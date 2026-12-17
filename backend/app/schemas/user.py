import re
from datetime import datetime
from typing import Annotated, List, Literal, Optional
from urllib.parse import urlparse
from pydantic import AfterValidator, ConfigDict, Field, field_validator, model_validator

from app.schemas.base import UtcBaseModel as BaseModel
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
    if not re.match(r"^[A-Za-z0-9_.-]+$", cleaned):
        raise ValueError("Username can only contain letters, numbers, underscores, periods, and hyphens")
    return cleaned


def _validate_country_code(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip().upper()
    if not cleaned:
        return None
    if not re.match(r"^[A-Z]{2}$", cleaned):
        raise ValueError("Country/region code must be a valid 2-letter ISO code (e.g., IN, US, JP)")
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
    if value != value.strip():
        raise ValueError("Password cannot start or end with spaces")
    if len(value) < 8 or len(value) > 128:
        raise ValueError("Password must be 8-128 characters in length")
    if not (any(c.isdigit() for c in value) or any(not c.isalnum() for c in value)):
        raise ValueError("Password must contain at least one number or special character")
    return value


class UserBase(BaseModel):
    email: AppEmailStr
    username: str = Field(..., min_length=3, max_length=50)


VALID_TASTE_AXES = (
    "Psychological",
    "Adrenaline",
    "Emotion",
    "Worldbuilding",
    "Wholesome",
    "Classics",
)

_LEGACY_AXIS_ALIASES = {
    "Action & Hype": "Adrenaline",
    "Emotion & Drama": "Emotion",
}


VALID_APP_LOCALES = (
    "system",
    "en",
    "ja",
    "es",
    "pt_BR",
    "fr",
    "hi",
)


def _normalize_app_locale(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned or cleaned.lower() == "system":
        return "system"
    norm = cleaned.replace("-", "_").lower()
    if norm in {"pt", "pt_br"}:
        return "pt_BR"
    for loc in VALID_APP_LOCALES:
        if loc.lower() == norm or loc.split("_", 1)[0].lower() == norm:
            return loc
    return "system"


_HEX_ACCENT_RE = re.compile(r"^#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$")

VALID_FONT_FAMILIES = Literal[
    "google_sans",
    "outfit",
    "poppins",
    "inter",
    "jetbrains_mono",
    "plus_jakarta_sans",
    "dm_sans",
    "manrope",
    "space_grotesk",
    "nunito",
    "sora",
    "rubik",
    "figtree",
    "urbanist",
    "noto_sans_jp",
]


def _normalize_hex_accent(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    if not _HEX_ACCENT_RE.match(cleaned):
        raise ValueError("Custom color must be a #RRGGBB or #AARRGGBB hex string")
    return cleaned.upper()


class UserPreferencesData(BaseModel):
    theme_mode: Literal["dark", "light", "system"] = "dark"
    theme_preset_id: str = Field(default="amber", min_length=1, max_length=32)
    custom_theme_enabled: bool = False
    custom_accent_hex: Optional[str] = Field(default=None, max_length=9)
    custom_secondary_hex: Optional[str] = Field(default=None, max_length=9)
    custom_background_hex: Optional[str] = Field(default=None, max_length=9)
    custom_foreground_hex: Optional[str] = Field(default=None, max_length=9)
    custom_text_hex: Optional[str] = Field(default=None, max_length=9)
    custom_border_hex: Optional[str] = Field(default=None, max_length=9)
    custom_shadow_hex: Optional[str] = Field(default=None, max_length=9)
    oled_mode: bool = False
    high_contrast_mode: bool = False
    density_mode: Literal["compact", "comfortable", "spacious"] = "comfortable"
    grid_card_size: Literal["compact", "default", "large"] = "default"
    list_card_size: Literal["compact", "default", "large"] = "default"
    corner_style: Literal["sharp", "subtle", "standard", "soft", "pill"] = "standard"
    shadow_mode: Literal["none", "subtle", "standard", "elevated"] = "standard"
    content_width_mode: Literal["contained", "full"] = "contained"
    default_launch_route: Literal[
        "/discover", "/community", "/feed", "/social", "/search", "/watchlist", "/schedule"
    ] = "/discover"
    glassmorphism_enabled: bool = True
    glass_transparency: float = Field(default=0.48, ge=0.15, le=0.85)
    font_family_id: VALID_FONT_FAMILIES = "google_sans"
    font_scale: float = Field(default=1.0, ge=0.85, le=1.35)
    font_weight_step: int = Field(default=0, ge=0, le=3)
    tabular_numerals: bool = False
    reduced_motion: bool = False
    app_locale: Literal["system", "en", "ja", "es", "pt_BR", "fr", "hi"] = "system"
    title_language: Literal["Romaji", "English", "Native Japanese"] = "Romaji"
    preferred_streaming: str = Field(default="Crunchyroll", min_length=1, max_length=50)
    cover_dub_language: Literal["all", "HI", "EN", "TA", "TE", "JA", "off"] = "all"
    auto_play_trailers: bool = False
    skip_filler_enabled: bool = False
    analytics_enabled: bool = True
    filter_18_plus: bool = True
    taste_seed_axes: List[str] = Field(default_factory=list, max_length=12)
    scrobble_enabled: bool = True
    scrobble_threshold_percent: float = Field(default=80.0, ge=50.0, le=99.0)
    scrobble_auto_complete: bool = True
    scrobble_allow_rewatch: bool = False
    notify_watchlist_episodes: bool = True
    notify_interests: bool = True
    notify_blog_news: bool = True
    notify_os_popups: bool = True
    notify_lead_minutes: int = Field(default=15, ge=0, le=1440)

    @field_validator(
        "custom_accent_hex",
        "custom_secondary_hex",
        "custom_background_hex",
        "custom_foreground_hex",
        "custom_text_hex",
        "custom_border_hex",
        "custom_shadow_hex",
        mode="before",
    )
    @classmethod
    def check_custom_hex_fields(cls, v: Optional[str]) -> Optional[str]:
        return _normalize_hex_accent(v)

    @field_validator("app_locale", mode="before")
    @classmethod
    def check_app_locale(cls, v: Optional[str]) -> str:
        return _normalize_app_locale(v) or "system"

    @field_validator("taste_seed_axes")
    @classmethod
    def check_taste_axes(cls, v: List[str]) -> List[str]:
        cleaned: List[str] = []
        for raw_axis in v:
            axis = _LEGACY_AXIS_ALIASES.get(raw_axis, raw_axis)
            if axis in VALID_TASTE_AXES and axis not in cleaned:
                cleaned.append(axis)
        return cleaned[:3]


class UserPreferencesPatch(BaseModel):
    theme_mode: Optional[Literal["dark", "light", "system"]] = None
    theme_preset_id: Optional[str] = Field(default=None, min_length=1, max_length=32)
    custom_theme_enabled: Optional[bool] = None
    custom_accent_hex: Optional[str] = Field(default=None, max_length=9)
    custom_secondary_hex: Optional[str] = Field(default=None, max_length=9)
    custom_background_hex: Optional[str] = Field(default=None, max_length=9)
    custom_foreground_hex: Optional[str] = Field(default=None, max_length=9)
    custom_text_hex: Optional[str] = Field(default=None, max_length=9)
    custom_border_hex: Optional[str] = Field(default=None, max_length=9)
    custom_shadow_hex: Optional[str] = Field(default=None, max_length=9)
    oled_mode: Optional[bool] = None
    high_contrast_mode: Optional[bool] = None
    density_mode: Optional[Literal["compact", "comfortable", "spacious"]] = None
    grid_card_size: Optional[Literal["compact", "default", "large"]] = None
    list_card_size: Optional[Literal["compact", "default", "large"]] = None
    corner_style: Optional[Literal["sharp", "subtle", "standard", "soft", "pill"]] = None
    shadow_mode: Optional[Literal["none", "subtle", "standard", "elevated"]] = None
    content_width_mode: Optional[Literal["contained", "full"]] = None
    default_launch_route: Optional[
        Literal["/discover", "/community", "/feed", "/social", "/search", "/watchlist", "/schedule"]
    ] = None
    glassmorphism_enabled: Optional[bool] = None
    glass_transparency: Optional[float] = Field(default=None, ge=0.15, le=0.85)
    font_family_id: Optional[VALID_FONT_FAMILIES] = None
    font_scale: Optional[float] = Field(default=None, ge=0.85, le=1.35)
    font_weight_step: Optional[int] = Field(default=None, ge=0, le=3)
    tabular_numerals: Optional[bool] = None
    reduced_motion: Optional[bool] = None

    @field_validator(
        "custom_accent_hex",
        "custom_secondary_hex",
        "custom_background_hex",
        "custom_foreground_hex",
        "custom_text_hex",
        "custom_border_hex",
        "custom_shadow_hex",
        mode="before",
    )
    @classmethod
    def check_custom_hex_fields(cls, v: Optional[str]) -> Optional[str]:
        return _normalize_hex_accent(v)
    app_locale: Optional[Literal["system", "en", "ja", "es", "pt_BR", "fr", "hi"]] = None
    title_language: Optional[Literal["Romaji", "English", "Native Japanese"]] = None
    preferred_streaming: Optional[str] = Field(default=None, min_length=1, max_length=50)
    cover_dub_language: Optional[Literal["all", "HI", "EN", "TA", "TE", "JA", "off"]] = None
    auto_play_trailers: Optional[bool] = None
    skip_filler_enabled: Optional[bool] = None
    analytics_enabled: Optional[bool] = None
    filter_18_plus: Optional[bool] = None
    taste_seed_axes: Optional[List[str]] = Field(default=None, max_length=12)
    scrobble_enabled: Optional[bool] = None
    scrobble_threshold_percent: Optional[float] = Field(default=None, ge=50.0, le=99.0)
    scrobble_auto_complete: Optional[bool] = None
    scrobble_allow_rewatch: Optional[bool] = None
    notify_watchlist_episodes: Optional[bool] = None
    notify_interests: Optional[bool] = None
    notify_blog_news: Optional[bool] = None
    notify_os_popups: Optional[bool] = None
    notify_lead_minutes: Optional[int] = Field(default=None, ge=0, le=1440)

    @field_validator("app_locale", mode="before")
    @classmethod
    def check_app_locale(cls, v: Optional[str]) -> Optional[str]:
        return _normalize_app_locale(v)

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
    avatar_history: List[str] = Field(default_factory=list)
    role: str = "user"
    is_pro: bool = False
    is_supporter: bool = False
    is_verified: bool = False
    has_password: bool = True
    is_active: bool = True
    permissions: List[str] = Field(default_factory=list)
    preferences: UserPreferencesData = Field(default_factory=UserPreferencesData)
    preferences_updated_at: Optional[datetime] = None
    is_two_factor_enabled: bool = False
    phone_number: Optional[str] = None
    phone_verified: bool = False
    country_code: Optional[str] = None
    profile_completed: bool = False
    username_updated_at: Optional[datetime] = None
    username_next_change_at: Optional[datetime] = None
    created_at: datetime

    @field_validator(
        "is_pro",
        "is_supporter",
        "is_verified",
        "is_two_factor_enabled",
        "phone_verified",
        "profile_completed",
        mode="before",
    )
    @classmethod
    def _coerce_false_bool(cls, v: object) -> object:
        """Default nullable cache/ORM booleans safely instead of failing serialization."""
        return False if v is None else v

    @model_validator(mode="after")
    def _sync_supporter_alias(self) -> "UserResponse":
        if self.is_pro:
            self.is_supporter = True
        return self

    @field_validator("is_active", mode="before")
    @classmethod
    def _coerce_active_bool(cls, v: object) -> object:
        return True if v is None else v

    model_config = ConfigDict(from_attributes=True)


class UserUpdate(BaseModel):
    username: Optional[str] = Field(None, min_length=3, max_length=50)
    avatar_url: Optional[str] = Field(None, max_length=500)
    country_code: Optional[str] = Field(None, min_length=2, max_length=10)
    profile_completed: Optional[bool] = None

    @field_validator("username")
    @classmethod
    def check_username(cls, v: Optional[str]) -> Optional[str]:
        return _validate_username(v) if v is not None else None

    @field_validator("avatar_url")
    @classmethod
    def check_avatar_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_avatar_url(v)

    @field_validator("country_code")
    @classmethod
    def check_country_code(cls, v: Optional[str]) -> Optional[str]:
        return _validate_country_code(v)


class PasswordChange(BaseModel):
    current_password: str
    new_password: str = Field(..., min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def check_new_password(cls, v: str) -> str:
        return _validate_password_strength(v)
