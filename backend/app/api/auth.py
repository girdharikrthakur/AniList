import json
import logging
from datetime import datetime, timedelta, timezone
from typing import Annotated, Optional
from fastapi import APIRouter, Body, Depends, File, HTTPException, Query, Request, Response, UploadFile, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from app.auth.cookies import (
    ACCESS_COOKIE_NAME,
    DEVICE_COOKIE_NAME,
    REFRESH_COOKIE_NAME,
    apply_cookie_transport_if_requested,
    clear_auth_cookies,
    ensure_csrf_cookie,
    wants_cookie_auth,
)
from app.auth.jwt import decode_access_token
from app.auth.password import hash_password_async, verify_password_async
from app.auth.session_meta import extract_session_metadata
from app.core.cache import cache_service
from app.api.uploads import (
    AVATAR_ALLOWED_EXTENSIONS,
    AVATAR_MAX_BYTES,
    AVATAR_MAX_DIM,
    AVATAR_MIN_DIM,
    delete_uploaded_image_asset,
    save_sanitized_image,
)
from app.config import settings
from app.core.network import extract_client_ip
from app.core.rate_limit import rate_limit_dependency
from app.core.time_utils import ensure_utc, utc_now
from app.db.database import get_db
from app.dependencies import (
    get_current_user,
    get_current_user_optional,
    invalidate_user_auth_cache,
    oauth2_scheme_optional,
)
from app.models.user import USERNAME_CHANGE_COOLDOWN, User
from app.schemas.auth import (
    ActiveSessionListResponse,
    AniListAuthorizeUrlResponse,
    AniListLinkStatusResponse,
    AniListOAuthCallbackRequest,
    AuthProvidersCapabilitiesResponse,
    AuthSecurityEventListResponse,
    AvailabilityCheckResponse,
    DeleteAccountRequest,
    EmailOTPSendResponse,
    EmailOTPVerifyRequest,
    LoginResponse,
    OAuthLoginRequest,
    PasswordResetConfirm,
    PasswordResetRequest,
    PasswordResetResponse,
    PhoneLoginSendOTPRequest,
    PhoneLoginVerifyOTPRequest,
    PhoneSendOTPRequest,
    PhoneVerifyOTPRequest,
    RefreshTokenRequest,
    RegenerateRecoveryCodesResponse,
    RevokeSessionsResponse,
    TokenResponse,
    TwoFactorConfirmRequest,
    TwoFactorConfirmResponse,
    TwoFactorDisableRequest,
    TwoFactorSendOTPRequest,
    TwoFactorSendOTPResponse,
    TwoFactorSetupResponse,
    TwoFactorStatusResponse,
    TwoFactorVerifyRequest,
    UserLogin,
    UserRegister,
    TrustedDeviceListResponse,
    UnverifiedEmailResendRequest,
    UnverifiedEmailVerifyRequest,
)
from app.schemas.user import (
    PasswordChange,
    UserPreferencesData,
    UserPreferencesPatch,
    UserPreferencesResponse,
    UserResponse,
    UserUpdate,
)
from app.services.auth_service import AuthService

logger = logging.getLogger("anitrack.auth")
router = APIRouter(prefix="/auth", tags=["Authentication"])
_auth_rate_limit = rate_limit_dependency(
    bucket="auth",
    limit=settings.AUTH_RATE_LIMIT_PER_MIN,
    window_seconds=60,
)
_refresh_rate_limit = rate_limit_dependency(
    bucket="auth_refresh",
    limit=max(settings.AUTH_RATE_LIMIT_PER_MIN * 5, 60),
    window_seconds=60,
)
_availability_rate_limit = rate_limit_dependency(
    bucket="auth_availability",
    limit=settings.AUTH_AVAILABILITY_RATE_LIMIT_PER_MIN,
    window_seconds=60,
)


@router.get(
    "/check-username",
    response_model=AvailabilityCheckResponse,
    dependencies=[Depends(_availability_rate_limit)],
)
async def check_username(
    username: str = Query(..., min_length=1, max_length=50, description="Username to check for availability"),
    db: Annotated[AsyncSession, Depends(get_db)] = None,
):
    """Check whether a username is available for registration."""
    available, message = await AuthService.check_username_availability(db, username)
    return AvailabilityCheckResponse(available=available, message=message)


