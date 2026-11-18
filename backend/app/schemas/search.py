from typing import List, Optional
from pydantic import BaseModel, ConfigDict
from app.schemas.anime import AnimeListItem


class QuickIndexItem(BaseModel):
    id: int
    anilist_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_medium: Optional[str] = None
    cover_image_large: Optional[str] = None
    format: Optional[str] = None
    season_year: Optional[int] = None
    avg_score: Optional[float] = None
    genres: List[str] = []

    model_config = ConfigDict(from_attributes=True)


class QuickIndexResponse(BaseModel):
    items: List[QuickIndexItem]
    total: int
    version: int = 1


class SearchSuggestion(BaseModel):
    id: int
    anilist_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_medium: Optional[str] = None
    format: Optional[str] = None
    season_year: Optional[int] = None

    model_config = ConfigDict(from_attributes=True)


class SearchResponse(BaseModel):
    query: str
    items: List[AnimeListItem]
    total: int
    page: int
    per_page: int
    total_pages: int
    has_next: bool = False


class SearchDiscoveryResponse(BaseModel):
    trending_terms: List[str]
    genres: List[str]
    popular_tags: List[str]


class VibeSearchRequest(BaseModel):
    vibe: str
    mood_tags: Optional[List[str]] = None
    intensity: Optional[float] = 0.5
    limit: int = 15


class VibeAnimeResult(BaseModel):
    anime: AnimeListItem
    match_score: int
    vibe_descriptor: str
    reasons: List[str] = []


class VibeSearchResponse(BaseModel):
    interpreted_vibe: str
    dominant_genres: List[str] = []
    matched_tags: List[str] = []
    results: List[VibeAnimeResult]

