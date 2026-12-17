from datetime import datetime
import ipaddress
import re
from typing import Any, Literal, Optional
from urllib.parse import urlparse
from pydantic import Field, field_validator, model_validator

from app.schemas.base import UtcBaseModel as BaseModel

_ALLOWED_BLOCK_TYPES = frozenset({
    "paragraph",
    "heading",
    "quote",
    "spoiler",
    "image",
    "youtube",
    "poll",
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


_BIDI_AND_CONTROL_RE = re.compile(r"[\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
_HTML_TAG_RE = re.compile(r"<[^>]+>")
ALLOWED_PROFILE_ACCENTS = frozenset({"indigo", "cyan", "amber", "rose", "emerald"})


def sanitize_profile_text(
    value: Optional[str],
    *,
    max_len: int,
    allow_newlines: bool = False,
) -> Optional[str]:
    if value is None:
        return None
    text = _BIDI_AND_CONTROL_RE.sub("", str(value))
    text = _HTML_TAG_RE.sub("", text)
    if allow_newlines:
        text = text.replace("\r\n", "\n").replace("\r", "\n")
        text = re.sub(r"\n{3,}", "\n\n", text)
    else:
        text = re.sub(r"[\r\n\t]+", " ", text)
        text = re.sub(r" {2,}", " ", text)
    text = text.strip()
    if not text:
        return None
    if len(text) > max_len:
        raise ValueError(f"Must be at most {max_len} characters")
    return text


def validate_profile_website_url(value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    cleaned = _BIDI_AND_CONTROL_RE.sub("", str(value)).strip()
    if not cleaned:
        return None
    if len(cleaned) > 300:
        raise ValueError("Website URL must be at most 300 characters")
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.netloc:
        raise ValueError("Website URL must start with http:// or https://")
    if parsed.username or parsed.password:
        raise ValueError("Embedded credentials in URL are not allowed")
    host = (parsed.hostname or "").strip().lower()
    if not host or "." not in host or _is_disallowed_ssrf_host(host) or host == "localhost":
        raise ValueError("Website domain is not allowed")
    return cleaned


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
            if key in {"url", "poster", "src", "cover", "image_url", "favicon_url"} and isinstance(val, str):
                cleaned_attrs[key] = _validate_safe_community_url(val, block_svg=True)
            elif key == "video_id" and isinstance(val, str):
                vid = _extract_safe_youtube_id(val)
                if not vid:
                    raise ValueError("Invalid YouTube video_id in block attributes")
                cleaned_attrs[key] = vid
            elif key in {"images", "items", "slides"} and isinstance(val, list):
                if len(val) > 24:
                    raise ValueError("Media gallery block exceeds maximum of 24 items")
                sanitized_imgs = []
                for img in val:
                    if isinstance(img, dict):
                        img_copy = dict(img)
                        if isinstance(img_copy.get("url"), str):
                            img_copy["url"] = _validate_safe_community_url(
                                img_copy["url"], block_svg=True
                            )
                        if isinstance(img_copy.get("poster"), str):
                            img_copy["poster"] = _validate_safe_community_url(
                                img_copy["poster"], block_svg=True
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
    spoiler_shield: bool = False
    spoiler_label: Optional[str] = Field(default=None, max_length=140)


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
    poll: Optional["PollCreateRequest"] = None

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


class CommunityModerationPolicyResponse(BaseModel):
    """Admin-configurable community post review & text-blocking rules."""

    social_post_review_required: bool = False
    blocked_post_terms: list[str] = Field(default_factory=list)


class CommunityModerationPolicyUpdate(BaseModel):
    """Payload to update social post review mode and blocked text keywords."""

    social_post_review_required: bool
    blocked_post_terms: list[str] = Field(default_factory=list, max_length=200)

    @field_validator("blocked_post_terms")
    @classmethod
    def normalize_terms(cls, values: list[str]) -> list[str]:
        cleaned: list[str] = []
        seen: set[str] = set()
        for raw in values:
            term = str(raw).strip()
            if not term:
                continue
            if len(term) > 120:
                raise ValueError("Each blocked term must be at most 120 characters")
            lowered = term.casefold()
            if lowered not in seen:
                seen.add(lowered)
                cleaned.append(term)
        return cleaned


class PostAuthorSummary(BaseModel):
    id: int
    username: str
    avatar_url: Optional[str] = None
    role: str = "user"
    is_pro: bool = False


class MentionSuggestionItem(BaseModel):
    id: int
    username: str
    display_name: Optional[str] = None
    avatar_url: Optional[str] = None
    role: str = "user"
    is_pro: bool = False


class HashtagSuggestionItem(BaseModel):
    tag: str
    posts_count: int = 0


class LinkedAnimeSnippet(BaseModel):
    id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    format: Optional[str] = None
    season: Optional[str] = None
    season_year: Optional[int] = None
    episodes: Optional[int] = None
    status: Optional[str] = None
    genres: list[str] = Field(default_factory=list)
    short_description: Optional[str] = None
    avg_score: Optional[float] = None


class OgLinkUnfurlRequest(BaseModel):
    url: str = Field(..., min_length=4, max_length=1000)


class OgLinkPreviewResponse(BaseModel):
    url: str
    domain: str
    site_name: Optional[str] = None
    title: str
    description: Optional[str] = None
    image_url: Optional[str] = None
    favicon_url: Optional[str] = None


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
    polls: list["PollResponse"] = Field(default_factory=list)


class FeedPostPaginationResponse(BaseModel):
    items: list[FeedPostCardResponse]
    total: int
    page: int
    per_page: int
    total_pages: int
    has_next: bool = False


class PostCommentCreateRequest(BaseModel):
    body: str = Field(default="", max_length=3000)
    parent_id: Optional[int] = None
    media_url: Optional[str] = Field(default=None, max_length=1000)
    media_type: Optional[Literal["gif", "image"]] = None
    linked_anime_id: Optional[int] = None

    @field_validator("media_url")
    @classmethod
    def check_comment_media_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v, block_svg=True)

    @model_validator(mode="after")
    def require_content_or_attachment(self) -> "PostCommentCreateRequest":
        has_text = bool((self.body or "").strip())
        has_media = bool(self.media_url)
        has_anime = self.linked_anime_id is not None
        if not has_text and not has_media and not has_anime:
            raise ValueError("Comment must contain text, a GIF/image, or a shared anime card")
        if has_media and not self.media_type:
            self.media_type = "gif" if self.media_url.lower().split("?")[0].endswith(".gif") else "image"
        return self


class PostCommentUpdateRequest(BaseModel):
    body: str = Field(..., min_length=1, max_length=3000)


class PostCommentResponse(BaseModel):
    id: int
    post_id: int
    parent_id: Optional[int] = None
    body: str
    media_url: Optional[str] = None
    media_type: Optional[str] = None
    linked_anime: Optional[LinkedAnimeSnippet] = None
    likes_count: int = 0
    viewer_liked: bool = False
    is_pinned: bool = False
    edited_at: Optional[datetime] = None
    is_deleted: bool = False
    created_at: datetime
    author: PostAuthorSummary
    replies: list["PostCommentResponse"] = Field(default_factory=list)


class CommentLikeResponse(BaseModel):
    comment_id: int
    likes_count: int
    viewer_liked: bool


class CommentPinResponse(BaseModel):
    comment_id: int
    is_pinned: bool


class PaginatedCommentsResponse(BaseModel):
    post_id: int
    items: list[PostCommentResponse] = Field(default_factory=list)
    total_root_comments: int = 0
    has_more: bool = False
    next_offset: Optional[int] = None


class PostDetailResponse(FeedPostCardResponse):
    """Full-page News / Post response including full text body and threaded comments."""

    body: str
    comments: list[PostCommentResponse] = Field(default_factory=list)
    total_root_comments: int = 0
    has_more_comments: bool = False
    next_comment_offset: Optional[int] = None


class PollOptionInput(BaseModel):
    label: str = Field(..., min_length=1, max_length=120)


class PollCreateRequest(BaseModel):
    question: str = Field(..., min_length=3, max_length=280)
    options: list[PollOptionInput] = Field(..., min_length=2, max_length=6)
    allow_multiple: bool = False
    blind_until_voted: bool = False
    closes_at: Optional[datetime] = None


class PollVoteRequest(BaseModel):
    option_ids: list[int] = Field(..., min_length=1, max_length=6)


class PollOptionResponse(BaseModel):
    id: int
    label: str
    sort_order: int
    votes_count: Optional[int] = None
    percentage: Optional[float] = None


class PollResponse(BaseModel):
    id: str
    post_id: Optional[int] = None
    question: str
    allow_multiple: bool = False
    blind_until_voted: bool = False
    closes_at: Optional[datetime] = None
    is_closed: bool = False
    total_votes: Optional[int] = None
    viewer_voted_option_ids: list[int] = Field(default_factory=list)
    results_visible: bool = True
    options: list[PollOptionResponse] = Field(default_factory=list)
    created_at: datetime


class UserBlockRequest(BaseModel):
    reason: Optional[str] = Field(default=None, max_length=200)


class UserBlockStatusResponse(BaseModel):
    user_id: int
    blocked: bool


class BlockedUserItem(BaseModel):
    id: int
    username: str
    avatar_url: Optional[str] = None
    reason: Optional[str] = None
    created_at: datetime


class UserFollowListItem(BaseModel):
    id: int
    username: str
    display_name: Optional[str] = None
    avatar_url: Optional[str] = None
    role: str = "user"
    is_verified: bool = False
    bio_snippet: Optional[str] = None
    viewer_following: bool = False
    follows_viewer: bool = False


class UserFollowListResponse(BaseModel):
    tab: str = "followers"
    items: list[UserFollowListItem] = Field(default_factory=list)
    total: int = 0
    page: int = 1
    per_page: int = 20
    has_next: bool = False


class SuggestedCreatorItem(BaseModel):
    id: int
    username: str
    display_name: Optional[str] = None
    avatar_url: Optional[str] = None
    role: str = "user"
    is_verified: bool = False
    bio_snippet: Optional[str] = None
    followers_count: int = 0
    posts_count: int = 0
    viewer_following: bool = False
    follows_viewer: bool = False


class UserProfileUpdateRequest(BaseModel):
    display_name: Optional[str] = Field(default=None, max_length=60)
    bio: Optional[str] = Field(default=None, max_length=300)
    location: Optional[str] = Field(default=None, max_length=80)
    website_url: Optional[str] = Field(default=None, max_length=300)
    profile_accent: Optional[str] = Field(default=None, max_length=16)
    show_likes_publicly: Optional[bool] = None
    show_watchlist_publicly: Optional[bool] = None

    @field_validator("display_name")
    @classmethod
    def check_display_name(cls, v: Optional[str]) -> Optional[str]:
        return sanitize_profile_text(v, max_len=50, allow_newlines=False)

    @field_validator("bio")
    @classmethod
    def check_bio(cls, v: Optional[str]) -> Optional[str]:
        return sanitize_profile_text(v, max_len=280, allow_newlines=True)

    @field_validator("location")
    @classmethod
    def check_location(cls, v: Optional[str]) -> Optional[str]:
        return sanitize_profile_text(v, max_len=60, allow_newlines=False)

    @field_validator("website_url")
    @classmethod
    def check_website_url(cls, v: Optional[str]) -> Optional[str]:
        return validate_profile_website_url(v)

    @field_validator("profile_accent")
    @classmethod
    def check_profile_accent(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        clean = v.strip().lower()
        if not clean:
            return "indigo"
        if clean not in ALLOWED_PROFILE_ACCENTS:
            raise ValueError("Invalid profile accent preset")
        return clean


class UserProfileReplyItem(BaseModel):
    id: int
    post_id: int
    post_title: Optional[str] = None
    post_excerpt: Optional[str] = None
    post_author_username: Optional[str] = None
    body: str
    media_url: Optional[str] = None
    media_type: Optional[str] = None
    linked_anime: Optional[LinkedAnimeSnippet] = None
    likes_count: int = 0
    created_at: datetime
    edited_at: Optional[datetime] = None


class UserProfileMediaItem(BaseModel):
    post_id: int
    block_id: str
    media_kind: Literal["image", "gif", "video", "youtube"]
    url: str
    thumbnail_url: Optional[str] = None
    caption: Optional[str] = None
    gallery_count: int = 1
    created_at: datetime


class UserProfileAnimeEntry(BaseModel):
    anime_id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    format: Optional[str] = None
    episodes: Optional[int] = None
    progress: int = 0
    status: str
    score: Optional[float] = None
    avg_score: Optional[float] = None


class UserProfileTabResponse(BaseModel):
    tab: str
    is_private: bool = False
    privacy_message: Optional[str] = None
    total: int = 0
    page: int = 1
    per_page: int = 20
    has_next: bool = False
    posts: list[FeedPostCardResponse] = Field(default_factory=list)
    replies: list[UserProfileReplyItem] = Field(default_factory=list)
    media_items: list[UserProfileMediaItem] = Field(default_factory=list)
    anime_items: list[UserProfileAnimeEntry] = Field(default_factory=list)
    tier_lists: list["CommunityTierListResponse"] = Field(default_factory=list)


class PinProfilePostRequest(BaseModel):
    pin: Optional[bool] = None


class PinProfilePostResponse(BaseModel):
    pinned_post_id: Optional[int] = None
    pinned: bool = False


class PublicCreatorProfileResponse(BaseModel):
    id: int
    username: str
    display_name: Optional[str] = None
    avatar_url: Optional[str] = None
    banner_url: Optional[str] = None
    role: str = "user"
    is_verified: bool = False
    bio: Optional[str] = None
    location: Optional[str] = None
    website_url: Optional[str] = None
    profile_accent: str = "indigo"
    joined_at: Optional[datetime] = None
    followers_count: int = 0
    following_count: int = 0
    posts_count: int = 0
    replies_count: int = 0
    media_count: int = 0
    likes_count: int = 0
    tier_lists_count: int = 0
    pinned_post_id: Optional[int] = None
    pinned_post: Optional[FeedPostCardResponse] = None
    is_self: bool = False
    viewer_following: bool = False
    follows_viewer: bool = False
    viewer_blocked: bool = False
    is_blocked_by_target: bool = False
    show_likes_publicly: bool = True
    show_watchlist_publicly: bool = True
    mutual_followers_count: int = 0
    mutual_followers: list[UserFollowListItem] = Field(default_factory=list)
    recent_media_previews: list[UserProfileMediaItem] = Field(default_factory=list)
    recent_posts: list[FeedPostCardResponse] = Field(default_factory=list)
    public_tier_lists: list["CommunityTierListResponse"] = Field(default_factory=list)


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
    likes_count: int = 0
    bookmarks_count: int = 0
    comments_count: int = 0
    remixes_count: int = 0
    remixed_from_id: Optional[str] = None
    viewer_liked: bool = False
    viewer_bookmarked: bool = False
    is_featured: bool = False
    is_hidden: bool = False
    created_at: datetime
    updated_at: Optional[datetime] = None


class TierListInteractionRequest(BaseModel):
    kind: Literal["like", "bookmark"] = "like"


class TierListInteractionResponse(BaseModel):
    tier_list_id: str
    likes_count: int
    bookmarks_count: int
    viewer_liked: bool
    viewer_bookmarked: bool


class TierListCommentCreate(BaseModel):
    body: str = Field(..., min_length=1, max_length=1500)


class TierListCommentResponse(BaseModel):
    id: int
    tier_list_id: str
    body: str
    author: PostAuthorSummary
    created_at: datetime


class TierListRemixRequest(BaseModel):
    title: Optional[str] = Field(default=None, min_length=2, max_length=150)
    visibility: str = Field(default="private", pattern="^(public|private)$")


class WatchPartyChatMessage(BaseModel):
    id: str
    user_handle: str
    user_avatar: Optional[str] = None
    timestamp_seconds: int
    message: str
    media_url: Optional[str] = None
    media_type: Optional[str] = None
    linked_anime: Optional[LinkedAnimeSnippet] = None
    created_at: datetime


class WatchPartyRoomCreate(BaseModel):
    anime_id: int
    episode_number: int = Field(default=1, ge=1, le=5000)
    room_title: str = Field(..., min_length=2, max_length=150)
    duration_seconds: int = Field(default=1440, ge=60, le=36000)
    companion_youtube_url: Optional[str] = Field(default=None, max_length=400)

    @field_validator("companion_youtube_url")
    @classmethod
    def check_yt_url(cls, v: Optional[str]) -> Optional[str]:
        if v is None or not v.strip():
            return None
        vid = _extract_safe_youtube_id(v)
        if not vid:
            raise ValueError("Companion embed must be a valid YouTube link or 11-character video ID")
        return vid


class WatchPartyRoomResponse(BaseModel):
    id: str
    anime_id: int
    anime_title: str
    anime_cover: Optional[str] = None
    episode_number: int
    room_title: str
    host_handle: str
    co_host_handles: list[str] = Field(default_factory=list)
    member_count: int
    is_playing: bool
    current_timestamp_seconds: int
    duration_seconds: int = 1440
    companion_youtube_id: Optional[str] = None
    is_closed: bool = False
    created_at: datetime
    messages: list[WatchPartyChatMessage] = Field(default_factory=list)


class WatchPartyChatRequest(BaseModel):
    timestamp_seconds: int = Field(default=0, ge=0, le=36000)
    message: str = Field(default="", max_length=500)
    media_url: Optional[str] = Field(default=None, max_length=1000)
    media_type: Optional[Literal["gif", "image"]] = None
    linked_anime_id: Optional[int] = None

    @field_validator("media_url")
    @classmethod
    def check_chat_media_url(cls, v: Optional[str]) -> Optional[str]:
        return _validate_safe_community_url(v, block_svg=True)

    @model_validator(mode="after")
    def require_chat_content(self) -> "WatchPartyChatRequest":
        has_text = bool((self.message or "").strip())
        has_media = bool(self.media_url)
        has_anime = self.linked_anime_id is not None
        if not has_text and not has_media and not has_anime:
            raise ValueError("Chat message must include text, a GIF, or a shared anime card")
        if has_media and not self.media_type:
            self.media_type = "gif" if self.media_url.lower().split("?")[0].endswith(".gif") else "image"
        return self


class WatchPartySyncRequest(BaseModel):
    is_playing: bool
    current_timestamp_seconds: int = Field(..., ge=0, le=36000)


class WatchPartyCoHostRequest(BaseModel):
    username: str = Field(..., min_length=2, max_length=80)
    action: Literal["add", "remove"] = "add"


class WatchPartyKickRequest(BaseModel):
    username: str = Field(..., min_length=2, max_length=80)
    ban: bool = True


class AdminCommentModItem(BaseModel):
    id: int
    post_id: int
    post_title: Optional[str] = None
    author_id: int
    author_username: str
    body: str
    likes_count: int = 0
    is_pinned: bool = False
    created_at: datetime


class AdminTierListModUpdate(BaseModel):
    is_featured: Optional[bool] = None
    is_hidden: Optional[bool] = None


class SidebarAnimeItem(BaseModel):
    id: int
    title_romaji: str
    title_english: Optional[str] = None
    cover_image_large: Optional[str] = None
    cover_image_medium: Optional[str] = None
    format: Optional[str] = None
    episodes: Optional[int] = None
    avg_score: Optional[float] = None
    trending: int = 0
    genres: list[str] = Field(default_factory=list)
    reason: Optional[str] = None


class CommunitySidebarResponse(BaseModel):
    trending_anime: list[SidebarAnimeItem] = Field(default_factory=list)
    suggested_posts: list[FeedPostCardResponse] = Field(default_factory=list)


PostCreateRequest.model_rebuild()
FeedPostCardResponse.model_rebuild()
PostDetailResponse.model_rebuild()
UserProfileTabResponse.model_rebuild()
PublicCreatorProfileResponse.model_rebuild()
CommunitySidebarResponse.model_rebuild()

