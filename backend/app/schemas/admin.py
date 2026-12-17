from datetime import date, datetime
from typing import Any, Dict, List, Optional
from urllib.parse import urlparse
from pydantic import ConfigDict, Field, StrictBool, field_validator

from app.schemas.base import UtcBaseModel as BaseModel
from app.auth.permissions import normalize_permissions
from app.schemas.anime import (
    AnimeAudioTrackUpsertItem,
    AnimeListItem,
    AnimeRelationItem,
    StreamingLinkUpsertItem,
    ThemeSongsItem,
    normalize_media_url,
)
from app.schemas.user import AppEmailStr, _validate_password_strength, _validate_username


def _validate_safe_url(value: Optional[str], *, allow_media: bool = True) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    if allow_media and cleaned.startswith("/media/"):
        return cleaned
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.netloc:
        raise ValueError("URL must use http:// or https://")
    return cleaned


class AdminUserProUpdateRequest(BaseModel):
    is_pro: StrictBool


class AdminDashboardStats(BaseModel):
    total_anime: int
    custom_anime: int
    total_users: int
    last_sync_at: Optional[datetime] = None
    last_sync_status: str = "IDLE"
    api_health: Dict[str, str] = {"anilist": "ONLINE", "jikan": "ONLINE"}
    # Extended Enterprise Metrics
    active_users: int = 0
    total_watchlist_items: int = 0
    total_ratings: int = 0
    missing_cover_count: int = 0
    missing_banner_count: int = 0
    total_episodes_count: int = 0
    curations_count: int = 0
    catalog_completeness_pct: float = 100.0
    cache_hit_ratio_pct: float = 100.0
    in_flight_requests: int = 0


class TimeSeriesPoint(BaseModel):
    label: str
    value: int


class BreakdownItem(BaseModel):
    name: str
    count: int


class ZeroResultQueryItem(BaseModel):
    query: str
    hits: int
    last_searched_at: datetime


class AdminAnalyticsOverview(BaseModel):
    stats: AdminDashboardStats
    daily_signups: List[TimeSeriesPoint] = []
    daily_ratings: List[TimeSeriesPoint] = []
    format_breakdown: List[BreakdownItem] = []
    top_genres: List[BreakdownItem] = []
    zero_result_searches: List[ZeroResultQueryItem] = []


class AnimeRelationUpsert(BaseModel):
    relation: str = Field(..., max_length=50)  # PREQUEL, SEQUEL, PARENT, SIDE_STORY, SPIN_OFF, ALTERNATIVE, OTHER
    title: str = Field(..., min_length=1, max_length=500)
    anilist_id: Optional[int] = None
    mal_id: Optional[int] = None
    type: Optional[str] = Field(None, max_length=50)
    status: Optional[str] = Field(None, max_length=50)
    season_year: Optional[int] = None
    episodes: Optional[int] = None
    avg_score: Optional[float] = None
    cover_image: Optional[str] = None
    url: Optional[str] = None
    story_order_weight: Optional[int] = 0
    is_canon: Optional[bool] = True


class CustomAnimeCreate(BaseModel):
    title_romaji: str = Field(..., min_length=1, max_length=500)
    title_english: Optional[str] = Field(None, max_length=500)
    title_native: Optional[str] = Field(None, max_length=500)
    description: Optional[str] = None
    format: str = Field("TV", pattern="^(TV|TV_SHORT|MOVIE|OVA|ONA|SPECIAL)$")
    status: str = Field("FINISHED", pattern="^(RELEASING|FINISHED|NOT_YET_RELEASED|CANCELLED|HIATUS)$")
    episodes: Optional[int] = Field(None, ge=0)
    duration: Optional[int] = Field(None, ge=0)
    season: Optional[str] = Field(None, pattern="^(SPRING|SUMMER|FALL|WINTER)$")
    season_year: Optional[int] = Field(None, ge=1950, le=2035)
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    banner_image: Optional[str] = None
    avg_score: Optional[float] = Field(None, ge=0.0, le=10.0)
    popularity: Optional[int] = Field(None, ge=0)
    trending: Optional[int] = Field(None, ge=0)
    imdb_id: Optional[str] = None
    imdb_rating: Optional[float] = Field(None, ge=0.0, le=10.0)
    imdb_votes: Optional[str] = Field(None, max_length=50)
    age_rating: Optional[str] = Field(None, max_length=50)
    age_rating_guide: Optional[str] = Field(None, max_length=255)
    country_of_origin: Optional[str] = Field(None, max_length=16)
    original_source: Optional[str] = Field(None, max_length=60)
    broadcast_day: Optional[str] = Field(None, max_length=20)
    broadcast_time: Optional[str] = Field(None, max_length=20)
    next_airing_episode: Optional[int] = Field(None, ge=1)
    next_airing_at: Optional[int] = Field(None, ge=0)
    clear_next_airing: Optional[bool] = False
    trailer_url: Optional[str] = Field(None, max_length=500)
    trailer_site: Optional[str] = Field(None, max_length=50)
    trailer_thumbnail: Optional[str] = Field(None, max_length=500)
    synonyms: List[str] = []
    staff: List[Dict[str, Any]] = []
    themes: Optional[ThemeSongsItem] = None
    manga_source_type: Optional[str] = Field(None, max_length=50)
    manga_start_chapter: Optional[str] = Field(None, max_length=50)
    manga_start_volume: Optional[str] = Field(None, max_length=50)
    manga_adapted_range: Optional[str] = Field(None, max_length=80)
    manga_adaptation_notes: Optional[str] = Field(None, max_length=2000)
    manga_skipped_notes: Optional[str] = Field(None, max_length=2000)
    manga_read_url: Optional[str] = Field(None, max_length=500)
    manga_source_anilist_id: Optional[int] = Field(None, ge=1)
    manga_verification_source: Optional[str] = Field(None, max_length=50)
    genres: List[str] = []
    tags: List[str] = []
    studios: List[str] = []
    relations: List[AnimeRelationUpsert] = []
    audio_tracks: List[AnimeAudioTrackUpsertItem] = []
    streaming_links: List[StreamingLinkUpsertItem] = []
    screenshots: List[str] = []

    @field_validator("cover_image_large", "cover_image_medium", "banner_image", "trailer_thumbnail")
    @classmethod
    def check_create_image_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)

    @field_validator("manga_read_url", "trailer_url")
    @classmethod
    def check_manga_read_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=False)


