from datetime import date, datetime
from typing import Any, Dict, List, Optional
from urllib.parse import urlparse
from pydantic import BaseModel, ConfigDict, Field, field_validator
from app.auth.permissions import normalize_permissions
from app.schemas.anime import AnimeListItem, AnimeRelationItem, normalize_media_url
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
    format: str = Field("TV", pattern="^(TV|MOVIE|OVA|ONA|SPECIAL)$")
    status: str = Field("FINISHED", pattern="^(RELEASING|FINISHED|NOT_YET_RELEASED|CANCELLED|HIATUS)$")
    episodes: Optional[int] = Field(None, ge=1)
    duration: Optional[int] = Field(None, ge=1)
    season: Optional[str] = Field(None, pattern="^(SPRING|SUMMER|FALL|WINTER)$")
    season_year: Optional[int] = Field(None, ge=1950, le=2035)
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    banner_image: Optional[str] = None
    avg_score: Optional[float] = Field(None, ge=0.0, le=10.0)
    imdb_id: Optional[str] = None
    imdb_rating: Optional[float] = Field(None, ge=0.0, le=10.0)
    manga_source_type: Optional[str] = None
    manga_start_chapter: Optional[str] = None
    manga_start_volume: Optional[str] = None
    manga_adaptation_notes: Optional[str] = None
    manga_read_url: Optional[str] = None
    genres: List[str] = []
    tags: List[str] = []
    studios: List[str] = []
    relations: List[AnimeRelationUpsert] = []

    @field_validator("cover_image_large", "cover_image_medium", "banner_image")
    @classmethod
    def check_image_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


class CustomAnimeUpdate(BaseModel):
    title_romaji: Optional[str] = Field(None, min_length=1, max_length=500)
    title_english: Optional[str] = Field(None, max_length=500)
    title_native: Optional[str] = Field(None, max_length=500)
    description: Optional[str] = None
    format: Optional[str] = Field(None, pattern="^(TV|MOVIE|OVA|ONA|SPECIAL)$")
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
    imdb_id: Optional[str] = None
    imdb_rating: Optional[float] = Field(None, ge=0.0, le=10.0)
    manga_source_type: Optional[str] = None
    manga_start_chapter: Optional[str] = None
    manga_start_volume: Optional[str] = None
    manga_adaptation_notes: Optional[str] = None
    manga_read_url: Optional[str] = None
    genres: Optional[List[str]] = None
    tags: Optional[List[str]] = None
    studios: Optional[List[str]] = None
    relations: Optional[List[AnimeRelationUpsert]] = None

    @field_validator("cover_image_large", "cover_image_medium", "banner_image")
    @classmethod
    def check_image_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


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
    is_active: bool
    is_verified: bool
    permissions: List[str] = Field(default_factory=list)
    has_custom_permissions: bool = False
    watchlist_count: int = 0
    ratings_count: int = 0
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AdminUserPagination(BaseModel):
    items: List[AdminUserItem]
    total: int
    page: int
    per_page: int
    total_pages: int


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
    job: str = Field("all", pattern="^(all|trending|airing|metadata)$")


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


class EmailAuthConfig(BaseModel):
    otp_enabled: bool = True
    require_verification_to_login: bool = False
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


class AuthSecurityConfigPayload(BaseModel):
    email: EmailAuthConfig = Field(default_factory=EmailAuthConfig)
    oauth: OAuthConfig = Field(default_factory=OAuthConfig)


class AuthSecurityTestEmailRequest(BaseModel):
    to_email: str
    smtp_config: Optional[EmailAuthConfig] = None


class AuthSecurityTestEmailResponse(BaseModel):
    success: bool
    latency_ms: Optional[int] = None
    message: str
    error_detail: Optional[str] = None
    checks: Dict[str, bool] = Field(default_factory=dict)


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


class SourceHealthResponse(BaseModel):
    sources: List[SourceHealthItem]
    timestamp: datetime







