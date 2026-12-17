from datetime import datetime
from typing import List, Literal, Optional
from pydantic import ConfigDict, Field, field_validator

from app.schemas.base import UtcBaseModel as BaseModel


ALLOWED_SCROBBLE_PROVIDERS = {
    "crunchyroll",
    "netflix",
    "hidive",
    "hulu",
    "youtube",
    "plex",
    "jellyfin",
    "emby",
    "mpv",
    "vlc",
    "windows_smtc",
    "webview",
    "android_media",
    "custom",
}


class ScrobbleEventIngest(BaseModel):
    provider: str = Field(..., min_length=2, max_length=50)
    provider_series_id: Optional[str] = Field(None, max_length=255)
    provider_url: Optional[str] = Field(None, max_length=1000)
    raw_title: str = Field(..., min_length=1, max_length=300)
    season_number: Optional[int] = Field(None, ge=1, le=100)
    episode_number: int = Field(..., ge=1, le=5000)
    progress_percent: float = Field(..., ge=0.0, le=100.0)
    watched_seconds: int = Field(0, ge=0, le=86400)
    duration_seconds: Optional[int] = Field(None, ge=1, le=86400)
    idempotency_key: str = Field(..., min_length=8, max_length=128, pattern=r"^[a-zA-Z0-9._:-]+$")
    event_type: Literal["progress", "ended", "scrobble"] = "progress"
    anime_id_hint: Optional[int] = Field(None, ge=1)

    @field_validator("provider")
    @classmethod
    def validate_provider(cls, value: str) -> str:
        norm = value.strip().lower()
        if norm not in ALLOWED_SCROBBLE_PROVIDERS:
            raise ValueError(f"Unsupported scrobble provider: {value}")
        return norm

    @field_validator("raw_title")
    @classmethod
    def sanitize_title(cls, value: str) -> str:
        cleaned = " ".join(value.strip().split())
        if not cleaned:
            raise ValueError("raw_title cannot be blank")
        return cleaned

    @field_validator("provider_url")
    @classmethod
    def validate_provider_url(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return None
        trimmed = value.strip()
        if not trimmed:
            return None
        lower = trimmed.lower()
        if not (lower.startswith("https://") or lower.startswith("http://")):
            raise ValueError("provider_url must use http or https scheme")
        return trimmed


class ScrobbleCandidateItem(BaseModel):
    anime_id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image: Optional[str] = None
    format: Optional[str] = None
    episodes: Optional[int] = None
    season_year: Optional[int] = None
    score: float


class ScrobbleEventResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    user_id: int
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    anime_cover_image: Optional[str] = None
    provider: str
    provider_series_id: Optional[str] = None
    raw_title: str
    season_number: Optional[int] = None
    parsed_episode: int
    applied_episode: Optional[int] = None
    progress_percent: float
    watched_seconds: int
    duration_seconds: Optional[int] = None
    status: str
    confidence: Optional[float] = None
    previous_watchlist_status: Optional[str] = None
    previous_progress: Optional[int] = None
    reason: Optional[str] = None
    candidates: List[ScrobbleCandidateItem] = Field(default_factory=list)
    created_at: datetime


class ScrobbleEventListResponse(BaseModel):
    items: List[ScrobbleEventResponse]
    total: int
    pending_count: int


class ScrobbleConfirmRequest(BaseModel):
    anime_id: int = Field(..., ge=1)
    save_mapping: bool = True
    episode_offset: int = Field(0, ge=-500, le=500)


class ScrobbleTokenCreateRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=100)
    expires_in_days: Optional[int] = Field(None, ge=1, le=365)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Token name cannot be blank")
        return cleaned


class ScrobbleTokenResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    token_prefix: str
    scopes: str
    is_revoked: bool
    expires_at: Optional[datetime] = None
    last_used_at: Optional[datetime] = None
    created_at: datetime


class ScrobbleTokenCreateResponse(ScrobbleTokenResponse):
    raw_token: str


class ScrobbleWebhookCreateRequest(BaseModel):
    provider: Literal["plex", "jellyfin", "emby"]
    label: str = Field(..., min_length=1, max_length=100)

    @field_validator("label")
    @classmethod
    def clean_label(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Webhook label cannot be blank")
        return cleaned


class ScrobbleWebhookResponse(BaseModel):
    id: int
    provider: str
    label: str
    webhook_id: str
    webhook_path: str
    is_active: bool
    last_event_at: Optional[datetime] = None
    created_at: datetime


class ScrobbleWebhookCreateResponse(ScrobbleWebhookResponse):
    secret: str


class ScrobbleMappingResponse(BaseModel):
    id: int
    provider: str
    provider_series_id: str
    anime_id: int
    anime_title: str
    season_number: Optional[int] = None
    episode_offset: int
    confidence: float
    verified_by_user: bool
    created_at: datetime