class CustomAnimeUpdate(BaseModel):
    title_romaji: Optional[str] = Field(None, min_length=1, max_length=500)
    title_english: Optional[str] = Field(None, max_length=500)
    title_native: Optional[str] = Field(None, max_length=500)
    description: Optional[str] = None
    format: Optional[str] = Field(None, pattern="^(TV|TV_SHORT|MOVIE|OVA|ONA|SPECIAL)$")
    status: Optional[str] = Field(None, pattern="^(RELEASING|FINISHED|NOT_YET_RELEASED|CANCELLED|HIATUS)$")
    episodes: Optional[int] = Field(None, ge=0)
    duration: Optional[int] = Field(None, ge=0)
    season: Optional[str] = Field(None, pattern="^(SPRING|SUMMER|FALL|WINTER)$")
    season_year: Optional[int] = Field(None, ge=1950, le=2035)
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    banner_image: Optional[str] = None
    avg_score: Optional[float] = Field(None, ge=0.0, le=10.0)
    popularity: Optional[int] = Field(None, ge=0)
    trending: Optional[int] = Field(None, ge=0)
    imdb_id: Optional[str] = None
    imdb_rating: Optional[float] = Field(None, ge=0.0, le=10.0)
    imdb_votes: Optional[str] = Field(None, max_length=50)
    age_rating: Optional[str] = Field(None, max_length=50)
    age_rating_guide: Optional[str] = Field(None, max_length=255)
    country_of_origin: Optional[str] = Field(None, max_length=16)
    original_source: Optional[str] = Field(None, max_length=60)
    broadcast_day: Optional[str] = Field(None, max_length=20)
    broadcast_time: Optional[str] = Field(None, max_length=20)
    next_airing_episode: Optional[int] = Field(None, ge=1)
    next_airing_at: Optional[int] = Field(None, ge=0)
    clear_next_airing: Optional[bool] = False
    trailer_url: Optional[str] = Field(None, max_length=500)
    trailer_site: Optional[str] = Field(None, max_length=50)
    trailer_thumbnail: Optional[str] = Field(None, max_length=500)
    synonyms: Optional[List[str]] = None
    staff: Optional[List[Dict[str, Any]]] = None
    themes: Optional[ThemeSongsItem] = None
    manga_source_type: Optional[str] = Field(None, max_length=50)
    manga_start_chapter: Optional[str] = Field(None, max_length=50)
    manga_start_volume: Optional[str] = Field(None, max_length=50)
    manga_adapted_range: Optional[str] = Field(None, max_length=80)
    manga_adaptation_notes: Optional[str] = Field(None, max_length=2000)
    manga_skipped_notes: Optional[str] = Field(None, max_length=2000)
    manga_read_url: Optional[str] = Field(None, max_length=500)
    manga_source_anilist_id: Optional[int] = Field(None, ge=1)
    manga_verification_source: Optional[str] = Field(None, max_length=50)
    genres: Optional[List[str]] = None
    tags: Optional[List[str]] = None
    studios: Optional[List[str]] = None
    relations: Optional[List[AnimeRelationUpsert]] = None

    @field_validator("cover_image_large", "cover_image_medium", "banner_image", "trailer_thumbnail")
    @classmethod
    def check_image_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)

    @field_validator("manga_read_url", "trailer_url")
    @classmethod
    def check_update_manga_read_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=False)


class AdminAnimeRow(BaseModel):
    id: int
    anilist_id: Optional[int] = None
    mal_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    banner_image: Optional[str] = None
    status: Optional[str] = None
    format: Optional[str] = None
    episodes: Optional[int] = None
    season_year: Optional[int] = None
    avg_score: Optional[float] = None
    popularity: Optional[int] = None
    source: str = "anilist"
    is_custom: bool = False
    is_deleted: bool = False
    deleted_at: Optional[datetime] = None
    genres: List[str] = []
    updated_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("cover_image_large", "banner_image", mode="before")
    @classmethod
    def normalize_admin_row_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class AdminAnimePagination(BaseModel):
    items: List[AdminAnimeRow]
    total: int
    page: int
    per_page: int
    total_pages: int


class AnimeImportRequest(BaseModel):
    anilist_id: int = Field(..., ge=1)


class BulkImportRequest(BaseModel):
    anilist_ids: List[int] = Field(..., min_length=1, max_length=50)


class BulkImportResultItem(BaseModel):
    anilist_id: int
    status: str  # "imported" | "failed"
    anime_id: Optional[int] = None
    title: Optional[str] = None
    error: Optional[str] = None


