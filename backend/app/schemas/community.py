from datetime import datetime
import ipaddress
import re
from typing import Any, Literal, Optional
from urllib.parse import urlparse
from pydantic import BaseModel, Field, field_validator, model_validator

_ALLOWED_BLOCK_TYPES = frozenset({
    "paragraph",
    "heading",
    "quote",
    "spoiler",
    "image",
    "youtube",
    "anime_card",
    "rating_card",
    "code",
    "code_block",
    "divider",
    "callout",
    "list",
    "checklist",
    "table",
    "gallery",
    "video",
    "audio",
    "embed",
    "section",
    "columns",
    "column",
    "card_grid",
    "spacer",
    "accordion",
    "timeline",
    "button",
    "rich_text",
})

_YT_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")
_YT_URL_RE = re.compile(
    r"^https?://(?:www\.|m\.)?(?:youtube\.com/(?:watch\?.*v=|embed/|shorts/|live/)|youtu\.be/)([A-Za-z0-9_-]{11})"
)


def _is_disallowed_ssrf_host(host: str) -> bool:
    clean = host.strip().lower().strip("[]")
    if not clean:
        return True
    if clean in {"metadata.google.internal", "0.0.0.0"}:
        return True
    try:
        ip = ipaddress.ip_address(clean)
        # Allow local loopback only if explicit dev testing, block link-local/RFC1918/multicast/unspecified
        return (
            ip.is_link_local
            or ip.is_private
            or ip.is_multicast
            or ip.is_unspecified
            or ip.is_reserved
        )
    except ValueError:
        return False


def _validate_safe_community_url(
    value: Optional[str],
    *,
    block_svg: bool = False,
) -> Optional[str]:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    if cleaned.startswith("/media/"):
        if ".." in cleaned or "\\" in cleaned:
            raise ValueError("Invalid /media/ path traversal")
        if block_svg and cleaned.lower().split("?")[0].endswith((".svg", ".svgz")):
            raise ValueError("SVG URLs are not allowed for image embeds")
        return cleaned
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.netloc:
        raise ValueError("URL must use http://, https://, or /media/ paths")
    host = parsed.hostname or ""
    if _is_disallowed_ssrf_host(host):
        raise ValueError("URL host is not allowed")
    if block_svg and parsed.path.lower().endswith((".svg", ".svgz")):
        raise ValueError("SVG URLs are not allowed for image embeds")
    return cleaned


