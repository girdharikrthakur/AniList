from datetime import datetime, timezone
from typing import Any, Dict, List, Literal, Optional
from pydantic import BaseModel, Field, field_serializer, field_validator
from app.schemas.anime import AnimeListItem


def _format_utc_iso(dt: Optional[datetime]) -> Optional[str]:
    """Serialize datetime as standard UTC ISO-8601 string with trailing 'Z'."""
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat().replace("+00:00", "Z")


ALLOWED_CATEGORIES = {
    "navigation",
    "discovery",
    "search",
    "engagement",
    "community",
    "recommendation",
    "error",
    "creator",
    "performance",
    "lifecycle",
    "system",
    "diagnostics",
}


class BehaviorEventInput(BaseModel):
    event_version: str = Field("1.0", max_length=16)
    event_name: str = Field(..., min_length=1, max_length=64)
    category: str = Field("engagement", min_length=1, max_length=32)
    screen: Optional[str] = Field(None, max_length=120)
    referrer_route: Optional[str] = Field(None, max_length=120)
    entity_type: Optional[str] = Field(None, max_length=32)
    entity_id: Optional[str] = Field(None, max_length=64)
    anime_id: Optional[int] = Field(None, ge=1)
    post_id: Optional[int] = Field(None, ge=1)
    duration_ms: Optional[int] = Field(None, ge=0, le=3_600_000)
    value: Optional[float] = None
    device_class: Optional[str] = Field(None, max_length=24)
    platform: Optional[str] = Field(None, max_length=24)
    os: Optional[str] = Field(None, max_length=32)
    app_version: Optional[str] = Field(None, max_length=32)
    anonymous_id: Optional[str] = Field(None, max_length=64)
    properties: Dict[str, Any] = Field(default_factory=dict)
    client_timestamp: Optional[datetime] = None

    @field_validator("event_name")
    @classmethod
    def clean_event_name(cls, v: str) -> str:
        return v.strip().lower()[:64]

    @field_validator("category")
    @classmethod
    def clean_category(cls, v: str) -> str:
        cleaned = v.strip().lower()
        return cleaned if cleaned in ALLOWED_CATEGORIES else "engagement"


class BehaviorEventBatchRequest(BaseModel):
    session_id: str = Field(..., min_length=3, max_length=64)
    device_id: Optional[str] = Field(None, max_length=64)
    anonymous_id: Optional[str] = Field(None, max_length=64)
    os: Optional[str] = Field(None, max_length=32)
    app_version: Optional[str] = Field(None, max_length=32)
    device_fingerprint: Optional[str] = Field(None, max_length=64)
    hardware: Optional[Dict[str, Any]] = Field(default_factory=dict)
    events: List[BehaviorEventInput] = Field(..., min_length=1, max_length=100)


class BehaviorEventBatchResponse(BaseModel):
    accepted: int
    skipped_opt_out: bool = False
    profile_updated: bool = False


class LearnedAffinityItem(BaseModel):
    name: str
    score: float
    share_percent: float = 0.0


class UserBehaviorInsightsResponse(BaseModel):
    user_id: Optional[int] = None
    username: Optional[str] = None
    email: Optional[str] = None
    lifecycle_tier: str = "New User"
    analytics_enabled: bool = True
    total_events: int = 0
    total_dwell_minutes: int = 0
    peak_hour_utc: Optional[int] = None
    peak_window_label: str = "Not enough activity yet"
    preferred_device: str = "Unknown"
    top_genres: List[LearnedAffinityItem] = []
    top_formats: List[LearnedAffinityItem] = []
    top_eras: List[LearnedAffinityItem] = []
    axis_scores: Dict[str, float] = {}
    top_features: List[LearnedAffinityItem] = []
    estimated_taste_archetype: str = "Emerging Explorer"
    top_search_intent: List[str] = []
    days_active: int = 0
    last_event_at: Optional[datetime] = None

    @field_serializer("last_event_at", check_fields=False)
    def serialize_last_event_at(self, dt: Optional[datetime]) -> Optional[str]:
        return _format_utc_iso(dt)


class UserTimelineEventItem(BaseModel):
    id: int
    event_name: str
    category: str
    screen: Optional[str] = None
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    post_id: Optional[int] = None
    duration_ms: Optional[int] = None
    device_class: Optional[str] = None
    platform: Optional[str] = None
    properties_json: Optional[str] = None
    created_at: datetime

    @field_serializer("created_at", check_fields=False)
    def serialize_created_at(self, dt: Optional[datetime]) -> Optional[str]:
        return _format_utc_iso(dt)


