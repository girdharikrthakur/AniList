from datetime import datetime
from typing import Dict, List, Literal, Optional
from pydantic import Field, field_validator, model_validator

from app.schemas.base import UtcBaseModel as BaseModel

from app.schemas.admin import _validate_safe_url


GoblinListCategory = Literal[
    "weekly_pick",
    "hidden_gem",
    "binge_trap",
    "chaos_pick",
    "zero_filler",
]

GoblinTabIconKey = Literal[
    "crest",
    "flame",
    "compass",
    "bolt",
    "bookmark",
    "layers",
    "goblin",
    "hobgoblin",
    "goblin_king",
    "bugbear",
    "goblin_shaman",
    "goblin_tinker",
    "goblin_scout",
    "goblin_berserker",
    "scimitar",
    "twin_daggers",
    "spiked_club",
    "cleaver",
    "totem_staff",
    "goblin_bomb",
    "shortbow",
    "crossbow",
    "war_horn",
    "buckler",
    "spear",
    "iron_crown",
    "potion_flask",
    "treasure_chest",
    "loot_pouch",
    "dungeon_torch",
    "skeleton_key",
    "goblin_banner",
    "campfire",
    "conspiracy_web",
]
GoblinSectionLayoutStyle = Literal["grid", "rail", "ranked"]

GoblinConspiracyDifficulty = Literal["recruit", "agent", "mastermind"]
GoblinStoryClearance = Literal["LEAKED", "CLASSIFIED", "TOP SECRET"]
GoblinVoteType = Literal["credible", "tinfoil"]


class GoblinPuzzleNode(BaseModel):
    id: str = Field(..., min_length=1, max_length=40)
    column: int = Field(..., ge=0, le=2)
    label: str = Field(..., min_length=1, max_length=80)
    sublabel: str = Field("", max_length=120)
    tag: str = Field("", max_length=40)


class GoblinPuzzleLink(BaseModel):
    from_id: str = Field(..., min_length=1, max_length=40)
    to_id: str = Field(..., min_length=1, max_length=40)

    @model_validator(mode="after")
    def _reject_self_loop(self):
        if self.from_id == self.to_id:
            raise ValueError("Puzzle link endpoints must differ")
        return self


class GoblinListEntryCreate(BaseModel):
    section_id: Optional[int] = Field(None, ge=1)
    anime_id: int = Field(..., ge=1)
    week_label: str = Field(..., min_length=2, max_length=48)
    category: GoblinListCategory = "weekly_pick"
    is_hero: bool = False
    priority: int = Field(10, ge=1, le=100)
    goblin_verdict: str = Field(..., min_length=4, max_length=400)
    chaos_score: int = Field(85, ge=1, le=100)
    binge_minutes_estimate: Optional[int] = Field(None, ge=5, le=50000)
    custom_badge: Optional[str] = Field(None, max_length=40)
    is_active: bool = True


class GoblinListEntryUpdate(BaseModel):
    section_id: Optional[int] = Field(None, ge=1)
    week_label: Optional[str] = Field(None, min_length=2, max_length=48)
    category: Optional[GoblinListCategory] = None
    is_hero: Optional[bool] = None
    priority: Optional[int] = Field(None, ge=1, le=100)
    goblin_verdict: Optional[str] = Field(None, min_length=4, max_length=400)
    chaos_score: Optional[int] = Field(None, ge=1, le=100)
    binge_minutes_estimate: Optional[int] = Field(None, ge=5, le=50000)
    custom_badge: Optional[str] = Field(None, max_length=40)
    is_active: Optional[bool] = None


class GoblinListEntryItem(BaseModel):
    id: int
    section_id: Optional[int] = None
    anime_id: int
    anime_title: str
    anime_title_english: Optional[str] = None
    anime_cover: Optional[str] = None
    anime_banner: Optional[str] = None
    anime_format: Optional[str] = None
    anime_episodes: Optional[int] = None
    anime_score: Optional[float] = None
    anime_genres: List[str] = Field(default_factory=list)
    week_label: str
    category: str
    is_hero: bool
    priority: int
    goblin_verdict: str
    chaos_score: int
    binge_minutes_estimate: Optional[int] = None
    custom_badge: Optional[str] = None
    is_active: bool
    updated_at: datetime