def _extract_safe_youtube_id(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    raw = str(value).strip()
    if not raw:
        return None
    if _YT_ID_RE.fullmatch(raw):
        return raw
    match = _YT_URL_RE.match(raw)
    return match.group(1) if match else None


class ContentBlockSchema(BaseModel):
    """Modular rich content block inside a Feed/Social post supporting v1 flat and v2 tree formats."""

    id: str = Field(..., max_length=80)
    type: str = Field(..., max_length=40)
    parent_id: Optional[str] = Field(default=None, max_length=80)
    children: list[str] = Field(default_factory=list, max_length=64)
    attributes: dict[str, Any] = Field(default_factory=dict)
    content: Optional[str] = Field(default=None, max_length=25000)
    text: Optional[str] = Field(default=None, max_length=25000)
    level: Optional[int] = Field(default=2, ge=1, le=6)
    align: Optional[str] = Field(default="left", max_length=16)
    url: Optional[str] = Field(default=None, max_length=1000)
    caption: Optional[str] = Field(default=None, max_length=500)
    aspect_ratio: Optional[str] = Field(default="16:9", max_length=16)
    video_id: Optional[str] = Field(default=None, max_length=32)
    start_seconds: Optional[int] = Field(default=0, ge=0, le=86400)
    title: Optional[str] = Field(default=None, max_length=300)
    accent: Optional[str] = Field(default=None, max_length=32)
    anime_id: Optional[int] = None
    anime_title: Optional[str] = Field(default=None, max_length=300)
    anime_cover: Optional[str] = Field(default=None, max_length=1000)
    anime_score: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    scores: Optional[dict[str, float]] = None
    responsive: Optional[dict[str, Any]] = None

    @field_validator("type")
    @classmethod
    def check_block_type(cls, v: str) -> str:
        clean = v.strip().lower()
        if clean not in _ALLOWED_BLOCK_TYPES:
            raise ValueError(f"Unsupported content block type: {clean}")
        return clean

    @field_validator("url", "anime_cover")
    @classmethod
    def check_urls(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v, block_svg=True)

    @field_validator("video_id")
    @classmethod
    def check_video_id(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        cleaned = _extract_safe_youtube_id(v)
        if not cleaned:
            raise ValueError("Invalid YouTube video ID")
        return cleaned

    @model_validator(mode="after")
    def sanitize_attributes(self) -> "ContentBlockSchema":
        if len(self.attributes) > 32:
            raise ValueError("Block attributes exceed maximum allowed keys")
        is_image_block = self.type in {"image", "gallery", "video"}
        cleaned_attrs: dict[str, Any] = {}
        for k, val in self.attributes.items():
            key = str(k)[:64]
            if key in {"url", "poster", "src", "cover"} and isinstance(val, str):
                cleaned_attrs[key] = _validate_safe_community_url(val, block_svg=is_image_block)
            elif key == "video_id" and isinstance(val, str):
                vid = _extract_safe_youtube_id(val)
                if not vid:
                    raise ValueError("Invalid YouTube video_id in block attributes")
                cleaned_attrs[key] = vid
            elif key == "images" and isinstance(val, list):
                if len(val) > 24:
                    raise ValueError("Gallery block exceeds maximum of 24 images")
                sanitized_imgs = []
                for img in val:
                    if isinstance(img, dict):
                        img_copy = dict(img)
                        if isinstance(img_copy.get("url"), str):
                            img_copy["url"] = _validate_safe_community_url(
                                img_copy["url"], block_svg=True
                            )
                        sanitized_imgs.append(img_copy)
                    elif isinstance(img, str):
                        sanitized_imgs.append(_validate_safe_community_url(img, block_svg=True))
                cleaned_attrs[key] = sanitized_imgs
            else:
                cleaned_attrs[key] = val
        self.attributes = cleaned_attrs
        if self.type == "youtube" and self.url and not self.video_id:
            self.video_id = _extract_safe_youtube_id(self.url)
        return self


class PostStyleSchema(BaseModel):
    """Visual customization properties for a rich post."""

    accent: str = "indigo"  # indigo | cyan | amber | rose | emerald
    font_style: str = "sans"  # sans | serif | mono
    layout: str = "editorial"  # editorial | thread | showcase


class PostCreateRequest(BaseModel):
    post_type: Literal["news", "social"] = "social"
    status: Literal["published", "draft", "pending_review"] = "pending_review"
    title: Optional[str] = Field(default=None, max_length=300)
    body: str = Field(default="", max_length=50000)
    content_blocks: list[dict[str, Any]] = Field(default_factory=list, max_length=150)
    style: PostStyleSchema = Field(default_factory=PostStyleSchema)
    cover_image_url: Optional[str] = Field(default=None, max_length=1000)
    category_tag: str = Field(default="Discussion", max_length=60)
    source_name: Optional[str] = Field(default=None, max_length=120)
    source_url: Optional[str] = Field(default=None, max_length=1000)
    linked_anime_id: Optional[int] = None
    is_pinned: bool = False
    notify_subscribers: bool = True

    @field_validator("cover_image_url")
    @classmethod
    def check_cover_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v, block_svg=True)

    @field_validator("source_url")
    @classmethod
    def check_source_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v)

    @field_validator("content_blocks")
    @classmethod
    def check_blocks(cls, v: list[dict[str, Any]]) -> list[dict[str, Any]]:
        if len(v) > 150:
            raise ValueError("A post cannot exceed 150 content blocks")
        return [ContentBlockSchema.model_validate(item).model_dump() for item in v]


