import json
import logging
from datetime import datetime, timezone
from typing import Annotated
from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from app.auth.password import hash_password_async, verify_password_async
from app.config import settings
from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db
from app.dependencies import get_current_user, invalidate_user_auth_cache
from app.models.user import User
from app.schemas.auth import (
    AvailabilityCheckResponse,
    EmailOTPSendResponse,
    EmailOTPVerifyRequest,
    OAuthLoginRequest,
    PasswordResetConfirm,
    PasswordResetRequest,
    PasswordResetResponse,
    RefreshTokenRequest,
    TokenResponse,
    UserLogin,
    UserRegister,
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


@router.post(
    "/register",
    response_model=TokenResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(_auth_rate_limit)],
)
async def register(
    data: UserRegister,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Register a new user with email, username, and password, and send verification OTP."""
    user = await AuthService.register_user(db, data)
    try:
        await AuthService.send_email_verification_otp(db, user, enforce_cooldown=False)
    except HTTPException as exc:
        logger.warning("Initial OTP send skipped for user %s: %s", user.id, exc.detail)
    return await AuthService.issue_tokens(db, user)


@router.post("/login", response_model=TokenResponse, dependencies=[Depends(_auth_rate_limit)])
async def login(
    data: UserLogin,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Authenticate with email and password, returning JWT and refresh token."""
    user = await AuthService.authenticate_user(db, data)
    return await AuthService.issue_tokens(db, user)


@router.post("/refresh", response_model=TokenResponse)
async def refresh_token(
    data: RefreshTokenRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Rotate refresh token and issue a fresh JWT access token."""
    return await AuthService.refresh_access_token(db, data.refresh_token)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(
    data: RefreshTokenRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Revoke a refresh token belonging to the current user on logout."""
    await AuthService.revoke_refresh_token(db, data.refresh_token, user_id=current_user.id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=UserResponse)
async def get_me(
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Get profile information for the currently authenticated user."""
    return UserResponse.model_validate(current_user)


@router.patch("/me", response_model=UserResponse)
async def update_me(
    data: UserUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update profile details (username or avatar)."""
    db_user = await db.get(User, current_user.id)
    if db_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    if data.username is not None and data.username != db_user.username:
        stmt = select(User).where(User.username == data.username)
        res = await db.execute(stmt)
        if res.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Username already in use",
            )
        db_user.username = data.username

    if data.avatar_url is not None:
        db_user.avatar_url = data.avatar_url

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


@router.post("/change-password", status_code=status.HTTP_200_OK)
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


@router.post(
    "/password-reset/request",
    response_model=PasswordResetResponse,
    dependencies=[Depends(_auth_rate_limit)],
)
async def request_password_reset(
    data: PasswordResetRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Initiate password recovery by requesting a 6-digit OTP sent to the user's email."""
    result = await AuthService.request_password_reset(db, data.email)
    return PasswordResetResponse(message=result["message"])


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


@router.post("/oauth", response_model=TokenResponse, dependencies=[Depends(_auth_rate_limit)])
async def oauth_login(
    data: OAuthLoginRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """OAuth login/signup via Google or GitHub token exchange."""
    return await AuthService.authenticate_oauth(db, data)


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

    now = datetime.now(timezone.utc).replace(tzinfo=None)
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
):
    """Permanently delete authenticated user's account and personal data (GDPR Right to Erasure)."""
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