class BulkImportResponse(BaseModel):
    total_requested: int
    imported_count: int
    failed_count: int
    results: List[BulkImportResultItem]


class AdminEpisodeUpsert(BaseModel):
    number: int = Field(..., ge=1)
    title: Optional[str] = Field(None, max_length=500)
    air_date: Optional[date] = None
    is_filler: bool = False
    is_recap: bool = False
    canon_type: Optional[str] = Field(
        None,
        pattern="^(canon|mixed_canon|anime_canon|filler|recap|CANON|MIXED_CANON|ANIME_CANON|FILLER|RECAP)$",
    )
    synopsis: Optional[str] = None
    thumbnail_url: Optional[str] = Field(None, max_length=500)

    @field_validator("thumbnail_url")
    @classmethod
    def check_thumbnail_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


class AdminStreamingLinkCreate(BaseModel):
    site: str = Field(..., min_length=1, max_length=100)
    url: str = Field(..., min_length=1, max_length=1000)
    color: Optional[str] = Field(None, max_length=20)
    type: str = Field("streaming", max_length=50)
    region_codes: Optional[str] = Field(None, max_length=120)
    is_free_with_ads: Optional[bool] = None
    audio_languages: List[str] = Field(default_factory=list, max_length=20)

    @field_validator("url")
    @classmethod
    def check_url(cls, v: str) -> str:
        validated = _validate_safe_url(v, allow_media=False)
        if not validated:
            raise ValueError("Streaming URL is required")
        return validated


class AdminUserItem(BaseModel):
    id: int
    email: str
    username: str
    role: str
    is_pro: bool = False
    is_active: bool
    is_verified: bool
    permissions: List[str] = Field(default_factory=list)
    has_custom_permissions: bool = False
    watchlist_count: int = 0
    ratings_count: int = 0
    is_two_factor_enabled: bool = False
    country_code: Optional[str] = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AdminUserPagination(BaseModel):
    items: List[AdminUserItem]
    total: int
    page: int
    per_page: int
    total_pages: int
    staff_count: Optional[int] = None
    regular_count: Optional[int] = None


class AdminPermissionMeta(BaseModel):
    key: str
    label: str
    description: str


class AdminPermissionsCatalogResponse(BaseModel):
    permissions: List[AdminPermissionMeta]
    role_defaults: Dict[str, List[str]]


class AdminUserCreateRequest(BaseModel):
    email: AppEmailStr
    username: str = Field(..., min_length=3, max_length=50)
    password: str = Field(..., min_length=8, max_length=128)
    role: str = Field(
        "user",
        pattern="^(user|admin|super_admin|catalog_editor|moderator|analyst)$",
    )
    is_active: bool = True
    is_verified: bool = True
    permissions: Optional[List[str]] = None

    @field_validator("username")
    @classmethod
    def check_username(cls, v: str) -> str:
        return _validate_username(v)

    @field_validator("password")
    @classmethod
    def check_password(cls, v: str) -> str:
        return _validate_password_strength(v)

    @field_validator("permissions")
    @classmethod
    def check_permissions(cls, v: Optional[List[str]]) -> Optional[List[str]]:
        return normalize_permissions(v)


class AdminUserPermissionsUpdate(BaseModel):
    permissions: Optional[List[str]] = None

    @field_validator("permissions")
    @classmethod
    def check_permissions(cls, v: Optional[List[str]]) -> Optional[List[str]]:
        return normalize_permissions(v)


class AdminUserRoleUpdate(BaseModel):
    role: str = Field(
        ...,
        pattern="^(user|admin|super_admin|catalog_editor|moderator|analyst)$",
    )


class AdminUserStatusUpdate(BaseModel):
    is_active: bool


class BulkIdsRequest(BaseModel):
    ids: List[int] = Field(..., min_length=1, max_length=100)


class BulkDeleteResponse(BaseModel):
    deleted_count: int
    skipped_count: int = 0
    message: str


class AdminBulkUserActionRequest(BaseModel):
    ids: List[int] = Field(..., min_length=1, max_length=100)
    action: str = Field(..., pattern="^(activate|suspend|delete)$")


class AdminBulkActionResponse(BaseModel):
    affected_count: int
    skipped_count: int = 0
    message: str


class AdminRatingItem(BaseModel):
    id: int
    user_id: int
    username: str
    user_email: str
    anime_id: int
    anime_title: str
    rating: int
    created_at: datetime


class AdminRatingPagination(BaseModel):
    items: List[AdminRatingItem]
    total: int
    page: int
    per_page: int
    total_pages: int


