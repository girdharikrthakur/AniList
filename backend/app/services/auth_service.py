import base64
from datetime import datetime, timedelta
import hashlib
import hmac
import io
import json
import logging
import re
import secrets
import time
from typing import Any, Dict, List, Optional, Tuple
from fastapi import HTTPException, status
import pyotp
import qrcode
from sqlalchemy import delete, func, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from app.auth.jwt import (
    create_access_token,
    create_refresh_token,
    create_mfa_token,
    decode_mfa_token,
    hash_token,
)
from app.auth.crypto import (
    encrypt_secret,
    decrypt_secret,
    encrypt_setting_secret,
    decrypt_setting_secret,
    hash_recovery_code,
    verify_recovery_code,
    generate_recovery_codes,
    normalize_recovery_code,
    generate_device_token,
    hash_device_token,
    hash_fingerprint,
)
from app.auth.password import hash_password_async, verify_password_async
from app.auth.oauth import (
    build_anilist_authorize_url,
    create_oauth_state,
    exchange_anilist_code,
    validate_anilist_redirect_uri,
    verify_discord_token,
    verify_github_token,
    verify_google_token,
    verify_oauth_state,
)
from app.config import settings
from app.core.cache import cache_service
from app.models.admin import SystemSetting
from app.models.user import EmailOTP, OAuthAccount, RefreshToken, User, UserRecoveryCode, UserSMSOTP, UserTrustedDevice
from app.schemas.auth import (
    AniListAuthorizeUrlResponse,
    AniListLinkStatusResponse,
    AuthProviderCapabilityItem,
    AuthProvidersCapabilitiesResponse,
    EmailOTPSendResponse,
    LoginResponse,
    OAuthLoginRequest,
    RegenerateRecoveryCodesResponse,
    TokenResponse,
    TwoFactorConfirmResponse,
    TwoFactorSetupResponse,
    TrustedDeviceItem,
    TrustedDeviceListResponse,
    TwoFactorStatusResponse,
    UserLogin,
    UserRegister,
)
from app.schemas.user import UserResponse, validate_app_email
from app.services.email_service import EmailService
from app.services.service_verification_service import (
    DeliveryResult,
    ServiceVerificationService,
    mask_email_target,
    mask_phone_target,
)
from app.services.sms_service import SMSService, normalize_phone_number

logger = logging.getLogger("anitrack.auth")
_OTP_PURPOSE_EMAIL_VERIFICATION = "email_verification"
_OTP_PURPOSE_PASSWORD_RESET = "password_reset"
_OTP_PURPOSE_2FA = "two_factor_auth"


def _mask_email(email: str) -> str:
    """Mask email address for secure 2FA prompts (e.g. g***k@gmail.com)."""
    parts = email.split("@")
    if len(parts) != 2:
        return "***"
    name, domain = parts
    if len(name) <= 2:
        masked_name = name[0] + "***" if len(name) >= 1 else "***"
    else:
        masked_name = name[0] + "***" + name[-1]
    return f"{masked_name}@{domain}"


def _mask_phone(phone: Optional[str]) -> Optional[str]:
    """Mask phone number for secure 2FA prompts (e.g. ******1234)."""
    if not phone:
        return None
    cleaned = re.sub(r"\D", "", phone)
    if len(cleaned) <= 4:
        return "****"
    return f"******{cleaned[-4:]}"


def _hash_otp(user_id: int, email: str, purpose: str, code: str) -> str:
    payload = f"{user_id}:{email.lower()}:{purpose}:{code}".encode("utf-8")
    return hmac.new(
        settings.SECRET_KEY.encode("utf-8"), payload, hashlib.sha256
    ).hexdigest()


async def _is_registration_allowed(db: AsyncSession) -> bool:
    """Check whether new user registration is enabled in system settings."""
    row = (
        await db.execute(select(SystemSetting.value_json).where(SystemSetting.key == "allow_registration"))
    ).scalar_one_or_none()
    if row is None:
        return True
    try:
        val = json.loads(row)
        return bool(val) if isinstance(val, bool) else True
    except Exception:
        return True


