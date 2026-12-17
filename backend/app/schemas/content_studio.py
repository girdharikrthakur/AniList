import json
from datetime import datetime
from typing import Any, Dict, List, Literal, Optional
from pydantic import ConfigDict, Field, field_validator, model_validator

from app.schemas.base import UtcBaseModel as BaseModel


def _safe_json_loads(val: Optional[str], default: Any = None) -> Any:
    """Helper to safely parse JSON strings or return fallback default."""
    if not val:
        return default
    try:
        return json.loads(val)
    except Exception:
        return default


# Enums & Allowed Values
PlatformType = Literal[
    "youtube",
    "shorts",
    "reels",
    "tiktok",
    "carousel",
    "x_thread",
    "facebook",
]

VerificationStatusType = Literal[
    "verified_fact",
    "speculation",
    "theory",
]

ContentStatusType = Literal[
    "idea",
    "draft",
    "in_review",
    "approved",
    "scheduled",
    "published",
    "archived",
]

OpportunityStatusType = Literal[
    "discovered",
    "saved",
    "generating",
    "in_progress",
    "completed",
    "dismissed",
    "archived",
    "active",
]

ScheduleStatusType = Literal[
    "scheduled",
    "published",
    "cancelled",
]


# ==========================================
# Opportunity Rationale & Explainability
# ==========================================

class OpportunitySignalBreakdown(BaseModel):
    internal_interest: float = Field(0.0, description="25% weight: First-party user dwell, views, and watchlist intent")
    momentum: float = Field(0.0, description="20% weight: Week-over-week velocity and acceleration")
    external_signals: float = Field(0.0, description="20% weight: AniList/MAL scores, trending rank, and IMDb score")
    search_interest: float = Field(0.0, description="10% weight: In-app search queries and unmet search demand")
    content_gap: float = Field(0.0, description="15% weight: Ratio of high audience demand to existing studio coverage")
    freshness: float = Field(0.0, description="10% weight: Currently releasing status, air dates, and recency")
    composite_score: float = Field(0.0, description="Weighted composite score out of 100.0")


class OpportunityRationale(BaseModel):
    summary: str = ""
    why_selected: List[str] = Field(default_factory=list)
    key_signals: Dict[str, float] = Field(default_factory=dict)
    recent_changes: List[str] = Field(default_factory=list)
    platform_fit: Dict[str, str] = Field(default_factory=dict)
    audience_appeal: Optional[str] = None
    suggested_angles: List[str] = Field(default_factory=list)


# ==========================================
# Content Opportunity Schemas
# ==========================================