class UserTimelineResponse(BaseModel):
    user_id: int
    total_events_returned: int
    events: List[UserTimelineEventItem] = []


class CohortRetentionItem(BaseModel):
    cohort_week: str
    start_date: str
    new_users: int
    day_1_pct: Optional[float] = None
    day_7_pct: Optional[float] = None
    day_14_pct: Optional[float] = None
    day_30_pct: Optional[float] = None
    day_1_count: Optional[int] = None
    day_7_count: Optional[int] = None
    day_14_count: Optional[int] = None
    day_30_count: Optional[int] = None


class CohortRetentionResponse(BaseModel):
    generated_at: datetime
    weeks_analyzed: int
    cohorts: List[CohortRetentionItem] = []
    avg_day_1_pct: float = 0.0
    avg_day_7_pct: float = 0.0
    avg_day_14_pct: float = 0.0
    avg_day_30_pct: float = 0.0


class PersonalizedRecommendationItem(BaseModel):
    anime: AnimeListItem
    match_percent: int
    reason: str
    primary_axis: str
    signals_used: List[str] = []


class PersonalizedRecommendationsResponse(BaseModel):
    items: List[PersonalizedRecommendationItem] = []
    learning_source: str = "hybrid"
    analyzed_signals: int = 0


class ClearHistoryResponse(BaseModel):
    deleted_events: int
    profile_reset: bool = True


class BehaviorFunnelStep(BaseModel):
    step: str
    count: int
    conversion_percent: float


class DeviceBreakdownItem(BaseModel):
    device_class: str
    events: int
    errors: int = 0
    avg_dwell_seconds: float = 0.0


class FeatureAdoptionItem(BaseModel):
    feature: str
    hits: int
    unique_sessions: int


class SearchCtrItem(BaseModel):
    query: str
    searches: int
    clicks: int
    ctr_percent: float
    avg_clicked_rank: Optional[float] = None


class ActionableInsightItem(BaseModel):
    severity: Literal["high", "medium", "info"] = "info"
    category: str
    title: str
    detail: str
    metric_badge: str = ""


class BehaviorAnalyticsSummary(BaseModel):
    window_days: int = 30
    total_events: int = 0
    dau: int = 0
    wau: int = 0
    active_sessions: int = 0
    avg_session_minutes: float = 0.0
    recommendation_ctr_percent: float = 0.0
    error_events_count: int = 0
    watchlist_funnel: List[BehaviorFunnelStep] = []
    post_editor_funnel: List[BehaviorFunnelStep] = []
    device_breakdown: List[DeviceBreakdownItem] = []
    feature_adoption: List[FeatureAdoptionItem] = []
    search_intelligence: List[SearchCtrItem] = []
    actionable_insights: List[ActionableInsightItem] = []


class CreatorOpportunityItem(BaseModel):
    opportunity_id: str
    opportunity_type: Literal[
        "breakout_rising",
        "search_gap",
        "polarizing_debate",
        "hidden_gem",
    ]
    badge_label: str
    title: str
    hook_angle: str
    opportunity_score: float
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    cover_image: Optional[str] = None
    banner_image: Optional[str] = None
    genres: List[str] = []
    avg_score: Optional[float] = None
    view_velocity_7d: int = 0
    avg_dwell_seconds: float = 0.0
    watchlist_adds_7d: int = 0
    completion_rate_percent: float = 0.0
    search_hits: int = 0
    recommended_formats: List[str] = []


class CreatorOpportunitiesResponse(BaseModel):
    generated_at: datetime
    peak_posting_window: str
    peak_hour_utc: Optional[int] = None
    audience_summary: str
    opportunities: List[CreatorOpportunityItem] = []


class ContentPackRequest(BaseModel):
    opportunity_type: str = "breakout_rising"
    anime_id: Optional[int] = None
    topic_query: Optional[str] = None
    creator_tone: Literal["hype", "analytical", "storytelling", "debate"] = "analytical"


class YouTubePack(BaseModel):
    titles: List[str]
    thumbnail_text: str
    hook_60s: str
    outline_chapters: List[str]
    description: str
    tags: List[str]


