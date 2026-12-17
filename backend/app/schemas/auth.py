from datetime import datetime
from typing import List, Optional
from pydantic import Field, field_validator

from app.schemas.base import UtcBaseModel as BaseModel
from app.schemas.user import (
    AppEmailStr,
    UserResponse,
    _validate_password_strength,
    _validate_username,
)


class UserRegister(BaseModel):
    email: AppEmailStr
    username: str = Field(..., min_length=3, max_length=50)
    password: str = Field(..., min_length=8, max_length=128)

    @field_validator("username")
    @classmethod
    def check_username(cls, v: str) -> str:
        return _validate_username(v)

    @field_validator("password")
    @classmethod
    def check_password(cls, v: str) -> str:
        return _validate_password_strength(v)


class UserLogin(BaseModel):
    email: AppEmailStr
    password: str
    trusted_device_token: Optional[str] = None
    device_fingerprint: Optional[str] = None


class TokenResponse(BaseModel):
    access_token: Optional[str] = None
    token_type: str = "bearer"
    refresh_token: Optional[str] = None
    user: UserResponse
    trusted_device_token: Optional[str] = None
    delivery_status: Optional[str] = None
    delivery_channel: Optional[str] = None
    delivery_provider: Optional[str] = None
    delivery_message: Optional[str] = None


class LoginResponse(BaseModel):
    # Full session (when 2FA not enabled or trusted device valid)
    access_token: Optional[str] = None
    token_type: Optional[str] = "bearer"
    refresh_token: Optional[str] = None
    user: Optional[UserResponse] = None
    trusted_device_token: Optional[str] = None
    # 2FA Challenge (when 2FA enabled and no valid trusted device)
    requires_2fa: bool = False
    mfa_token: Optional[str] = None
    allowed_methods: Optional[list[str]] = None
    primary_method: Optional[str] = None
    masked_email: Optional[str] = None
    masked_phone: Optional[str] = None
    delivery_status: Optional[str] = None
    delivery_channel: Optional[str] = None
    delivery_provider: Optional[str] = None
    delivery_message: Optional[str] = None


class TwoFactorVerifyRequest(BaseModel):
    mfa_token: str
    factor: str = Field(..., pattern="^(totp|email|sms|recovery_code)$")
    code: str = Field(..., min_length=4, max_length=32)
    remember_device: bool = False
    device_name: Optional[str] = None
    device_fingerprint: Optional[str] = None


class TwoFactorSendOTPRequest(BaseModel):
    mfa_token: str
    factor: str = Field(..., pattern="^(email|sms)$")
    destination: Optional[str] = None


class TwoFactorSetupResponse(BaseModel):
    secret: str
    qr_code_data_uri: str
    issuer: str = "AniTrack"
    account: str


class TwoFactorConfirmRequest(BaseModel):
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")


class TwoFactorConfirmResponse(BaseModel):
    message: str
    recovery_codes: list[str]


class TwoFactorDisableRequest(BaseModel):
    password: str
    code: str = Field(..., min_length=4, max_length=32)


class TwoFactorStatusResponse(BaseModel):
    is_two_factor_enabled: bool = False
    two_factor_method: str = "totp"
    has_recovery_codes: bool
    recovery_codes_remaining: int
    phone_number: Optional[str] = None
    masked_phone: Optional[str] = None
    masked_email: Optional[str] = None


class RegenerateRecoveryCodesResponse(BaseModel):
    message: str
    recovery_codes: list[str]


class RefreshTokenRequest(BaseModel):
    refresh_token: Optional[str] = None


class ActiveSessionItem(BaseModel):
    id: int
    family_id: Optional[str] = None
    device_name: str
    device_type: str
    ip_address: Optional[str] = None
    last_ip_address: Optional[str] = None
    created_at: datetime
    last_used_at: Optional[datetime] = None
    expires_at: datetime
    is_current: bool = False


class ActiveSessionListResponse(BaseModel):
    sessions: List[ActiveSessionItem]
    total: int
    is_staff_capped: bool = False
    max_concurrent_sessions: Optional[int] = None


class AuthSecurityEventItem(BaseModel):
    id: int
    session_id: Optional[int] = None
    family_id: Optional[str] = None
    event_type: str
    severity: str
    ip_address: Optional[str] = None
    device_name: Optional[str] = None
    user_agent: Optional[str] = None
    metadata: Optional[dict] = None
    created_at: datetime


