from datetime import date, datetime
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, ConfigDict, Field, field_validator
from app.config import settings


def normalize_media_url(url: Optional[str]) -> Optional[str]:
    """Ensure relative /media/ paths are expanded with the configured CDN or local backend URL."""
    if not url:
        return url
    cleaned = url.strip()
    if cleaned.startswith("/media/") or cleaned.startswith("media/"):
        if not cleaned.startswith("/"):
            cleaned = f"/{cleaned}"
        base = (settings.MEDIA_CDN_BASE_URL or "http://localhost:8000").rstrip("/")
        return f"{base}{cleaned}"
    return cleaned


class VoiceActorResponse(BaseModel):
    id: int
    name_full: str
    image_url: Optional[str] = None
    language: str
    nationality: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("image_url", mode="before")
    @classmethod
    def normalize_va_image(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class CharacterResponse(BaseModel):
    id: int
    anilist_char_id: Optional[int] = None
    name_full: str
    name_native: Optional[str] = None
    image_url: Optional[str] = None
    role: str
    favorites: Optional[int] = 0
    voice_actors: List[VoiceActorResponse] = []

    model_config = ConfigDict(from_attributes=True)

    @field_validator("image_url", mode="before")
    @classmethod
    def normalize_char_image(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class EpisodeResponse(BaseModel):
    id: int
    number: int
    title: Optional[str] = None
    air_date: Optional[date] = None
    is_filler: bool = False
    is_recap: bool = False
    synopsis: Optional[str] = None
    thumbnail_url: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("thumbnail_url", mode="before")
    @classmethod
    def normalize_episode_thumbnail(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class StreamingLinkResponse(BaseModel):
    id: int
    site: str
    url: str
    icon_url: Optional[str] = None
    color: Optional[str] = None
    type: str = "streaming"

    model_config = ConfigDict(from_attributes=True)


class StudioResponse(BaseModel):
    id: int
    name: str
    is_animation_studio: bool = True

    model_config = ConfigDict(from_attributes=True)


class AnimeStudioItem(BaseModel):
    studio: StudioResponse
    is_main: bool = False

    model_config = ConfigDict(from_attributes=True)


class AnimeImageCreate(BaseModel):
    image_url: str = Field(..., min_length=1, max_length=1024)
    image_type: str = Field(default="screenshot", max_length=50)
    caption: Optional[str] = Field(default=None, max_length=255)
    source: str = Field(default="admin", max_length=50)
    is_custom: bool = True


class AnimeImageResponse(BaseModel):
    id: int
    anime_id: int
    image_url: str
    image_type: str
    source: str
    caption: Optional[str] = None
    is_custom: bool = False
    created_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("image_url", mode="before")
    @classmethod
    def normalize_gallery_image(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class AnimeListItem(BaseModel):
    id: int
    anilist_id: Optional[int] = None
    mal_id: Optional[int] = None
    title_romaji: str
    title_english: Optional[str] = None
    title_native: Optional[str] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    banner_image: Optional[str] = None
    status: Optional[str] = None
    format: Optional[str] = None
    episodes: Optional[int] = None
    duration: Optional[int] = None
    season: Optional[str] = None
    season_year: Optional[int] = None
    avg_score: Optional[float] = None
    popularity: Optional[int] = None
    short_description: Optional[str] = None
    genres: List[str] = []
    release_tag: Optional[str] = None
    release_status: Optional[str] = None
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    aired_string: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("cover_image_large", "cover_image_medium", "banner_image", mode="before")
    @classmethod
    def normalize_list_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class AnimeRelationItem(BaseModel):
    relation: str
    title: str
    anilist_id: Optional[int] = None
    mal_id: Optional[int] = None
    type: Optional[str] = None
    status: Optional[str] = None
    season_year: Optional[int] = None
    episodes: Optional[int] = None
    avg_score: Optional[float] = None
    cover_image: Optional[str] = None
    url: Optional[str] = None
    story_order_weight: Optional[int] = None
    is_canon: Optional[bool] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("cover_image", mode="before")
    @classmethod
    def normalize_relation_image(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class NextAiringEpisodeItem(BaseModel):
    episode: int
    airing_at: int
    time_until_airing: int


class ThemeSongsItem(BaseModel):
    openings: List[str] = []
    endings: List[str] = []


class GenreCountItem(BaseModel):
    genre: str
    count: int


class TagCountItem(BaseModel):
    tag: str
    count: int


class TopByYearGroup(BaseModel):
    year_or_era: str
    podium: List[AnimeListItem]


class AnimeDetailResponse(AnimeListItem):
    description: Optional[str] = None
    trending: Optional[int] = None
    source: str = "anilist"
    is_custom: bool = False
    fetched_at: Optional[datetime] = None
    trailer_url: Optional[str] = None
    imdb_id: Optional[str] = None
    imdb_rating: Optional[float] = None
    imdb_votes: Optional[str] = None
    age_rating: Optional[str] = None
    age_rating_guide: Optional[str] = None
    tags: List[str] = []
    characters: List[CharacterResponse] = []
    episodes_list: List[EpisodeResponse] = []
    streaming_links: List[StreamingLinkResponse] = []
    studios: List[AnimeStudioItem] = []
    screenshots: List[str] = []
    gallery_images: List[AnimeImageResponse] = []
    available_languages: List[str] = []
    relations: List[AnimeRelationItem] = []
    next_airing_episode: Optional[NextAiringEpisodeItem] = None
    themes: Optional[ThemeSongsItem] = None
    manga_source_type: Optional[str] = None
    manga_start_chapter: Optional[str] = None
    manga_start_volume: Optional[str] = None
    manga_adaptation_notes: Optional[str] = None
    manga_read_url: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)

    @field_validator("screenshots", mode="before")
    @classmethod
    def normalize_screenshots_list(cls, v: Any) -> Any:
        if isinstance(v, list):
            return [normalize_media_url(s) if isinstance(s, str) else s for s in v]
        return v


class EpisodeNoteUpsert(BaseModel):
    note_text: Optional[str] = Field(default="", max_length=2000)
    rating: Optional[float] = Field(None, ge=1.0, le=10.0)
    is_spoiler: bool = False


class EpisodeRatingUpsert(BaseModel):
    rating: float = Field(..., ge=1.0, le=10.0)


class EpisodeNoteResponse(BaseModel):
    id: int
    user_id: int
    anime_id: int
    episode_number: int
    note_text: str
    rating: Optional[float] = None
    is_spoiler: bool = False
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AnimeJourneyReceipt(BaseModel):
    anime_id: int
    anime_title: str
    cover_image: Optional[str] = None
    user_handle: str
    episodes_watched: int
    total_episodes: Optional[int] = None
    total_hours_spent: float
    average_note_rating: Optional[float] = None
    notes_count: int
    favorite_episode_note: Optional[EpisodeNoteResponse] = None
    completed_date: Optional[str] = None
    receipt_code: str

    @field_validator("cover_image", mode="before")
    @classmethod
    def normalize_receipt_cover(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class HeroSlideItem(BaseModel):
    id: int
    title: str
    title_secondary: Optional[str] = None
    short_description: Optional[str] = None
    banner_image: Optional[str] = None
    cover_image: Optional[str] = None
    avg_score: Optional[float] = None
    category: str
    badge_label: str
    format: Optional[str] = None
    episodes: Optional[int] = None
    genres: List[str] = []

    model_config = ConfigDict(from_attributes=True)

    @field_validator("banner_image", "cover_image", mode="before")
    @classmethod
    def normalize_hero_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class AnimePagination(BaseModel):
    items: List[AnimeListItem]
    total: int
    page: int
    per_page: int
    total_pages: int
    has_next: bool = False


class AiringScheduleItem(BaseModel):
    id: int
    anime_id: int
    anilist_id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    banner_image: Optional[str] = None
    episode: int
    airing_at: int
    time_until_airing: int
    format: Optional[str] = None
    avg_score: Optional[float] = None
    genres: List[str] = []

    @field_validator("cover_image_large", "cover_image_medium", "banner_image", mode="before")
    @classmethod
    def normalize_airing_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class DiscoverBundleResponse(BaseModel):
    """Aggregated cold-start payload replacing 9 parallel Discover screen requests."""

    model_config = ConfigDict(extra="allow")

    featured: List[HeroSlideItem] = []
    trending: List[AnimeListItem] = []
    seasonal: List[AnimeListItem] = []
    action: List[AnimeListItem] = []
    romance: List[AnimeListItem] = []
    slice_of_life: List[AnimeListItem] = []
    psychological: List[AnimeListItem] = []
    sci_fi: List[AnimeListItem] = []
    top_rated: List[AnimeListItem] = []
    rails_config: List[Dict[str, Any]] = []
    dynamic_rails: Dict[str, List[AnimeListItem]] = {}


class AnimeComparisonItem(BaseModel):
    id: int
    title: str
    title_english: Optional[str] = None
    cover_image: Optional[str] = None
    banner_image: Optional[str] = None
    score: Optional[float] = None
    popularity: Optional[int] = None
    episodes: Optional[int] = None
    duration: Optional[int] = None
    total_hours: float
    status: Optional[str] = None
    format: Optional[str] = None
    season_year: Optional[int] = None
    studios: List[str] = []
    genres: List[str] = []

    @field_validator("cover_image", "banner_image", mode="before")
    @classmethod
    def normalize_comparison_images(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class AnimeComparisonResponse(BaseModel):
    anime1: AnimeComparisonItem
    anime2: AnimeComparisonItem
    score_winner_id: Optional[int] = None
    popularity_winner_id: Optional[int] = None
    episodes_winner_id: Optional[int] = None
    verdict: str


class SeiyuuCharacterRole(BaseModel):
    character_name: str
    character_image: Optional[str] = None
    anime_id: int
    anime_title: str
    anime_cover: Optional[str] = None
    role_type: str = "MAIN"


class SeiyuuConstellationNode(BaseModel):
    voice_actor_name: str
    voice_actor_native: Optional[str] = None
    voice_actor_image: Optional[str] = None
    language: str = "Japanese"
    current_character_name: str
    iconic_roles: List[SeiyuuCharacterRole] = []


class SeiyuuConstellationResponse(BaseModel):
    anime_id: int
    anime_title: str
    constellation: List[SeiyuuConstellationNode] = []


class UpcomingRailItem(BaseModel):
    id: str
    title: str
    subtitle: Optional[str] = None
    icon: str
    tag: Optional[str] = None
    items: List[AnimeListItem] = []

    model_config = ConfigDict(from_attributes=True)


class UpcomingBundleResponse(BaseModel):
    hero_slides: List[HeroSlideItem] = []
    rails: List[UpcomingRailItem] = []
    total_upcoming: int = 0

