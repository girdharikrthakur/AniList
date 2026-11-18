from datetime import datetime
from typing import Dict, List, Optional
from pydantic import BaseModel, ConfigDict, Field
from app.schemas.anime import AnimeListItem


class WatchlistCreate(BaseModel):
    anime_id: int
    status: str = Field("PLAN_TO_WATCH", pattern="^(WATCHING|COMPLETED|PLAN_TO_WATCH|DROPPED|PAUSED|REWATCHING)$")
    progress: int = Field(0, ge=0)
    score: Optional[float] = Field(None, ge=0.0, le=10.0)
    notes: Optional[str] = None
    is_private: bool = False


class WatchlistUpdate(BaseModel):
    status: Optional[str] = Field(None, pattern="^(WATCHING|COMPLETED|PLAN_TO_WATCH|DROPPED|PAUSED|REWATCHING)$")
    progress: Optional[int] = Field(None, ge=0)
    total_rewatches: Optional[int] = Field(None, ge=0)
    score: Optional[float] = Field(None, ge=0.0, le=10.0)
    notes: Optional[str] = None
    is_private: Optional[bool] = None


class WatchlistResponse(BaseModel):
    id: int
    user_id: int
    anime_id: int
    status: str
    progress: int
    total_rewatches: int
    score: Optional[float] = None
    notes: Optional[str] = None
    is_private: bool
    started_at: Optional[datetime] = None
    completed_at: Optional[datetime] = None
    updated_at: datetime
    anime: AnimeListItem

    model_config = ConfigDict(from_attributes=True)


class WatchlistListResponse(BaseModel):
    items: List[WatchlistResponse]
    total: int
    by_status: Dict[str, int]
    mean_score: Optional[float] = None
    episodes_watched: int


class WatchlistStatsResponse(BaseModel):
    total_anime: int
    total_episodes: int
    days_watched: float = 0.0
    hours_watched: float = 0.0
    mean_score: Optional[float] = None
    by_status: Dict[str, int]
    by_genre: Dict[str, int]
    by_format: Dict[str, int]


class WatchlistImportItem(BaseModel):
    anime_id: Optional[int] = Field(None, ge=1)
    title: Optional[str] = Field(None, max_length=500)
    anilist_id: Optional[int] = Field(None, ge=1)
    mal_id: Optional[int] = Field(None, ge=1)
    status: str = Field(
        "COMPLETED",
        pattern="^(WATCHING|COMPLETED|PLAN_TO_WATCH|DROPPED|PAUSED|REWATCHING)$",
    )
    progress: int = Field(0, ge=0)
    score: Optional[float] = Field(None, ge=0.0, le=10.0)
    notes: Optional[str] = Field(None, max_length=2000)


class WatchlistImportRequest(BaseModel):
    source: Optional[str] = Field(None, max_length=100)
    items: List[WatchlistImportItem] = Field(..., min_length=1, max_length=500)


class WatchlistImportResult(BaseModel):
    imported_count: int
    failed_count: int
    errors: List[str] = []