class GoblinConspiracyCaseCreate(BaseModel):
    slug: str = Field(..., min_length=2, max_length=80, pattern="^[a-z0-9-]+$")
    case_number: str = Field(..., min_length=2, max_length=24)
    title: str = Field(..., min_length=3, max_length=160)
    codename: str = Field(..., min_length=2, max_length=80)
    category: str = Field("budget_heist", min_length=2, max_length=40)
    briefing: str = Field(..., min_length=8, max_length=1200)
    confession_epilogue: str = Field(..., min_length=8, max_length=1200)
    difficulty: GoblinConspiracyDifficulty = "recruit"
    time_limit_seconds: int = Field(90, ge=0, le=600)
    nodes: List[GoblinPuzzleNode] = Field(..., min_length=4, max_length=18)
    links: List[GoblinPuzzleLink] = Field(..., min_length=2, max_length=24)
    distractor_hints: List[str] = Field(default_factory=list, max_length=12)
    is_daily: bool = False
    priority: int = Field(10, ge=1, le=100)
    is_active: bool = True

    @model_validator(mode="after")
    def _validate_graph(self):
        node_ids = {n.id for n in self.nodes}
        if len(node_ids) != len(self.nodes):
            raise ValueError("Puzzle node IDs must be unique")
        for link in self.links:
            if link.from_id not in node_ids or link.to_id not in node_ids:
                raise ValueError(
                    f"Puzzle link references missing node: {link.from_id} -> {link.to_id}"
                )
        return self


class GoblinConspiracyCaseUpdate(BaseModel):
    case_number: Optional[str] = Field(None, min_length=2, max_length=24)
    title: Optional[str] = Field(None, min_length=3, max_length=160)
    codename: Optional[str] = Field(None, min_length=2, max_length=80)
    category: Optional[str] = Field(None, min_length=2, max_length=40)
    briefing: Optional[str] = Field(None, min_length=8, max_length=1200)
    confession_epilogue: Optional[str] = Field(None, min_length=8, max_length=1200)
    difficulty: Optional[GoblinConspiracyDifficulty] = None
    time_limit_seconds: Optional[int] = Field(None, ge=0, le=600)
    nodes: Optional[List[GoblinPuzzleNode]] = Field(None, min_length=4, max_length=18)
    links: Optional[List[GoblinPuzzleLink]] = Field(None, min_length=2, max_length=24)
    distractor_hints: Optional[List[str]] = Field(None, max_length=12)
    is_daily: Optional[bool] = None
    priority: Optional[int] = Field(None, ge=1, le=100)
    is_active: Optional[bool] = None

    @model_validator(mode="after")
    def _validate_partial_graph(self):
        if (self.nodes is None) ^ (self.links is None):
            raise ValueError("Update both nodes and links together when modifying puzzle topology")
        if self.nodes is not None and self.links is not None:
            node_ids = {n.id for n in self.nodes}
            if len(node_ids) != len(self.nodes):
                raise ValueError("Puzzle node IDs must be unique")
            for link in self.links:
                if link.from_id not in node_ids or link.to_id not in node_ids:
                    raise ValueError("Puzzle link references missing node")
        return self


class GoblinConspiracyCaseItem(BaseModel):
    id: int
    slug: str
    case_number: str
    title: str
    codename: str
    category: str
    briefing: str
    confession_epilogue: str
    difficulty: str
    time_limit_seconds: int
    nodes: List[GoblinPuzzleNode]
    links: List[GoblinPuzzleLink]
    distractor_hints: List[str] = Field(default_factory=list)
    is_daily: bool
    priority: int
    is_active: bool
    viewer_best_score: Optional[int] = None
    viewer_best_time_seconds: Optional[int] = None
    viewer_max_combo: Optional[int] = None
    viewer_solves_count: int = 0
    updated_at: datetime