class AuthService:
    @staticmethod
    async def register_user(db: AsyncSession, data: UserRegister) -> User:
        """Register a new user with email and password."""
        if not await _is_registration_allowed(db):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="New user registration is currently disabled by administrator.",
            )
        # Check existing email
        stmt = select(User).where(User.email == data.email.lower())
        result = await db.execute(stmt)
        if result.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A user with this email already exists.",
            )

        # Check existing username (case-insensitive to match availability check)
        stmt = select(User).where(func.lower(User.username) == data.username.lower())
        result = await db.execute(stmt)
        if result.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A user with this username already exists.",
            )

        user = User(
            email=data.email.lower(),
            username=data.username,
            hashed_password=await hash_password_async(data.password),
            role="user",
            is_active=True,
            is_verified=False,
        )
        db.add(user)
        try:
            await db.commit()
        except IntegrityError:
            await db.rollback()
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A user with this email or username already exists.",
            )
        await db.refresh(user)
        return user

    @staticmethod
    async def authenticate_user(db: AsyncSession, data: UserLogin) -> User:
        """Verify email and password credentials."""
        stmt = select(User).where(User.email == data.email.lower())
        result = await db.execute(stmt)
        user = result.scalar_one_or_none()

        if not user or not user.hashed_password:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password.",
            )

        if not await verify_password_async(data.password, user.hashed_password):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password.",
            )

        if not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This account has been deactivated.",
            )

        if not user.is_verified:
            from app.services.admin_service import AdminService
            email_cfg = await AdminService.get_auth_email_raw_config(db)
            if email_cfg.get("require_verification_to_login", False):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Email verification is required before login. Please verify your OTP code.",
                )

        return user

    @staticmethod
    async def issue_tokens(
        db: AsyncSession,
        user: User,
        trusted_device_token: Optional[str] = None,
    ) -> TokenResponse:
        """Generate access and refresh tokens for user and enforce admin concurrent session limits."""
        raw_refresh, token_hash, expires_at = create_refresh_token()

        ADMIN_STAFF_ROLES = {"super_admin", "admin", "moderator", "catalog_editor", "analyst"}
        if user.role in ADMIN_STAFF_ROLES:
            # Query configured max concurrent sessions (1 to 5, default 1)
            setting_row = (
                await db.execute(
                    select(SystemSetting).where(SystemSetting.key == "admin_max_concurrent_sessions")
                )
            ).scalar_one_or_none()
            max_sessions = 1
            if setting_row and setting_row.value_json:
                try:
                    val = json.loads(setting_row.value_json)
                    if isinstance(val, int) and 1 <= val <= 5:
                        max_sessions = val
                except Exception:
                    pass

            # Query existing active unrevoked refresh tokens
            active_tokens = (
                await db.execute(
                    select(RefreshToken)
                    .where(
                        RefreshToken.user_id == user.id,
                        RefreshToken.revoked.is_(False),
                        RefreshToken.expires_at > datetime.utcnow(),
                    )
                    .order_by(RefreshToken.created_at.asc())
                )
            ).scalars().all()

            # If at or exceeding limit, revoke the oldest active session(s)
            if len(active_tokens) >= max_sessions:
                num_to_revoke = len(active_tokens) - max_sessions + 1
                for old_tok in active_tokens[:num_to_revoke]:
                    old_tok.revoked = True
                    await cache_service.set_raw(f"admin_session_valid:{user.id}:{old_tok.id}", "0", ttl_seconds=3600)

        refresh_record = RefreshToken(
            user_id=user.id,
            token_hash=token_hash,
            expires_at=expires_at,
            revoked=False,
        )
        db.add(refresh_record)
        await db.flush()

        token_data = {
            "sub": str(user.id),
            "email": user.email,
            "username": user.username,
            "role": user.role,
            "sid": str(refresh_record.id),
        }
        access_token = create_access_token(data=token_data)
        await db.commit()

        if user.role in ADMIN_STAFF_ROLES:
            await cache_service.set_raw(f"admin_session_valid:{user.id}:{refresh_record.id}", "1", ttl_seconds=600)

        return TokenResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            token_type="bearer",
            user=UserResponse.model_validate(user),
            trusted_device_token=trusted_device_token,
        )

    @staticmethod
    async def refresh_access_token(db: AsyncSession, raw_refresh_token: str) -> TokenResponse:
        """Rotate refresh token atomically (with reuse detection) and issue a fresh access token."""
        token_hash = hash_token(raw_refresh_token)
        stmt = select(RefreshToken).where(RefreshToken.token_hash == token_hash)
        result = await db.execute(stmt)
        record = result.scalar_one_or_none()

        if record and record.revoked:
            # Reuse of an already-rotated/revoked refresh token signals token theft:
            # revoke all active refresh tokens in the family so the chain cannot mint more tokens.
            await AuthService._revoke_user_refresh_tokens(db, record.user_id)
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Refresh token reuse detected. All active refresh sessions have been revoked.",
            )

        if not record or record.expires_at < datetime.utcnow():
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired refresh token.",
            )

        # Atomic conditional revocation prevents concurrent replay of the same refresh token
        revoke_res = await db.execute(
            update(RefreshToken)
            .where(RefreshToken.id == record.id, RefreshToken.revoked.is_(False))
            .values(revoked=True)
        )
        if revoke_res.rowcount != 1:
            await AuthService._revoke_user_refresh_tokens(db, record.user_id)
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Refresh token has already been used or revoked.",
            )

        # Invalidate old admin session cache key on rotation
        await cache_service.set_raw(f"admin_session_valid:{record.user_id}:{record.id}", "0", ttl_seconds=300)

        # Fetch user
        stmt_user = select(User).where(User.id == record.user_id)
        user_res = await db.execute(stmt_user)
        user = user_res.scalar_one_or_none()
        if not user or not user.is_active:
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="User no longer exists or is inactive.",
            )

        # Issue new token pair (commits both old token revocation and new token creation)
        return await AuthService.issue_tokens(db, user)

    @staticmethod
    async def revoke_refresh_token(
        db: AsyncSession,
        raw_refresh_token: str,
        user_id: Optional[int] = None,
        access_sid: Optional[int] = None,
    ) -> None:
        """Revoke refresh token and blocklist access session sid on logout."""
        token_hash = hash_token(raw_refresh_token)
        stmt = select(RefreshToken).where(RefreshToken.token_hash == token_hash)
        if user_id is not None:
            stmt = stmt.where(RefreshToken.user_id == user_id)
        result = await db.execute(stmt)
        record = result.scalar_one_or_none()
        revoked_ttl = settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60 + 60
        if record and not record.revoked:
            record.revoked = True
            await db.commit()
            await cache_service.set_raw(f"admin_session_valid:{record.user_id}:{record.id}", "0", ttl_seconds=300)
            await cache_service.set_raw(f"revoked_sid:{record.user_id}:{record.id}", "1", ttl_seconds=revoked_ttl)
        if access_sid is not None and user_id is not None:
            await cache_service.set_raw(f"admin_session_valid:{user_id}:{access_sid}", "0", ttl_seconds=300)
            await cache_service.set_raw(f"revoked_sid:{user_id}:{access_sid}", "1", ttl_seconds=revoked_ttl)

    @staticmethod
    async def _revoke_user_refresh_tokens(db: AsyncSession, user_id: int) -> None:
        """Revoke all active refresh tokens on refresh replay without terminating held short-lived sessions."""
        res = await db.execute(
            select(RefreshToken.id).where(
                RefreshToken.user_id == user_id,
                RefreshToken.revoked.is_(False),
            )
        )
        active_sids = res.scalars().all()
        await db.execute(
            update(RefreshToken)
            .where(RefreshToken.user_id == user_id, RefreshToken.revoked.is_(False))
            .values(revoked=True)
        )
        await db.commit()
        for sid in active_sids:
            await cache_service.set_raw(f"admin_session_valid:{user_id}:{sid}", "0", ttl_seconds=300)

    @staticmethod
    async def revoke_all_user_tokens(db: AsyncSession, user_id: int) -> None:
        """Revoke all active refresh tokens and invalidate active JWT sessions for a user."""
        res = await db.execute(
            select(RefreshToken.id).where(
                RefreshToken.user_id == user_id,
                RefreshToken.revoked.is_(False),
            )
        )
        active_sids = res.scalars().all()
        max_sid = (
            await db.execute(
                select(func.max(RefreshToken.id)).where(RefreshToken.user_id == user_id)
            )
        ).scalar_one_or_none()
        await db.execute(
            update(RefreshToken)
            .where(RefreshToken.user_id == user_id, RefreshToken.revoked.is_(False))
            .values(revoked=True)
        )
        await db.execute(
            update(UserTrustedDevice)
            .where(UserTrustedDevice.user_id == user_id, UserTrustedDevice.is_revoked.is_(False))
            .values(is_revoked=True)
        )
        await db.commit()
        for sid in active_sids:
            await cache_service.set_raw(f"admin_session_valid:{user_id}:{sid}", "0", ttl_seconds=300)
        if max_sid is not None:
            await cache_service.set_raw(
                f"user_min_valid_sid:{user_id}",
                str(int(max_sid) + 1),
                ttl_seconds=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60 + 60,
            )
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user_id)

    @staticmethod
    async def authenticate_oauth(
        db: AsyncSession,
        data: OAuthLoginRequest,
        ip_address: Optional[str] = None,
    ) -> LoginResponse:
        """Handle Google, GitHub, or Discord OAuth token exchange & user upsert with mandatory 2FA enforcement."""
        from app.services.admin_service import AdminService
        oauth_cfg = await AdminService.get_auth_oauth_raw_config(db)
        oauth_start = time.perf_counter()
        service_type = f"oauth_{data.provider}"

        try:
            if data.provider == "google":
                if not oauth_cfg.get("google_enabled", False) and not settings.GOOGLE_CLIENT_ID:
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Google OAuth is currently disabled by administrator.",
                    )
                info = await verify_google_token(
                    data.id_token_or_code,
                    expected_client_id=oauth_cfg.get("google_client_id"),
                )
            elif data.provider == "github":
                if not oauth_cfg.get("github_enabled", False):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="GitHub OAuth is currently disabled by administrator.",
                    )
                info = await verify_github_token(
                    data.id_token_or_code,
                    expected_client_id=oauth_cfg.get("github_client_id"),
                    expected_client_secret=oauth_cfg.get("github_client_secret"),
                )
            elif data.provider == "discord":
                if not oauth_cfg.get("discord_enabled", False):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Discord OAuth is currently disabled by administrator.",
                    )
                info = await verify_discord_token(
                    data.id_token_or_code,
                    expected_client_id=oauth_cfg.get("discord_client_id"),
                )
            elif data.provider == "anilist":
                anilist_id_cfg = (oauth_cfg.get("anilist_client_id") or settings.ANILIST_CLIENT_ID or "").strip()
                anilist_secret_cfg = (
                    oauth_cfg.get("anilist_client_secret") or settings.ANILIST_CLIENT_SECRET or ""
                ).strip()
                anilist_enabled = bool(oauth_cfg.get("anilist_enabled", False) or (anilist_id_cfg and anilist_secret_cfg))
                if not anilist_enabled:
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="AniList OAuth is currently disabled by administrator.",
                    )
                if data.state and not verify_oauth_state(data.state, expected_purpose="login"):
                    raise HTTPException(
                        status_code=status.HTTP_401_UNAUTHORIZED,
                        detail="Invalid or expired AniList OAuth state parameter.",
                    )
                info = await exchange_anilist_code(
                    data.id_token_or_code,
                    redirect_uri=data.redirect_uri or oauth_cfg.get("anilist_redirect_uri"),
                    expected_client_id=anilist_id_cfg,
                    expected_client_secret=anilist_secret_cfg,
                )
            else:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Unsupported OAuth provider: {data.provider}",
                )
        except HTTPException as exc:
            await ServiceVerificationService.record_event(
                db,
                service_type=service_type,
                operation="oauth_login",
                provider=data.provider,
                status="failed",
                latency_ms=int((time.perf_counter() - oauth_start) * 1000),
                error_code=f"HTTP_{exc.status_code}",
                error_detail=str(exc.detail)[:450],
            )
            raise

        await ServiceVerificationService.record_event(
            db,
            service_type=service_type,
            operation="oauth_login",
            provider=data.provider,
            status="verified",
            target_masked=mask_email_target(info.get("email")),
            latency_ms=int((time.perf_counter() - oauth_start) * 1000),
        )

        provider_user_id = info["provider_user_id"]
        email = info["email"].lower()
        email_verified = bool(info.get("email_verified", False))
        name = info["name"]
        avatar = info.get("avatar_url")

        # Check if oauth account exists
        stmt = select(OAuthAccount).where(
            OAuthAccount.provider == data.provider,
            OAuthAccount.provider_user_id == provider_user_id,
        )
        res = await db.execute(stmt)
        oauth_acc = res.scalar_one_or_none()

        raw_access_token = info.get("access_token")
        raw_refresh_token = info.get("refresh_token")
        expires_in = info.get("expires_in")
        expires_at = (
            datetime.utcnow() + timedelta(seconds=int(expires_in))
            if isinstance(expires_in, (int, float)) and expires_in > 0
            else None
        )

        if oauth_acc:
            stmt_user = select(User).where(User.id == oauth_acc.user_id)
            user_res = await db.execute(stmt_user)
            user = user_res.scalar_one()
            if raw_access_token:
                oauth_acc.access_token = encrypt_setting_secret(str(raw_access_token))
            if raw_refresh_token:
                oauth_acc.refresh_token = encrypt_setting_secret(str(raw_refresh_token))
            if expires_at is not None:
                oauth_acc.expires_at = expires_at
            if avatar and not user.avatar_url:
                user.avatar_url = avatar
            await db.commit()
            await db.refresh(user)
        else:
            # Check if user with same email exists
            stmt_user = select(User).where(User.email == email)
            user_res = await db.execute(stmt_user)
            user = user_res.scalar_one_or_none()

            if user and not email_verified:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="Cannot link OAuth account to existing user without verified email.",
                )

            if not user:
                if not await _is_registration_allowed(db):
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="New user registration is currently disabled by administrator.",
                    )
                # Generate unique clean username
                sanitized = re.sub(r"[^a-zA-Z0-9_.-]", "", name.replace(" ", "")).lower()[:20]
                base_username = sanitized if len(sanitized) >= 3 else "anitrackuser"
                username = base_username
                counter = 1
                while True:
                    check_stmt = select(User).where(User.username == username)
                    check_res = await db.execute(check_stmt)
                    if not check_res.scalar_one_or_none():
                        break
                    username = f"{base_username[:16]}{counter}"
                    counter += 1

                user = User(
                    email=email,
                    username=username,
                    avatar_url=avatar,
                    role="user",
                    is_active=True,
                    is_verified=email_verified,
                )
                db.add(user)
                await db.flush()

            # Link OAuth account with encrypted tokens when present
            new_oauth = OAuthAccount(
                user_id=user.id,
                provider=data.provider,
                provider_user_id=provider_user_id,
                access_token=encrypt_setting_secret(str(raw_access_token)) if raw_access_token else None,
                refresh_token=encrypt_setting_secret(str(raw_refresh_token)) if raw_refresh_token else None,
                expires_at=expires_at,
            )
            db.add(new_oauth)
            try:
                await db.commit()
            except IntegrityError:
                await db.rollback()
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="OAuth account conflict while linking. Please try again.",
                )
            await db.refresh(user)

        if not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This account has been deactivated.",
            )

        if user.is_two_factor_enabled:
            if data.trusted_device_token:
                is_valid, rotated_token = await AuthService.validate_and_rotate_trusted_device(
                    db,
                    user=user,
                    raw_token=data.trusted_device_token,
                    fingerprint=data.device_fingerprint,
                    ip_address=ip_address,
                )
                if is_valid:
                    token_resp = await AuthService.issue_tokens(
                        db, user, trusted_device_token=rotated_token
                    )
                    return LoginResponse(
                        access_token=token_resp.access_token,
                        token_type=token_resp.token_type,
                        refresh_token=token_resp.refresh_token,
                        user=token_resp.user,
                        trusted_device_token=token_resp.trusted_device_token,
                        requires_2fa=False,
                    )
            return await AuthService.create_mfa_challenge(db, user)

        token_resp = await AuthService.issue_tokens(db, user)
        return LoginResponse(
            access_token=token_resp.access_token,
            token_type=token_resp.token_type,
            refresh_token=token_resp.refresh_token,
            user=token_resp.user,
            requires_2fa=False,
        )

    @staticmethod
    async def send_email_verification_otp(
        db: AsyncSession,
        user: User,
        *,
        enforce_cooldown: bool = True,
    ) -> EmailOTPSendResponse:
        """Generate, store (hashed), and email a 6-digit verification OTP."""
        if user.is_verified:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Email is already verified.",
            )

        from app.services.admin_service import AdminService
        email_cfg = await AdminService.get_auth_email_raw_config(db)
        if not email_cfg.get("otp_enabled", True):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Email OTP verification is currently disabled by administrator.",
            )

        cooldown_sec = max(
            60,
            int(email_cfg.get("otp_resend_cooldown_seconds") or settings.OTP_RESEND_COOLDOWN_SECONDS),
        )
        expire_min = int(email_cfg.get("otp_expire_minutes") or settings.OTP_EXPIRE_MINUTES)

        now = datetime.utcnow()
        if enforce_cooldown:
            latest_stmt = (
                select(EmailOTP)
                .where(
                    EmailOTP.user_id == user.id,
                    EmailOTP.purpose == _OTP_PURPOSE_EMAIL_VERIFICATION,
                )
                .order_by(EmailOTP.created_at.desc(), EmailOTP.id.desc())
                .limit(1)
            )
            latest = (await db.execute(latest_stmt)).scalar_one_or_none()
            if latest:
                elapsed = (now - latest.created_at).total_seconds()
                if elapsed < cooldown_sec:
                    remaining = max(1, int(cooldown_sec - elapsed))
                    raise HTTPException(
                        status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                        detail=f"Please wait {remaining}s before requesting a new verification code.",
                        headers={"Retry-After": str(remaining)},
                    )

        await db.execute(
            update(EmailOTP)
            .where(
                EmailOTP.user_id == user.id,
                EmailOTP.purpose == _OTP_PURPOSE_EMAIL_VERIFICATION,
                EmailOTP.consumed_at.is_(None),
            )
            .values(consumed_at=now)
        )

        code = f"{secrets.randbelow(1_000_000):06d}"
        otp_record = EmailOTP(
            user_id=user.id,
            email=user.email,
            purpose=_OTP_PURPOSE_EMAIL_VERIFICATION,
            code_hash=_hash_otp(user.id, user.email, _OTP_PURPOSE_EMAIL_VERIFICATION, code),
            attempts=0,
            expires_at=now + timedelta(minutes=expire_min),
            created_at=now,
        )
        db.add(otp_record)
        await db.commit()
        await db.refresh(otp_record)

        delivery = await EmailService.send_otp_email(
            to_email=user.email,
            username=user.username,
            code=code,
            expires_minutes=expire_min,
            custom_config=email_cfg,
        )
        if delivery is None:
            delivery = DeliveryResult(
                ok=True,
                delivery_status="sent",
                channel="email",
                provider="smtp",
                message="Verification code sent to your email.",
            )
        await ServiceVerificationService.record_event(
            db,
            service_type="email_smtp",
            operation="email_verify_otp",
            provider=delivery.provider,
            status=delivery.delivery_status,
            user_id=user.id,
            target_masked=mask_email_target(user.email),
            latency_ms=delivery.latency_ms,
            error_code=delivery.error_code,
            error_detail=delivery.error_detail,
        )
        if not delivery.ok:
            otp_record.consumed_at = datetime.utcnow()
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=delivery.message or "Failed to deliver verification email. Please try again shortly.",
            )

        return EmailOTPSendResponse(
            message=delivery.message or "Verification code sent to your email.",
            expires_in_seconds=expire_min * 60,
            cooldown_seconds=cooldown_sec,
            delivery_status=delivery.delivery_status,
            delivery_channel="email",
            delivery_provider=delivery.provider,
        )

    @staticmethod
    async def verify_email_otp(db: AsyncSession, user: User, code: str) -> User:
        """Verify a 6-digit email OTP and mark the user's email as verified."""
        if user.is_verified:
            return user

        now = datetime.utcnow()
        stmt = (
            select(EmailOTP)
            .where(
                EmailOTP.user_id == user.id,
                EmailOTP.purpose == _OTP_PURPOSE_EMAIL_VERIFICATION,
                EmailOTP.consumed_at.is_(None),
            )
            .order_by(EmailOTP.created_at.desc(), EmailOTP.id.desc())
            .limit(1)
        )
        record = (await db.execute(stmt)).scalar_one_or_none()
        if not record:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No active verification code found. Please request a new code.",
            )

        if record.expires_at < now:
            record.consumed_at = now
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Verification code has expired. Please request a new code.",
            )

        if record.attempts >= settings.OTP_MAX_ATTEMPTS:
            record.consumed_at = now
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many incorrect attempts. Please request a new code.",
            )

        expected_hash = _hash_otp(
            user.id, user.email, _OTP_PURPOSE_EMAIL_VERIFICATION, code.strip()
        )
        if not hmac.compare_digest(record.code_hash, expected_hash):
            record.attempts += 1
            remaining = settings.OTP_MAX_ATTEMPTS - record.attempts
            if remaining <= 0:
                record.consumed_at = now
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many incorrect attempts. Please request a new code.",
                )
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid verification code. {remaining} attempt(s) remaining.",
            )

        record.consumed_at = now
        user.is_verified = True
        await db.commit()
        await db.refresh(user)
        return user

    @staticmethod
    async def _authenticate_unverified_credentials(
        db: AsyncSession, email: str, password: str
    ) -> User:
        """Verify email + password for an active user needing pre-login email verification."""
        stmt = select(User).where(User.email == email.strip().lower())
        user = (await db.execute(stmt)).scalar_one_or_none()
        if not user or not user.hashed_password:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password.",
            )
        if not await verify_password_async(password, user.hashed_password):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password.",
            )
        if not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This account has been deactivated.",
            )
        return user

    @staticmethod
    async def resend_unverified_login_otp(
        db: AsyncSession, email: str, password: str
    ) -> EmailOTPSendResponse:
        """Send/resend email verification OTP for a user blocked at login prior to verification."""
        user = await AuthService._authenticate_unverified_credentials(db, email, password)
        return await AuthService.send_email_verification_otp(db, user, enforce_cooldown=True)

    @staticmethod
    async def verify_unverified_login_otp(
        db: AsyncSession,
        email: str,
        password: str,
        code: str,
    ) -> LoginResponse:
        """Verify email OTP with credentials and complete sign-in (or 2FA challenge)."""
        user = await AuthService._authenticate_unverified_credentials(db, email, password)
        user = await AuthService.verify_email_otp(db, user, code)
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)
        if user.is_two_factor_enabled:
            return await AuthService.create_mfa_challenge(db, user)
        token_resp = await AuthService.issue_tokens(db, user)
        return LoginResponse(
            access_token=token_resp.access_token,
            token_type=token_resp.token_type,
            refresh_token=token_resp.refresh_token,
            user=token_resp.user,
            requires_2fa=False,
        )

    @staticmethod
    async def delete_user_account(db: AsyncSession, user_id: int) -> None:
        """Permanently delete a user account and all personal data (GDPR Right to Erasure)."""
        user = await db.get(User, user_id)
        if not user:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        await AuthService.revoke_all_user_tokens(db, user_id)
        await db.delete(user)
        await db.commit()

    @staticmethod
    async def export_user_data(db: AsyncSession, user_id: int) -> dict:
        """Export all personal data associated with a user (GDPR Right to Data Portability)."""
        user = await db.get(User, user_id)
        if not user:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

        # 1. Watchlist
        from app.models.watchlist import Watchlist
        wl_stmt = select(Watchlist).where(Watchlist.user_id == user_id)
        wl_res = await db.execute(wl_stmt)
        watchlist_items = [
            {
                "anime_id": item.anime_id,
                "status": item.status,
                "progress": item.progress,
                "score": item.score,
                "notes": item.notes,
                "started_at": item.started_at.isoformat() if item.started_at else None,
                "completed_at": item.completed_at.isoformat() if item.completed_at else None,
                "created_at": item.created_at.isoformat() if item.created_at else None,
                "updated_at": item.updated_at.isoformat() if item.updated_at else None,
            }
            for item in wl_res.scalars().all()
        ]

        # 2. Ratings & Reviews
        from app.models.rating import AnimeRating
        r_stmt = select(AnimeRating).where(AnimeRating.user_id == user_id)
        r_res = await db.execute(r_stmt)
        ratings = [
            {
                "anime_id": r.anime_id,
                "score": r.score,
                "review": r.review,
                "created_at": r.created_at.isoformat() if r.created_at else None,
                "updated_at": r.updated_at.isoformat() if r.updated_at else None,
            }
            for r in r_res.scalars().all()
        ]

        # 3. Episode Notes
        from app.models.episode import EpisodeNote
        ep_stmt = select(EpisodeNote).where(EpisodeNote.user_id == user_id)
        ep_res = await db.execute(ep_stmt)
        episode_notes = [
            {
                "anime_id": note.anime_id,
                "episode_number": note.episode_number,
                "note": note.note_text,
                "rating": note.rating,
                "created_at": note.created_at.isoformat() if note.created_at else None,
                "updated_at": note.updated_at.isoformat() if note.updated_at else None,
            }
            for note in ep_res.scalars().all()
        ]

        # 4. Community Posts & Comments
        from app.models.community import FeedPost, PostComment
        p_stmt = select(FeedPost).where(FeedPost.author_id == user_id)
        p_res = await db.execute(p_stmt)
        posts = [
            {
                "post_id": p.id,
                "title": p.title,
                "body": p.body,
                "category_tag": p.category_tag,
                "created_at": p.created_at.isoformat() if p.created_at else None,
            }
            for p in p_res.scalars().all()
        ]

        c_stmt = select(PostComment).where(PostComment.author_id == user_id)
        c_res = await db.execute(c_stmt)
        comments = [
            {
                "comment_id": c.id,
                "post_id": c.post_id,
                "body": c.body,
                "created_at": c.created_at.isoformat() if c.created_at else None,
            }
            for c in c_res.scalars().all()
        ]

        return {
            "format": "AniTrack GDPR User Archive v1.0",
            "exported_at": datetime.utcnow().isoformat() + "Z",
            "profile": {
                "id": user.id,
                "email": user.email,
                "username": user.username,
                "avatar_url": user.avatar_url,
                "role": user.role,
                "is_verified": user.is_verified,
                "created_at": user.created_at.isoformat() if user.created_at else None,
                "preferences": user.preferences,
            },
            "watchlist": watchlist_items,
            "ratings": ratings,
            "episode_notes": episode_notes,
            "community": {
                "posts": posts,
                "comments": comments,
            },
        }

    @staticmethod
    async def check_username_availability(db: AsyncSession, username: str) -> tuple[bool, str]:
        """Check if username meets syntax rules and is not already registered."""
        cleaned = username.strip() if username else ""
        if len(cleaned) < 3 or len(cleaned) > 50:
            return False, "Username must be between 3 and 50 characters."
        if any(c.isspace() for c in cleaned):
            return False, "Username cannot contain spaces."
        if not re.match(r"^[A-Za-z0-9_.-]+$", cleaned):
            return False, "Username can only contain letters, numbers, underscores, periods, and hyphens."

        stmt = select(User.id).where(func.lower(User.username) == cleaned.lower()).limit(1)
        res = await db.execute(stmt)
        if res.scalar_one_or_none() is not None:
            return False, "This username is already taken."
        return True, "Username is available."

    @staticmethod
    async def check_email_availability(db: AsyncSession, email: str) -> tuple[bool, str]:
        """Check if email is syntactically valid and not already registered."""
        cleaned = email.strip() if email else ""
        if not cleaned:
            return False, "Email cannot be empty."
        try:
            validated_email = validate_app_email(cleaned)
        except Exception:
            return False, "Please enter a valid email address."

        stmt = select(User.id).where(User.email == validated_email.lower()).limit(1)
        res = await db.execute(stmt)
        if res.scalar_one_or_none() is not None:
            return False, "This email is already in use."
        return True, "Email is available."

    @staticmethod
    async def request_password_reset(db: AsyncSession, email: str) -> dict:
        """Issue a 6-digit password reset OTP with anti-enumeration protection and rate limiting."""
        email_clean = email.strip().lower()
        stmt = select(User).where(User.email == email_clean)
        res = await db.execute(stmt)
        user = res.scalar_one_or_none()

        cooldown_sec = 60
        expire_min = 15
        email_hash = hashlib.sha256(email_clean.encode("utf-8")).hexdigest()[:24]
        email_cd_key = f"rl:pw_reset_email:{email_hash}"

        generic_response = {
            "message": "If an account exists with this email address, a 6-digit password reset code has been sent.",
            "cooldown_seconds": cooldown_sec,
            "expires_in_seconds": expire_min * 60,
            "delivery_status": "sent",
            "delivery_channel": "email",
            "delivery_provider": "smtp",
        }

        if await cache_service.get_raw(email_cd_key):
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=f"Please wait {cooldown_sec}s before requesting a new password reset code.",
                headers={"Retry-After": str(cooldown_sec)},
            )

        if not user or not user.is_active:
            await cache_service.set_raw(email_cd_key, "1", ttl_seconds=cooldown_sec)
            return generic_response

        from app.services.admin_service import AdminService
        email_cfg = await AdminService.get_auth_email_raw_config(db)

        now = datetime.utcnow()
        latest_stmt = (
            select(EmailOTP)
            .where(
                EmailOTP.user_id == user.id,
                EmailOTP.purpose == _OTP_PURPOSE_PASSWORD_RESET,
            )
            .order_by(EmailOTP.created_at.desc(), EmailOTP.id.desc())
            .limit(1)
        )
        latest = (await db.execute(latest_stmt)).scalar_one_or_none()
        if latest:
            elapsed = (now - latest.created_at).total_seconds()
            if elapsed < cooldown_sec:
                remaining = max(1, int(cooldown_sec - elapsed))
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail=f"Please wait {remaining}s before requesting a new password reset code.",
                    headers={"Retry-After": str(remaining)},
                )

        await db.execute(
            update(EmailOTP)
            .where(
                EmailOTP.user_id == user.id,
                EmailOTP.purpose == _OTP_PURPOSE_PASSWORD_RESET,
                EmailOTP.consumed_at.is_(None),
            )
            .values(consumed_at=now)
        )

        code = f"{secrets.randbelow(1_000_000):06d}"
        otp_record = EmailOTP(
            user_id=user.id,
            email=user.email,
            purpose=_OTP_PURPOSE_PASSWORD_RESET,
            code_hash=_hash_otp(user.id, user.email, _OTP_PURPOSE_PASSWORD_RESET, code),
            attempts=0,
            expires_at=now + timedelta(minutes=expire_min),
            created_at=now,
        )
        db.add(otp_record)
        await db.commit()
        await db.refresh(otp_record)

        delivery = await EmailService.send_password_reset_email(
            to_email=user.email,
            username=user.username,
            code=code,
            expires_minutes=expire_min,
            custom_config=email_cfg,
        )
        if delivery is None:
            delivery = DeliveryResult(
                ok=True,
                delivery_status="sent",
                channel="email",
                provider="smtp",
                message=generic_response["message"],
            )
        await ServiceVerificationService.record_event(
            db,
            service_type="email_smtp",
            operation="password_reset_otp",
            provider=delivery.provider,
            status=delivery.delivery_status,
            user_id=user.id,
            target_masked=mask_email_target(user.email),
            latency_ms=delivery.latency_ms,
            error_code=delivery.error_code,
            error_detail=delivery.error_detail,
        )
        if not delivery.ok:
            otp_record.consumed_at = datetime.utcnow()
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=delivery.message or "Failed to deliver password reset email. Please try again shortly.",
            )

        await cache_service.set_raw(email_cd_key, "1", ttl_seconds=cooldown_sec)
        return generic_response

    @staticmethod
    async def confirm_password_reset(db: AsyncSession, email: str, code: str, new_password: str) -> dict:
        """Verify the 6-digit OTP, update password, and revoke all active user tokens."""
        email_clean = email.strip().lower()
        stmt = select(User).where(User.email == email_clean)
        res = await db.execute(stmt)
        user = res.scalar_one_or_none()

        if not user or not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid password reset code or email.",
            )

        now = datetime.utcnow()
        otp_stmt = (
            select(EmailOTP)
            .where(
                EmailOTP.user_id == user.id,
                EmailOTP.purpose == _OTP_PURPOSE_PASSWORD_RESET,
                EmailOTP.consumed_at.is_(None),
            )
            .order_by(EmailOTP.created_at.desc(), EmailOTP.id.desc())
            .limit(1)
        )
        otp_record = (await db.execute(otp_stmt)).scalar_one_or_none()
        if not otp_record:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No active password reset request found. Please request a new code.",
            )

        if otp_record.expires_at < now:
            otp_record.consumed_at = now
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Password reset code has expired. Please request a new one.",
            )

        max_attempts = 5
        if otp_record.attempts >= max_attempts:
            otp_record.consumed_at = now
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many failed attempts. Please request a new reset code.",
            )

        expected_hash = _hash_otp(user.id, user.email, _OTP_PURPOSE_PASSWORD_RESET, code.strip())
        if not hmac.compare_digest(otp_record.code_hash, expected_hash):
            otp_record.attempts += 1
            await db.commit()
            remaining_attempts = max_attempts - otp_record.attempts
            if remaining_attempts <= 0:
                otp_record.consumed_at = now
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Invalid reset code. Maximum attempts exceeded. Please request a new code.",
                )
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid reset code. {remaining_attempts} attempts remaining.",
            )

        # Mark OTP consumed
        otp_record.consumed_at = now

        # Update password
        user.hashed_password = await hash_password_async(new_password)
        user.is_verified = True

        # Revoke all active sessions
        await AuthService.revoke_all_user_tokens(db, user.id)

        await db.commit()
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)

        return {"message": "Password has been successfully reset. You may now sign in with your new password."}

    @staticmethod
    async def create_mfa_challenge(db: AsyncSession, user: User) -> LoginResponse:
        """Create a short-lived MFA challenge response when 2FA is active on the account."""
        allowed_methods = []
        if user.is_two_factor_enabled and user.totp_secret_encrypted:
            allowed_methods.append("totp")
        if user.email and user.is_verified:
            allowed_methods.append("email")
        if user.phone_number and getattr(user, "phone_verified", True):
            allowed_methods.append("sms")

        rec_count_res = await db.execute(
            select(func.count(UserRecoveryCode.id)).where(
                UserRecoveryCode.user_id == user.id,
                UserRecoveryCode.consumed_at.is_(None),
            )
        )
        if (rec_count_res.scalar() or 0) > 0:
            allowed_methods.append("recovery_code")

        if not allowed_methods:
            allowed_methods = ["totp"]

        mfa_token, jti = create_mfa_token(user.id, allowed_methods)
        primary_method = (
            user.two_factor_method
            if user.two_factor_method in allowed_methods
            else allowed_methods[0]
        )

        return LoginResponse(
            requires_2fa=True,
            mfa_token=mfa_token,
            allowed_methods=allowed_methods,
            primary_method=primary_method,
            masked_email=_mask_email(user.email) if user.email else None,
            masked_phone=_mask_phone(user.phone_number),
        )

    @staticmethod
    async def verify_mfa_challenge(
        db: AsyncSession,
        mfa_token: str,
        factor: str,
        code: str,
        remember_device: bool = False,
        device_name: Optional[str] = None,
        device_fingerprint: Optional[str] = None,
        ip_address: Optional[str] = None,
    ) -> TokenResponse:
        """Validate secondary factor during MFA challenge and issue final access & refresh tokens."""
        payload = decode_mfa_token(mfa_token)
        if not payload:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired multi-factor authentication token. Please login again.",
            )

        jti = payload.get("jti")
        user_id = int(payload.get("sub", 0))

        # Check if challenge token was already invalidated
        is_invalid = await cache_service.get_raw(f"mfa_invalidated:{jti}")
        if is_invalid == "1":
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="MFA challenge session has expired or was terminated. Please restart login.",
            )

        # Rate limiting / online guessing protection (NIST SP 800-63B keyed to user_id)
        lockout_key = f"mfa_lockout:{user_id}"
        if await cache_service.get_raw(lockout_key) == "1":
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Account temporarily locked due to excessive failed 2FA attempts. Please try again in 10 minutes.",
            )

        attempt_key = f"mfa_attempts:{user_id}"
        raw_attempts = await cache_service.get_raw(attempt_key)
        attempts = int(raw_attempts) if raw_attempts and raw_attempts.isdigit() else 0
        if attempts >= 5:
            await cache_service.set_raw(lockout_key, "1", ttl_seconds=600)
            await cache_service.set_raw(f"mfa_invalidated:{jti}", "1", ttl_seconds=600)
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Maximum verification attempts exceeded (5/5). Account locked for 10 minutes.",
            )

        # Verify requested factor was authorized by this challenge token
        allowed_methods = payload.get("allowed_methods") or []
        if factor not in allowed_methods:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Verification method is not enabled or permitted for this challenge.",
            )

        # Load user
        user = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
        if not user or not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="User account is inactive or not found.",
            )

        clean_code = code.strip()

        # Validate based on factor
        if factor == "totp":
            if not user.totp_secret_encrypted:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Authenticator app is not configured for this account.",
                )

            # Replay protection: check if code was already used within this window
            replay_key = f"totp_replay:{user.id}:{clean_code}"
            if await cache_service.get_raw(replay_key):
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="This one-time passcode has already been used. Please wait for the next time-step.",
                )

            try:
                secret = decrypt_secret(user.totp_secret_encrypted)
                totp = pyotp.TOTP(secret)
                if not totp.verify(clean_code, valid_window=1):
                    await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                    raise HTTPException(
                        status_code=status.HTTP_401_UNAUTHORIZED,
                        detail="Invalid authenticator code. Please check your authenticator app.",
                    )
            except Exception as e:
                if isinstance(e, HTTPException):
                    raise
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Failed to verify authenticator code.",
                )

            # Atomic replay claim (SEC-10: eliminate TOCTOU race)
            claimed = await cache_service.set_nx(replay_key, "1", ttl_seconds=90)
            if not claimed:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="This one-time passcode has already been used. Please wait for the next time-step.",
                )

        elif factor == "recovery_code":
            normalized_candidate = normalize_recovery_code(clean_code)
            rec_stmt = select(UserRecoveryCode).where(
                UserRecoveryCode.user_id == user.id,
                UserRecoveryCode.consumed_at.is_(None),
            )
            recovery_rows = (await db.execute(rec_stmt)).scalars().all()
            matched_row = None
            for row in recovery_rows:
                if verify_recovery_code(normalized_candidate, row.code_hash):
                    matched_row = row
                    break

            if not matched_row:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid or already consumed backup recovery code.",
                )

            # Atomic conditional consumption (SEC-10)
            now = datetime.utcnow()
            consume_res = await db.execute(
                update(UserRecoveryCode)
                .where(
                    UserRecoveryCode.id == matched_row.id,
                    UserRecoveryCode.consumed_at.is_(None),
                )
                .values(consumed_at=now)
            )
            if consume_res.rowcount != 1:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid or already consumed backup recovery code.",
                )
            await db.commit()

            # Count remaining
            remaining = len(recovery_rows) - 1
            await AuthService._send_and_log_security_alert(
                db,
                user=user,
                title="Emergency Recovery Code Used",
                description=f"A backup recovery code was just used to log into your AniTrack account. You have {remaining} recovery code(s) remaining.",
            )

        elif factor == "email":
            hashed_input = _hash_otp(user.id, user.email, _OTP_PURPOSE_2FA, clean_code)
            stmt = select(EmailOTP).where(
                EmailOTP.user_id == user.id,
                EmailOTP.purpose == _OTP_PURPOSE_2FA,
                EmailOTP.consumed_at.is_(None),
            ).order_by(EmailOTP.created_at.desc())
            otp_record = (await db.execute(stmt)).scalars().first()

            if not otp_record or otp_record.expires_at < datetime.utcnow():
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Email verification code has expired or was not requested. Please click 'Resend Code'.",
                )

            if otp_record.attempts >= settings.OTP_MAX_ATTEMPTS:
                otp_record.consumed_at = datetime.utcnow()
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Email verification code exceeded maximum attempts. Please click 'Resend Code'.",
                )

            if not hmac.compare_digest(otp_record.code_hash, hashed_input):
                otp_record.attempts += 1
                if otp_record.attempts >= settings.OTP_MAX_ATTEMPTS:
                    otp_record.consumed_at = datetime.utcnow()
                await db.commit()
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid email verification code.",
                )

            now = datetime.utcnow()
            consume_res = await db.execute(
                update(EmailOTP)
                .where(EmailOTP.id == otp_record.id, EmailOTP.consumed_at.is_(None))
                .values(consumed_at=now)
            )
            if consume_res.rowcount != 1:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Email verification code has already been consumed.",
                )
            await db.commit()

        elif factor == "sms":
            if not user.phone_number:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="No phone number configured for SMS verification.",
                )
            hashed_hmac = _hash_otp(user.id, user.phone_number, _OTP_PURPOSE_2FA, clean_code)
            hashed_legacy = hashlib.sha256(clean_code.encode("utf-8")).hexdigest()
            sms_stmt = select(UserSMSOTP).where(
                UserSMSOTP.user_id == user.id,
                UserSMSOTP.consumed_at.is_(None),
            ).order_by(UserSMSOTP.created_at.desc())
            sms_record = (await db.execute(sms_stmt)).scalars().first()

            if not sms_record or sms_record.expires_at < datetime.utcnow():
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="SMS code has expired or was not requested.",
                )

            if sms_record.attempts >= settings.OTP_MAX_ATTEMPTS:
                sms_record.consumed_at = datetime.utcnow()
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="SMS code exceeded maximum verification attempts. Please click 'Resend Code'.",
                )

            code_ok = hmac.compare_digest(sms_record.code_hash, hashed_hmac) or hmac.compare_digest(
                sms_record.code_hash, hashed_legacy
            )
            if not code_ok:
                sms_record.attempts += 1
                if sms_record.attempts >= settings.OTP_MAX_ATTEMPTS:
                    sms_record.consumed_at = datetime.utcnow()
                await db.commit()
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Invalid SMS verification code.",
                )

            now = datetime.utcnow()
            consume_res = await db.execute(
                update(UserSMSOTP)
                .where(UserSMSOTP.id == sms_record.id, UserSMSOTP.consumed_at.is_(None))
                .values(consumed_at=now)
            )
            if consume_res.rowcount != 1:
                await cache_service.set_raw(attempt_key, str(attempts + 1), ttl_seconds=300)
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="SMS verification code has already been consumed.",
                )
            await db.commit()
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Unsupported factor '{factor}'.",
            )

        # Invalidate challenge token and reset failure counters now that it was successfully used
        await cache_service.set_raw(f"mfa_invalidated:{jti}", "1", ttl_seconds=600)
        await cache_service.delete(attempt_key, f"mfa_lockout:{user_id}")

        trusted_device_token = None
        if remember_device:
            trusted_device_token = await AuthService.create_trusted_device(
                db,
                user=user,
                device_name=device_name or "Trusted Browser",
                fingerprint=device_fingerprint,
                ip_address=ip_address,
            )

        # Issue full tokens and enforce admin session concurrency
        return await AuthService.issue_tokens(
            db, user, trusted_device_token=trusted_device_token
        )

    @staticmethod
    async def send_mfa_otp(
        db: AsyncSession, mfa_token: str, factor: str, destination: Optional[str] = None
    ) -> dict:
        """Send a 6-digit OTP code to the user via Email or SMS during 2FA login challenge.
        
        Validates destination ownership against user record if destination verification is provided.
        """
        payload = decode_mfa_token(mfa_token)
        if not payload:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired multi-factor authentication token.",
            )

        jti = payload.get("jti")
        user_id = int(payload.get("sub", 0))
        if await cache_service.get_raw(f"mfa_invalidated:{jti}") == "1":
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="MFA challenge session has expired or was terminated.",
            )
        if await cache_service.get_raw(f"mfa_lockout:{user_id}") == "1":
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Account temporarily locked due to excessive failed 2FA attempts.",
            )
        if factor not in (payload.get("allowed_methods") or []):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Verification method is not enabled or permitted for this challenge.",
            )

        user = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
        if not user or not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="User account is inactive or not found.",
            )

        # Global platform-wide financial circuit breaker (max 100 per hour across all users)
        global_hourly_key = f"mfa_otp_global_count:{datetime.utcnow().strftime('%Y%m%d%H')}"
        hourly_count_raw = await cache_service.get_raw(global_hourly_key)
        hourly_count = int(hourly_count_raw) if hourly_count_raw and hourly_count_raw.isdigit() else 0
        if hourly_count >= 100:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="System verification volume limit temporarily reached. Please try again later.",
            )

        if factor == "email":
            if destination is not None and destination.strip():
                if destination.strip().lower() != user.email.lower():
                    fail_key = f"mfa_fail_dest:{user.id}"
                    fails = int(await cache_service.get_raw(fail_key) or 0) + 1
                    await cache_service.set_raw(fail_key, str(fails), ttl_seconds=600)
                    if fails >= 4:
                        from app.services.security_monitor_service import SecurityMonitorService
                        await SecurityMonitorService.record_incident(
                            db,
                            incident_type="mfa_destination_probing",
                            severity="high",
                            details=f"Repeated mismatched 2FA email destinations for user {user.id}",
                        )
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="The email address you entered does not match our records. Please try again.",
                    )
        elif factor == "sms":
            if not user.phone_number:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="No phone number configured for SMS verification.",
                )
            if destination is not None and destination.strip():
                cleaned_dest = re.sub(r"\D", "", destination)
                cleaned_user = re.sub(r"\D", "", user.phone_number or "")
                if not cleaned_dest or (cleaned_dest != cleaned_user and not cleaned_user.endswith(cleaned_dest)):
                    fail_key = f"mfa_fail_dest:{user.id}"
                    fails = int(await cache_service.get_raw(fail_key) or 0) + 1
                    await cache_service.set_raw(fail_key, str(fails), ttl_seconds=600)
                    if fails >= 4:
                        from app.services.security_monitor_service import SecurityMonitorService
                        await SecurityMonitorService.record_incident(
                            db,
                            incident_type="mfa_destination_probing",
                            severity="high",
                            details=f"Repeated mismatched 2FA SMS destinations for user {user.id}",
                        )
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="The phone number you entered does not match our records. Please try again.",
                    )

        cooldown_key = f"mfa_otp_cooldown:{user.id}:{factor}"
        if await cache_service.get_raw(cooldown_key):
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Please wait 60 seconds before requesting a new code.",
            )

        code = f"{secrets.randbelow(1_000_000):06d}"

        if factor == "email":
            now = datetime.utcnow()
            await db.execute(
                update(EmailOTP)
                .where(
                    EmailOTP.user_id == user.id,
                    EmailOTP.purpose == _OTP_PURPOSE_2FA,
                    EmailOTP.consumed_at.is_(None),
                )
                .values(consumed_at=now)
            )
            expires_at = now + timedelta(minutes=5)
            hashed_code = _hash_otp(user.id, user.email, _OTP_PURPOSE_2FA, code)
            otp_record = EmailOTP(
                user_id=user.id,
                email=user.email,
                purpose=_OTP_PURPOSE_2FA,
                code_hash=hashed_code,
                expires_at=expires_at,
            )
            db.add(otp_record)
            await db.commit()

            from app.services.admin_service import AdminService
            cfg = await AdminService.get_auth_email_raw_config(db)
            delivery = await EmailService.send_otp_email(
                to_email=user.email,
                username=user.username,
                code=code,
                expires_minutes=5,
                custom_config=cfg,
            )
            if delivery is None:
                delivery = DeliveryResult(
                    ok=True,
                    delivery_status="sent",
                    channel="email",
                    provider="smtp",
                    message="Verification code sent via email.",
                )
            await ServiceVerificationService.record_event(
                db,
                service_type="email_smtp",
                operation="mfa_email_otp",
                provider=delivery.provider,
                status=delivery.delivery_status,
                user_id=user.id,
                target_masked=mask_email_target(user.email),
                latency_ms=delivery.latency_ms,
                error_code=delivery.error_code,
                error_detail=delivery.error_detail,
            )
            if not delivery.ok:
                otp_record.consumed_at = datetime.utcnow()
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_502_BAD_GATEWAY,
                    detail=delivery.message or "Failed to send verification code via email.",
                )
        elif factor == "sms":
            if not user.phone_number:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="No phone number configured for SMS verification.",
                )
            from app.services.admin_service import AdminService
            sms_cfg = await AdminService.get_auth_sms_raw_config(db)
            now = datetime.utcnow()
            await db.execute(
                update(UserSMSOTP)
                .where(UserSMSOTP.user_id == user.id, UserSMSOTP.consumed_at.is_(None))
                .values(consumed_at=now)
            )
            expires_at = now + timedelta(minutes=5)
            hashed_code = _hash_otp(user.id, user.phone_number, _OTP_PURPOSE_2FA, code)
            sms_record = UserSMSOTP(
                user_id=user.id,
                phone_number=user.phone_number,
                code_hash=hashed_code,
                expires_at=expires_at,
            )
            db.add(sms_record)
            await db.commit()

            delivery = await SMSService.send_otp_sms(
                to_phone=user.phone_number,
                code=code,
                expires_minutes=5,
                config=sms_cfg,
            )
            await ServiceVerificationService.record_event(
                db,
                service_type="sms_gateway",
                operation="mfa_sms_otp",
                provider=delivery.provider,
                status=delivery.delivery_status,
                user_id=user.id,
                target_masked=mask_phone_target(user.phone_number),
                latency_ms=delivery.latency_ms,
                error_code=delivery.error_code,
                error_detail=delivery.error_detail,
            )
            if not delivery.ok:
                sms_record.consumed_at = datetime.utcnow()
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_502_BAD_GATEWAY,
                    detail=delivery.message or "Failed to deliver SMS verification code.",
                )
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Factor '{factor}' does not support on-demand OTP dispatch.",
            )

        await cache_service.set_raw(global_hourly_key, str(hourly_count + 1), ttl_seconds=3600)
        await cache_service.set_raw(cooldown_key, "1", ttl_seconds=60)
        return {
            "message": delivery.message or f"Verification code sent via {factor}.",
            "expires_in_seconds": 300,
            "cooldown_seconds": 60,
            "delivery_status": delivery.delivery_status,
            "delivery_channel": factor,
            "delivery_provider": delivery.provider,
        }

    @staticmethod
    async def setup_two_factor(db: AsyncSession, user: User) -> TwoFactorSetupResponse:
        """Generate a new base32 secret and QR code data URI for enrolling in TOTP authenticator."""
        if user.is_two_factor_enabled and user.totp_secret_encrypted:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Two-factor authentication is already enabled. Disable it with your password and current code before re-enrolling.",
            )
        secret = pyotp.random_base32()
        await cache_service.set_raw(f"pending_totp_setup:{user.id}", secret, ttl_seconds=600)

        totp = pyotp.TOTP(secret)
        issuer = "AniTrack"
        account_name = user.email or user.username
        provisioning_uri = totp.provisioning_uri(name=account_name, issuer_name=issuer)

        img = qrcode.make(provisioning_uri)
        buffer = io.BytesIO()
        img.save(buffer, format="PNG")
        qr_b64 = base64.b64encode(buffer.getvalue()).decode("utf-8")
        qr_data_uri = f"data:image/png;base64,{qr_b64}"

        return TwoFactorSetupResponse(
            secret=secret,
            qr_code_data_uri=qr_data_uri,
            issuer=issuer,
            account=account_name,
        )

    @staticmethod
    async def confirm_two_factor(
        db: AsyncSession, user: User, code: str
    ) -> TwoFactorConfirmResponse:
        """Confirm the first TOTP code, activate 2FA on the user account, and generate 10 recovery codes."""
        secret = await cache_service.get_raw(f"pending_totp_setup:{user.id}")
        if not secret:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No pending 2FA setup found or session expired. Please restart the setup process.",
            )

        totp = pyotp.TOTP(secret)
        if not totp.verify(code.strip(), valid_window=1):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid verification code. Please check your authenticator app and try again.",
            )

        # Encrypt and save via explicit update
        encrypted_secret = encrypt_secret(secret)
        await db.execute(
            update(User)
            .where(User.id == user.id)
            .values(
                is_two_factor_enabled=True,
                two_factor_method="totp",
                totp_secret_encrypted=encrypted_secret,
            )
        )

        # Generate 10 recovery codes
        plain_codes, hashed_codes = generate_recovery_codes(10)
        await db.execute(
            delete(UserRecoveryCode).where(UserRecoveryCode.user_id == user.id)
        )
        for h in hashed_codes:
            db.add(UserRecoveryCode(user_id=user.id, code_hash=h))

        await db.commit()
        await cache_service.delete(f"pending_totp_setup:{user.id}")
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)

        await AuthService._send_and_log_security_alert(
            db,
            user=user,
            title="Two-Factor Authentication Enabled",
            description="Two-factor authentication (Authenticator App) has been successfully activated on your AniTrack account.",
        )

        return TwoFactorConfirmResponse(
            message="Two-factor authentication has been successfully enabled.",
            recovery_codes=plain_codes,
        )

    @staticmethod
    async def disable_two_factor(
        db: AsyncSession, user: User, password: str, code: str
    ) -> dict:
        """Disable 2FA after validating both the user's primary password and an active TOTP or recovery code."""
        if not user.hashed_password or not await verify_password_async(password, user.hashed_password):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Incorrect account password.",
            )

        clean_code = code.strip()
        code_valid = False

        if user.totp_secret_encrypted:
            try:
                secret = decrypt_secret(user.totp_secret_encrypted)
                if pyotp.TOTP(secret).verify(clean_code, valid_window=1):
                    code_valid = True
            except Exception:
                pass

        if not code_valid:
            norm = normalize_recovery_code(clean_code)
            rec_rows = (
                await db.execute(
                    select(UserRecoveryCode).where(
                        UserRecoveryCode.user_id == user.id,
                        UserRecoveryCode.consumed_at.is_(None),
                    )
                )
            ).scalars().all()
            for r in rec_rows:
                if verify_recovery_code(norm, r.code_hash):
                    r.consumed_at = datetime.utcnow()
                    code_valid = True
                    break

        if not code_valid:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid verification or backup recovery code.",
            )

        await db.execute(
            update(User)
            .where(User.id == user.id)
            .values(
                is_two_factor_enabled=False,
                totp_secret_encrypted=None,
            )
        )
        await db.execute(delete(UserRecoveryCode).where(UserRecoveryCode.user_id == user.id))
        await db.execute(delete(UserSMSOTP).where(UserSMSOTP.user_id == user.id))
        await db.execute(delete(UserTrustedDevice).where(UserTrustedDevice.user_id == user.id))
        await db.commit()
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(user.id)

        await AuthService._send_and_log_security_alert(
            db,
            user=user,
            title="Two-Factor Authentication Disabled",
            description="Two-factor authentication has been turned off on your AniTrack account. If you did not make this change, contact an administrator immediately.",
        )

        return {"message": "Two-factor authentication has been disabled."}

    @staticmethod
    async def regenerate_recovery_codes(
        db: AsyncSession, user: User
    ) -> RegenerateRecoveryCodesResponse:
        """Invalidate old recovery codes and generate a fresh set of 10 backup codes."""
        if not user.is_two_factor_enabled:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Two-factor authentication is not enabled on this account.",
            )

        plain_codes, hashed_codes = generate_recovery_codes(10)
        await db.execute(
            delete(UserRecoveryCode).where(UserRecoveryCode.user_id == user.id)
        )
        for h in hashed_codes:
            db.add(UserRecoveryCode(user_id=user.id, code_hash=h))
        await db.commit()

        await EmailService.send_security_alert_email(
            to_email=user.email,
            username=user.username,
            title="Recovery Codes Regenerated",
            description="A new set of 10 backup recovery codes was generated for your account. All previous backup codes are now permanently invalid.",
        )

        return RegenerateRecoveryCodesResponse(
            message="New recovery codes generated. Please store them securely.",
            recovery_codes=plain_codes,
        )

    @staticmethod
    async def get_two_factor_status(db: AsyncSession, user: User) -> TwoFactorStatusResponse:
        """Retrieve current 2FA status, remaining recovery codes, and masked credentials."""
        db_user = await db.get(User, user.id)
        active_user = db_user if db_user else user

        rec_count_res = await db.execute(
            select(func.count(UserRecoveryCode.id)).where(
                UserRecoveryCode.user_id == active_user.id,
                UserRecoveryCode.consumed_at.is_(None),
            )
        )
        remaining = rec_count_res.scalar() or 0

        return TwoFactorStatusResponse(
            is_two_factor_enabled=bool(active_user.is_two_factor_enabled),
            two_factor_method=active_user.two_factor_method or "totp",
            has_recovery_codes=remaining > 0,
            recovery_codes_remaining=remaining,
            phone_number=active_user.phone_number,
            masked_phone=_mask_phone(active_user.phone_number),
            masked_email=_mask_email(active_user.email) if active_user.email else None,
        )

    @staticmethod
    async def admin_reset_two_factor(
        db: AsyncSession,
        target_user_id: int,
        admin_user: User,
        ip_address: Optional[str] = None,
    ) -> dict:
        """Admin override to reset 2FA on a locked account and log an audit trail."""
        target_user = (
            await db.execute(select(User).where(User.id == target_user_id))
        ).scalar_one_or_none()
        if not target_user:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Target user not found.",
            )

        if target_user.id != admin_user.id:
            from app.services.admin_service import ROLE_RANK
            if admin_user.role != "super_admin" and ROLE_RANK.get(target_user.role, 0) >= ROLE_RANK.get(admin_user.role, 0):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Insufficient privileges to reset 2FA for an account with equal or higher role privileges.",
                )

        await db.execute(
            update(User)
            .where(User.id == target_user_id)
            .values(
                is_two_factor_enabled=False,
                totp_secret_encrypted=None,
            )
        )
        await db.execute(delete(UserRecoveryCode).where(UserRecoveryCode.user_id == target_user_id))
        await db.execute(delete(UserSMSOTP).where(UserSMSOTP.user_id == target_user_id))
        await db.execute(delete(UserTrustedDevice).where(UserTrustedDevice.user_id == target_user_id))
        await db.commit()
        from app.dependencies import invalidate_user_auth_cache
        await invalidate_user_auth_cache(target_user.id)

        from app.services.admin_service import AdminService
        await AdminService.record_audit_log(
            db,
            actor=admin_user,
            action="user.2fa_reset",
            target_type="user",
            target_id=str(target_user.id),
            summary=f"Admin '{admin_user.username}' reset two-factor authentication for user '{target_user.username}' (#{target_user.id})",
            changes={"is_two_factor_enabled": False, "totp_secret_cleared": True},
            ip_address=ip_address,
        )

        logger.warning(
            "Admin %s (ID: %s) reset 2FA for user %s (ID: %s)",
            admin_user.username,
            admin_user.id,
            target_user.username,
            target_user.id,
        )

        await EmailService.send_security_alert_email(
            to_email=target_user.email,
            username=target_user.username,
            title="Two-Factor Authentication Reset by Administrator",
            description=f"An administrator ({admin_user.username}) has reset the two-factor authentication on your account. You can now log in with your primary password and configure a new authenticator.",
        )

        return {
            "message": f"Two-factor authentication has been reset for {target_user.username}.",
            "user_id": target_user.id,
        }

    # =========================================================================
    # Trusted Device Management (Remember Device with Zero Security Degradation)
    # =========================================================================

    @staticmethod
    async def create_trusted_device(
        db: AsyncSession,
        user: User,
        device_name: Optional[str] = None,
        fingerprint: Optional[str] = None,
        ip_address: Optional[str] = None,
        duration_days: int = 30,
    ) -> str:
        """Create a new cryptographically hashed trusted device entry and return the raw 256-bit token."""
        raw_token = generate_device_token()
        token_hash = hash_device_token(raw_token)
        fp_hash = hash_fingerprint(fingerprint)
        clean_name = (device_name or "Trusted Browser").strip()[:120]
        now = datetime.utcnow()
        expires_at = now + timedelta(days=duration_days)

        record = UserTrustedDevice(
            user_id=user.id,
            device_name=clean_name,
            token_hash=token_hash,
            fingerprint_hash=fp_hash,
            ip_address=ip_address[:45] if ip_address else None,
            created_at=now,
            last_used_at=now,
            expires_at=expires_at,
            is_revoked=False,
        )
        db.add(record)
        await db.commit()
        return raw_token

    @staticmethod
    async def validate_and_rotate_trusted_device(
        db: AsyncSession,
        user: User,
        raw_token: str,
        fingerprint: Optional[str] = None,
        ip_address: Optional[str] = None,
    ) -> Tuple[bool, Optional[str]]:
        """
        Validate incoming trusted device token against user's active devices.
        If valid and fingerprint checks pass, atomically rotates the token to prevent replay/leakage
        and returns (True, new_raw_token). Otherwise returns (False, None).
        """
        if not raw_token or not raw_token.strip():
            return False, None

        token_hash = hash_device_token(raw_token)
        stmt = select(UserTrustedDevice).where(
            UserTrustedDevice.user_id == user.id,
            UserTrustedDevice.token_hash == token_hash,
            UserTrustedDevice.is_revoked.is_(False),
        )
        record = (await db.execute(stmt)).scalar_one_or_none()
        if not record:
            return False, None

        now = datetime.utcnow()
        if record.expires_at < now:
            return False, None

        # Enforce fingerprint verification whenever the trusted device was bound to a fingerprint
        if record.fingerprint_hash:
            if not fingerprint or not fingerprint.strip():
                logger.warning(
                    "Missing device fingerprint for fingerprint-bound trusted device %s (user %s)",
                    record.id,
                    user.id,
                )
                return False, None
            incoming_fp_hash = hash_fingerprint(fingerprint)
            if incoming_fp_hash != record.fingerprint_hash:
                logger.warning(
                    "Fingerprint mismatch on trusted device %s for user %s",
                    record.id,
                    user.id,
                )
                return False, None

        # Rotate token atomically
        new_raw_token = generate_device_token()
        record.token_hash = hash_device_token(new_raw_token)
        record.last_used_at = now
        # Slide expiration up to 30 days from now
        record.expires_at = now + timedelta(days=30)
        if ip_address:
            record.ip_address = ip_address[:45]

        await db.commit()
        return True, new_raw_token

    @staticmethod
    async def list_trusted_devices(
        db: AsyncSession,
        user_id: int,
        current_token: Optional[str] = None,
    ) -> TrustedDeviceListResponse:
        """List active non-revoked trusted devices for user."""
        current_hash = hash_device_token(current_token) if current_token else None
        now = datetime.utcnow()
        stmt = (
            select(UserTrustedDevice)
            .where(
                UserTrustedDevice.user_id == user_id,
                UserTrustedDevice.is_revoked.is_(False),
                UserTrustedDevice.expires_at > now,
            )
            .order_by(UserTrustedDevice.last_used_at.desc())
        )
        records = (await db.execute(stmt)).scalars().all()
        items = [
            TrustedDeviceItem(
                id=rec.id,
                device_name=rec.device_name,
                ip_address=rec.ip_address,
                created_at=rec.created_at,
                last_used_at=rec.last_used_at,
                expires_at=rec.expires_at,
                is_current=(current_hash is not None and rec.token_hash == current_hash),
            )
            for rec in records
        ]
        return TrustedDeviceListResponse(devices=items)

    @staticmethod
    async def revoke_trusted_device(
        db: AsyncSession,
        user_id: int,
        device_id: int,
    ) -> bool:
        """Revoke a single trusted device record by ID."""
        stmt = select(UserTrustedDevice).where(
            UserTrustedDevice.id == device_id,
            UserTrustedDevice.user_id == user_id,
        )
        record = (await db.execute(stmt)).scalar_one_or_none()
        if not record:
            return False
        record.is_revoked = True
        await db.commit()
        return True

    @staticmethod
    async def revoke_all_trusted_devices(
        db: AsyncSession,
        user_id: int,
        exclude_id: Optional[int] = None,
    ) -> int:
        """Revoke all active trusted devices for user."""
        stmt = update(UserTrustedDevice).where(
            UserTrustedDevice.user_id == user_id,
            UserTrustedDevice.is_revoked.is_(False),
        )
        if exclude_id is not None:
            stmt = stmt.where(UserTrustedDevice.id != exclude_id)
        res = await db.execute(stmt.values(is_revoked=True))
        await db.commit()
        return res.rowcount

    @staticmethod
    async def _send_and_log_security_alert(
        db: AsyncSession,
        *,
        user: User,
        title: str,
        description: str,
    ) -> None:
        from app.services.admin_service import AdminService

        cfg = await AdminService.get_auth_email_raw_config(db)
        delivery = await EmailService.send_security_alert_email(
            to_email=user.email,
            username=user.username,
            title=title,
            description=description,
            custom_config=cfg,
        )
        if delivery is None:
            delivery = DeliveryResult(
                ok=True,
                delivery_status="sent",
                channel="email",
                provider="smtp",
            )
        await ServiceVerificationService.record_event(
            db,
            service_type="email_smtp",
            operation="security_alert",
            provider=delivery.provider,
            status=delivery.delivery_status,
            user_id=user.id,
            target_masked=mask_email_target(user.email),
            latency_ms=delivery.latency_ms,
            error_code=delivery.error_code,
            error_detail=delivery.error_detail,
        )

    @staticmethod
    async def send_phone_verification_otp(
        db: AsyncSession,
        user: User,
        phone_number: str,
    ) -> EmailOTPSendResponse:
        """Send a 6-digit SMS verification OTP to bind and verify a user's phone number."""
        normalized = normalize_phone_number(phone_number)
        if not normalized:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Please enter a valid phone number including country code (e.g., +15551234567).",
            )

        conflict = (
            await db.execute(
                select(User.id).where(
                    User.phone_number == normalized,
                    User.phone_verified.is_(True),
                    User.id != user.id,
                )
            )
        ).scalar_one_or_none()
        if conflict is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This phone number is already verified on another account.",
            )

        from app.services.admin_service import AdminService
        sms_cfg = await AdminService.get_auth_sms_raw_config(db)
        cooldown_sec = max(60, int(sms_cfg.get("otp_resend_cooldown_seconds") or 60))
        expire_min = int(sms_cfg.get("otp_expire_minutes") or 5)

        cooldown_key = f"phone_verify_cooldown:{user.id}"
        if await cache_service.get_raw(cooldown_key):
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=f"Please wait {cooldown_sec}s before requesting another SMS verification code.",
                headers={"Retry-After": str(cooldown_sec)},
            )

        await db.execute(
            update(UserSMSOTP)
            .where(UserSMSOTP.user_id == user.id, UserSMSOTP.consumed_at.is_(None))
            .values(consumed_at=datetime.utcnow())
        )

        code = f"{secrets.randbelow(1_000_000):06d}"
        sms_record = UserSMSOTP(
            user_id=user.id,
            phone_number=normalized,
            code_hash=_hash_otp(user.id, normalized, "phone_verify", code),
            expires_at=datetime.utcnow() + timedelta(minutes=expire_min),
        )
        db.add(sms_record)
        await db.commit()

        delivery = await SMSService.send_otp_sms(
            to_phone=normalized,
            code=code,
            expires_minutes=expire_min,
            config=sms_cfg,
        )
        await ServiceVerificationService.record_event(
            db,
            service_type="sms_gateway",
            operation="phone_verify_otp",
            provider=delivery.provider,
            status=delivery.delivery_status,
            user_id=user.id,
            target_masked=mask_phone_target(normalized),
            latency_ms=delivery.latency_ms,
            error_code=delivery.error_code,
            error_detail=delivery.error_detail,
        )
        if not delivery.ok:
            sms_record.consumed_at = datetime.utcnow()
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=delivery.message or "Failed to send verification SMS.",
            )

        await cache_service.set_raw(cooldown_key, "1", ttl_seconds=cooldown_sec)
        return EmailOTPSendResponse(
            message=delivery.message or "Verification SMS sent.",
            expires_in_seconds=expire_min * 60,
            cooldown_seconds=cooldown_sec,
            delivery_status=delivery.delivery_status,
            delivery_channel="sms",
            delivery_provider=delivery.provider,
        )

    @staticmethod
    async def verify_phone_otp(
        db: AsyncSession,
        user: User,
        phone_number: str,
        code: str,
    ) -> User:
        """Validate SMS OTP and persist the user's verified phone number."""
        normalized = normalize_phone_number(phone_number)
        if not normalized:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid phone number format.",
            )

        record = (
            await db.execute(
                select(UserSMSOTP)
                .where(
                    UserSMSOTP.user_id == user.id,
                    UserSMSOTP.phone_number == normalized,
                    UserSMSOTP.consumed_at.is_(None),
                )
                .order_by(UserSMSOTP.created_at.desc(), UserSMSOTP.id.desc())
                .limit(1)
            )
        ).scalar_one_or_none()

        now = datetime.utcnow()
        if not record or record.expires_at < now:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="SMS verification code has expired or was not requested.",
            )

        hashed_hmac = _hash_otp(user.id, normalized, "phone_verify", code.strip())
        hashed_legacy = hashlib.sha256(code.strip().encode("utf-8")).hexdigest()
        if not (hmac.compare_digest(record.code_hash, hashed_hmac) or hmac.compare_digest(record.code_hash, hashed_legacy)):
            record.attempts += 1
            if record.attempts >= settings.OTP_MAX_ATTEMPTS:
                record.consumed_at = now
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid SMS verification code.",
            )

        record.consumed_at = now
        user.phone_number = normalized
        user.phone_verified = True
        await db.commit()
        await db.refresh(user)

        await ServiceVerificationService.record_event(
            db,
            service_type="sms_gateway",
            operation="phone_verify_complete",
            provider="sms",
            status="verified",
            user_id=user.id,
            target_masked=mask_phone_target(normalized),
        )
        return user

    @staticmethod
    async def get_public_auth_providers(db: AsyncSession) -> AuthProvidersCapabilitiesResponse:
        """Expose safe verification & OAuth capability flags + latest service health states to clients."""
        from app.services.admin_service import AdminService

        email_cfg = await AdminService.get_auth_email_raw_config(db)
        sms_cfg = await AdminService.get_auth_sms_raw_config(db)
        oauth_cfg = await AdminService.get_auth_oauth_raw_config(db)
        overview = await ServiceVerificationService.get_overview(
            db,
            hours=24,
            email_cfg=email_cfg,
            sms_cfg=sms_cfg,
            oauth_cfg=oauth_cfg,
            webhook_cfg={},
        )
        by_type = {s["service_type"]: s for s in overview["services"]}

        def _cap(st: str, *, allow_sim: bool = False) -> AuthProviderCapabilityItem:
            info = by_type.get(st, {})
            enabled = bool(info.get("enabled", False))
            configured = bool(info.get("configured", False))
            sim = bool(allow_sim and enabled and not configured and settings.APP_ENV.lower() not in {"production", "prod"})
            return AuthProviderCapabilityItem(
                enabled=enabled,
                configured=configured,
                health_state=str(info.get("health_state") or "unconfigured"),
                simulation_mode=sim,
            )

        return AuthProvidersCapabilitiesResponse(
            email_otp=_cap("email_smtp", allow_sim=bool(email_cfg.get("allow_dev_simulation", True))),
            sms_otp=_cap("sms_gateway", allow_sim=bool(sms_cfg.get("allow_dev_simulation", True))),
            google=_cap("oauth_google"),
            github=_cap("oauth_github"),
            discord=_cap("oauth_discord"),
            anilist=_cap("oauth_anilist"),
        )

    @staticmethod
    async def get_anilist_authorize_url(
        db: AsyncSession,
        *,
        redirect_uri: Optional[str] = None,
        purpose: str = "login",
        user_id: Optional[int] = None,
    ) -> AniListAuthorizeUrlResponse:
        """Build a signed AniList OAuth2 authorization URL using configured client credentials."""
        from app.services.admin_service import AdminService

        oauth_cfg = await AdminService.get_auth_oauth_raw_config(db)
        client_id = (oauth_cfg.get("anilist_client_id") or settings.ANILIST_CLIENT_ID or "").strip()
        client_secret = (oauth_cfg.get("anilist_client_secret") or settings.ANILIST_CLIENT_SECRET or "").strip()
        enabled = bool(oauth_cfg.get("anilist_enabled", False) or (client_id and client_secret))
        if not enabled:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="AniList OAuth is currently disabled by administrator.",
            )
        if not client_id or not client_secret:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="AniList OAuth client credentials are not configured on the server.",
            )
        resolved_redirect = validate_anilist_redirect_uri(
            redirect_uri,
            configured_redirect_uri=oauth_cfg.get("anilist_redirect_uri"),
        )
        state = create_oauth_state(purpose=purpose, user_id=user_id)
        authorize_url = build_anilist_authorize_url(
            client_id=client_id,
            redirect_uri=resolved_redirect,
            state=state,
        )
        return AniListAuthorizeUrlResponse(
            authorize_url=authorize_url,
            state=state,
            redirect_uri=resolved_redirect,
        )

    @staticmethod
    async def link_anilist_account(
        db: AsyncSession,
        user: User,
        *,
        code: str,
        state: str,
        redirect_uri: Optional[str] = None,
    ) -> AniListLinkStatusResponse:
        """Link or refresh an AniList OAuth2 connection on an existing signed-in AniTrack user."""
        from app.services.admin_service import AdminService

        if not verify_oauth_state(state, expected_purpose="link", expected_user_id=user.id):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired AniList link state token.",
            )

        oauth_cfg = await AdminService.get_auth_oauth_raw_config(db)
        client_id = (oauth_cfg.get("anilist_client_id") or settings.ANILIST_CLIENT_ID or "").strip()
        client_secret = (oauth_cfg.get("anilist_client_secret") or settings.ANILIST_CLIENT_SECRET or "").strip()
        resolved_redirect = validate_anilist_redirect_uri(
            redirect_uri,
            configured_redirect_uri=oauth_cfg.get("anilist_redirect_uri"),
        )
        info = await exchange_anilist_code(
            code,
            redirect_uri=resolved_redirect,
            expected_client_id=client_id,
            expected_client_secret=client_secret,
        )
        provider_uid = info["provider_user_id"]

        # Reject linking if another AniTrack user already owns this AniList account
        existing_other = (
            await db.execute(
                select(OAuthAccount).where(
                    OAuthAccount.provider == "anilist",
                    OAuthAccount.provider_user_id == provider_uid,
                    OAuthAccount.user_id != user.id,
                )
            )
        ).scalar_one_or_none()
        if existing_other is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This AniList account is already linked to another user.",
            )

        own_acc = (
            await db.execute(
                select(OAuthAccount).where(
                    OAuthAccount.user_id == user.id,
                    OAuthAccount.provider == "anilist",
                )
            )
        ).scalar_one_or_none()

        expires_in = info.get("expires_in")
        expires_at = (
            datetime.utcnow() + timedelta(seconds=int(expires_in))
            if isinstance(expires_in, (int, float)) and expires_in > 0
            else None
        )
        enc_access = encrypt_setting_secret(str(info["access_token"]))
        enc_refresh = encrypt_setting_secret(str(info["refresh_token"])) if info.get("refresh_token") else None

        if own_acc is None:
            own_acc = OAuthAccount(
                user_id=user.id,
                provider="anilist",
                provider_user_id=provider_uid,
                access_token=enc_access,
                refresh_token=enc_refresh,
                expires_at=expires_at,
            )
            db.add(own_acc)
        else:
            own_acc.provider_user_id = provider_uid
            own_acc.access_token = enc_access
            own_acc.refresh_token = enc_refresh
            own_acc.expires_at = expires_at

        await db.commit()
        return AniListLinkStatusResponse(
            linked=True,
            anilist_user_id=int(provider_uid),
            anilist_username=info["name"],
            avatar_url=info.get("avatar_url"),
            expires_at=expires_at,
            is_expired=False,
        )

    @staticmethod
    async def unlink_anilist_account(db: AsyncSession, user: User) -> None:
        """Remove linked AniList OAuth credentials from the signed-in user."""
        await db.execute(
            delete(OAuthAccount).where(
                OAuthAccount.user_id == user.id,
                OAuthAccount.provider == "anilist",
            )
        )
        await db.commit()

    @staticmethod
    async def get_anilist_link_status(db: AsyncSession, user: User) -> AniListLinkStatusResponse:
        """Return AniList OAuth link state and live Viewer identity when token is valid."""
        from app.services.sync.anilist_client import AniListAuthError, anilist_client

        acc = (
            await db.execute(
                select(OAuthAccount).where(
                    OAuthAccount.user_id == user.id,
                    OAuthAccount.provider == "anilist",
                )
            )
        ).scalar_one_or_none()
        if acc is None:
            return AniListLinkStatusResponse(linked=False)

        now = datetime.utcnow()
        token = decrypt_setting_secret(acc.access_token)
        expired_by_clock = bool(acc.expires_at and acc.expires_at <= now)
        anilist_uid = int(acc.provider_user_id) if str(acc.provider_user_id).isdigit() else None

        if not token or expired_by_clock:
            return AniListLinkStatusResponse(
                linked=True,
                anilist_user_id=anilist_uid,
                expires_at=acc.expires_at,
                is_expired=True,
            )

        try:
            viewer = await anilist_client.get_viewer(token)
            avatar_obj = viewer.get("avatar") or {}
            return AniListLinkStatusResponse(
                linked=True,
                anilist_user_id=int(viewer.get("id") or anilist_uid or 0) or anilist_uid,
                anilist_username=viewer.get("name"),
                avatar_url=avatar_obj.get("large") or avatar_obj.get("medium"),
                expires_at=acc.expires_at,
                is_expired=False,
            )
        except AniListAuthError:
            return AniListLinkStatusResponse(
                linked=True,
                anilist_user_id=anilist_uid,
                expires_at=acc.expires_at,
                is_expired=True,
            )
        except Exception:
            return AniListLinkStatusResponse(
                linked=True,
                anilist_user_id=anilist_uid,
                expires_at=acc.expires_at,
                is_expired=False,
            )

    @staticmethod
    async def get_anilist_access_token(db: AsyncSession, user_id: int) -> Tuple[str, int]:
        """Return decrypted (access_token, anilist_user_id) or raise HTTP 401 when unlinked/expired."""
        acc = (
            await db.execute(
                select(OAuthAccount).where(
                    OAuthAccount.user_id == user_id,
                    OAuthAccount.provider == "anilist",
                )
            )
        ).scalar_one_or_none()
        if acc is None or not acc.access_token:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="AniList account is not linked. Sign in with AniList to synchronize.",
            )
        if acc.expires_at and acc.expires_at <= datetime.utcnow():
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="AniList OAuth token has expired. Please reconnect your AniList account.",
            )
        token = decrypt_setting_secret(acc.access_token)
        if not token:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="AniList OAuth token could not be decrypted. Please reconnect your AniList account.",
            )
        if not str(acc.provider_user_id).isdigit():
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid linked AniList user ID.",
            )
        return token, int(acc.provider_user_id)



