from typing import Optional
from pydantic import BaseModel, Field, field_validator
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


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    refresh_token: Optional[str] = None
    user: UserResponse


class RefreshTokenRequest(BaseModel):
    refresh_token: str


class OAuthLoginRequest(BaseModel):
    provider: str = Field(..., pattern="^(google|github)$")
    id_token_or_code: str
    redirect_uri: Optional[str] = None


class EmailOTPVerifyRequest(BaseModel):
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")


class EmailOTPSendResponse(BaseModel):
    message: str
    expires_in_seconds: int
    cooldown_seconds: int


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