class ContentOpportunityBase(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    anime_id: Optional[int] = None
    character_id: Optional[int] = None
    score: float = Field(0.0, ge=0.0)
    internal_interest: float = Field(0.0, ge=0.0)
    momentum: float = Field(0.0, ge=0.0)
    external_signals: float = Field(0.0, ge=0.0)
    search_interest: float = Field(0.0, ge=0.0)
    content_gap: float = Field(0.0, ge=0.0)
    freshness: float = Field(0.0, ge=0.0)
    rationale_json: Optional[str] = None
    target_platforms_json: Optional[str] = None
    recommended_formats_json: Optional[str] = None
    status: str = Field("discovered", max_length=50)


class ContentOpportunityCreate(ContentOpportunityBase):
    rationale: Optional[Dict[str, Any]] = None
    target_platforms: Optional[List[str]] = None
    recommended_formats: Optional[List[str]] = None


class ContentOpportunityUpdate(BaseModel):
    topic: Optional[str] = None
    anime_id: Optional[int] = None
    character_id: Optional[int] = None
    score: Optional[float] = None
    internal_interest: Optional[float] = None
    momentum: Optional[float] = None
    external_signals: Optional[float] = None
    search_interest: Optional[float] = None
    content_gap: Optional[float] = None
    freshness: Optional[float] = None
    rationale_json: Optional[str] = None
    target_platforms_json: Optional[str] = None
    recommended_formats_json: Optional[str] = None
    status: Optional[str] = None


class OpportunityStatusUpdateRequest(BaseModel):
    status: Optional[OpportunityStatusType] = None
    new_status: Optional[OpportunityStatusType] = None

    def resolve_status(self) -> str:
        s = self.status or self.new_status
        if not s:
            raise ValueError("Status field is required")
        return s


class ContentOpportunityResponse(ContentOpportunityBase):
    id: int
    created_at: datetime
    updated_at: datetime
    anime_title: Optional[str] = None
    character_name: Optional[str] = None
    rationale: Optional[Dict[str, Any]] = None
    target_platforms: List[str] = Field(default_factory=list)
    recommended_formats: List[str] = Field(default_factory=list)

    model_config = ConfigDict(from_attributes=True)

    @model_validator(mode="after")
    def populate_parsed_fields(self) -> "ContentOpportunityResponse":
        if self.rationale is None and self.rationale_json:
            self.rationale = _safe_json_loads(self.rationale_json, {})
        if not self.target_platforms and self.target_platforms_json:
            self.target_platforms = _safe_json_loads(self.target_platforms_json, [])
        if not self.recommended_formats and self.recommended_formats_json:
            self.recommended_formats = _safe_json_loads(self.recommended_formats_json, [])
        return self


class ContentOpportunityListResponse(BaseModel):
    items: List[ContentOpportunityResponse]
    total: int
    limit: int
    offset: int


class ContentOpportunityFilter(BaseModel):
    status: Optional[str] = None
    anime_id: Optional[int] = None
    character_id: Optional[int] = None
    min_score: Optional[float] = None
    search: Optional[str] = None
    platform: Optional[str] = None
    limit: int = Field(20, ge=1, le=100)
    offset: int = Field(0, ge=0)
    order_by: str = Field("score", pattern="^(score|created_at|momentum|freshness|internal_interest)$")
    order_desc: bool = True


class DiscoverOpportunitiesRequest(BaseModel):
    limit: int = Field(20, ge=1, le=100)
    force_refresh: bool = False
    min_score: float = Field(0.0, ge=0.0, le=100.0)


# ==========================================
# Content Research Record Schemas
# ==========================================

class ResearchFindingItem(BaseModel):
    id: Optional[str] = None
    claim: str
    context: Optional[str] = None
    verification_status: VerificationStatusType = "verified_fact"
    source_name: Optional[str] = None
    source_quote: Optional[str] = None
    confidence: Optional[float] = 0.95


class ContentResearchRecordBase(BaseModel):
    opportunity_id: Optional[int] = None
    query: str = Field(..., min_length=1, max_length=500)
    source_name: str = Field(..., min_length=1, max_length=100)
    url: Optional[str] = Field(None, max_length=1000)
    findings_json: Optional[str] = None
    reliability_score: float = Field(0.0, ge=0.0, le=100.0)
    verification_status: VerificationStatusType = "verified_fact"
    publication_date: Optional[datetime] = None

    @field_validator("url")
    @classmethod
    def validate_url(cls, v: Optional[str]) -> Optional[str]:
        if not v:
            return None
        v = v.strip()
        if not v:
            return None
        if not (v.startswith("http://") or v.startswith("https://")):
            raise ValueError("Research URL must start with http:// or https://")
        return v


class ContentResearchRecordCreate(ContentResearchRecordBase):
    findings: Optional[Any] = None


class ContentResearchRecordResponse(ContentResearchRecordBase):
    id: int
    created_at: datetime
    findings: Optional[Any] = None

    model_config = ConfigDict(from_attributes=True)

    @model_validator(mode="after")
    def populate_findings(self) -> "ContentResearchRecordResponse":
        if self.findings is None and self.findings_json:
            self.findings = _safe_json_loads(self.findings_json, None)
        return self


class ContentResearchRecordFilter(BaseModel):
    opportunity_id: Optional[int] = None
    verification_status: Optional[VerificationStatusType] = None
    source_name: Optional[str] = None
    limit: int = Field(50, ge=1, le=200)
    offset: int = Field(0, ge=0)


# ==========================================
# Generated Content Item Schemas
# ==========================================

class GeneratedContentItemBase(BaseModel):
    opportunity_id: Optional[int] = None
    title: str = Field(..., min_length=1, max_length=500)
    platform: PlatformType
    format: str = Field(..., min_length=1, max_length=50)
    topic: str = Field(..., min_length=1, max_length=500)
    anime_id: Optional[int] = None
    character_id: Optional[int] = None
    script_body: Optional[str] = None
    description: Optional[str] = None
    hook: Optional[str] = None
    hashtags_json: Optional[str] = None
    visual_concept: Optional[str] = None
    research_context_json: Optional[str] = None
    claims_requiring_verification_json: Optional[str] = None
    status: ContentStatusType = "idea"
    version: int = Field(1, ge=1)
    parent_id: Optional[int] = None


class GeneratedContentItemCreate(GeneratedContentItemBase):
    hashtags: Optional[List[str]] = None
    research_context: Optional[Any] = None
    claims_requiring_verification: Optional[List[str]] = None


class GeneratedContentItemUpdate(BaseModel):
    title: Optional[str] = None
    platform: Optional[PlatformType] = None
    format: Optional[str] = None
    topic: Optional[str] = None
    script_body: Optional[str] = None
    description: Optional[str] = None
    hook: Optional[str] = None
    hashtags_json: Optional[str] = None
    hashtags: Optional[List[str]] = None
    visual_concept: Optional[str] = None
    research_context_json: Optional[str] = None
    research_context: Optional[Any] = None
    claims_requiring_verification_json: Optional[str] = None
    claims_requiring_verification: Optional[List[str]] = None
    status: Optional[ContentStatusType] = None
    version: Optional[int] = None


class GeneratedContentItemResponse(GeneratedContentItemBase):
    id: int
    created_at: datetime
    updated_at: datetime
    anime_title: Optional[str] = None
    character_name: Optional[str] = None
    hashtags: List[str] = Field(default_factory=list)
    research_context: Optional[Any] = None
    claims_requiring_verification: List[str] = Field(default_factory=list)
    slides_breakdown: Optional[List[Dict[str, Any]]] = None
    generation_mode: Optional[str] = None
    llm_provider: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)

    @model_validator(mode="after")
    def populate_parsed_fields(self) -> "GeneratedContentItemResponse":
        if not self.hashtags and self.hashtags_json:
            self.hashtags = _safe_json_loads(self.hashtags_json, [])
        if self.research_context is None and self.research_context_json:
            self.research_context = _safe_json_loads(self.research_context_json, None)
        if not self.claims_requiring_verification and self.claims_requiring_verification_json:
            self.claims_requiring_verification = _safe_json_loads(self.claims_requiring_verification_json, [])
        return self