class EditorialCurationCreate(BaseModel):
    surface: str = Field(..., pattern="^(hero|podium|collection)$")
    slot_key: str = Field(..., min_length=1, max_length=60)
    anime_id: int = Field(..., ge=1)
    priority: int = Field(1, ge=1, le=100)
    custom_title: Optional[str] = Field(None, max_length=255)
    custom_subtitle: Optional[str] = Field(None, max_length=500)
    custom_banner: Optional[str] = Field(None, max_length=500)
    is_active: bool = True

    @field_validator("custom_banner")
    @classmethod
    def check_custom_banner(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


class EditorialCurationUpdate(BaseModel):
    slot_key: Optional[str] = Field(None, min_length=1, max_length=60)
    priority: Optional[int] = Field(None, ge=1, le=100)
    custom_title: Optional[str] = Field(None, max_length=255)
    custom_subtitle: Optional[str] = Field(None, max_length=500)
    custom_banner: Optional[str] = Field(None, max_length=500)
    is_active: Optional[bool] = None

    @field_validator("custom_banner")
    @classmethod
    def check_custom_banner(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


class EditorialCurationItem(BaseModel):
    id: int
    surface: str
    slot_key: str
    anime_id: int
    anime_title: str
    anime_cover: Optional[str] = None
    priority: int
    custom_title: Optional[str] = None
    custom_subtitle: Optional[str] = None
    custom_banner: Optional[str] = None
    is_active: bool
    is_deleted: bool = False
    updated_at: datetime


class AdminAuditLogItem(BaseModel):
    id: int
    actor_id: Optional[int] = None
    actor_username: str
    action: str
    target_type: str
    target_id: Optional[str] = None
    summary: str
    changes_json: Optional[str] = None
    ip_address: Optional[str] = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AdminAuditLogPagination(BaseModel):
    items: List[AdminAuditLogItem]
    total: int
    page: int
    per_page: int
    total_pages: int


class SystemSettingItem(BaseModel):
    key: str
    value: Any
    description: Optional[str] = None
    category: Optional[str] = "core"
    updated_by: Optional[str] = None
    updated_at: datetime


class SystemSettingUpdate(BaseModel):
    value: Any
    description: Optional[str] = None


class BulkSystemSettingUpdate(BaseModel):
    settings: Dict[str, Any]


class PublicFeatureFlagsResponse(BaseModel):
    flags: Dict[str, Any]
    updated_at: datetime


class AdminSyncTriggerRequest(BaseModel):
    job: str = Field("all", pattern="^(all|trending|airing|metadata|upcoming_schedule)$")


class SyncLogResponse(BaseModel):
    id: int
    job_name: str
    status: str
    items_synced: int
    error_msg: Optional[str] = None
    started_at: datetime
    completed_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


class AdminHallOfFameSlotItem(BaseModel):
    rank: int = Field(..., ge=1, le=3)
    anime: Optional[AnimeListItem] = None
    is_pinned: bool = False
    curation_id: Optional[int] = None
    custom_title: Optional[str] = None
    default_anime: Optional[AnimeListItem] = None


class AdminHallOfFameResponse(BaseModel):
    era: str
    slots: List[AdminHallOfFameSlotItem]
    available_eras: List[str]


class AdminHallOfFameSlotUpdate(BaseModel):
    anime_id: int = Field(..., ge=1)
    era: str = Field(..., min_length=1, max_length=60)
    rank: int = Field(..., ge=1, le=3)
    custom_title: Optional[str] = Field(None, max_length=255)


class WebhookBroadcastRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=200)
    message: str = Field(..., min_length=1, max_length=2000)
    anime_id: Optional[int] = None
    target_platforms: List[str] = Field(default_factory=lambda: ["discord", "telegram"])
    embed_color: Optional[str] = "#6366F1"
    test_mode: bool = False


class WebhookBroadcastResult(BaseModel):
    platform: str
    status: str
    detail: str


class WebhookBroadcastResponse(BaseModel):
    success: bool
    broadcast_id: str
    timestamp: str
    results: List[WebhookBroadcastResult]


class ServerLogItem(BaseModel):
    id: str
    timestamp: str
    level: str
    logger: str
    message: str
    traceback: Optional[str] = None


class ServerLogsResponse(BaseModel):
    items: List[ServerLogItem]
    total_returned: int
    log_type: str
    stats: Dict[str, Any]


class StorageConfigPayload(BaseModel):
    provider: str = Field("r2", pattern="^(r2|s3|local)$")
    enabled: bool = False
    account_id: Optional[str] = ""
    endpoint_url: Optional[str] = ""
    access_key_id: Optional[str] = ""
    secret_access_key: Optional[str] = ""
    bucket_name: Optional[str] = ""
    public_base_url: Optional[str] = ""
    region: Optional[str] = "auto"
    auto_cache_on_sync: bool = True
    last_tested_at: Optional[datetime] = None
    last_test_status: Optional[str] = "untested"
    last_test_message: Optional[str] = None
    last_test_latency_ms: Optional[int] = None


class StorageTestRequest(BaseModel):
    provider: str = Field("r2", pattern="^(r2|s3|local)$")
    account_id: Optional[str] = None
    endpoint_url: Optional[str] = None
    access_key_id: Optional[str] = None
    secret_access_key: Optional[str] = None
    bucket_name: Optional[str] = None
    public_base_url: Optional[str] = None
    region: Optional[str] = "auto"


class StorageTestResponse(BaseModel):
    success: bool
    latency_ms: Optional[int] = None
    checks: Dict[str, bool] = Field(default_factory=dict)
    message: str
    error_detail: Optional[str] = None


class StorageStatsResponse(BaseModel):
    total_anime: int
    cached_covers: int
    cached_banners: int
    uncached_anime: int
    active_provider: str
    caching_enabled: bool
    public_base_url: Optional[str] = None


class StorageBatchCacheRequest(BaseModel):
    limit: int = Field(50, ge=1, le=500)
    force_refresh: bool = False


class StorageBatchCacheResponse(BaseModel):
    scanned: int
    cached: int
    skipped: int
    failed: int
    message: str


class StorageBackfillStartRequest(BaseModel):
    rpm_limit: int = Field(120, ge=30, le=600, description="Max external image requests per minute")
    chunk_size: int = Field(20, ge=5, le=100, description="Processing batch size per DB query")


class StorageBackfillStatusResponse(BaseModel):
    is_running: bool
    status: str  # IDLE, RUNNING, STOPPED, COMPLETED, ERROR
    total_initial: int = 0
    uncached_remaining: int = 0
    cached_count: int = 0
    failed_count: int = 0
    current_title: Optional[str] = None
    percent_complete: float = 0.0
    rpm_limit: int = 120
    started_at: Optional[datetime] = None
    last_error: Optional[str] = None
    message: str = ""


class EmailAuthConfig(BaseModel):
    otp_enabled: bool = True
    require_verification_to_login: bool = False
    allow_dev_simulation: bool = True
    smtp_host: Optional[str] = None
    smtp_port: int = 587
    smtp_username: Optional[str] = None
    smtp_password: Optional[str] = None
    smtp_from_email: Optional[str] = None
    smtp_from_name: str = "AniTrack"
    smtp_use_tls: bool = True
    smtp_use_ssl: bool = False
    otp_expire_minutes: int = Field(10, ge=1, le=120)
    otp_resend_cooldown_seconds: int = Field(60, ge=10, le=600)


class SmsAuthConfig(BaseModel):
    enabled: bool = False
    provider: str = Field("console", pattern="^(twilio|webhook|console)$")
    twilio_account_sid: Optional[str] = None
    twilio_auth_token: Optional[str] = None
    twilio_from_number: Optional[str] = None
    webhook_url: Optional[str] = None
    webhook_secret: Optional[str] = None
    allow_dev_simulation: bool = True
    otp_expire_minutes: int = Field(5, ge=1, le=60)
    otp_resend_cooldown_seconds: int = Field(60, ge=10, le=600)


class OAuthConfig(BaseModel):
    google_enabled: bool = False
    google_client_id: Optional[str] = None
    google_client_secret: Optional[str] = None
    github_enabled: bool = False
    github_client_id: Optional[str] = None
    github_client_secret: Optional[str] = None
    discord_enabled: bool = False
    discord_client_id: Optional[str] = None
    discord_client_secret: Optional[str] = None
    anilist_enabled: bool = False
    anilist_client_id: Optional[str] = None
    anilist_client_secret: Optional[str] = None
    anilist_redirect_uri: Optional[str] = None


class AuthSecurityConfigPayload(BaseModel):
    email: EmailAuthConfig = Field(default_factory=EmailAuthConfig)
    sms: SmsAuthConfig = Field(default_factory=SmsAuthConfig)
    oauth: OAuthConfig = Field(default_factory=OAuthConfig)
    admin_max_concurrent_sessions: int = Field(
        1,
        ge=1,
        le=5,
        description="Maximum concurrent active sessions for admin/staff accounts (1 = single login lock, up to 5)",
    )


class AuthSecurityTestEmailRequest(BaseModel):
    to_email: str
    smtp_config: Optional[EmailAuthConfig] = None


class AuthSecurityTestEmailResponse(BaseModel):
    success: bool
    latency_ms: Optional[int] = None
    message: str
    error_detail: Optional[str] = None
    checks: Dict[str, bool] = Field(default_factory=dict)


class AuthSecurityTestSmsRequest(BaseModel):
    to_phone: Optional[str] = None
    sms_config: Optional[SmsAuthConfig] = None


class AuthSecurityTestOAuthRequest(BaseModel):
    provider: str = Field(..., pattern="^(google|github|discord)$")
    oauth_config: Optional[OAuthConfig] = None


class ServiceVerificationProbeResponse(BaseModel):
    success: bool
    provider: str
    latency_ms: Optional[int] = None
    message: str
    error_detail: Optional[str] = None
    checks: Dict[str, bool] = Field(default_factory=dict)


class ServiceHealthSummaryItem(BaseModel):
    service_type: str
    label: str
    category: str = "auth"
    channel: str
    provider: str
    enabled: bool
    configured: bool
    running: bool = False
    health_state: str
    status_reason: str = ""
    missing_config: List[str] = Field(default_factory=list)
    action_hint: Optional[str] = None
    total_24h: int
    succeeded_24h: int
    simulated_24h: int
    failed_24h: int
    success_rate: float
    avg_latency_ms: Optional[int] = None
    last_status: Optional[str] = None
    last_checked_at: Optional[datetime] = None
    last_error: Optional[str] = None


class ServiceVerificationOverviewResponse(BaseModel):
    window_hours: int
    total_events_24h: int
    total_failures_24h: int
    healthy_services: int
    running_services: int = 0
    unconfigured_services: int = 0
    failing_services: int = 0
    disabled_services: int = 0
    total_services: int
    services: List[ServiceHealthSummaryItem]


class ServiceHealthCheckAllResponse(BaseModel):
    checked_at: datetime
    probed_count: int
    failed_probes: int
    overview: ServiceVerificationOverviewResponse


class ServiceDeliveryLogItem(BaseModel):
    id: int
    service_type: str
    operation: str
    provider: str
    status: str
    user_id: Optional[int] = None
    target_masked: Optional[str] = None
    latency_ms: Optional[int] = None
    error_code: Optional[str] = None
    error_detail: Optional[str] = None
    created_at: datetime


class ServiceDeliveryLogPagination(BaseModel):
    items: List[ServiceDeliveryLogItem]
    total: int
    page: int
    per_page: int
    total_pages: int


class AuthSecurityStatsResponse(BaseModel):
    total_users: int
    verified_users: int
    unverified_users: int
    verified_percentage: float
    oauth_users: int
    password_users: int
    pending_otps: int


class AnimeArtworkCacheStatus(BaseModel):
    cover_large_cached: bool = False
    cover_medium_cached: bool = False
    banner_cached: bool = False
    cover_large_url: Optional[str] = None
    banner_url: Optional[str] = None
    is_cached: bool = False

    @field_validator("cover_large_url", "banner_url", mode="before")
    @classmethod
    def normalize_urls(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class AnimeCategoryCacheCount(BaseModel):
    total_cached: int = 0
    expected: Optional[int] = None
    is_cached: bool = False


class AnimeDynamicMetrics(BaseModel):
    avg_score: Optional[float] = None
    imdb_rating: Optional[float] = None
    imdb_votes: Optional[str] = None
    popularity: Optional[int] = None
    trending: Optional[int] = None
    status: Optional[str] = None
    episodes: Optional[int] = None
    next_airing_episode: Optional[int] = None
    time_until_airing: Optional[int] = None
    last_synced_at: Optional[datetime] = None


class AnimeCacheAuditStatus(BaseModel):
    anime_id: int
    title: str
    artwork: AnimeArtworkCacheStatus
    screenshots: AnimeCategoryCacheCount
    episodes: AnimeCategoryCacheCount
    characters: AnimeCategoryCacheCount
    relations: AnimeCategoryCacheCount
    streaming: AnimeCategoryCacheCount
    dynamic_metrics: AnimeDynamicMetrics
    is_fully_cached: bool = False
    integrity_status: str = "PENDING"
    completeness_score: float = 0.0
    db_verified: bool = False
    storage_verified: bool = False
    continuation_ok: bool = True
    storage_enabled: bool = False
    uncached_assets_count: int = 0
    missing_fields: List[str] = Field(default_factory=list)
    broken_assets: List[Dict[str, Any]] = Field(default_factory=list)
    last_audited_at: Optional[datetime] = None


class RedisConfigPayload(BaseModel):
    redis_url: Optional[str] = Field(None, max_length=500)
    enabled: bool = True
    key_prefix: str = Field("anitrack:", max_length=50)
    default_ttl: int = Field(300, ge=1, le=86400)


class RedisConfigResponse(BaseModel):
    redis_url: Optional[str] = None
    enabled: bool = True
    key_prefix: str = "anitrack:"
    default_ttl: int = 300
    source: str = "default"
    is_connected: bool = False


class CatalogReverifyStartRequest(BaseModel):
    mode: str = Field(
        default="full",
        description="verify_only, repair_storage, heal_missing, full, banners_only, or integrity_only",
    )
    max_rpm: int = Field(default=45, ge=15, le=120, description="Paced requests per minute")
    target_ids: Optional[List[int]] = Field(default=None, description="Optional targeted list of anime IDs to verify/heal")
    limit: Optional[int] = Field(default=None, ge=1, le=5000, description="Optional max candidates for bounded sweeps")


class CatalogReverifyStatusResponse(BaseModel):
    is_running: bool = False
    stop_requested: bool = False
    mode: str = "full"
    rpm: int = 45
    total_candidates: int = 0
    scanned_count: int = 0
    healed_count: int = 0
    healthy_count: int = 0
    failed_count: int = 0
    banners_recovered: int = 0
    episodes_healed: int = 0
    stills_healed: int = 0
    cast_healed: int = 0
    relations_healed: int = 0
    trailers_healed: int = 0
    corrupted_files_fixed: int = 0
    current_anime_id: Optional[int] = None
    current_anime_title: Optional[str] = None
    elapsed_seconds: float = 0.0
    percent_complete: float = 0.0
    last_error: Optional[str] = None


class CatalogIntegritySummaryResponse(BaseModel):
    total_active_anime: int = 0
    audited_count: int = 0
    unaudited_count: int = 0
    healthy_count: int = 0
    partial_count: int = 0
    needs_repair_count: int = 0
    failed_count: int = 0
    storage_verified_count: int = 0
    average_completeness_score: float = 0.0
    job_status: CatalogReverifyStatusResponse
    rate_limits: Dict[str, Any] = Field(default_factory=dict)


class OnlineFetchAnimeRequest(BaseModel):
    scopes: Optional[List[str]] = Field(
        default=None,
        description="Optional scopes: metadata, artwork, episodes, stills, relations, themes_and_ratings, continuation, media_cache",
    )
    cache_media: bool = True
    force_refresh: bool = False


class OnlineFetchResultResponse(BaseModel):
    anime_id: Optional[int] = None
    status: str
    sources_used: List[str] = Field(default_factory=list)
    scopes_applied: List[str] = Field(default_factory=list)
    media_cached_count: int = 0
    errors: List[str] = Field(default_factory=list)
    duration_ms: float = 0.0


class RedisTestRequest(BaseModel):
    redis_url: Optional[str] = Field(None, max_length=500)


class RedisTestResponse(BaseModel):
    success: bool
    latency_ms: Optional[float] = None
    server_version: Optional[str] = None
    used_memory_human: Optional[str] = None
    connected_clients: Optional[int] = None
    read_write_verified: bool = False
    message: str
    error_detail: Optional[str] = None


class RedisStatsResponse(BaseModel):
    connected: bool
    engine: str
    server_version: Optional[str] = None
    uptime_days: Optional[float] = None
    used_memory_human: Optional[str] = None
    total_keys: int = 0
    hits: int = 0
    misses: int = 0
    hit_ratio_percent: float = 0.0


class SourceLogItem(BaseModel):
    id: int
    source: str
    action: str
    item_identifier: Optional[str] = None
    status: str
    is_cached: bool = False
    http_status: Optional[int] = None
    error_message: Optional[str] = None
    latency_ms: Optional[float] = None
    request_meta: Optional[str] = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class SourceLogPagination(BaseModel):
    items: List[SourceLogItem]
    total: int
    page: int
    page_size: int
    pages: int


class SourceHealthItem(BaseModel):
    name: str
    label: str
    status: str
    is_open: bool
    failures: int
    failure_threshold: int
    reset_timeout_seconds: float
    recent_success_rate: float = 100.0
    recent_total_calls: int = 0
    recent_error_count: int = 0
    recent_rate_limit_count: int = 0
    avg_latency_ms: Optional[float] = None
    last_request_at: Optional[datetime] = None
    last_error_message: Optional[str] = None


class CacheShieldingStats(BaseModel):
    total_cached_titles: int = 0
    cache_hit_rate: float = 100.0
    total_upstream_calls_24h: int = 0
    shielding_status: str = "ACTIVE_SHIELDING"


class SourceHealthResponse(BaseModel):
    sources: List[SourceHealthItem]
    timestamp: datetime
    cache_shielding: Optional[CacheShieldingStats] = None


# ---------------------------------------------------------------------------
# API Observability, Telemetry & Security Incident Flow Schemas
# ---------------------------------------------------------------------------

class ApiEndpointMetric(BaseModel):
    endpoint: str
    method: str = "GET"
    domain: str = "General API"
    health_status: str = "HEALTHY"  # HEALTHY, DEGRADED, SLOW, CRITICAL
    total_calls_24h: int = 0
    avg_latency_ms: float = 0.0
    p50_latency_ms: float = 0.0
    p95_latency_ms: float = 0.0
    p99_latency_ms: float = 0.0
    max_latency_ms: float = 0.0
    error_rate: float = 0.0
    cache_hit_rate: float = 100.0
    status_2xx_count: int = 0
    status_4xx_count: int = 0
    status_5xx_count: int = 0
    last_called_at: Optional[datetime] = None


class ApiEndpointCatalogResponse(BaseModel):
    endpoints: List[ApiEndpointMetric]
    total_endpoints: int
    healthy_endpoints: int
    avg_system_latency_ms: float
    total_queries_24h: int
    timestamp: datetime


class ApiQueryLogItem(BaseModel):
    id: str
    request_id: str
    timestamp: datetime
    method: str
    path: str
    endpoint: str
    status_code: int
    latency_ms: float
    client_ip: str
    user_agent: Optional[str] = None
    actor: str = "Anonymous"
    data_source: str = "local_db"  # local_db, redis_cache, external_upstream
    query_params: Optional[Dict[str, Any]] = None
    request_payload_summary: Optional[Dict[str, Any]] = None
    response_error: Optional[str] = None
    is_threat: bool = False
    threat_type: Optional[str] = None
    threat_score: int = 0
    infrastructure_type: str = "LOCAL_NETWORK"
    asn: Optional[str] = None
    country_code: Optional[str] = None
    is_spoofed_browser: bool = False
    client_platform: Optional[str] = None
    app_version: Optional[str] = None
    device_id: Optional[str] = None


class ApiQueryLogPagination(BaseModel):
    items: List[ApiQueryLogItem]
    total: int
    page: int
    page_size: int
    pages: int
    threat_count: int = 0


class AttackFlowStage(BaseModel):
    stage_number: int  # 1 to 5
    title: str
    status: str  # DETECTED, BLOCKED, CONTAINED, WARNING, MITIGATED
    detail: str
    timestamp: datetime
    evidence: Optional[Dict[str, Any]] = None


class SecurityIncidentItem(BaseModel):
    id: str
    title: str
    severity: str  # CRITICAL, HIGH, MEDIUM, LOW
    threat_type: str  # SQL_INJECTION, IDOR_ENUMERATION, AUTH_BRUTE_FORCE, PATH_TRAVERSAL, SCRAPING_SURGE
    source_ip: str
    location_hint: Optional[str] = None
    target_endpoint: str
    status: str  # CONTAINED, BLOCKED, INVESTIGATING, QUARANTINED
    detected_at: datetime
    summary: str
    attack_flow: List[AttackFlowStage]
    threat_score: int = 85
    infrastructure_type: str = "DATACENTER_VPS"
    asn: str = "AS63949"
    organization: str = "Linode / Akamai Cloud"
    country_code: str = "US"
    is_spoofed_browser: bool = False
    is_quarantined: bool = False


class SecurityIncidentPagination(BaseModel):
    incidents: List[SecurityIncidentItem]
    total: int
    critical_count: int
    high_count: int
    quarantined_ips_count: int


class QuarantineIpRequest(BaseModel):
    ip: str
    reason: Optional[str] = "Admin manual quarantine via Incident Flow Center"


class QuarantineIpResponse(BaseModel):
    success: bool
    ip: str
    is_quarantined: bool
    message: str


# ---------------------------------------------------------------------------
# Threat Intelligence & Actor Profiling Schemas
# ---------------------------------------------------------------------------

class ThreatActorItem(BaseModel):
    ip: str
    asn: str
    organization: str
    country_code: str
    country_name: str
    infrastructure_type: str  # DATACENTER_VPS, TOR_VPN_PROXY, RESIDENTIAL_ISP, LOCAL_NETWORK
    threat_score: int  # 0 to 100
    risk_level: str  # CRITICAL, HIGH, MEDIUM, LOW
    total_incidents: int = 0
    total_queries: int = 0
    attack_vectors: List[str] = []
    targeted_endpoints: List[str] = []
    first_seen_at: datetime
    last_seen_at: datetime
    is_quarantined: bool = False
    is_spoofed_browser: bool = False


class ThreatActorPagination(BaseModel):
    actors: List[ThreatActorItem]
    total: int
    quarantined_count: int
    high_risk_count: int
    datacenter_count: int
    tor_proxy_count: int


class ThreatIntelOverview(BaseModel):
    total_threat_actors: int
    quarantined_ips_count: int
    critical_risk_count: int
    datacenter_ips_count: int
    tor_proxy_ips_count: int
    avg_threat_score: float
    auto_quarantine_enabled: bool = True
    auto_quarantine_threshold: int = 80
    timestamp: datetime


class AutoQuarantineRulesPayload(BaseModel):
    enabled: bool
    threshold: int = 80


# ---------------------------------------------------------------------------
# Upcoming Anime & Weekly Airing Schedule Schemas
# ---------------------------------------------------------------------------

class UpcomingAnimeItem(BaseModel):
    id: int
    anilist_id: Optional[int] = None
    mal_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    title_native: Optional[str] = None
    description: Optional[str] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    banner_image: Optional[str] = None
    status: Optional[str] = None
    format: Optional[str] = None
    episodes: Optional[int] = None
    duration: Optional[int] = None
    season: Optional[str] = None
    season_year: Optional[int] = None
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    avg_score: Optional[float] = None
    popularity: Optional[int] = None
    broadcast_day: Optional[str] = None
    broadcast_time: Optional[str] = None
    next_airing_episode: Optional[int] = None
    next_airing_at: Optional[int] = None
    release_tag: Optional[str] = None
    release_status: Optional[str] = None
    trailer_url: Optional[str] = None
    source: str = "anilist"
    is_custom: bool = False
    genres: List[str] = []
    studios: List[str] = []
    updated_at: Optional[datetime] = None

    @field_validator("cover_image_large", "cover_image_medium", "banner_image", mode="before")
    @classmethod
    def normalize_upcoming_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class UpcomingKpiSummary(BaseModel):
    total_upcoming: int = 0
    confirmed_date: int = 0
    season_locked: int = 0
    tba_or_production: int = 0
    custom_count: int = 0
    weekly_schedule_count: int = 0


class AdminUpcomingListResponse(BaseModel):
    items: List[UpcomingAnimeItem]
    total: int
    page: int
    per_page: int
    total_pages: int
    kpis: UpcomingKpiSummary


class WeeklyScheduleSlotItem(BaseModel):
    id: int
    anime_id: int
    anilist_id: Optional[int] = None
    anilist_schedule_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    banner_image: Optional[str] = None
    format: Optional[str] = None
    status: Optional[str] = None
    episodes: Optional[int] = None
    episode: int
    airing_at: int
    time_until_airing: int = 0
    broadcast_day: Optional[str] = None
    broadcast_time: Optional[str] = None
    avg_score: Optional[float] = None
    popularity: Optional[int] = None
    genres: List[str] = []
    studios: List[str] = []
    available_languages: List[str] = []
    is_dubbed: bool = False
    is_custom_override: bool = False
    is_custom_anime: bool = False
    source: str = "anilist"
    synced_at: Optional[datetime] = None

    @field_validator("cover_image_large", "banner_image", mode="before")
    @classmethod
    def normalize_slot_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class WeeklyScheduleDayBucket(BaseModel):
    day_index: int
    date_iso: str
    weekday: str
    is_today: bool = False
    count: int = 0
    items: List[WeeklyScheduleSlotItem] = []


class WeeklyScheduleCacheMeta(BaseModel):
    cache_source: str = "db"  # "redis_or_memory", "db_rebuilt", "live_sync"
    cached_at: Optional[str] = None
    expires_at: Optional[str] = None
    ttl_seconds: int = 86400
    last_daily_sync_at: Optional[str] = None
    last_daily_sync_date: Optional[str] = None
    last_daily_sync_status: str = "NEVER"
    synced_today: bool = False
    next_scheduled_sync_at: Optional[str] = None
    sync_hour_utc: int = 3
    upcoming_synced_count: int = 0
    schedule_synced_count: int = 0


class AdminWeeklyScheduleResponse(BaseModel):
    days: List[WeeklyScheduleDayBucket] = []
    total_slots: int = 0
    tz_offset_min: int = 0
    cache_meta: WeeklyScheduleCacheMeta


class AdminScheduleSlotUpsert(BaseModel):
    episode: int = Field(..., ge=1, le=5000)
    airing_at: int = Field(..., ge=0)
    broadcast_day: Optional[str] = Field(None, max_length=20)
    broadcast_time: Optional[str] = Field(None, max_length=20)
    is_custom_override: bool = True


class UpcomingSyncTriggerRequest(BaseModel):
    force: bool = False


class UpcomingSyncTriggerResponse(BaseModel):
    status: str  # "SUCCESS", "SKIPPED", "FAILED"
    skipped: bool = False
    reason: Optional[str] = None
    synced_at: Optional[str] = None
    upcoming_synced: int = 0
    schedule_synced: int = 0
    cache_meta: WeeklyScheduleCacheMeta


class UpcomingSyncStatusResponse(BaseModel):
    cache_meta: WeeklyScheduleCacheMeta
    recent_logs: List[SyncLogResponse] = []