class ShortFormScript(BaseModel):
    hook_3s: str
    body_beats: List[str]
    cta_outro: str
    on_screen_captions: List[str]
    hashtags: List[str]


class SocialThreadPack(BaseModel):
    x_thread: List[str]
    instagram_carousel: List[str]
    poll_question: str
    poll_options: List[str]


class ContentPackResponse(BaseModel):
    headline: str
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    cover_image: Optional[str] = None
    banner_image: Optional[str] = None
    best_post_window: str
    stat_callouts: List[str] = []
    youtube: YouTubePack
    short_form: ShortFormScript
    social: SocialThreadPack
    anitrack_post_title: str
    anitrack_post_body: str


class RawBehaviorEventItem(BaseModel):
    id: int
    event_version: str = "1.0"
    user_id: Optional[int] = None
    username: Optional[str] = None
    anonymous_id: Optional[str] = None
    session_id: str
    device_id: Optional[str] = None
    event_name: str
    category: str
    screen: Optional[str] = None
    referrer_route: Optional[str] = None
    entity_type: Optional[str] = None
    entity_id: Optional[str] = None
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    post_id: Optional[int] = None
    duration_ms: Optional[int] = None
    value: Optional[float] = None
    device_class: Optional[str] = None
    platform: Optional[str] = None
    os: Optional[str] = None
    app_version: Optional[str] = None
    properties_json: Optional[str] = None
    client_timestamp: Optional[datetime] = None
    created_at: datetime

    @field_serializer("client_timestamp", "created_at", check_fields=False)
    def serialize_raw_ts(self, dt: Optional[datetime]) -> Optional[str]:
        return _format_utc_iso(dt)


class RawBehaviorEventsResponse(BaseModel):
    total: int
    page: int
    per_page: int
    total_pages: int
    items: List[RawBehaviorEventItem] = []


class DeviceEnvironmentStatsResponse(BaseModel):
    total_events_sample: int
    device_breakdown: Dict[str, int]
    platform_breakdown: Dict[str, int]
    hourly_distribution: Dict[str, int]
    top_screens: List[Dict[str, Any]]


class UserAnalyticsOverview(BaseModel):
    window_days: int = 30
    total_users: int = 0
    dau: int = 0
    wau: int = 0
    mau: int = 0
    new_users_period: int = 0
    returning_users_period: int = 0
    dau_growth_pct: float = 0.0
    wau_growth_pct: float = 0.0
    avg_session_duration_sec: float = 0.0
    median_session_duration_sec: float = 0.0
    session_duration_buckets: Dict[str, int] = {}
    daily_active_trend: List[Dict[str, Any]] = []
    daily_signup_trend: List[Dict[str, Any]] = []
    country_distribution: List[Dict[str, Any]] = []


class AnimeDiscoveryAnalytics(BaseModel):
    window_days: int = 30
    total_anime_views: int = 0
    unique_anime_viewers: int = 0
    most_viewed_anime: List[Dict[str, Any]] = []
    views_by_status: Dict[str, int] = {}
    views_by_season: Dict[str, int] = {}
    top_genres: List[Dict[str, Any]] = []
    top_studios: List[Dict[str, Any]] = []
    top_characters: List[Dict[str, Any]] = []
    top_staff: List[Dict[str, Any]] = []
    recommendation_stats: Dict[str, Any] = {}


class SearchAnalyticsResponse(BaseModel):
    window_days: int = 30
    total_searches: int = 0
    unique_query_count: int = 0
    zero_result_rate_pct: float = 0.0
    abandonment_rate_pct: float = 0.0
    overall_ctr_pct: float = 0.0
    top_searches: List[SearchCtrItem] = []
    zero_result_queries: List[Dict[str, Any]] = []
    filter_usage: Dict[str, int] = {}


class UserBehaviourAnalyticsResponse(BaseModel):
    window_days: int = 30
    top_entry_routes: List[Dict[str, Any]] = []
    top_exit_routes: List[Dict[str, Any]] = []
    top_journey_flows: List[Dict[str, Any]] = []
    interaction_breakdown: Dict[str, int] = {}


class DynamicFunnelStage(BaseModel):
    stage_name: str
    count: int
    conversion_percent: float
    dropoff_percent: float
    avg_time_to_next_sec: Optional[float] = None