@router.get(
    "/check-email",
    response_model=AvailabilityCheckResponse,
    dependencies=[Depends(_availability_rate_limit)],
)
async def check_email(
    email: str = Query(..., min_length=1, max_length=254, description="Email address to check for availability"),
    db: Annotated[AsyncSession, Depends(get_db)] = None,
):
    """Check whether an email address is available for registration."""
    available, message = await AuthService.check_email_availability(db, email)
    return AvailabilityCheckResponse(available=available, message=message)


@router.get("/providers", response_model=AuthProvidersCapabilitiesResponse)
async def get_auth_providers(
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Return active verification & OAuth sign-in methods and their live service health status."""
    return await AuthService.get_public_auth_providers(db)


@router.post(
    "/register",
    response_model=TokenResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(_auth_rate_limit)],
)
async def register(
    data: UserRegister,
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Register a new user with email, username, and password, and send verification OTP."""
    user = await AuthService.register_user(db, data)
    device_info = extract_session_metadata(request)
    delivery_status = "sent"
    delivery_channel = "email"
    delivery_provider = None
    delivery_message = None
    try:
        otp_res = await AuthService.send_email_verification_otp(db, user, enforce_cooldown=False)
        delivery_status = otp_res.delivery_status
        delivery_channel = otp_res.delivery_channel
        delivery_provider = otp_res.delivery_provider
        delivery_message = otp_res.message
    except HTTPException as exc:
        logger.warning("Initial OTP send failed for user %s: %s", user.id, exc.detail)
        delivery_status = "failed"
        delivery_message = str(exc.detail)
    token_resp = await AuthService.issue_tokens(
        db, user, device_info=device_info, event_type="register_login"
    )
    token_resp.delivery_status = delivery_status
    token_resp.delivery_channel = delivery_channel
    token_resp.delivery_provider = delivery_provider
    token_resp.delivery_message = delivery_message
    return token_resp


@router.post("/login", response_model=LoginResponse, dependencies=[Depends(_auth_rate_limit)])
async def login(
    data: UserLogin,
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Authenticate with email and password, with per-account velocity guardrails and device logging."""
    device_info = extract_session_metadata(request)
    email_norm = data.email.lower().strip()
    try:
        user = await AuthService.authenticate_user(db, data)
    except HTTPException as exc:
        if exc.status_code == status.HTTP_401_UNAUTHORIZED:
            target = (await db.execute(select(User).where(User.email == email_norm))).scalar_one_or_none()
            if target is not None:
                await AuthService.record_security_event(
                    db,
                    user_id=target.id,
                    event_type="login_failed",
                    severity="warning",
                    device_info=device_info,
                    metadata={"reason": "invalid_credentials"},
                    commit=True,
                )
        raise

    # Per-account new-login velocity guardrail (10 new logins / 10 min; prevents session flooding)
    if settings.RATE_LIMIT_ENABLED:
        vel_key = f"login_vel:{user.id}"
        try:
            vel_count = int(await cache_service.get_raw(vel_key) or "0")
        except ValueError:
            vel_count = 0
        if vel_count >= 10:
            await AuthService.record_security_event(
                db,
                user_id=user.id,
                event_type="suspicious_velocity_alert",
                severity="warning",
                device_info=device_info,
                metadata={"new_logins_10m": vel_count},
                commit=True,
            )
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many new sign-ins for this account. Please wait a few minutes and retry.",
            )
        await cache_service.set_raw(vel_key, str(vel_count + 1), ttl_seconds=600)

    if user.is_two_factor_enabled:
        trusted_token = data.trusted_device_token or request.cookies.get(DEVICE_COOKIE_NAME)
        if trusted_token:
            client_ip = extract_client_ip(request)
            is_valid, rotated_token = await AuthService.validate_and_rotate_trusted_device(
                db,
                user=user,
                raw_token=trusted_token,
                fingerprint=data.device_fingerprint,
                ip_address=client_ip,
            )
            if is_valid:
                token_resp = await AuthService.issue_tokens(
                    db, user, trusted_device_token=rotated_token, device_info=device_info
                )
                login_resp = LoginResponse(
                    access_token=token_resp.access_token,
                    token_type=token_resp.token_type,
                    refresh_token=token_resp.refresh_token,
                    user=token_resp.user,
                    trusted_device_token=token_resp.trusted_device_token,
                    requires_2fa=False,
                )
                return apply_cookie_transport_if_requested(response, request, login_resp)
        return await AuthService.create_mfa_challenge(db, user)
    token_resp = await AuthService.issue_tokens(db, user, device_info=device_info)
    login_resp = LoginResponse(
        access_token=token_resp.access_token,
        token_type=token_resp.token_type,
        refresh_token=token_resp.refresh_token,
        user=token_resp.user,
        requires_2fa=False,
    )
    return apply_cookie_transport_if_requested(response, request, login_resp)


@router.post("/refresh", response_model=TokenResponse, dependencies=[Depends(_refresh_rate_limit)])
async def refresh_token(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    data: Optional[RefreshTokenRequest] = Body(default=None),
):
    """Rotate refresh token atomically with family isolation and issue a fresh JWT/cookie session."""
    raw_refresh = (data.refresh_token if data else None) or request.cookies.get(REFRESH_COOKIE_NAME)
    if not raw_refresh:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing refresh token",
        )
    token_resp = await AuthService.refresh_access_token(
        db, raw_refresh, device_info=extract_session_metadata(request)
    )
    return apply_cookie_transport_if_requested(response, request, token_resp)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
    data: Optional[RefreshTokenRequest] = Body(default=None),
    bearer_token: Annotated[Optional[str], Depends(oauth2_scheme_optional)] = None,
):
    """Revoke refresh token, blocklist access session, and clear auth cookies on logout."""
    raw_access = bearer_token or request.cookies.get(ACCESS_COOKIE_NAME)
    access_sid: Optional[int] = None
    if raw_access:
        payload = decode_access_token(raw_access)
        if payload and payload.get("sid"):
            try:
                access_sid = int(payload["sid"])
            except (TypeError, ValueError):
                pass
    raw_refresh = (data.refresh_token if data else None) or request.cookies.get(REFRESH_COOKIE_NAME)
    if raw_refresh:
        await AuthService.revoke_refresh_token(
            db,
            raw_refresh,
            user_id=current_user.id,
            access_sid=access_sid,
            device_info=extract_session_metadata(request),
        )
    elif access_sid is not None:
        await cache_service.set_raw(
            f"revoked_sid:{current_user.id}:{access_sid}",
            "1",
            ttl_seconds=int(settings.ACCESS_TOKEN_EXPIRE_MINUTES) * 60 + 60,
        )
    resp = Response(status_code=status.HTTP_204_NO_CONTENT)
    clear_auth_cookies(resp, request)
    return resp


@router.get("/me", response_model=UserResponse)
async def get_me(
    request: Request,
    response: Response,
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Get profile information for the currently authenticated user."""
    if wants_cookie_auth(request):
        ensure_csrf_cookie(response, request)
    return UserResponse.model_validate(current_user)


@router.patch("/me", response_model=UserResponse)
async def update_me(
    data: UserUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update profile details (username with 7-day cooldown, avatar, region, onboarding status)."""
    db_user = await db.get(User, current_user.id)
    if db_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    now = utc_now()

    if data.username is not None and data.username != db_user.username:
        if db_user.profile_completed and db_user.username_updated_at is not None:
            next_allowed = ensure_utc(db_user.username_updated_at) + USERNAME_CHANGE_COOLDOWN
            if now < next_allowed:
                remaining_days = max(1, (next_allowed - now).days + (1 if (next_allowed - now).seconds > 0 else 0))
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail=(
                        f"Username can only be changed once every 7 days. "
                        f"Try again in {remaining_days} day(s) ({next_allowed.strftime('%Y-%m-%d %H:%M UTC')})."
                    ),
                )

        stmt = select(User).where(
            func.lower(User.username) == data.username.lower(),
            User.id != db_user.id,
        )
        res = await db.execute(stmt)
        if res.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Username already in use",
            )
        db_user.username = data.username
        db_user.username_updated_at = now

    if "avatar_url" in data.model_fields_set:
        db_user.avatar_url = data.avatar_url

    if data.country_code is not None:
        db_user.country_code = data.country_code

    if data.profile_completed is True and not db_user.profile_completed:
        if not (db_user.country_code and db_user.country_code.strip()):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Please select your region before completing profile setup.",
            )
        db_user.profile_completed = True
        if db_user.username_updated_at is None:
            db_user.username_updated_at = now

    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Username already in use",
        )
    await db.refresh(db_user)
    await invalidate_user_auth_cache(db_user.id)
    return UserResponse.model_validate(db_user)


@router.post(
    "/me/avatar",
    response_model=UserResponse,
    dependencies=[Depends(rate_limit_dependency("upload_media", limit=20, window_seconds=60))],
)
async def upload_my_avatar(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    file: UploadFile = File(...),
):
    """Upload, inspect (format/size/min-max resolution), store, and bind a new profile picture."""
    db_user = await db.get(User, current_user.id)
    if db_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    upload_result = await save_sanitized_image(
        db,
        user_id=current_user.id,
        file=file,
        key_prefix="avatars",
        allowed_extensions=AVATAR_ALLOWED_EXTENSIONS,
        max_bytes=AVATAR_MAX_BYTES,
        min_dim=AVATAR_MIN_DIM,
        max_dim=AVATAR_MAX_DIM,
    )
    width = int(upload_result.get("width") or 0)
    height = int(upload_result.get("height") or 0)
    uploaded_url = str(upload_result.get("url") or "").strip()

    try:
        # Double-verify constraints after storage before binding to profile; delete if violated.
        if (
            width < AVATAR_MIN_DIM
            or height < AVATAR_MIN_DIM
            or width > AVATAR_MAX_DIM
            or height > AVATAR_MAX_DIM
            or int(upload_result.get("size") or 0) > AVATAR_MAX_BYTES
            or not uploaded_url
        ):
            await delete_uploaded_image_asset(
                db,
                url=uploaded_url,
                object_key=upload_result.get("object_key"),
                filename=upload_result.get("filename"),
            )
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    f"Profile image must be between {AVATAR_MIN_DIM}x{AVATAR_MIN_DIM} and "
                    f"{AVATAR_MAX_DIM}x{AVATAR_MAX_DIM} px and up to {AVATAR_MAX_BYTES // (1024 * 1024)} MB."
                ),
            )

        db_user.avatar_url = uploaded_url
        raw_filename = (file.filename or "").strip().lower()
        if not raw_filename.startswith("emblem_"):
            history = [u for u in db_user.avatar_history if u != uploaded_url]
            history.insert(0, uploaded_url)
            db_user.avatar_history_json = json.dumps(history[:10])

        await db.commit()
    except HTTPException:
        await db.rollback()
        raise
    except Exception:
        await db.rollback()
        await delete_uploaded_image_asset(
            db,
            url=uploaded_url,
            object_key=upload_result.get("object_key"),
            filename=upload_result.get("filename"),
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to save profile picture.",
        )

    await db.refresh(db_user)
    await invalidate_user_auth_cache(db_user.id)
    return UserResponse.model_validate(db_user)


@router.delete("/me/avatars", response_model=UserResponse)
async def delete_saved_avatar(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    url: str = Query(..., min_length=1, max_length=500),
):
    """Remove a previously uploaded custom avatar from user history and clean up stored asset."""
    db_user = await db.get(User, current_user.id)
    if db_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    cleaned = url.strip()
    owned_urls = set(db_user.avatar_history)
    if db_user.avatar_url:
        owned_urls.add(db_user.avatar_url)
    if cleaned not in owned_urls:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot delete an avatar asset that does not belong to your account.",
        )

    clean_path = cleaned.split("?")[0].rstrip("/")
    if "/media/uploads/" in clean_path:
        fname = clean_path.split("/media/uploads/")[-1]
        if "/" in fname or "\\" in fname or not fname.startswith(f"u{current_user.id}_"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Cannot delete another user's uploaded asset.",
            )

    history = [u for u in db_user.avatar_history if u != cleaned]
    db_user.avatar_history_json = json.dumps(history[:10])
    if db_user.avatar_url == cleaned:
        db_user.avatar_url = history[0] if history else None

    await db.commit()
    await db.refresh(db_user)
    await invalidate_user_auth_cache(db_user.id)

    await delete_uploaded_image_asset(db, url=cleaned)
    return UserResponse.model_validate(db_user)


@router.post("/change-password", status_code=status.HTTP_200_OK, dependencies=[Depends(_auth_rate_limit)])
async def change_password(
    data: PasswordChange,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Change user password after verifying the existing password and revoke active tokens."""
    db_user = await db.get(User, current_user.id)
    if not db_user or not db_user.hashed_password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Account created via OAuth has no password. Set password directly.",
        )

    if not await verify_password_async(data.current_password, db_user.hashed_password):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Current password does not match.",
        )

    db_user.hashed_password = await hash_password_async(data.new_password)
    await AuthService.revoke_all_user_tokens(db, db_user.id)
    await db.commit()
    await invalidate_user_auth_cache(db_user.id)
    return {"message": "Password updated successfully"}


@router.post("/password-reset/request", response_model=PasswordResetResponse, dependencies=[Depends(_auth_rate_limit)])
async def request_password_reset(
    data: PasswordResetRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Initiate password recovery by requesting a 6-digit OTP sent to the user's email."""
    result = await AuthService.request_password_reset(db, data.email)
    return PasswordResetResponse(
        message=result["message"],
        cooldown_seconds=result.get("cooldown_seconds"),
        expires_in_seconds=result.get("expires_in_seconds"),
        delivery_status=result.get("delivery_status"),
        delivery_channel=result.get("delivery_channel"),
        delivery_provider=result.get("delivery_provider"),
    )


@router.post(
    "/password-reset/confirm",
    response_model=PasswordResetResponse,
    dependencies=[Depends(_auth_rate_limit)],
)
async def confirm_password_reset(
    data: PasswordResetConfirm,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify OTP and reset account password, revoking all existing active sessions."""
    result = await AuthService.confirm_password_reset(db, data.email, data.code, data.new_password)
    return PasswordResetResponse(message=result["message"])


@router.post("/oauth", response_model=LoginResponse, dependencies=[Depends(_auth_rate_limit)])
async def oauth_login(
    data: OAuthLoginRequest,
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """OAuth login/signup via Google, GitHub, Discord, or AniList with MFA challenge support."""
    client_ip = extract_client_ip(request)
    return await AuthService.authenticate_oauth(db, data, ip_address=client_ip)


@router.get("/anilist/authorize-url", response_model=AniListAuthorizeUrlResponse)
async def get_anilist_authorize_url(
    db: Annotated[AsyncSession, Depends(get_db)],
    redirect_uri: Optional[str] = Query(None, max_length=500),
    purpose: str = Query("login", pattern="^(login|link)$"),
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Return signed AniList OAuth2 authorization URL and CSRF state token."""
    if purpose == "link" and current_user is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required to link an AniList account.",
        )
    user_id = current_user.id if (purpose == "link" and current_user) else None
    return await AuthService.get_anilist_authorize_url(
        db,
        redirect_uri=redirect_uri,
        purpose=purpose,
        user_id=user_id,
    )


@router.get("/anilist/login-url", response_model=AniListAuthorizeUrlResponse)
async def get_anilist_login_url(
    db: Annotated[AsyncSession, Depends(get_db)],
    redirect_uri: Optional[str] = Query(None, max_length=500),
):
    """Return public signed AniList OAuth2 authorization URL for login."""
    return await AuthService.get_anilist_authorize_url(
        db,
        redirect_uri=redirect_uri,
        purpose="login",
        user_id=None,
    )


@router.post("/anilist/callback", response_model=LoginResponse, dependencies=[Depends(_auth_rate_limit)])
async def anilist_oauth_callback(
    data: AniListOAuthCallbackRequest,
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify AniList OAuth2 state and exchange authorization code for an authenticated AniTrack session."""
    from app.auth.oauth import verify_oauth_state

    if not verify_oauth_state(data.state, expected_purpose="login"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired AniList OAuth state parameter.",
        )
    client_ip = extract_client_ip(request)
    oauth_req = OAuthLoginRequest(
        provider="anilist",
        id_token_or_code=data.code,
        redirect_uri=data.redirect_uri,
        state=data.state,
        trusted_device_token=data.trusted_device_token,
        device_fingerprint=data.device_fingerprint,
    )
    return await AuthService.authenticate_oauth(db, oauth_req, ip_address=client_ip)


@router.post("/anilist/link", response_model=AniListLinkStatusResponse, dependencies=[Depends(_auth_rate_limit)])
async def link_anilist_account(
    data: AniListOAuthCallbackRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Link an AniList account to the currently authenticated AniTrack user."""
    return await AuthService.link_anilist_account(
        db,
        current_user,
        code=data.code,
        state=data.state,
        redirect_uri=data.redirect_uri,
    )


@router.delete("/anilist/unlink", status_code=status.HTTP_204_NO_CONTENT)
async def unlink_anilist_account(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Disconnect AniList OAuth credentials from the currently authenticated user."""
    await AuthService.unlink_anilist_account(db, current_user)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/anilist/status", response_model=AniListLinkStatusResponse)
async def get_anilist_status(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Inspect whether the current user has a linked AniList account and whether its token is valid."""
    return await AuthService.get_anilist_link_status(db, current_user)


@router.post("/email/send-otp", response_model=EmailOTPSendResponse, dependencies=[Depends(_auth_rate_limit)])
async def send_email_otp(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Send or resend a 6-digit email verification OTP to the authenticated user."""
    db_user = await db.get(User, current_user.id)
    if not db_user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    return await AuthService.send_email_verification_otp(db, db_user, enforce_cooldown=True)


@router.post("/email/verify-otp", response_model=UserResponse, dependencies=[Depends(_auth_rate_limit)])
async def verify_email_otp(
    data: EmailOTPVerifyRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify the 6-digit email OTP and mark the user's account as verified."""
    db_user = await db.get(User, current_user.id)
    if not db_user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    updated_user = await AuthService.verify_email_otp(db, db_user, data.code)
    await invalidate_user_auth_cache(updated_user.id)
    return UserResponse.model_validate(updated_user)


@router.post("/email/resend-unverified", response_model=EmailOTPSendResponse, dependencies=[Depends(_auth_rate_limit)])
async def resend_unverified_email_otp(
    data: UnverifiedEmailResendRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Send or resend email verification OTP prior to login when email verification is enforced."""
    return await AuthService.resend_unverified_login_otp(db, data.email, data.password)


@router.post("/email/verify-unverified", response_model=LoginResponse, dependencies=[Depends(_auth_rate_limit)])
async def verify_unverified_email_otp(
    data: UnverifiedEmailVerifyRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify email OTP with credentials prior to login and issue session tokens (or 2FA challenge)."""
    return await AuthService.verify_unverified_login_otp(db, data.email, data.password, data.code)


@router.get("/preferences", response_model=UserPreferencesResponse)
async def get_preferences(
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Retrieve the signed-in user's synced UI and playback preferences."""
    return UserPreferencesResponse(
        preferences=UserPreferencesData.model_validate(current_user.preferences),
        updated_at=current_user.preferences_updated_at,
    )


@router.patch("/preferences", response_model=UserPreferencesResponse)
async def update_preferences(
    data: UserPreferencesPatch,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Merge and persist user UI and playback preferences in the cloud database."""
    db_user = await db.get(User, current_user.id)
    if db_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    current = UserPreferencesData.model_validate(db_user.preferences).model_dump()
    patch = data.model_dump(exclude_unset=True)
    current.update(patch)
    validated = UserPreferencesData.model_validate(current)

    now = utc_now()
    db_user.preferences_json = json.dumps(validated.model_dump())
    db_user.preferences_updated_at = now
    await db.commit()
    await db.refresh(db_user)
    await invalidate_user_auth_cache(db_user.id)

    return UserPreferencesResponse(
        preferences=validated,
        updated_at=db_user.preferences_updated_at,
    )


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
async def delete_me(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: Optional[DeleteAccountRequest] = Body(default=None),
):
    """Permanently delete authenticated user's account and personal data (GDPR Right to Erasure)."""
    if payload is not None:
        if payload.confirmation is not None and payload.confirmation.strip().upper() != "DELETE":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Confirmation text must be DELETE.",
            )
        db_user = await db.get(User, current_user.id)
        if not db_user:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        if db_user.hashed_password:
            if not payload.password or not await verify_password_async(payload.password, db_user.hashed_password):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Invalid password. Account deletion requires your current password.",
                )
        elif (payload.confirmation or "").strip().upper() != "DELETE":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Type DELETE to confirm account deletion.",
            )
    user_id = current_user.id
    await AuthService.delete_user_account(db, user_id)
    await invalidate_user_auth_cache(user_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me/export")
async def export_me(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Export complete personal data archive for authenticated user (GDPR Right to Data Portability)."""
    return await AuthService.export_user_data(db, current_user.id)


# =========================================================================
# 2-Step Verification (MFA / 2FA) Routes
# =========================================================================


@router.post("/2fa/verify", response_model=TokenResponse, dependencies=[Depends(_auth_rate_limit)])
async def verify_two_factor(
    data: TwoFactorVerifyRequest,
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Validate secondary factor during MFA challenge and issue final access/refresh tokens."""
    client_ip = extract_client_ip(request)
    token_resp = await AuthService.verify_mfa_challenge(
        db,
        mfa_token=data.mfa_token,
        factor=data.factor,
        code=data.code,
        remember_device=data.remember_device,
        device_name=data.device_name,
        device_fingerprint=data.device_fingerprint,
        ip_address=client_ip,
    )
    return apply_cookie_transport_if_requested(response, request, token_resp)


@router.post("/phone-login/send-otp", response_model=EmailOTPSendResponse, dependencies=[Depends(_auth_rate_limit)])
async def send_phone_login_otp(
    data: PhoneLoginSendOTPRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Send a 6-digit SMS OTP for passwordless phone sign-in or account creation."""
    return await AuthService.send_phone_login_otp(db, data.phone_number)


@router.post("/phone-login/verify-otp", response_model=LoginResponse, dependencies=[Depends(_auth_rate_limit)])
async def verify_phone_login_otp(
    data: PhoneLoginVerifyOTPRequest,
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify SMS OTP to sign in or auto-create a verified phone account."""
    client_ip = extract_client_ip(request)
    return await AuthService.verify_phone_login_otp(
        db,
        phone_number=data.phone_number,
        code=data.code,
        trusted_device_token=data.trusted_device_token,
        device_fingerprint=data.device_fingerprint,
        ip_address=client_ip,
    )


@router.post("/phone/send-otp", response_model=EmailOTPSendResponse, dependencies=[Depends(_auth_rate_limit)])
async def send_phone_otp(
    data: PhoneSendOTPRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Send a 6-digit SMS verification OTP to link and verify the user's phone number."""
    db_user = await db.get(User, current_user.id)
    if not db_user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    return await AuthService.send_phone_verification_otp(db, db_user, data.phone_number)


@router.post("/phone/verify-otp", response_model=UserResponse, dependencies=[Depends(_auth_rate_limit)])
async def verify_phone_otp(
    data: PhoneVerifyOTPRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify the 6-digit SMS OTP and mark the user's phone number as verified."""
    db_user = await db.get(User, current_user.id)
    if not db_user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    updated_user = await AuthService.verify_phone_otp(db, db_user, data.phone_number, data.code)
    await invalidate_user_auth_cache(updated_user.id)
    return UserResponse.model_validate(updated_user)


@router.post("/2fa/send-otp", response_model=TwoFactorSendOTPResponse, dependencies=[Depends(_auth_rate_limit)])
async def send_two_factor_otp(
    data: TwoFactorSendOTPRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Dispatch a 6-digit OTP code via email or SMS during 2FA challenge."""
    return await AuthService.send_mfa_otp(
        db, mfa_token=data.mfa_token, factor=data.factor, destination=data.destination
    )


@router.get("/2fa/status", response_model=TwoFactorStatusResponse)
async def get_two_factor_status(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Check whether 2FA is active, count remaining recovery codes, and get masked credentials."""
    return await AuthService.get_two_factor_status(db, current_user)


@router.post("/2fa/setup", response_model=TwoFactorSetupResponse, dependencies=[Depends(_auth_rate_limit)])
async def setup_two_factor(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generate a new TOTP secret and QR code data URI for enrolling an authenticator app."""
    return await AuthService.setup_two_factor(db, current_user)


@router.post("/2fa/confirm", response_model=TwoFactorConfirmResponse, dependencies=[Depends(_auth_rate_limit)])
async def confirm_two_factor(
    data: TwoFactorConfirmRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Confirm first TOTP code to activate 2FA and receive 10 emergency recovery codes."""
    return await AuthService.confirm_two_factor(db, current_user, data.code)


@router.post("/2fa/disable", dependencies=[Depends(_auth_rate_limit)])
async def disable_two_factor(
    data: TwoFactorDisableRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Disable 2FA after verifying current password and a valid TOTP or recovery code."""
    return await AuthService.disable_two_factor(
        db, current_user, password=data.password, code=data.code
    )


@router.post("/2fa/recovery-codes/regenerate", response_model=RegenerateRecoveryCodesResponse, dependencies=[Depends(_auth_rate_limit)])
async def regenerate_recovery_codes(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Invalidate all prior recovery codes and issue 10 fresh backup codes."""
    return await AuthService.regenerate_recovery_codes(db, current_user)


# =========================================================================
# Trusted Device Routes (Remembered Devices Management)
# =========================================================================


@router.get("/trusted-devices", response_model=TrustedDeviceListResponse)
async def list_trusted_devices(
    request: Request,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """List active remembered trusted devices for the authenticated user."""
    current_token = request.headers.get("X-Device-Token")
    return await AuthService.list_trusted_devices(
        db, user_id=current_user.id, current_token=current_token
    )


@router.delete("/trusted-devices/{device_id}", status_code=status.HTTP_200_OK)
async def revoke_trusted_device(
    device_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Revoke a specific trusted device so it requires full 2FA on subsequent logins."""
    revoked = await AuthService.revoke_trusted_device(db, user_id=current_user.id, device_id=device_id)
    if not revoked:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Trusted device not found.")
    return {"message": "Trusted device revoked successfully."}


@router.delete("/trusted-devices", status_code=status.HTTP_200_OK)
async def revoke_all_trusted_devices(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Revoke all remembered devices for the authenticated user."""
    count = await AuthService.revoke_all_trusted_devices(db, user_id=current_user.id)
    return {"message": f"Successfully revoked {count} trusted device(s)."}


# =========================================================================
# Per-Device Active Sessions & Personal Security Activity Log
# =========================================================================


def _extract_current_sid(bearer_token: Optional[str]) -> Optional[int]:
    if not bearer_token:
        return None
    payload = decode_access_token(bearer_token)
    if payload and payload.get("sid"):
        try:
            return int(payload["sid"])
        except (TypeError, ValueError):
            return None
    return None


@router.get("/sessions", response_model=ActiveSessionListResponse)
async def list_my_sessions(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    bearer_token: Annotated[Optional[str], Depends(oauth2_scheme_optional)] = None,
):
    """List all active logged-in device sessions for the authenticated user."""
    return await AuthService.list_active_sessions(
        db, current_user, current_sid=_extract_current_sid(bearer_token)
    )


@router.delete("/sessions/{session_id}", response_model=RevokeSessionsResponse)
async def revoke_my_session(
    session_id: int,
    request: Request,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Sign out and revoke a single active device session owned by the current user."""
    revoked = await AuthService.revoke_session_by_id(
        db,
        user_id=current_user.id,
        session_id=session_id,
        reason="user_revoked",
        actor_info=extract_session_metadata(request),
    )
    if not revoked:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Active session not found.",
        )
    return RevokeSessionsResponse(revoked_count=1, message="Device session revoked.")


@router.delete("/sessions", response_model=RevokeSessionsResponse)
async def revoke_my_other_sessions(
    request: Request,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    bearer_token: Annotated[Optional[str], Depends(oauth2_scheme_optional)] = None,
):
    """Sign out all other devices while keeping the current device signed in."""
    keep_sid = _extract_current_sid(bearer_token)
    count = await AuthService.revoke_other_sessions(
        db,
        user_id=current_user.id,
        keep_sid=keep_sid,
        reason="user_revoked",
        actor_info=extract_session_metadata(request),
    )
    return RevokeSessionsResponse(
        revoked_count=count,
        message=f"Signed out {count} other device session(s).",
    )


@router.get("/security-events", response_model=AuthSecurityEventListResponse)
async def list_my_security_events(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: int = Query(40, ge=1, le=100),
    offset: int = Query(0, ge=0),
):
    """Return recent authentication and security audit events for the current user."""
    return await AuthService.list_security_events(
        db, user_id=current_user.id, limit=limit, offset=offset
    )


