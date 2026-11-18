from datetime import datetime, timedelta
import hashlib
import hmac
import logging
import re
import secrets
from typing import Optional
from fastapi import HTTPException, status
from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from app.auth.jwt import (
    create_access_token,
    create_refresh_token,
    hash_token,
)
from app.auth.password import hash_password_async, verify_password_async
from app.auth.oauth import verify_discord_token, verify_github_token, verify_google_token
from app.config import settings
from app.models.user import EmailOTP, OAuthAccount, RefreshToken, User
from app.schemas.auth import (
    EmailOTPSendResponse,
    OAuthLoginRequest,
    TokenResponse,
    UserLogin,
    UserRegister,
)
from app.schemas.user import UserResponse, validate_app_email
from app.services.email_service import EmailService

logger = logging.getLogger("anitrack.auth")
_OTP_PURPOSE_EMAIL_VERIFICATION = "email_verification"
_OTP_PURPOSE_PASSWORD_RESET = "password_reset"


def _hash_otp(user_id: int, email: str, purpose: str, code: str) -> str:
    payload = f"{user_id}:{email.lower()}:{purpose}:{code}".encode("utf-8")
    return hmac.new(
        settings.SECRET_KEY.encode("utf-8"), payload, hashlib.sha256
    ).hexdigest()


class AuthService:
    @staticmethod
    async def register_user(db: AsyncSession, data: UserRegister) -> User:
        """Register a new user with email and password."""
        # Check existing email
        stmt = select(User).where(User.email == data.email.lower())
        result = await db.execute(stmt)
        if result.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A user with this email already exists.",
            )

        # Check existing username
        stmt = select(User).where(User.username == data.username)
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
    async def issue_tokens(db: AsyncSession, user: User) -> TokenResponse:
        """Generate access and refresh tokens for user and save refresh token hash."""
        token_data = {
            "sub": str(user.id),
            "email": user.email,
            "username": user.username,
            "role": user.role,
        }
        access_token = create_access_token(data=token_data)
        raw_refresh, token_hash, expires_at = create_refresh_token()

        refresh_record = RefreshToken(
            user_id=user.id,
            token_hash=token_hash,
            expires_at=expires_at,
            revoked=False,
        )
        db.add(refresh_record)
        await db.commit()

        return TokenResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            token_type="bearer",
            user=UserResponse.model_validate(user),
        )

    @staticmethod
    async def refresh_access_token(db: AsyncSession, raw_refresh_token: str) -> TokenResponse:
        """Rotate refresh token atomically and issue a fresh access token."""
        token_hash = hash_token(raw_refresh_token)
        stmt = select(RefreshToken).where(
            RefreshToken.token_hash == token_hash,
            RefreshToken.revoked.is_(False),
        )
        result = await db.execute(stmt)
        record = result.scalar_one_or_none()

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
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Refresh token has already been used or revoked.",
            )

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
    ) -> None:
        """Revoke a refresh token on logout, scoped to user_id when provided."""
        token_hash = hash_token(raw_refresh_token)
        stmt = select(RefreshToken).where(RefreshToken.token_hash == token_hash)
        if user_id is not None:
            stmt = stmt.where(RefreshToken.user_id == user_id)
        result = await db.execute(stmt)
        record = result.scalar_one_or_none()
        if record and not record.revoked:
            record.revoked = True
            await db.commit()

    @staticmethod
    async def revoke_all_user_tokens(db: AsyncSession, user_id: int) -> None:
        """Revoke all active refresh tokens for a user (e.g. after password change)."""
        await db.execute(
            update(RefreshToken)
            .where(RefreshToken.user_id == user_id, RefreshToken.revoked.is_(False))
            .values(revoked=True)
        )

    @staticmethod
    async def authenticate_oauth(db: AsyncSession, data: OAuthLoginRequest) -> TokenResponse:
        """Handle Google, GitHub, or Discord OAuth token exchange & user upsert."""
        from app.services.admin_service import AdminService
        oauth_cfg = await AdminService.get_auth_oauth_raw_config(db)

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
            info = await verify_github_token(data.id_token_or_code)
        elif data.provider == "discord":
            if not oauth_cfg.get("discord_enabled", False):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Discord OAuth is currently disabled by administrator.",
                )
            info = await verify_discord_token(data.id_token_or_code)
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Unsupported OAuth provider: {data.provider}",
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

        if oauth_acc:
            stmt_user = select(User).where(User.id == oauth_acc.user_id)
            user_res = await db.execute(stmt_user)
            user = user_res.scalar_one()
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

            # Link OAuth account
            new_oauth = OAuthAccount(
                user_id=user.id,
                provider=data.provider,
                provider_user_id=provider_user_id,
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

        return await AuthService.issue_tokens(db, user)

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

        cooldown_sec = int(email_cfg.get("otp_resend_cooldown_seconds") or settings.OTP_RESEND_COOLDOWN_SECONDS)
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

        try:
            await EmailService.send_otp_email(
                to_email=user.email,
                username=user.username,
                code=code,
                expires_minutes=expire_min,
                custom_config=email_cfg,
            )
        except Exception as exc:
            otp_record.consumed_at = datetime.utcnow()
            await db.commit()
            logger.error("Failed to send OTP email to %s: %s", user.email, exc, exc_info=True)
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Failed to deliver verification email. Please try again shortly.",
            )

        return EmailOTPSendResponse(
            message="Verification code sent to your email.",
            expires_in_seconds=expire_min * 60,
            cooldown_seconds=cooldown_sec,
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
                "start_date": item.start_date.isoformat() if item.start_date else None,
                "finish_date": item.finish_date.isoformat() if item.finish_date else None,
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
                "note": note.note,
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

        generic_response = {
            "message": "If an account exists with this email address, a 6-digit password reset code has been sent.",
            "cooldown_seconds": 60,
            "expires_in_seconds": 900,
        }

        if not user or not user.is_active:
            return generic_response

        from app.services.admin_service import AdminService
        email_cfg = await AdminService.get_auth_email_raw_config(db)
        cooldown_sec = 60
        expire_min = 15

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

        try:
            await EmailService.send_password_reset_email(
                to_email=user.email,
                username=user.username,
                code=code,
                expires_minutes=expire_min,
                custom_config=email_cfg,
            )
        except Exception as exc:
            otp_record.consumed_at = datetime.utcnow()
            await db.commit()
            logger.error("Failed to send password reset email to %s: %s", user.email, exc, exc_info=True)
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Failed to deliver password reset email. Please try again shortly.",
            )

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