class GoblinConspiracyStoryCreate(BaseModel):
    issue_number: str = Field(..., min_length=2, max_length=24)
    title: str = Field(..., min_length=3, max_length=180)
    department: str = Field(..., min_length=3, max_length=80)
    clearance_level: GoblinStoryClearance = "CLASSIFIED"
    summary: str = Field(..., min_length=8, max_length=320)
    body: str = Field(..., min_length=12, max_length=4000)
    redacted_secret: Optional[str] = Field(None, max_length=320)
    priority: int = Field(10, ge=1, le=100)
    is_active: bool = True


class GoblinConspiracyStoryUpdate(BaseModel):
    issue_number: Optional[str] = Field(None, min_length=2, max_length=24)
    title: Optional[str] = Field(None, min_length=3, max_length=180)
    department: Optional[str] = Field(None, min_length=3, max_length=80)
    clearance_level: Optional[GoblinStoryClearance] = None
    summary: Optional[str] = Field(None, min_length=8, max_length=320)
    body: Optional[str] = Field(None, min_length=12, max_length=4000)
    redacted_secret: Optional[str] = Field(None, max_length=320)
    priority: Optional[int] = Field(None, ge=1, le=100)
    is_active: Optional[bool] = None


class GoblinConspiracyStoryItem(BaseModel):
    id: int
    issue_number: str
    title: str
    department: str
    clearance_level: str
    summary: str
    body: str
    redacted_secret: Optional[str] = None
    credible_votes: int
    tinfoil_votes: int
    viewer_vote: Optional[str] = None
    priority: int
    is_active: bool
    updated_at: datetime


class GoblinConspiracyScoreSubmit(BaseModel):
    score: int = Field(..., ge=0, le=100000)
    elapsed_seconds: int = Field(..., ge=0, le=3600)
    max_combo: int = Field(1, ge=0, le=100)


class GoblinConspiracyScoreResult(BaseModel):
    case_id: int
    best_score: int
    best_time_seconds: int
    max_combo: int
    solves_count: int
    is_new_best: bool


class GoblinStoryVoteRequest(BaseModel):
    vote_type: GoblinVoteType


class GoblinStoryVoteResult(BaseModel):
    story_id: int
    credible_votes: int
    tinfoil_votes: int
    viewer_vote: Optional[str] = None


class GoblinPersonalStats(BaseModel):
    cases_solved: int = 0
    total_best_score: int = 0
    highest_combo: int = 0
    daily_solved: bool = False


class GoblinListTabCreate(BaseModel):
    slug: str = Field(..., min_length=2, max_length=60, pattern="^[a-z0-9-]+$")
    title: str = Field(..., min_length=2, max_length=80)
    icon_key: GoblinTabIconKey = "crest"
    sort_order: int = Field(1, ge=1, le=100)
    is_active: bool = True
    hero_enabled: bool = True
    hero_badge: Optional[str] = Field(None, max_length=48)
    hero_title: Optional[str] = Field(None, max_length=160)
    hero_subtitle: Optional[str] = Field(None, max_length=400)
    hero_anime_id: Optional[int] = Field(None, ge=1)
    hero_banner_url: Optional[str] = Field(None, max_length=500)
    hero_cta_label: Optional[str] = Field(None, max_length=40)

    @field_validator("hero_banner_url")
    @classmethod
    def _check_banner_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