class GeneratedContentItemListResponse(BaseModel):
    items: List[GeneratedContentItemResponse]
    total: int
    limit: int
    offset: int


class GeneratedContentFilter(BaseModel):
    platform: Optional[PlatformType] = None
    status: Optional[ContentStatusType] = None
    opportunity_id: Optional[int] = None
    anime_id: Optional[int] = None
    character_id: Optional[int] = None
    search: Optional[str] = None
    limit: int = Field(20, ge=1, le=100)
    offset: int = Field(0, ge=0)
    order_by: str = Field("updated_at", pattern="^(updated_at|created_at|title|version)$")
    order_desc: bool = True


# ==========================================
# Content Schedule Item Schemas
# ==========================================

class ContentScheduleItemBase(BaseModel):
    content_id: int
    scheduled_for: datetime
    platform: str = Field(..., min_length=1, max_length=50)
    status: ScheduleStatusType = "scheduled"
    notes: Optional[str] = None


class ContentScheduleItemCreate(ContentScheduleItemBase):
    pass


class ContentScheduleItemUpdate(BaseModel):
    scheduled_for: Optional[datetime] = None
    platform: Optional[str] = None
    status: Optional[ScheduleStatusType] = None
    notes: Optional[str] = None


class ContentScheduleItemResponse(ContentScheduleItemBase):
    id: int
    created_at: datetime
    content_title: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)


class ContentScheduleFilter(BaseModel):
    content_id: Optional[int] = None
    platform: Optional[str] = None
    status: Optional[ScheduleStatusType] = None
    from_date: Optional[datetime] = None
    to_date: Optional[datetime] = None
    limit: int = Field(50, ge=1, le=200)
    offset: int = Field(0, ge=0)


# ==========================================
# Content Performance Metric Schemas
# ==========================================

class ContentPerformanceMetricBase(BaseModel):
    content_id: int
    platform: str = Field(..., min_length=1, max_length=50)
    views: int = Field(0, ge=0)
    watch_time_sec: float = Field(0.0, ge=0.0)
    avg_view_duration_sec: float = Field(0.0, ge=0.0)
    retention_rate: float = Field(0.0, ge=0.0, le=100.0)
    likes: int = Field(0, ge=0)
    comments: int = Field(0, ge=0)
    shares: int = Field(0, ge=0)
    saves: int = Field(0, ge=0)
    subscribers_gained: int = Field(0)
    impressions: int = Field(0, ge=0)
    ctr: float = Field(0.0, ge=0.0, le=100.0)
    engagement_rate: float = Field(0.0, ge=0.0, le=100.0)
    recorded_at: Optional[datetime] = None


