import re
from datetime import datetime
from typing import Annotated, List, Literal, Optional
from urllib.parse import urlparse
from pydantic import AfterValidator, BaseModel, ConfigDict, Field, field_validator
from pydantic_core import PydanticCustomError

_EMAIL_RE = re.compile(
    r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@"
    r"(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+"
    r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"
)


def validate_app_email(value: str) -> str:
    """Validate email syntax while permitting internal domains such as .local."""
    cleaned = value.strip()
    if len(cleaned) > 254 or not _EMAIL_RE.match(cleaned):
        raise PydanticCustomError("value_error", "value is not a valid email address")
    local, domain = cleaned.split("@", 1)
    if len(local) > 64 or ".." in local:
        raise PydanticCustomError("value_error", "value is not a valid email address")
    return f"{local}@{domain.lower()}"


AppEmailStr = Annotated[str, AfterValidator(validate_app_email)]


def _validate_username(value: str) -> str:
    cleaned = value.strip()
    if len(cleaned) < 3 or len(cleaned) > 50 or any(c.isspace() for c in cleaned):
        raise ValueError("Username must be 3-50 non-whitespace characters")
    return cleaned


def _validate_safe_avatar_url(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    if cleaned.startswith("/media/"):
        return cleaned
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.netloc:
        raise ValueError("Avatar URL must use http(s) or a /media/ path")
    return cleaned


def _validate_password_strength(value: str) -> str:
    cleaned = value.strip()
    if len(cleaned) < 8 or len(cleaned) > 128:
        raise ValueError("Password must be 8-128 characters in length")
    if not (any(c.isdigit() for c in cleaned) or any(not c.isalnum() for c in cleaned)):
        raise ValueError("Password must contain at least one number or special character")
    return cleaned


class UserBase(BaseModel):
    email: AppEmailStr
    username: str = Field(..., min_length=3, max_length=50)


VALID_TASTE_AXES = (
    "Psychological",
    "Action & Hype",
    "Emotion & Drama",
    "Worldbuilding",
    "Wholesome",
    "Classics",
)


class UserPreferencesData(BaseModel):
    theme_mode: Literal["dark", "light", "system"] = "dark"
    theme_preset_id: str = Field(default="amber", min_length=1, max_length=32)
    oled_mode: bool = False
    font_family_id: Literal[
        "google_sans", "outfit", "poppins", "inter", "jetbrains_mono"
    ] = "google_sans"
    title_language: Literal["Romaji", "English", "Native Japanese"] = "Romaji"
    preferred_streaming: str = Field(default="Crunchyroll", min_length=1, max_length=50)
    auto_play_trailers: bool = False
    skip_filler_enabled: bool = False
    analytics_enabled: bool = True
    taste_seed_axes: List[str] = Field(default_factory=list, max_length=12)

    @field_validator("taste_seed_axes")
    @classmethod
    def check_taste_axes(cls, v: List[str]) -> List[str]:
        cleaned: List[str] = []
        for axis in v:
            if axis in VALID_TASTE_AXES and axis not in cleaned:
                cleaned.append(axis)
        return cleaned[:3]


class UserPreferencesPatch(BaseModel):
    theme_mode: Optional[Literal["dark", "light", "system"]] = None
    theme_preset_id: Optional[str] = Field(default=None, min_length=1, max_length=32)
    oled_mode: Optional[bool] = None
    font_family_id: Optional[
        Literal["google_sans", "outfit", "poppins", "inter", "jetbrains_mono"]
    ] = None
    title_language: Optional[Literal["Romaji", "English", "Native Japanese"]] = None
    preferred_streaming: Optional[str] = Field(default=None, min_length=1, max_length=50)
    auto_play_trailers: Optional[bool] = None
    skip_filler_enabled: Optional[bool] = None
    analytics_enabled: Optional[bool] = None
    taste_seed_axes: Optional[List[str]] = Field(default=None, max_length=12)

    @field_validator("taste_seed_axes")
    @classmethod
    def check_taste_axes(cls, v: Optional[List[str]]) -> Optional[List[str]]:
        if v is None:
            return None
        cleaned: List[str] = []
        for axis in v:
            if axis in VALID_TASTE_AXES and axis not in cleaned:
                cleaned.append(axis)
        return cleaned[:3]


class UserPreferencesResponse(BaseModel):
    preferences: UserPreferencesData
    updated_at: Optional[datetime] = None


class UserResponse(UserBase):
    id: int
    avatar_url: Optional[str] = None
    role: str = "user"
    is_verified: bool = False
    is_active: bool = True
    permissions: List[str] = Field(default_factory=list)
    preferences: UserPreferencesData = Field(default_factory=UserPreferencesData)
    preferences_updated_at: Optional[datetime] = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class UserUpdate(BaseModel):
    username: Optional[str] = Field(None, min_length=3, max_length=50)
    avatar_url: Optional[str] = Field(None, max_length=500)

    @field_validator("username")
    @classmethod
    def check_username(cls, v: Optional[str]) -> Optional[str]:
        return _validate_username(v) if v is not None else None

    @field_validator("avatar_url")
    @classmethod
    def check_avatar_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_avatar_url(v)


class PasswordChange(BaseModel):
    current_password: str
    new_password: str = Field(..., min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def check_new_password(cls, v: str) -> str:
        return _validate_password_strength(v)
