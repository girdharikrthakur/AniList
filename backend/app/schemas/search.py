from typing import List, Optional
from pydantic import BaseModel, ConfigDict, field_validator
from app.schemas.anime import AnimeListItem, normalize_media_url


class QuickIndexItem(BaseModel):
    id: int
    anilist_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    title_native: Optional[str] = None
    cover_image_medium: Optional[str] = None
    cover_image_large: Optional[str] = None
    format: Optional[str] = None
    status: Optional[str] = None
    episodes: Optional[int] = None
    available_episodes: Optional[int] = None
    season: Optional[str] = None
    season_year: Optional[int] = None
    aired_string: Optional[str] = None
    release_tag: Optional[str] = None
    avg_score: Optional[float] = None
    popularity: Optional[int] = None
    genres: List[str] = []
    available_languages: List[str] = []
    is_adult: bool = False

    model_config = ConfigDict(from_attributes=True)

    @field_validator("cover_image_medium", "cover_image_large", mode="before")
    @classmethod
    def normalize_quick_index_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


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

    @field_validator("cover_image_medium", mode="before")
    @classmethod
    def normalize_suggestion_image(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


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
    filter_18_plus: bool = True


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

