from datetime import datetime
from typing import Any, Literal, Optional
from urllib.parse import urlparse
from pydantic import BaseModel, Field, field_validator


def _validate_safe_community_url(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    if cleaned.startswith("/media/"):
        return cleaned
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.netloc:
        raise ValueError("URL must use http://, https://, or /media/ paths")
    return cleaned


class ContentBlockSchema(BaseModel):
    """Modular rich content block inside a Feed/Social post."""

    id: str
    type: Literal[
        "paragraph",
        "heading",
        "image",
        "youtube",
        "quote",
        "spoiler",
        "anime_card",
        "rating_card",
        "divider",
    ]
    text: Optional[str] = None
    level: Optional[int] = Field(default=2, ge=1, le=3)
    align: Optional[str] = "left"
    url: Optional[str] = None
    caption: Optional[str] = None
    aspect_ratio: Optional[str] = "16:9"
    video_id: Optional[str] = None
    start_seconds: Optional[int] = Field(default=0, ge=0)
    title: Optional[str] = None
    accent: Optional[str] = None
    anime_id: Optional[int] = None
    anime_title: Optional[str] = None
    anime_cover: Optional[str] = None
    anime_score: Optional[float] = None
    scores: Optional[dict[str, float]] = None

    @field_validator("url", "anime_cover")
    @classmethod
    def check_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v)


class PostStyleSchema(BaseModel):
    """Visual customization properties for a rich post."""

    accent: str = "indigo"  # indigo | cyan | amber | rose | emerald
    font_style: str = "sans"  # sans | serif | mono
    layout: str = "editorial"  # editorial | thread | showcase


class PostCreateRequest(BaseModel):
    post_type: Literal["news", "social"] = "social"
    status: Literal["published", "draft"] = "published"
    title: Optional[str] = Field(default=None, max_length=300)
    body: str = ""
    content_blocks: list[dict[str, Any]] = Field(default_factory=list)
    style: PostStyleSchema = Field(default_factory=PostStyleSchema)
    cover_image_url: Optional[str] = Field(default=None, max_length=1000)
    category_tag: str = Field(default="Discussion", max_length=60)
    source_name: Optional[str] = Field(default=None, max_length=120)
    source_url: Optional[str] = Field(default=None, max_length=1000)
    linked_anime_id: Optional[int] = None
    is_pinned: bool = False

    @field_validator("cover_image_url", "source_url")
    @classmethod
    def check_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v)

    @field_validator("content_blocks")
    @classmethod
    def check_blocks(cls, v: list[dict[str, Any]]) -> list[dict[str, Any]]:
        return [ContentBlockSchema.model_validate(item).model_dump() for item in v]


class PostUpdateRequest(BaseModel):
    status: Optional[Literal["published", "draft"]] = None
    title: Optional[str] = Field(default=None, max_length=300)
    body: Optional[str] = None
    content_blocks: Optional[list[dict[str, Any]]] = None
    style: Optional[PostStyleSchema] = None
    cover_image_url: Optional[str] = Field(default=None, max_length=1000)
    category_tag: Optional[str] = Field(default=None, max_length=60)
    source_name: Optional[str] = Field(default=None, max_length=120)
    source_url: Optional[str] = Field(default=None, max_length=1000)
    linked_anime_id: Optional[int] = None
    is_pinned: Optional[bool] = None

    @field_validator("cover_image_url", "source_url")
    @classmethod
    def check_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v)

    @field_validator("content_blocks")
    @classmethod
    def check_blocks(cls, v: Optional[list[dict[str, Any]]]) -> Optional[list[dict[str, Any]]]:
        if v is None:
            return None
        return [ContentBlockSchema.model_validate(item).model_dump() for item in v]


class PostAuthorSummary(BaseModel):
    id: int
    username: str
    avatar_url: Optional[str] = None
    role: str = "user"


class LinkedAnimeSnippet(BaseModel):
    id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    format: Optional[str] = None
    avg_score: Optional[float] = None