class DynamicFunnelResponse(BaseModel):
    funnel_name: str
    window_days: int = 30
    total_starters: int = 0
    total_converters: int = 0
    overall_conversion_pct: float = 0.0
    stages: List[DynamicFunnelStage] = []


class UserInterestIntelligenceResponse(BaseModel):
    window_days: int = 30
    min_cohort_size: int = 5
    top_affinity_genres: List[LearnedAffinityItem] = []
    top_affinity_formats: List[LearnedAffinityItem] = []
    top_affinity_eras: List[LearnedAffinityItem] = []
    taste_archetype_clusters: List[Dict[str, Any]] = []
    active_hours_distribution: Dict[str, int] = {}


class DeviceFleetItem(BaseModel):
    fingerprint: str
    device_model: str = "Unknown Device"
    platform_os: str = "unknown"
    device_class: str = "desktop"
    cpu_cores: Optional[int] = None
    cpu_arch: Optional[str] = None
    total_ram: Optional[str] = None
    viewport_resolution: Optional[str] = None
    device_pixel_ratio: Optional[float] = None
    refresh_rate_hz: Optional[float] = None
    is_guest: bool = True
    user_count: int = 0
    event_count: int = 0
    last_seen_at: datetime
    first_seen_at: datetime


class DeviceTelemetryAnalytics(BaseModel):
    window_days: int = 30
    total_device_records: int = 0
    total_unique_devices: int = 0
    total_guest_devices: int = 0
    total_authenticated_devices: int = 0
    device_categories: Dict[str, int] = {}
    os_breakdown: Dict[str, int] = {}
    browser_or_client_breakdown: Dict[str, int] = {}
    screen_resolutions: Dict[str, int] = {}
    dpr_distribution: Dict[str, int] = {}
    device_error_rates: List[Dict[str, Any]] = []
    device_fleet: List[DeviceFleetItem] = []


class PerformanceAnalyticsResponse(BaseModel):
    window_days: int = 30
    avg_route_transition_ms: float = 0.0
    p95_route_transition_ms: float = 0.0
    web_vitals: Dict[str, Any] = {}
    api_endpoint_latency: List[Dict[str, Any]] = []
    image_performance: Dict[str, Any] = {}


class ErrorGroupItem(BaseModel):
    fingerprint: str
    source: str
    message_sample: str
    severity: Literal["critical", "high", "medium", "low"] = "medium"
    frequency: int
    first_seen: datetime
    last_seen: datetime
    affected_sessions: int
    affected_versions: List[str] = []
    affected_os: List[str] = []
    status: Literal["open", "investigating", "resolved"] = "open"


class ErrorMonitoringResponse(BaseModel):
    window_days: int = 30
    total_errors: int = 0
    unique_error_groups: int = 0
    error_groups: List[ErrorGroupItem] = []


class ContentIntelligenceResponse(BaseModel):
    total_anime: int = 0
    catalog_completeness_pct: float = 100.0
    missing_posters_count: int = 0
    missing_banners_count: int = 0
    missing_descriptions_count: int = 0
    missing_episodes_count: int = 0
    missing_characters_count: int = 0
    missing_relations_count: int = 0
    sync_health: Dict[str, Any] = {}


class SessionExplorerItem(BaseModel):
    session_id: str
    user_label: str
    anonymous_id: Optional[str] = None
    device_class: Optional[str] = None
    os: Optional[str] = None
    platform: Optional[str] = None
    duration_seconds: int = 0
    event_count: int = 0
    error_count: int = 0
    started_at: datetime
    last_active_at: datetime
    route_flow: List[str] = []


class SessionExplorerResponse(BaseModel):
    total_sessions: int
    page: int
    per_page: int
    sessions: List[SessionExplorerItem] = []


class AutomatedInsightItem(BaseModel):
    id: str
    severity: Literal["high", "medium", "info"] = "info"
    category: str
    evidence_level: Literal["HIGH", "MEDIUM", "LOW"] = "MEDIUM"
    title: str
    summary: str
    evidence_metric: str
    recommendation: str


class AutomatedInsightsEngineResponse(BaseModel):
    generated_at: datetime
    comparison_window_days: int = 30
    insights: List[AutomatedInsightItem] = []


class RetentionPurgeResponse(BaseModel):
    retention_days: int
    cutoff_timestamp: datetime
    events_purged: int
    search_queries_purged: int
    executed_at: datetime


