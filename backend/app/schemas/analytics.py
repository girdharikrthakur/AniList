from datetime import datetime
from typing import Any, Dict, List, Literal, Optional
from pydantic import BaseModel, Field, field_validator
from app.schemas.anime import AnimeListItem


ALLOWED_CATEGORIES = {
    "navigation",
    "discovery",
    "search",
    "engagement",
    "community",
    "recommendation",
    "error",
    "creator",
}


class BehaviorEventInput(BaseModel):
    event_name: str = Field(..., min_length=1, max_length=64)
    category: str = Field("engagement", min_length=1, max_length=32)
    screen: Optional[str] = Field(None, max_length=120)
    anime_id: Optional[int] = Field(None, ge=1)
    post_id: Optional[int] = Field(None, ge=1)
    duration_ms: Optional[int] = Field(None, ge=0, le=3_600_000)
    value: Optional[float] = None
    device_class: Optional[str] = Field(None, max_length=24)
    platform: Optional[str] = Field(None, max_length=24)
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
    last_event_at: Optional[datetime] = None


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
    user_id: Optional[int] = None
    username: Optional[str] = None
    session_id: str
    device_id: Optional[str] = None
    event_name: str
    category: str
    screen: Optional[str] = None
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    post_id: Optional[int] = None
    duration_ms: Optional[int] = None
    value: Optional[float] = None
    device_class: Optional[str] = None
    platform: Optional[str] = None
    properties_json: Optional[str] = None
    client_timestamp: Optional[datetime] = None
    created_at: datetime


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