class FeedPostCardResponse(BaseModel):
    """Feed/Social list card payload. Intentionally omits comment threads (interactions only)."""

    id: int
    post_type: str
    status: str
    title: Optional[str] = None
    excerpt: str
    content_blocks: list[dict[str, Any]] = Field(default_factory=list)
    style: PostStyleSchema = Field(default_factory=PostStyleSchema)
    cover_image_url: Optional[str] = None
    category_tag: str
    source_name: Optional[str] = None
    source_url: Optional[str] = None
    is_pinned: bool = False
    edited_at: Optional[datetime] = None
    created_at: datetime
    author: PostAuthorSummary
    linked_anime: Optional[LinkedAnimeSnippet] = None

    likes_count: int = 0
    bookmarks_count: int = 0
    reposts_count: int = 0
    comments_count: int = 0

    viewer_liked: bool = False
    viewer_reaction: Optional[str] = None
    viewer_bookmarked: bool = False
    viewer_reposted: bool = False
    viewer_following_author: bool = False


class FeedPostPaginationResponse(BaseModel):
    items: list[FeedPostCardResponse]
    total: int
    page: int
    per_page: int
    total_pages: int
    has_next: bool = False


class PostCommentCreateRequest(BaseModel):
    body: str = Field(..., min_length=1, max_length=3000)
    parent_id: Optional[int] = None


class PostCommentResponse(BaseModel):
    id: int
    post_id: int
    parent_id: Optional[int] = None
    body: str
    likes_count: int = 0
    is_deleted: bool = False
    created_at: datetime
    author: PostAuthorSummary
    replies: list["PostCommentResponse"] = Field(default_factory=list)


class PostDetailResponse(FeedPostCardResponse):
    """Full-page News / Post response including full text body and threaded comments."""

    body: str
    comments: list[PostCommentResponse] = Field(default_factory=list)


class InteractionToggleRequest(BaseModel):
    kind: Literal["like", "bookmark", "repost"] = "like"
    reaction_type: str = Field(default="heart", max_length=30)


class InteractionToggleResponse(BaseModel):
    post_id: int
    likes_count: int
    bookmarks_count: int
    reposts_count: int
    viewer_liked: bool
    viewer_reaction: Optional[str] = None
    viewer_bookmarked: bool
    viewer_reposted: bool


class FollowToggleResponse(BaseModel):
    user_id: int
    following: bool
    followers_count: int


class TournamentCompetitor(BaseModel):
    anime_id: int
    title: str
    cover_image: Optional[str] = None
    seed: int
    votes: int = 0


class TournamentMatchup(BaseModel):
    id: str
    round_name: str  # "Quarterfinals", "Semifinals", "Championship"
    competitor1: TournamentCompetitor
    competitor2: TournamentCompetitor
    winner_anime_id: Optional[int] = None
    user_voted_id: Optional[int] = None


class SeasonalTournamentResponse(BaseModel):
    id: str
    title: str
    season: str
    year: int
    status: str  # "active", "completed"
    total_votes: int
    matchups: list[TournamentMatchup] = Field(default_factory=list)


class TournamentVoteRequest(BaseModel):
    matchup_id: str
    anime_id: int


class TierListRow(BaseModel):
    tier: str  # "S", "A", "B", "C", "D"
    anime_ids: list[int] = Field(default_factory=list)


class CommunityTierListCreate(BaseModel):
    title: str = Field(..., min_length=2, max_length=150)
    description: Optional[str] = None
    rows: list[TierListRow] = Field(default_factory=list)


class CommunityTierListResponse(BaseModel):
    id: str
    title: str
    description: Optional[str] = None
    user_handle: str
    rows: list[TierListRow] = Field(default_factory=list)
    created_at: datetime


class WatchPartyChatMessage(BaseModel):
    id: str
    user_handle: str
    user_avatar: Optional[str] = None
    timestamp_seconds: int
    message: str
    created_at: datetime


class WatchPartyRoomCreate(BaseModel):
    anime_id: int
    episode_number: int
    room_title: str = Field(..., min_length=2, max_length=150)


class WatchPartyRoomResponse(BaseModel):
    id: str
    anime_id: int
    anime_title: str
    anime_cover: Optional[str] = None
    episode_number: int
    room_title: str
    host_handle: str
    member_count: int
    is_playing: bool
    current_timestamp_seconds: int
    created_at: datetime
    messages: list[WatchPartyChatMessage] = Field(default_factory=list)


class WatchPartyChatRequest(BaseModel):
    timestamp_seconds: int
    message: str = Field(..., min_length=1, max_length=500)


class WatchPartySyncRequest(BaseModel):
    is_playing: bool
    current_timestamp_seconds: int