class ContentPerformanceMetricCreate(ContentPerformanceMetricBase):
    pass


class ContentPerformanceMetricResponse(ContentPerformanceMetricBase):
    id: int
    content_title: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)


class ContentPerformanceFilter(BaseModel):
    content_id: Optional[int] = None
    platform: Optional[str] = None
    from_date: Optional[datetime] = None
    to_date: Optional[datetime] = None
    limit: int = Field(50, ge=1, le=200)
    offset: int = Field(0, ge=0)


# ==========================================
# Content Studio Settings & Scoring Weights
# ==========================================

class ContentStudioWeightsSchema(BaseModel):
    internal_interest: float = Field(25.0, ge=0.0, le=100.0)
    momentum: float = Field(20.0, ge=0.0, le=100.0)
    external_signals: float = Field(20.0, ge=0.0, le=100.0)
    content_gap: float = Field(15.0, ge=0.0, le=100.0)
    search_interest: float = Field(10.0, ge=0.0, le=100.0)
    freshness: float = Field(10.0, ge=0.0, le=100.0)

    @model_validator(mode="after")
    def validate_sum(self) -> "ContentStudioWeightsSchema":
        total = round(
            self.internal_interest
            + self.momentum
            + self.external_signals
            + self.content_gap
            + self.search_interest
            + self.freshness,
            2,
        )
        if abs(total - 100.0) > 0.01:
            raise ValueError(f"Scoring weights must sum to 100% (got {total}%)")
        return self


class ContentStudioSettingsResponse(BaseModel):
    weights: ContentStudioWeightsSchema = Field(default_factory=ContentStudioWeightsSchema)
    llm_provider: str = Field("ollama", pattern="^(ollama|gemini|openai|openai_compatible|anthropic)$")
    llm_endpoint: Optional[str] = "http://localhost:11434"
    llm_model: str = ""
    ollama_endpoint: str = "http://localhost:11434"
    llm_temperature: float = Field(0.7, ge=0.0, le=2.0)
    llm_max_tokens: int = Field(4096, ge=128, le=32768)
    has_api_key: bool = False
    api_key_masked: Optional[str] = None
    default_tone: str = "analytical"
    default_audience: str = "lore"
    auto_fact_check: bool = True
    min_opportunity_score: float = Field(75.0, ge=0.0, le=100.0)


class ContentStudioSettingsUpdate(BaseModel):
    weights: Optional[ContentStudioWeightsSchema] = None
    llm_provider: Optional[str] = Field(None, pattern="^(ollama|gemini|openai|openai_compatible|anthropic)$")
    llm_endpoint: Optional[str] = Field(None, max_length=500)
    llm_model: Optional[str] = Field(None, max_length=200)
    llm_api_key: Optional[str] = Field(None, max_length=500)
    clear_api_key: bool = False
    ollama_endpoint: Optional[str] = Field(None, max_length=500)
    llm_temperature: Optional[float] = Field(None, ge=0.0, le=2.0)
    llm_max_tokens: Optional[int] = Field(None, ge=128, le=32768)
    default_tone: Optional[str] = Field(None, max_length=100)
    default_audience: Optional[str] = Field(None, max_length=100)
    auto_fact_check: Optional[bool] = None
    min_opportunity_score: Optional[float] = Field(None, ge=0.0, le=100.0)


class ContentStudioTestLlmRequest(BaseModel):
    provider: str = Field(..., pattern="^(ollama|gemini|openai|openai_compatible|anthropic)$")
    endpoint: Optional[str] = Field(None, max_length=500)
    model: Optional[str] = Field(None, max_length=200)
    api_key: Optional[str] = Field(None, max_length=500)
    temperature: float = Field(0.7, ge=0.0, le=2.0)
    max_tokens: int = Field(4096, ge=128, le=32768)


class ContentStudioTestLlmResponse(BaseModel):
    success: bool
    provider: str
    endpoint: Optional[str] = None
    model: Optional[str] = None
    latency_ms: int = 0
    models_available: List[str] = Field(default_factory=list)
    message: str
    error_detail: Optional[str] = None