class AuthSecurityEventListResponse(BaseModel):
    events: List[AuthSecurityEventItem]
    total: int


class RevokeSessionsResponse(BaseModel):
    revoked_count: int
    message: str


class OAuthLoginRequest(BaseModel):
    provider: str = Field(..., pattern="^(google|github|discord|anilist)$")
    id_token_or_code: str
    redirect_uri: Optional[str] = None
    state: Optional[str] = None
    trusted_device_token: Optional[str] = None
    device_fingerprint: Optional[str] = None


class AniListAuthorizeUrlResponse(BaseModel):
    authorize_url: str
    state: str
    redirect_uri: str


class AniListOAuthCallbackRequest(BaseModel):
    code: str = Field(..., min_length=1, max_length=4096)
    state: str = Field(..., min_length=8, max_length=512)
    redirect_uri: Optional[str] = None
    trusted_device_token: Optional[str] = None
    device_fingerprint: Optional[str] = None


class AniListLinkStatusResponse(BaseModel):
    linked: bool = False
    anilist_user_id: Optional[int] = None
    anilist_username: Optional[str] = None
    avatar_url: Optional[str] = None
    expires_at: Optional[datetime] = None
    is_expired: bool = False


class EmailOTPVerifyRequest(BaseModel):
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")


class UnverifiedEmailResendRequest(BaseModel):
    email: AppEmailStr
    password: str


class UnverifiedEmailVerifyRequest(BaseModel):
    email: AppEmailStr
    password: str
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")


class EmailOTPSendResponse(BaseModel):
    message: str
    expires_in_seconds: int
    cooldown_seconds: int
    delivery_status: str = "sent"
    delivery_channel: str = "email"
    delivery_provider: Optional[str] = None


class TwoFactorSendOTPResponse(BaseModel):
    message: str
    expires_in_seconds: int
    cooldown_seconds: int
    delivery_status: str = "sent"
    delivery_channel: str = "email"
    delivery_provider: Optional[str] = None


class PhoneSendOTPRequest(BaseModel):
    phone_number: str = Field(..., min_length=7, max_length=32)


class PhoneVerifyOTPRequest(BaseModel):
    phone_number: str = Field(..., min_length=7, max_length=32)
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")


class PhoneLoginSendOTPRequest(BaseModel):
    phone_number: str = Field(..., min_length=7, max_length=32)


class PhoneLoginVerifyOTPRequest(BaseModel):
    phone_number: str = Field(..., min_length=7, max_length=32)
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")
    trusted_device_token: Optional[str] = None
    device_fingerprint: Optional[str] = None


class AuthProviderCapabilityItem(BaseModel):
    enabled: bool = False
    configured: bool = False
    health_state: str = "unconfigured"
    simulation_mode: bool = False


class AuthProvidersCapabilitiesResponse(BaseModel):
    email_otp: AuthProviderCapabilityItem
    sms_otp: AuthProviderCapabilityItem
    google: AuthProviderCapabilityItem
    github: AuthProviderCapabilityItem
    discord: AuthProviderCapabilityItem
    anilist: AuthProviderCapabilityItem = Field(default_factory=AuthProviderCapabilityItem)


class AvailabilityCheckResponse(BaseModel):
    available: bool
    message: str


class PasswordResetRequest(BaseModel):
    email: AppEmailStr


class PasswordResetConfirm(BaseModel):
    email: AppEmailStr
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")
    new_password: str = Field(..., min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def check_new_password(cls, v: str) -> str:
        return _validate_password_strength(v)


class PasswordResetResponse(BaseModel):
    message: str
    cooldown_seconds: Optional[int] = None
    expires_in_seconds: Optional[int] = None
    delivery_status: Optional[str] = None
    delivery_channel: Optional[str] = None
    delivery_provider: Optional[str] = None


class TrustedDeviceItem(BaseModel):
    id: int
    device_name: str
    ip_address: Optional[str] = None
    created_at: datetime
    last_used_at: datetime
    expires_at: datetime
    is_current: bool = False


class TrustedDeviceListResponse(BaseModel):
    devices: List[TrustedDeviceItem]


class DeleteAccountRequest(BaseModel):
    password: Optional[str] = Field(default=None, max_length=128)
    confirmation: Optional[str] = Field(default=None, max_length=32)