class PostUpdateRequest(BaseModel):
    status: Optional[Literal["published", "draft", "pending_review", "rejected"]] = None
    title: Optional[str] = Field(default=None, max_length=300)
    body: Optional[str] = Field(default=None, max_length=50000)
    content_blocks: Optional[list[dict[str, Any]]] = Field(default=None, max_length=150)
    style: Optional[PostStyleSchema] = None
    cover_image_url: Optional[str] = Field(default=None, max_length=1000)
    category_tag: Optional[str] = Field(default=None, max_length=60)
    source_name: Optional[str] = Field(default=None, max_length=120)
    source_url: Optional[str] = Field(default=None, max_length=1000)
    notify_subscribers: Optional[bool] = None
    linked_anime_id: Optional[int] = None
    is_pinned: Optional[bool] = None

    @field_validator("cover_image_url")
    @classmethod
    def check_cover_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v, block_svg=True)

    @field_validator("source_url")
    @classmethod
    def check_source_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v)

    @field_validator("content_blocks")
    @classmethod
    def check_blocks(cls, v: Optional[list[dict[str, Any]]]) -> Optional[list[dict[str, Any]]]:
        if v is None:
            return None
        if len(v) > 150:
            raise ValueError("A post cannot exceed 150 content blocks")
        return [ContentBlockSchema.model_validate(item).model_dump() for item in v]


class PostReviewRequest(BaseModel):
    """Review and verify a post by a moderator or admin."""

    action: Literal["approve", "reject"]
    review_notes: Optional[str] = Field(default=None, max_length=1000)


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

    # Verification / Reviewer Metadata
    reviewer_id: Optional[int] = None
    reviewed_at: Optional[datetime] = None
    review_notes: Optional[str] = None
    reviewer_username: Optional[str] = None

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
    status: str  # "active", "completed", "draft", "empty"
    total_votes: int
    host_handle: Optional[str] = None
    matchups: list[TournamentMatchup] = Field(default_factory=list)


class TournamentVoteRequest(BaseModel):
    matchup_id: str
    anime_id: int
    tournament_id: Optional[str] = None


class AdminTournamentUpsertRequest(BaseModel):
    title: str = Field(..., min_length=2, max_length=160)
    season: str = Field(default="FALL", min_length=2, max_length=24)
    year: int = Field(default=2026, ge=1980, le=2100)
    status: str = Field(default="active", pattern="^(active|draft|completed)$")
    anime_ids: list[int] = Field(..., min_length=2, max_length=8)


class AdminTournamentItem(BaseModel):
    id: str
    title: str
    season: str
    year: int
    status: str
    total_votes: int
    competitors: list[TournamentCompetitor] = Field(default_factory=list)
    matchups: list[TournamentMatchup] = Field(default_factory=list)
    created_at: Optional[datetime] = None


class TierListAnimeItem(BaseModel):
    id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    format: Optional[str] = None
    avg_score: Optional[float] = None


class TierListRow(BaseModel):
    tier: str  # "S", "A", "B", "C", "D"
    anime_ids: list[int] = Field(default_factory=list)
    animes: list[TierListAnimeItem] = Field(default_factory=list)


class CommunityTierListCreate(BaseModel):
    title: str = Field(..., min_length=2, max_length=150)
    description: Optional[str] = None
    visibility: str = Field(default="public", pattern="^(public|private)$")
    rows: list[TierListRow] = Field(default_factory=list)


class CommunityTierListResponse(BaseModel):
    id: str
    title: str
    description: Optional[str] = None
    user_handle: str
    visibility: str = "public"
    rows: list[TierListRow] = Field(default_factory=list)
    created_at: datetime
    updated_at: Optional[datetime] = None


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