class GoblinListTabUpdate(BaseModel):
    title: Optional[str] = Field(None, min_length=2, max_length=80)
    icon_key: Optional[GoblinTabIconKey] = None
    sort_order: Optional[int] = Field(None, ge=1, le=100)
    is_active: Optional[bool] = None
    hero_enabled: Optional[bool] = None
    hero_badge: Optional[str] = Field(None, max_length=48)
    hero_title: Optional[str] = Field(None, max_length=160)
    hero_subtitle: Optional[str] = Field(None, max_length=400)
    hero_anime_id: Optional[int] = Field(None, ge=1)
    hero_banner_url: Optional[str] = Field(None, max_length=500)
    hero_cta_label: Optional[str] = Field(None, max_length=40)

    @field_validator("hero_banner_url")
    @classmethod
    def _check_banner_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_url(v, allow_media=True)


class GoblinListSectionCreate(BaseModel):
    tab_id: int = Field(..., ge=1)
    title: str = Field(..., min_length=2, max_length=100)
    subtitle: Optional[str] = Field(None, max_length=240)
    layout_style: GoblinSectionLayoutStyle = "grid"
    sort_order: int = Field(1, ge=1, le=100)
    is_active: bool = True


class GoblinListSectionUpdate(BaseModel):
    tab_id: Optional[int] = Field(None, ge=1)
    title: Optional[str] = Field(None, min_length=2, max_length=100)
    subtitle: Optional[str] = Field(None, max_length=240)
    layout_style: Optional[GoblinSectionLayoutStyle] = None
    sort_order: Optional[int] = Field(None, ge=1, le=100)
    is_active: Optional[bool] = None


class GoblinListSectionItem(BaseModel):
    id: int
    tab_id: int
    title: str
    subtitle: Optional[str] = None
    layout_style: str
    sort_order: int
    is_active: bool
    items: List[GoblinListEntryItem] = Field(default_factory=list)
    updated_at: datetime


class GoblinListTabItem(BaseModel):
    id: int
    slug: str
    title: str
    icon_key: str
    sort_order: int
    is_active: bool
    hero_enabled: bool
    hero_badge: Optional[str] = None
    hero_title: Optional[str] = None
    hero_subtitle: Optional[str] = None
    hero_anime_id: Optional[int] = None
    hero_anime_title: Optional[str] = None
    hero_anime_cover: Optional[str] = None
    hero_anime_banner: Optional[str] = None
    hero_anime_score: Optional[float] = None
    hero_anime_episodes: Optional[int] = None
    hero_banner_url: Optional[str] = None
    hero_cta_label: Optional[str] = None
    sections: List[GoblinListSectionItem] = Field(default_factory=list)
    updated_at: datetime


class GoblinReorderRequest(BaseModel):
    ids: List[int] = Field(..., min_length=1, max_length=200)


class GoblinListPublicResponse(BaseModel):
    sections_enabled: Dict[str, bool]
    selected_week: Optional[str] = None
    weeks: List[str] = Field(default_factory=list)
    active_tab_slug: Optional[str] = None
    tabs: List[GoblinListTabItem] = Field(default_factory=list)
    hero_pick: Optional[GoblinListEntryItem] = None
    items: List[GoblinListEntryItem] = Field(default_factory=list)


class GoblinConspiracyPublicResponse(BaseModel):
    sections_enabled: Dict[str, bool]
    daily_case: Optional[GoblinConspiracyCaseItem] = None
    cases: List[GoblinConspiracyCaseItem] = Field(default_factory=list)
    stories: List[GoblinConspiracyStoryItem] = Field(default_factory=list)
    personal_stats: GoblinPersonalStats = Field(default_factory=GoblinPersonalStats)


class GoblinAutoCurateRequest(BaseModel):
    section_id: Optional[int] = Field(None, ge=1)
    week_label: Optional[str] = Field(None, min_length=2, max_length=48)
    limit: int = Field(6, ge=1, le=15)


class GoblinAdminOverviewResponse(BaseModel):
    flags: Dict[str, bool]
    tabs: List[GoblinListTabItem] = Field(default_factory=list)
    list_entries: List[GoblinListEntryItem] = Field(default_factory=list)
    cases: List[GoblinConspiracyCaseItem] = Field(default_factory=list)
    stories: List[GoblinConspiracyStoryItem] = Field(default_factory=list)
