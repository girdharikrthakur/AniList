import json
import logging
import math
import re
from datetime import datetime, timezone
from typing import Any, Optional
from fastapi import HTTPException, status
from sqlalchemy import case, delete, desc, func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.config import settings
from app.models.admin import SystemSetting
from app.models.anime import Anime, AnimeGenre
from app.models.community import FeedPost, PostComment, PostInteraction, UserFollow
from app.models.user import User
from app.models.watchlist import Watchlist
from app.schemas.community import (
    CommunityModerationPolicyResponse,
    CommunityModerationPolicyUpdate,
    CommunitySidebarResponse,
    FeedPostCardResponse,
    FeedPostPaginationResponse,
    FollowToggleResponse,
    InteractionToggleResponse,
    LinkedAnimeSnippet,
    PollResponse,
    PostAuthorSummary,
    PostCommentResponse,
    PostCreateRequest,
    PostDetailResponse,
    PostReviewRequest,
    PostStyleSchema,
    PostUpdateRequest,
    SidebarAnimeItem,
)
from app.services import community_v2_service

logger = logging.getLogger("anitrack.community")

FEED_POST_LOAD_OPTIONS = (
    selectinload(FeedPost.author),
    selectinload(FeedPost.reviewer),
    selectinload(FeedPost.linked_anime),
)
POST_COMMENT_LOAD_OPTIONS = (
    selectinload(PostComment.author),
    selectinload(PostComment.linked_anime),
)

PUBLISH_AUTHORITY_ROLES = {"moderator", "admin", "super_admin"}
EDITORIAL_AUTHOR_ROLES = {"catalog_editor", "moderator", "admin", "super_admin"}
SOCIAL_SAFE_BLOCK_TYPES = frozenset(
    {
        "paragraph",
        "image",
        "gallery",
        "video",
        "embed",
        "youtube",
        "poll",
        "spoiler",
        "quote",
        "anime_card",
    }
)
_VALID_POST_STATUSES = frozenset({"published", "draft", "pending_review", "rejected", "all"})
_STRIP_HTML_RE = re.compile(r"<[^>]+>")
_COLLAPSE_WS_RE = re.compile(r"\s+")

_YT_REGEX = re.compile(
    r"^https?://(?:www\.|m\.)?(?:youtube\.com/(?:watch\?.*v=|embed/|shorts/|live/)|youtu\.be/)([A-Za-z0-9_-]{11})"
)


def _can_moderate_community(user: User) -> bool:
    return user.role in PUBLISH_AUTHORITY_ROLES or "posts:moderate" in user.permissions


def _can_publish_editorial(user: User) -> bool:
    return user.role in EDITORIAL_AUTHOR_ROLES or "posts:publish" in user.permissions


def _can_view_non_public(user: User) -> bool:
    return _can_moderate_community(user) or _can_publish_editorial(user)


def _normalize_blocked_terms(raw_terms: Any) -> list[str]:
    if not isinstance(raw_terms, list):
        return []
    cleaned: list[str] = []
    seen: set[str] = set()
    for item in raw_terms:
        if not isinstance(item, str):
            continue
        term = item.strip()
        if not term:
            continue
        key = term.casefold()
        if key not in seen:
            seen.add(key)
            cleaned.append(term[:120])
    return cleaned[:200]


async def get_community_moderation_policy(
    db: AsyncSession,
) -> CommunityModerationPolicyResponse:
    """Load current post review toggle and blocked text terms from SystemSetting."""
    rows = (
        await db.execute(
            select(SystemSetting).where(
                SystemSetting.key.in_(["social_post_review_required", "blocked_post_terms"])
            )
        )
    ).scalars().all()
    by_key = {row.key: row.value_json for row in rows}

    review_required = False
    if "social_post_review_required" in by_key:
        try:
            review_required = bool(json.loads(by_key["social_post_review_required"]))
        except (ValueError, TypeError):
            review_required = False

    blocked_terms: list[str] = []
    if "blocked_post_terms" in by_key:
        try:
            blocked_terms = _normalize_blocked_terms(json.loads(by_key["blocked_post_terms"]))
        except (ValueError, TypeError):
            blocked_terms = []

    return CommunityModerationPolicyResponse(
        social_post_review_required=review_required,
        blocked_post_terms=blocked_terms,
    )


async def update_community_moderation_policy(
    db: AsyncSession,
    payload: CommunityModerationPolicyUpdate,
    actor: User,
    ip_address: Optional[str] = None,
) -> CommunityModerationPolicyResponse:
    """Persist social post review flag and blocked keyword rules with an audit entry."""
    if not _can_moderate_community(actor):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Missing 'posts:moderate' permission to update moderation policy.",
        )

    cleaned_terms = _normalize_blocked_terms(payload.blocked_post_terms)
    desired = {
        "social_post_review_required": (
            bool(payload.social_post_review_required),
            "Require moderator approval before regular users' social posts appear publicly.",
        ),
        "blocked_post_terms": (
            cleaned_terms,
            "Case-insensitive words or phrases that automatically block community posts and comments.",
        ),
    }

    existing_rows = {
        row.key: row
        for row in (
            await db.execute(select(SystemSetting).where(SystemSetting.key.in_(list(desired.keys()))))
        )
        .scalars()
        .all()
    }
    now = datetime.now(timezone.utc)
    for key, (val, desc_text) in desired.items():
        encoded = json.dumps(val)
        row = existing_rows.get(key)
        if row:
            row.value_json = encoded
            row.updated_by = actor.username
            row.updated_at = now
        else:
            db.add(
                SystemSetting(
                    key=key,
                    value_json=encoded,
                    description=desc_text,
                    updated_by=actor.username,
                    updated_at=now,
                )
            )
    await db.commit()

    from app.services.admin_service import AdminService

    await AdminService.record_audit_log(
        db,
        actor=actor,
        action="community.moderation_policy_update",
        target_type="system_setting",
        target_id="social_moderation_policy",
        summary=(
            f"Updated post review={'required' if payload.social_post_review_required else 'off'}, "
            f"{len(cleaned_terms)} blocked term(s)"
        ),
        changes={
            "social_post_review_required": bool(payload.social_post_review_required),
            "blocked_post_terms_count": len(cleaned_terms),
        },
        ip_address=ip_address,
    )
    return CommunityModerationPolicyResponse(
        social_post_review_required=bool(payload.social_post_review_required),
        blocked_post_terms=cleaned_terms,
    )


def _extract_block_strings(blocks: list[dict[str, Any]]) -> list[str]:
    texts: list[str] = []
    for blk in blocks:
        if not isinstance(blk, dict):
            continue
        for key in ("text", "content", "title", "caption"):
            val = blk.get(key)
            if isinstance(val, str) and val.strip():
                texts.append(val)
        attrs = blk.get("attributes")
        if isinstance(attrs, dict):
            for key in ("text", "content", "title", "caption", "description", "site_name", "domain"):
                val = attrs.get(key)
                if isinstance(val, str) and val.strip():
                    texts.append(val)
            for list_key in ("items", "images", "slides"):
                arr = attrs.get(list_key)
                if isinstance(arr, list):
                    for item in arr:
                        if isinstance(item, dict):
                            for sub_k in ("caption", "alt_text", "title"):
                                sub_v = item.get(sub_k)
                                if isinstance(sub_v, str) and sub_v.strip():
                                    texts.append(sub_v)
    return texts


def _assert_no_blocked_terms(
    blocked_terms: list[str],
    *,
    title: Optional[str] = None,
    body: Optional[str] = None,
    blocks: Optional[list[dict[str, Any]]] = None,
) -> None:
    if not blocked_terms:
        return
    haystack_parts: list[str] = []
    if title:
        haystack_parts.append(title)
    if body:
        haystack_parts.append(body)
    if blocks:
        haystack_parts.extend(_extract_block_strings(blocks))
    haystack = "\n".join(haystack_parts).casefold()
    if not haystack:
        return

    for term in blocked_terms:
        if term.casefold() in haystack:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Post contains blocked text ('{term}') and cannot be saved.",
            )


def _count_media_slides(blocks: list[dict[str, Any]]) -> tuple[int, int, bool, bool]:
    """Return (media_count, embed_count, has_video, has_embed)."""
    media_count = 0
    embed_count = 0
    has_video = False
    has_embed = False
    for blk in blocks:
        btype = str(blk.get("type") or "").strip().lower()
        attrs = blk.get("attributes") if isinstance(blk.get("attributes"), dict) else {}
        if btype == "image":
            media_count += 1
        elif btype == "video":
            media_count += 1
            has_video = True
        elif btype == "gallery":
            items = attrs.get("items") or attrs.get("slides") or attrs.get("images") or []
            if isinstance(items, list):
                media_count += len(items)
                for item in items:
                    if isinstance(item, dict) and str(item.get("kind") or "").lower() == "video":
                        has_video = True
        elif btype == "embed":
            embed_count += 1
            has_embed = True
    return media_count, embed_count, has_video, has_embed


def _validate_social_post_blocks(user: User, blocks: list[dict[str, Any]]) -> None:
    """Restrict rich editorial block types to staff or users with posts:publish permission."""
    if _can_publish_editorial(user):
        return
    for blk in blocks:
        btype = str(blk.get("type") or "").strip().lower()
        if btype not in SOCIAL_SAFE_BLOCK_TYPES:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Rich editorial blocks require posts:publish permission or a staff editorial role.",
            )
    media_count, embed_count, _, _ = _count_media_slides(blocks)
    if media_count > 10:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Social posts support up to 10 carousel photos/videos.",
        )
    if embed_count > 3:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Social posts support up to 3 site link previews.",
        )


async def _enforce_post_feature_flags(db: AsyncSession, blocks: list[dict[str, Any]]) -> None:
    _, _, has_video, has_embed = _count_media_slides(blocks)
    if has_video and not await community_v2_service.is_flag_enabled(
        db, "community_video_posts_enabled", True
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Video uploads/embeds in posts are currently disabled by an administrator.",
        )
    if has_embed and not await community_v2_service.is_flag_enabled(
        db, "community_link_previews_enabled", True
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Site link preview embeds are currently disabled by an administrator.",
        )


def build_linked_anime_snippet(
    anime: Optional[Anime],
    genres: Optional[list[str]] = None,
) -> Optional[LinkedAnimeSnippet]:
    if anime is None:
        return None
    raw_desc = getattr(anime, "description", None) or ""
    clean_desc = _COLLAPSE_WS_RE.sub(" ", _STRIP_HTML_RE.sub(" ", raw_desc)).strip()
    if len(clean_desc) > 160:
        clean_desc = clean_desc[:157].rstrip() + "..."
    return LinkedAnimeSnippet(
        id=anime.id,
        title_romaji=anime.title_romaji,
        title_english=anime.title_english,
        cover_image_large=anime.cover_image_large or getattr(anime, "cover_image_medium", None),
        format=anime.format,
        season=getattr(anime, "season", None),
        season_year=getattr(anime, "season_year", None),
        episodes=getattr(anime, "episodes", None),
        status=getattr(anime, "status", None),
        genres=list(genres or [])[:4],
        short_description=clean_desc or None,
        avg_score=anime.avg_score,
    )


def _escape_like(value: str) -> str:
    from app.db.query_utils import escape_like

    return escape_like(value)


def extract_youtube_id(url_or_id: Optional[str]) -> Optional[str]:
    if not url_or_id:
        return None
    raw = str(url_or_id).strip()
    if re.fullmatch(r"[A-Za-z0-9_-]{11}", raw):
        return raw
    match = _YT_REGEX.match(raw)
    return match.group(1) if match else None


def _normalize_blocks(blocks: list[dict[str, Any]]) -> list[dict[str, Any]]:
    normalized: list[dict[str, Any]] = []
    for idx, blk in enumerate(blocks):
        if not isinstance(blk, dict):
            continue
        item = dict(blk)
        item.setdefault("id", f"blk_{idx}")
        if item.get("type") == "youtube":
            attrs = item.get("attributes") if isinstance(item.get("attributes"), dict) else {}
            vid = extract_youtube_id(
                item.get("video_id")
                or item.get("url")
                or attrs.get("video_id")
                or attrs.get("url")
            )
            if vid:
                item["video_id"] = vid
                item.setdefault("url", f"https://www.youtube.com/watch?v={vid}")
        normalized.append(item)
    return normalized


def _build_excerpt(body: str, blocks: list[dict[str, Any]], max_len: int = 240) -> str:
    text = (body or "").strip()
    if not text:
        parts: list[str] = []
        for blk in blocks:
            btype = blk.get("type")
            content_val = blk.get("text") or blk.get("content")
            if btype in ("paragraph", "heading", "quote", "callout", "rich_text", "code_block") and content_val:
                parts.append(str(content_val).strip())
        text = " ".join(parts).strip()
    if len(text) > max_len:
        return text[: max_len - 1].rstrip() + "…"
    return text


def _parse_json_list(raw: Optional[str]) -> list[dict[str, Any]]:
    if not raw:
        return []
    try:
        data = json.loads(raw)
        return data if isinstance(data, list) else []
    except Exception:
        return []


def _parse_style(raw: Optional[str]) -> PostStyleSchema:
    if not raw:
        return PostStyleSchema()
    try:
        return PostStyleSchema(**json.loads(raw))
    except Exception:
        return PostStyleSchema()


async def _viewer_maps(
    db: AsyncSession,
    viewer: Optional[User],
    post_ids: list[int],
    author_ids: list[int],
) -> tuple[dict[int, dict[str, Any]], set[int]]:
    interaction_map: dict[int, dict[str, Any]] = {}
    following_ids: set[int] = set()
    if not viewer:
        return interaction_map, following_ids

    if post_ids:
        rows = (
            await db.execute(
                select(PostInteraction).where(
                    PostInteraction.user_id == viewer.id,
                    PostInteraction.post_id.in_(post_ids),
                )
            )
        ).scalars().all()
        for row in rows:
            entry = interaction_map.setdefault(row.post_id, {})
            if row.kind == "like":
                entry["liked"] = True
                entry["reaction"] = row.reaction_type
            elif row.kind == "bookmark":
                entry["bookmarked"] = True
            elif row.kind == "repost":
                entry["reposted"] = True

    if author_ids:
        follows = (
            await db.execute(
                select(UserFollow.following_id).where(
                    UserFollow.follower_id == viewer.id,
                    UserFollow.following_id.in_(author_ids),
                )
            )
        ).scalars().all()
        following_ids = set(follows)

    return interaction_map, following_ids


def _to_card_response(
    post: FeedPost,
    viewer_state: dict[str, Any],
    following_author: bool,
    viewer: Optional[User] = None,
    polls: Optional[list[PollResponse]] = None,
    anime_genres_map: Optional[dict[int, list[str]]] = None,
) -> FeedPostCardResponse:
    blocks = _parse_json_list(post.content_blocks_json)
    style = _parse_style(post.style_json)
    author = PostAuthorSummary(
        id=post.author.id,
        username=post.author.username,
        avatar_url=post.author.avatar_url,
        role=post.author.role,
        is_pro=bool(getattr(post.author, "is_pro", False)),
    )
    genres = (
        anime_genres_map.get(post.linked_anime.id, [])
        if anime_genres_map and post.linked_anime is not None
        else []
    )
    linked = build_linked_anime_snippet(post.linked_anime, genres=genres)

    include_review_meta = viewer is not None and (
        viewer.id == post.author_id or _can_moderate_community(viewer)
    )

    return FeedPostCardResponse(
        id=post.id,
        post_type=post.post_type,
        status=post.status,
        title=post.title,
        excerpt=_build_excerpt(post.body, blocks),
        content_blocks=blocks,
        style=style,
        cover_image_url=post.cover_image_url,
        category_tag=post.category_tag,
        source_name=post.source_name,
        source_url=post.source_url,
        is_pinned=post.is_pinned,
        edited_at=post.edited_at,
        created_at=post.created_at,
        author=author,
        linked_anime=linked,
        reviewer_id=post.reviewer_id if include_review_meta else None,
        reviewed_at=post.reviewed_at if include_review_meta else None,
        review_notes=post.review_notes if include_review_meta else None,
        reviewer_username=(
            post.reviewer.username
            if include_review_meta and getattr(post, "reviewer", None)
            else None
        ),
        likes_count=post.likes_count,
        bookmarks_count=post.bookmarks_count,
        reposts_count=post.reposts_count,
        comments_count=post.comments_count,
        viewer_liked=bool(viewer_state.get("liked", False)),
        viewer_reaction=viewer_state.get("reaction"),
        viewer_bookmarked=bool(viewer_state.get("bookmarked", False)),
        viewer_reposted=bool(viewer_state.get("reposted", False)),
        viewer_following_author=following_author,
        polls=polls or [],
    )


async def list_posts(
    db: AsyncSession,
    viewer: Optional[User],
    post_type: Optional[str] = None,
    sort: str = "latest",
    tag: Optional[str] = None,
    hashtag: Optional[str] = None,
    q: Optional[str] = None,
    author_id: Optional[int] = None,
    status_filter: Optional[str] = None,
    include_drafts: bool = False,
    page: int = 1,
    per_page: int = 20,
) -> FeedPostPaginationResponse:
    filters = []
    is_staff = viewer is not None and _can_view_non_public(viewer)

    if status_filter:
        clean_status = status_filter.strip().lower()
        if clean_status not in _VALID_POST_STATUSES:
            raise HTTPException(status_code=422, detail="Invalid status filter")
        if clean_status == "all" and is_staff:
            pass
        elif is_staff:
            filters.append(FeedPost.status == clean_status)
        else:
            if viewer is not None and clean_status not in {"published", "all"}:
                filters.append(FeedPost.author_id == viewer.id)
                filters.append(FeedPost.status == clean_status)
            else:
                filters.append(FeedPost.status == "published")
    elif include_drafts:
        if viewer is None:
            return FeedPostPaginationResponse(
                items=[], total=0, page=page, per_page=per_page, total_pages=1, has_next=False
            )
        filters.append(FeedPost.author_id == viewer.id)
        filters.append(FeedPost.status.in_(["draft", "pending_review", "rejected"]))
    else:
        filters.append(FeedPost.status == "published")

    if post_type in ("news", "social"):
        filters.append(FeedPost.post_type == post_type)
    if tag and tag.lower() != "all":
        filters.append(func.lower(FeedPost.category_tag) == tag.strip().lower())
    if hashtag and hashtag.strip():
        from app.models.community import PostHashtag

        clean_ht = hashtag.strip().lstrip("#").lower()[:48]
        if clean_ht:
            ht_sub = select(PostHashtag.post_id).where(PostHashtag.tag == clean_ht)
            filters.append(FeedPost.id.in_(ht_sub))
    if author_id:
        filters.append(FeedPost.author_id == author_id)
    if q and q.strip():
        like = f"%{_escape_like(q.strip())}%"
        filters.append(or_(FeedPost.title.ilike(like, escape="\\"), FeedPost.body.ilike(like, escape="\\")))

    if sort == "following":
        if viewer is None:
            return FeedPostPaginationResponse(
                items=[], total=0, page=page, per_page=per_page, total_pages=1, has_next=False
            )
        followed = select(UserFollow.following_id).where(UserFollow.follower_id == viewer.id)
        filters.append(FeedPost.author_id.in_(followed))
    elif sort == "bookmarked":
        if viewer is None:
            return FeedPostPaginationResponse(
                items=[], total=0, page=page, per_page=per_page, total_pages=1, has_next=False
            )
        bookmarked_ids = select(PostInteraction.post_id).where(
            PostInteraction.user_id == viewer.id,
            PostInteraction.kind == "bookmark",
        )
        filters.append(FeedPost.id.in_(bookmarked_ids))

    if viewer is not None and not include_drafts and not is_staff:
        blocked_ids = await community_v2_service.get_blocked_user_ids(db, viewer.id)
        if blocked_ids:
            filters.append(~FeedPost.author_id.in_(list(blocked_ids)))

    total = (
        await db.execute(select(func.count(FeedPost.id)).where(*filters))
    ).scalar() or 0
    total_pages = max(1, math.ceil(total / per_page))

    stmt = select(FeedPost).options(*FEED_POST_LOAD_OPTIONS).execution_options(populate_existing=True).where(*filters)
    if sort == "trending":
        stmt = stmt.order_by(
            desc(FeedPost.is_pinned),
            desc(FeedPost.likes_count + FeedPost.reposts_count * 2 + FeedPost.comments_count),
            desc(FeedPost.created_at),
        )
    else:
        stmt = stmt.order_by(desc(FeedPost.is_pinned), desc(FeedPost.created_at))

    stmt = stmt.offset((page - 1) * per_page).limit(per_page)
    posts = (await db.execute(stmt)).scalars().all()

    post_ids = [p.id for p in posts]
    author_ids = list({p.author_id for p in posts})
    anime_ids = [p.linked_anime_id for p in posts if p.linked_anime_id is not None]
    interaction_map, following_ids = await _viewer_maps(db, viewer, post_ids, author_ids)
    polls_map = await community_v2_service.load_polls_for_posts(db, post_ids, viewer)
    genres_map = await _load_anime_genres_map(db, anime_ids)

    cards = [
        _to_card_response(
            p,
            interaction_map.get(p.id, {}),
            p.author_id in following_ids,
            viewer=viewer,
            polls=polls_map.get(p.id, []),
            anime_genres_map=genres_map,
        )
        for p in posts
    ]
    return FeedPostPaginationResponse(
        items=cards,
        total=total,
        page=page,
        per_page=per_page,
        total_pages=total_pages,
        has_next=page < total_pages,
    )


async def get_post_detail(
    db: AsyncSession,
    post_id: int,
    viewer: Optional[User],
    comment_limit: int = 50,
    comment_offset: int = 0,
) -> PostDetailResponse:
    post = (
        await db.execute(
            select(FeedPost)
            .options(*FEED_POST_LOAD_OPTIONS)
            .execution_options(populate_existing=True)
            .where(FeedPost.id == post_id)
        )
    ).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    if post.status != "published":
        is_staff = viewer is not None and _can_view_non_public(viewer)
        if viewer is None or (viewer.id != post.author_id and not is_staff):
            raise HTTPException(status_code=404, detail="Post not found")
    if viewer is not None and await community_v2_service.has_bidirectional_block(
        db, viewer.id, post.author_id
    ):
        raise HTTPException(status_code=404, detail="Post not found")

    interaction_map, following_ids = await _viewer_maps(db, viewer, [post.id], [post.author_id])
    polls_map = await community_v2_service.load_polls_for_posts(db, [post.id], viewer)
    genres_map = (
        await _load_anime_genres_map(db, [post.linked_anime_id])
        if post.linked_anime_id is not None
        else {}
    )
    card = _to_card_response(
        post,
        interaction_map.get(post.id, {}),
        post.author_id in following_ids,
        viewer=viewer,
        polls=polls_map.get(post.id, []),
        anime_genres_map=genres_map,
    )

    top_level, total_roots, has_more_comments, next_comment_offset = (
        await community_v2_service.load_comments_tree(
            db,
            post.id,
            viewer,
            limit=comment_limit,
            offset=comment_offset,
        )
    )

    full_body = post.body or _build_excerpt("", card.content_blocks, max_len=10000)
    return PostDetailResponse(
        **card.model_dump(),
        body=full_body,
        comments=top_level,
        total_root_comments=total_roots,
        has_more_comments=has_more_comments,
        next_comment_offset=next_comment_offset,
    )


async def create_post(
    db: AsyncSession,
    author: User,
    payload: PostCreateRequest,
) -> PostDetailResponse:
    can_publish_editorial = _can_publish_editorial(author)
    if payload.post_type == "news" and not can_publish_editorial:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only staff/editors can publish official News articles",
        )

    blocks = _normalize_blocks(payload.content_blocks)
    _validate_social_post_blocks(author, blocks)
    await _enforce_post_feature_flags(db, blocks)
    clean_title = payload.title.strip() if payload.title else None
    clean_title = clean_title or None
    plain_body = payload.body.strip()
    if not plain_body and blocks:
        plain_body = _build_excerpt("", blocks, max_len=5000)
    if not clean_title and not plain_body and not blocks and payload.poll is None:
        raise HTTPException(status_code=400, detail="Post cannot be empty")

    if payload.linked_anime_id is not None:
        anime_exists = (
            await db.execute(
                select(Anime.id).where(
                    Anime.id == payload.linked_anime_id,
                    Anime.is_deleted.is_(False),
                )
            )
        ).scalar_one_or_none()
        if not anime_exists:
            raise HTTPException(status_code=404, detail="Linked anime not found")

    is_pinned = payload.is_pinned if can_publish_editorial else False
    if can_publish_editorial:
        effective_style = payload.style.model_dump()
    else:
        effective_style = PostStyleSchema(
            spoiler_shield=bool(payload.style.spoiler_shield),
            spoiler_label=(
                payload.style.spoiler_label.strip()[:140]
                if payload.style.spoiler_label and payload.style.spoiler_label.strip()
                else None
            ),
        ).model_dump()
    effective_source_name = (
        payload.source_name.strip() if can_publish_editorial and payload.source_name else None
    )
    effective_source_url = (
        payload.source_url.strip() if can_publish_editorial and payload.source_url else None
    )

    # Content Publishing & Verification Pipeline:
    # - Check blocked text filter first across title, body, and all block content.
    # - Explicit "draft" saves privately for the author.
    # - Social posts ("social" with safe blocks) publish directly unless `social_post_review_required` is enabled.
    # - Editorial / news posts require publishing authority ("posts:publish" or staff moderation role).
    policy = await get_community_moderation_policy(db)
    _assert_no_blocked_terms(
        policy.blocked_post_terms,
        title=clean_title,
        body=plain_body,
        blocks=blocks,
    )

    requested_status = payload.status
    has_publish_authority = (
        author.role in PUBLISH_AUTHORITY_ROLES or "posts:publish" in author.permissions
    )
    if requested_status == "draft":
        effective_status = "draft"
        reviewer_id = None
        reviewed_at = None
        review_notes = None
    elif (
        payload.post_type == "social"
        and requested_status == "published"
        and (not policy.social_post_review_required or has_publish_authority)
    ):
        effective_status = "published"
        reviewer_id = None
        reviewed_at = None
        review_notes = None
    elif has_publish_authority:
        effective_status = requested_status
        reviewer_id = author.id if effective_status == "published" else None
        reviewed_at = datetime.now(timezone.utc) if effective_status == "published" else None
        review_notes = "Direct publication by authorized staff" if effective_status == "published" else None
    else:
        effective_status = "pending_review"
        reviewer_id = None
        reviewed_at = None
        review_notes = None

    post = FeedPost(
        author_id=author.id,
        post_type=payload.post_type,
        status=effective_status,
        reviewer_id=reviewer_id,
        reviewed_at=reviewed_at,
        review_notes=review_notes,
        title=payload.title.strip() if payload.title else None,
        body=plain_body,
        content_blocks_json=json.dumps(blocks),
        style_json=json.dumps(effective_style),
        cover_image_url=payload.cover_image_url.strip() if payload.cover_image_url else None,
        category_tag=payload.category_tag.strip() or "Discussion",
        source_name=effective_source_name,
        source_url=effective_source_url,
        linked_anime_id=payload.linked_anime_id,
        is_pinned=is_pinned,
    )
    try:
        db.add(post)
        await db.flush()
        if payload.poll is not None:
            poll_item = await community_v2_service.create_poll_for_post(
                db,
                post.id,
                author,
                payload.poll,
                blocked_terms=policy.blocked_post_terms,
                commit=False,
            )
            if not any(b.get("type") == "poll" for b in blocks):
                blocks.append(
                    {
                        "id": poll_item.id,
                        "type": "poll",
                        "title": poll_item.question,
                        "attributes": {"poll_id": poll_item.id},
                    }
                )
                post.content_blocks_json = json.dumps(blocks)
        await db.commit()
        await db.refresh(post)
    except Exception:
        await db.rollback()
        raise
    if post.status == "published" and payload.notify_subscribers:
        try:
            from app.services.notification_service import NotificationService

            await NotificationService.notify_published_post(
                db, post, notify_subscribers=True
            )
        except Exception:
            await db.rollback()
    # Index #hashtags and notify @mentions safely
    try:
        from app.services.community_text_service import collect_plain_text

        plain_all = collect_plain_text(post.title, post.body, blocks)
        await sync_post_hashtags(db, post.id, plain_all)
        if post.status == "published":
            await notify_mentions_safe(db, author, plain_all, post_id=post.id)
    except Exception as exc:
        await db.rollback()
        logger.warning("Hashtag/mention post-hook failed for post %s: %s", post.id, exc)
    return await get_post_detail(db, post.id, author)


async def update_post(
    db: AsyncSession,
    post_id: int,
    actor: User,
    payload: PostUpdateRequest,
) -> PostDetailResponse:
    post = (
        await db.execute(
            select(FeedPost)
            .options(*FEED_POST_LOAD_OPTIONS)
            .execution_options(populate_existing=True)
            .where(FeedPost.id == post_id)
        )
    ).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    can_moderate = _can_moderate_community(actor)
    can_publish_editorial = _can_publish_editorial(actor)
    if post.author_id != actor.id and not can_moderate:
        raise HTTPException(status_code=403, detail="Not permitted to edit this post")
    if post.post_type == "news" and not can_publish_editorial and not can_moderate:
        raise HTTPException(status_code=403, detail="Only staff/editors can edit official News articles")

    prev_status = post.status
    from app.services.community_text_service import assert_edit_window

    assert_edit_window(
        actor,
        post.created_at,
        entity_label="posts",
        allow_unlimited=(prev_status in ("draft", "pending_review", "rejected")),
    )

    updates = payload.model_dump(exclude_unset=True)
    for non_null_col in ("status", "body", "category_tag"):
        if non_null_col in updates and updates[non_null_col] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Field '{non_null_col}' cannot be null",
            )

    for str_col in ("title", "cover_image_url", "source_name", "source_url"):
        if str_col in updates and isinstance(updates[str_col], str):
            updates[str_col] = updates[str_col].strip() or None
    if "category_tag" in updates and isinstance(updates["category_tag"], str):
        updates["category_tag"] = updates["category_tag"].strip() or "Discussion"
    if "body" in updates and isinstance(updates["body"], str):
        updates["body"] = updates["body"].strip()

    if "linked_anime_id" in updates and updates["linked_anime_id"] is not None:
        anime_exists = (
            await db.execute(
                select(Anime.id).where(
                    Anime.id == updates["linked_anime_id"],
                    Anime.is_deleted.is_(False),
                )
            )
        ).scalar_one_or_none()
        if not anime_exists:
            raise HTTPException(status_code=404, detail="Linked anime not found")

    next_blocks = _parse_json_list(post.content_blocks_json)
    if "content_blocks" in updates and updates["content_blocks"] is not None:
        next_blocks = _normalize_blocks(updates.pop("content_blocks"))
        _validate_social_post_blocks(actor, next_blocks)
        await _enforce_post_feature_flags(db, next_blocks)
        post.content_blocks_json = json.dumps(next_blocks)
        if not updates.get("body") and not post.body:
            post.body = _build_excerpt("", next_blocks, max_len=5000)

    next_title = updates["title"] if "title" in updates else post.title
    next_body = updates["body"] if "body" in updates else post.body
    if not next_title and not (next_body or "").strip() and not next_blocks:
        raise HTTPException(status_code=400, detail="Post cannot be empty")

    policy = await get_community_moderation_policy(db)
    _assert_no_blocked_terms(
        policy.blocked_post_terms,
        title=next_title,
        body=next_body,
        blocks=next_blocks,
    )

    if "style" in updates and updates["style"] is not None:
        style_val = updates.pop("style")
        if can_publish_editorial:
            post.style_json = json.dumps(style_val)
        elif isinstance(style_val, dict):
            existing_style = _parse_style(post.style_json)
            existing_style.spoiler_shield = bool(style_val.get("spoiler_shield", False))
            raw_label = style_val.get("spoiler_label")
            existing_style.spoiler_label = (
                str(raw_label).strip()[:140]
                if isinstance(raw_label, str) and raw_label.strip()
                else None
            )
            post.style_json = json.dumps(existing_style.model_dump())
    if not can_publish_editorial:
        updates.pop("source_name", None)
        updates.pop("source_url", None)
    if "is_pinned" in updates:
        if not can_moderate or updates["is_pinned"] is None:
            updates.pop("is_pinned")

    # Content Verification & Ownership Rules on update:
    # - Moderators (non-author) and super_admins have full status authority.
    # - Authors can save/unpublish to "draft", and can publish/update their own "social" posts
    #   (except resubmitting a rejected post, which enters "pending_review").
    # - Editorial "news" posts still require publishing authority.
    is_author = actor.id == post.author_id
    actor_has_moderation_authority = ((not is_author) and can_moderate) or (actor.role == "super_admin")
    has_publish_authority = (
        actor.role in PUBLISH_AUTHORITY_ROLES or "posts:publish" in actor.permissions
    )
    can_self_publish_social = (
        is_author
        and post.post_type == "social"
        and post.status in ("published", "draft")
        and (not policy.social_post_review_required or has_publish_authority)
    )
    can_self_publish_news = (
        is_author
        and post.post_type == "news"
        and has_publish_authority
    )

    if not actor_has_moderation_authority:
        if updates.get("status") == "draft":
            pass
        elif (can_self_publish_social or can_self_publish_news) and updates.get(
            "status", post.status
        ) == "published":
            updates["status"] = "published"
        elif updates.get("status") == "published" or post.status == "published":
            updates["status"] = "pending_review"
        elif "status" in updates and updates["status"] not in ("draft", "pending_review"):
            updates["status"] = "pending_review"
        if updates.get("status") != "published":
            post.reviewer_id = None
            post.reviewed_at = None
            post.review_notes = None
    else:
        if updates.get("status") == "published":
            post.reviewer_id = actor.id
            post.reviewed_at = datetime.now(timezone.utc)

    allowed_scalar_fields = {
        "status",
        "title",
        "body",
        "cover_image_url",
        "category_tag",
        "source_name",
        "source_url",
        "linked_anime_id",
        "is_pinned",
    }
    for k, v in updates.items():
        if k in allowed_scalar_fields:
            setattr(post, k, v)
    post.edited_at = datetime.now(timezone.utc)

    await db.commit()
    try:
        from app.services.community_text_service import collect_plain_text

        await sync_post_hashtags(db, post.id, collect_plain_text(post.title, post.body, next_blocks))
    except Exception as exc:
        await db.rollback()
        logger.warning("Hashtag re-index failed for post %s: %s", post.id, exc)

    # Notify subscribers only when transitioning into published (not on quick edits)
    if (
        prev_status != "published"
        and post.status == "published"
        and updates.get("notify_subscribers", True) is True
    ):
        try:
            from app.services.notification_service import NotificationService

            await NotificationService.notify_published_post(
                db, post, notify_subscribers=True
            )
        except Exception as exc:
            logger.warning("Post notification fanout failed for post %s: %s", post.id, exc)
            await db.rollback()
    return await get_post_detail(db, post.id, actor)


async def sync_post_hashtags(db: AsyncSession, post_id: int, text: str) -> None:
    """Replace indexed #hashtags for a post atomically (capped at 15 unique tags)."""
    from sqlalchemy import delete as sa_delete
    from app.models.community import PostHashtag
    from app.services.community_text_service import extract_hashtags

    tags = extract_hashtags(text, max_count=15)
    await db.execute(sa_delete(PostHashtag).where(PostHashtag.post_id == post_id))
    for tag in tags:
        db.add(PostHashtag(post_id=post_id, tag=tag))
    await db.commit()


async def notify_mentions_safe(
    db: AsyncSession,
    actor: User,
    text: str,
    *,
    post_id: int,
    comment_id: Optional[int] = None,
) -> None:
    """Create in-app notifications for valid @mentions (skips self and blocked users)."""
    from app.models.community import UserBlock
    from app.models.notifications import UserNotification
    from app.services.community_text_service import extract_mentions

    handles = extract_mentions(text, max_count=10)
    if not handles:
        return
    targets = (
        await db.execute(
            select(User).where(
                func.lower(User.username).in_(handles),
                User.is_active.is_(True),
            )
        )
    ).scalars().all()
    if not targets:
        return
    target_ids = [t.id for t in targets if t.id != actor.id]
    if not target_ids:
        return
    blocked_rows = (
        await db.execute(
            select(UserBlock.blocker_id, UserBlock.blocked_id).where(
                or_(
                    (UserBlock.blocker_id == actor.id) & (UserBlock.blocked_id.in_(target_ids)),
                    (UserBlock.blocked_id == actor.id) & (UserBlock.blocker_id.in_(target_ids)),
                )
            )
        )
    ).all()
    excluded: set[int] = set()
    for b_id, t_id in blocked_rows:
        excluded.add(b_id)
        excluded.add(t_id)
    candidate_rows: list[tuple[User, str]] = []
    candidate_user_ids: list[int] = []
    candidate_keys: list[str] = []
    for target in targets:
        if target.id == actor.id or target.id in excluded:
            continue
        dedupe_key = f"mention:p{post_id}:c{comment_id or 0}:u{actor.id}:t{target.id}"[:160]
        candidate_rows.append((target, dedupe_key))
        candidate_user_ids.append(target.id)
        candidate_keys.append(dedupe_key)
    if not candidate_rows:
        return
    existing_pairs = set(
        (
            await db.execute(
                select(UserNotification.user_id, UserNotification.dedupe_key).where(
                    UserNotification.user_id.in_(candidate_user_ids),
                    UserNotification.dedupe_key.in_(candidate_keys),
                )
            )
        ).all()
    )
    kind_label = "a comment" if comment_id else "a post"
    to_create: list[UserNotification] = []
    for target, dedupe_key in candidate_rows:
        if (target.id, dedupe_key) in existing_pairs:
            continue
        to_create.append(
            UserNotification(
                user_id=target.id,
                category="community_mention",
                title=f"@{actor.username} mentioned you",
                body=f"@{actor.username} mentioned you in {kind_label}.",
                post_id=post_id,
                route=f"/post/{post_id}",
                dedupe_key=dedupe_key,
                is_read=False,
            )
        )
    if to_create:
        db.add_all(to_create)
        await db.commit()


async def suggest_mentions(
    db: AsyncSession,
    viewer: Optional[User],
    q: str,
    limit: int = 8,
) -> list[dict[str, Any]]:
    """Instagram-style prefix search for active, non-blocked @mention targets."""
    clean = q.strip().lstrip("@").lower()[:40]
    filters = [User.is_active.is_(True)]
    if clean:
        like = f"{_escape_like(clean)}%"
        filters.append(
            or_(
                func.lower(User.username).like(like, escape="\\"),
                func.lower(func.coalesce(User.display_name, "")).like(like, escape="\\"),
            )
        )
    if viewer is not None:
        blocked_ids = await community_v2_service.get_blocked_user_ids(db, viewer.id)
        if blocked_ids:
            filters.append(~User.id.in_(list(blocked_ids)))
    rows = (
        await db.execute(
            select(User)
            .where(*filters)
            .order_by(User.is_pro.desc(), User.username.asc())
            .limit(max(1, min(limit, 15)))
        )
    ).scalars().all()
    return [
        {
            "id": u.id,
            "username": u.username,
            "display_name": u.display_name,
            "avatar_url": u.avatar_url,
            "role": u.role,
            "is_pro": bool(getattr(u, "is_pro", False)),
        }
        for u in rows
    ]


async def suggest_hashtags(
    db: AsyncSession,
    q: str,
    limit: int = 8,
) -> list[dict[str, Any]]:
    """Twitter/X-style prefix & trending count search across indexed #hashtags."""
    from app.models.community import PostHashtag

    clean = q.strip().lstrip("#").lower()[:48]
    stmt = (
        select(PostHashtag.tag, func.count(PostHashtag.id).label("posts_count"))
        .group_by(PostHashtag.tag)
    )
    if clean:
        stmt = stmt.where(PostHashtag.tag.like(f"{_escape_like(clean)}%", escape="\\"))
    stmt = stmt.order_by(desc(func.count(PostHashtag.id)), PostHashtag.tag.asc()).limit(max(1, min(limit, 20)))
    rows = (await db.execute(stmt)).all()
    return [{"tag": r[0], "posts_count": int(r[1] or 0)} for r in rows]


async def review_post(
    db: AsyncSession,
    post_id: int,
    reviewer: User,
    payload: PostReviewRequest,
    ip_address: Optional[str] = None,
) -> PostDetailResponse:
    """Managerial verification & review workflow: approve & publish or reject."""
    if reviewer.role not in PUBLISH_AUTHORITY_ROLES and "posts:moderate" not in reviewer.permissions:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only managers, moderators, or admins can review community posts.",
        )
    post = (
        await db.execute(
            select(FeedPost)
            .options(*FEED_POST_LOAD_OPTIONS)
            .execution_options(populate_existing=True)
            .where(FeedPost.id == post_id)
        )
    ).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")

    # Strict Separation of Duties (Maker != Checker):
    # An author cannot approve their own submitted post.
    if payload.action == "approve" and reviewer.id == post.author_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Separation of duties violation: Authors cannot approve their own submissions.",
        )

    new_status = "published" if payload.action == "approve" else "rejected"
    post.status = new_status
    post.reviewer_id = reviewer.id
    post.reviewed_at = datetime.now(timezone.utc)
    post.review_notes = payload.review_notes

    await db.commit()
    await db.refresh(post)

    if post.status == "published":
        try:
            from app.services.notification_service import NotificationService

            await NotificationService.notify_published_post(
                db, post, notify_subscribers=True
            )
        except Exception:
            await db.rollback()

    from app.services.admin_service import AdminService

    await AdminService.record_audit_log(
        db,
        actor=reviewer,
        action=f"community.post_{payload.action}",
        target_type="feed_post",
        target_id=str(post.id),
        summary=f"Post #{post.id} ('{post.title or post.category_tag}') {payload.action}d by {reviewer.username}",
        changes={"status": new_status, "notes": payload.review_notes},
        ip_address=ip_address,
    )
    return await get_post_detail(db, post.id, reviewer)


async def delete_post(db: AsyncSession, post_id: int, actor: User) -> None:
    post = (
        await db.execute(
            select(FeedPost)
            .options(*FEED_POST_LOAD_OPTIONS)
            .execution_options(populate_existing=True)
            .where(FeedPost.id == post_id)
        )
    ).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    can_moderate = _can_moderate_community(actor)
    if post.author_id != actor.id and not can_moderate:
        raise HTTPException(status_code=403, detail="Not permitted to delete this post")
    await db.execute(
        update(User).where(User.pinned_post_id == post_id).values(pinned_post_id=None)
    )
    await db.delete(post)
    await db.commit()


async def toggle_interaction(
    db: AsyncSession,
    post_id: int,
    user: User,
    kind: str,
    reaction_type: str = "heart",
) -> InteractionToggleResponse:
    post = (
        await db.execute(
            select(FeedPost)
            .options(*FEED_POST_LOAD_OPTIONS)
            .execution_options(populate_existing=True)
            .where(FeedPost.id == post_id)
        )
    ).scalar_one_or_none()
    if not post or post.status != "published":
        raise HTTPException(status_code=404, detail="Post not found")
    if await community_v2_service.has_bidirectional_block(db, user.id, post.author_id):
        raise HTTPException(status_code=403, detail="Interaction blocked between accounts.")

    counter_col = {
        "like": FeedPost.likes_count,
        "bookmark": FeedPost.bookmarks_count,
        "repost": FeedPost.reposts_count,
    }[kind]

    existing = (
        await db.execute(
            select(PostInteraction).where(
                PostInteraction.post_id == post_id,
                PostInteraction.user_id == user.id,
                PostInteraction.kind == kind,
            )
        )
    ).scalar_one_or_none()

    if existing:
        if kind == "like" and existing.reaction_type != reaction_type:
            existing.reaction_type = reaction_type
            await db.commit()
        else:
            del_res = await db.execute(
                delete(PostInteraction).where(
                    PostInteraction.post_id == post_id,
                    PostInteraction.user_id == user.id,
                    PostInteraction.kind == kind,
                )
            )
            if del_res.rowcount == 1:
                await db.execute(
                    update(FeedPost)
                    .where(FeedPost.id == post_id)
                    .values({counter_col.key: case((counter_col > 0, counter_col - 1), else_=0)})
                )
            await db.commit()
    else:
        try:
            db.add(
                PostInteraction(
                    post_id=post_id,
                    user_id=user.id,
                    kind=kind,
                    reaction_type=reaction_type,
                )
            )
            await db.flush()
            await db.execute(
                update(FeedPost)
                .where(FeedPost.id == post_id)
                .values({counter_col.key: counter_col + 1})
            )
            await db.commit()
        except IntegrityError:
            await db.rollback()

    await db.refresh(post)
    interaction_map, _ = await _viewer_maps(db, user, [post_id], [])
    state = interaction_map.get(post_id, {})
    return InteractionToggleResponse(
        post_id=post.id,
        likes_count=post.likes_count,
        bookmarks_count=post.bookmarks_count,
        reposts_count=post.reposts_count,
        viewer_liked=bool(state.get("liked", False)),
        viewer_reaction=state.get("reaction"),
        viewer_bookmarked=bool(state.get("bookmarked", False)),
        viewer_reposted=bool(state.get("reposted", False)),
    )


async def add_comment(
    db: AsyncSession,
    post_id: int,
    user: User,
    body: str,
    parent_id: Optional[int] = None,
    media_url: Optional[str] = None,
    media_type: Optional[str] = None,
    linked_anime_id: Optional[int] = None,
) -> PostCommentResponse:
    post = (
        await db.execute(
            select(FeedPost)
            .options(*FEED_POST_LOAD_OPTIONS)
            .execution_options(populate_existing=True)
            .where(FeedPost.id == post_id)
        )
    ).scalar_one_or_none()
    if not post or post.status != "published":
        raise HTTPException(status_code=404, detail="Post not found")
    if await community_v2_service.has_bidirectional_block(db, user.id, post.author_id):
        raise HTTPException(status_code=403, detail="Commenting blocked between accounts.")

    if (media_url or linked_anime_id is not None) and not await community_v2_service.is_flag_enabled(
        db, "community_gif_chat_enabled", True
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="GIF and Anime card attachments in comments are currently disabled by an administrator.",
        )

    policy = await get_community_moderation_policy(db)
    _assert_no_blocked_terms(policy.blocked_post_terms, body=body)

    linked_anime_row: Optional[Anime] = None
    linked_genres: list[str] = []
    if linked_anime_id is not None:
        linked_anime_row = (
            await db.execute(select(Anime).where(Anime.id == linked_anime_id))
        ).scalar_one_or_none()
        if linked_anime_row is None or getattr(linked_anime_row, "is_deleted", False):
            raise HTTPException(status_code=404, detail="Linked anime not found")
        genres_map = await _load_anime_genres_map(db, [linked_anime_row.id])
        linked_genres = genres_map.get(linked_anime_row.id, [])

    if parent_id is not None:
        parent = (
            await db.execute(
                select(PostComment).where(
                    PostComment.id == parent_id,
                    PostComment.post_id == post_id,
                    PostComment.is_deleted.is_(False),
                )
            )
        ).scalar_one_or_none()
        if not parent:
            raise HTTPException(status_code=404, detail="Parent comment not found")
        if await community_v2_service.has_bidirectional_block(db, user.id, parent.author_id):
            raise HTTPException(status_code=403, detail="Replying blocked between accounts.")

    comment = PostComment(
        post_id=post_id,
        author_id=user.id,
        parent_id=parent_id,
        body=body.strip(),
        media_url=media_url,
        media_type=media_type if media_url else None,
        linked_anime_id=linked_anime_row.id if linked_anime_row is not None else None,
    )
    db.add(comment)
    await db.execute(
        update(FeedPost)
        .where(FeedPost.id == post_id)
        .values(comments_count=FeedPost.comments_count + 1)
    )
    await db.commit()
    await db.refresh(comment)
    try:
        await notify_mentions_safe(db, user, comment.body, post_id=post_id, comment_id=comment.id)
    except Exception as exc:
        await db.rollback()
        logger.warning("Mention notify failed for comment %s: %s", comment.id, exc)

    return PostCommentResponse(
        id=comment.id,
        post_id=comment.post_id,
        parent_id=comment.parent_id,
        body=comment.body,
        media_url=comment.media_url,
        media_type=comment.media_type,
        linked_anime=build_linked_anime_snippet(linked_anime_row, genres=linked_genres),
        likes_count=0,
        is_deleted=False,
        created_at=comment.created_at,
        author=PostAuthorSummary(
            id=user.id,
            username=user.username,
            avatar_url=user.avatar_url,
            role=user.role,
            is_pro=bool(getattr(user, "is_pro", False)),
        ),
        replies=[],
    )


async def delete_comment(db: AsyncSession, comment_id: int, actor: User) -> None:
    comment = (
        await db.execute(select(PostComment).where(PostComment.id == comment_id))
    ).scalar_one_or_none()
    if not comment or comment.is_deleted:
        raise HTTPException(status_code=404, detail="Comment not found")
    if comment.author_id != actor.id and not _can_moderate_community(actor):
        raise HTTPException(status_code=403, detail="Not permitted to delete comment")

    res = await db.execute(
        update(PostComment)
        .where(PostComment.id == comment_id, PostComment.is_deleted.is_(False))
        .values(is_deleted=True)
    )
    if res.rowcount == 1:
        await db.execute(
            update(FeedPost)
            .where(FeedPost.id == comment.post_id)
            .values(
                comments_count=case(
                    (FeedPost.comments_count > 0, FeedPost.comments_count - 1),
                    else_=0,
                )
            )
        )
    await db.commit()


async def toggle_follow(
    db: AsyncSession,
    follower: User,
    target_user_id: int,
) -> FollowToggleResponse:
    if follower.id == target_user_id:
        raise HTTPException(status_code=400, detail="Cannot follow yourself")
    target = (
        await db.execute(
            select(User).where(User.id == target_user_id, User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=404, detail="User not found")

    existing = (
        await db.execute(
            select(UserFollow).where(
                UserFollow.follower_id == follower.id,
                UserFollow.following_id == target_user_id,
            )
        )
    ).scalar_one_or_none()

    if existing:
        await db.delete(existing)
        await db.commit()
        following = False
    else:
        from app.models.community import UserBlock

        has_block = (
            await db.execute(
                select(UserBlock.id).where(
                    or_(
                        (UserBlock.blocker_id == follower.id) & (UserBlock.blocked_id == target_user_id),
                        (UserBlock.blocker_id == target_user_id) & (UserBlock.blocked_id == follower.id),
                    )
                )
            )
        ).scalar_one_or_none()
        if has_block is not None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Cannot follow while a block is active between accounts.",
            )
        try:
            db.add(UserFollow(follower_id=follower.id, following_id=target_user_id))
            await db.commit()
            following = True
        except IntegrityError:
            await db.rollback()
            following = True

    followers_count = (
        await db.execute(
            select(func.count(UserFollow.id)).where(UserFollow.following_id == target_user_id)
        )
    ).scalar() or 0

    return FollowToggleResponse(
        user_id=target_user_id,
        following=following,
        followers_count=followers_count,
    )


_SIDEBAR_STOP_WORDS = frozenset(
    {
        "about",
        "after",
        "again",
        "anime",
        "because",
        "could",
        "episode",
        "every",
        "from",
        "have",
        "just",
        "like",
        "more",
        "really",
        "season",
        "should",
        "some",
        "that",
        "their",
        "there",
        "these",
        "they",
        "this",
        "what",
        "when",
        "where",
        "which",
        "with",
        "would",
    }
)


def _extract_sidebar_tokens(*parts: Optional[str]) -> set[str]:
    """Extract normalized topical keywords (len >= 4) from titles/excerpts."""
    tokens: set[str] = set()
    for part in parts:
        if not part:
            continue
        for tok in re.findall(r"[A-Za-z0-9]{4,}", part.casefold()):
            if tok not in _SIDEBAR_STOP_WORDS:
                tokens.add(tok)
    return tokens


async def _load_anime_genres_map(
    db: AsyncSession,
    anime_ids: list[int],
) -> dict[int, list[str]]:
    if not anime_ids:
        return {}
    rows = (
        await db.execute(
            select(AnimeGenre.anime_id, AnimeGenre.genre).where(
                AnimeGenre.anime_id.in_(list(dict.fromkeys(anime_ids)))
            )
        )
    ).all()
    out: dict[int, list[str]] = {}
    for aid, genre in rows:
        out.setdefault(aid, []).append(genre)
    return out


async def _load_viewer_sidebar_signals(
    db: AsyncSession,
    viewer: Optional[User],
) -> tuple[dict[str, float], set[int], set[int], set[int]]:
    """Return (preferred_genre_weights, watchlist_anime_ids, blocked_ids, following_ids)."""
    if not viewer:
        return {}, set(), set(), set()

    wl_rows = (
        await db.execute(
            select(Watchlist.anime_id, Watchlist.score)
            .where(Watchlist.user_id == viewer.id)
            .order_by(desc(Watchlist.score), desc(Watchlist.updated_at))
            .limit(40)
        )
    ).all()
    watchlist_ids = {aid for aid, _ in wl_rows}
    score_by_aid = {aid: float(score or 0.0) for aid, score in wl_rows}

    preferred_genres: dict[str, float] = {}
    if watchlist_ids:
        genres_map = await _load_anime_genres_map(db, list(watchlist_ids))
        for aid, genres in genres_map.items():
            weight = 1.0 + max(score_by_aid.get(aid, 0.0) - 5.0, 0.0) * 0.25
            for g in genres:
                preferred_genres[g] = preferred_genres.get(g, 0.0) + weight

    blocked_ids = await community_v2_service.get_blocked_user_ids(db, viewer.id)
    following_ids = set(
        (
            await db.execute(
                select(UserFollow.following_id).where(UserFollow.follower_id == viewer.id)
            )
        )
        .scalars()
        .all()
    )
    return preferred_genres, watchlist_ids, blocked_ids, following_ids


async def _build_trending_sidebar_anime(
    db: AsyncSession,
    *,
    context_anime_id: Optional[int],
    context_genres: list[str],
    context_tokens: set[str],
    preferred_genres: dict[str, float],
    watchlist_ids: set[int],
    limit: int,
) -> list[SidebarAnimeItem]:
    """Select and rank Trending & For You anime aligned with viewer + current post."""
    candidates_by_id: dict[int, Anime] = {}

    if context_anime_id is not None:
        ctx_anime = (
            await db.execute(
                select(Anime).where(Anime.id == context_anime_id, Anime.is_deleted.is_(False))
            )
        ).scalar_one_or_none()
        if ctx_anime:
            candidates_by_id[ctx_anime.id] = ctx_anime

    top_trending = (
        await db.execute(
            select(Anime)
            .where(Anime.is_deleted.is_(False))
            .order_by(desc(Anime.trending), desc(Anime.popularity))
            .limit(28)
        )
    ).scalars().all()
    for a in top_trending:
        candidates_by_id[a.id] = a

    seed_genres = list(dict.fromkeys([*context_genres, *sorted(preferred_genres, key=preferred_genres.get, reverse=True)[:5]]))
    if seed_genres:
        matching_ids = (
            await db.execute(
                select(AnimeGenre.anime_id)
                .where(AnimeGenre.genre.in_(seed_genres))
                .limit(120)
            )
        ).scalars().all()
        if matching_ids:
            genre_anime = (
                await db.execute(
                    select(Anime)
                    .where(Anime.id.in_(list(dict.fromkeys(matching_ids))), Anime.is_deleted.is_(False))
                    .order_by(desc(Anime.trending), desc(Anime.avg_score), desc(Anime.popularity))
                    .limit(24)
                )
            ).scalars().all()
            for a in genre_anime:
                candidates_by_id[a.id] = a

    if not candidates_by_id:
        return []

    genres_by_aid = await _load_anime_genres_map(db, list(candidates_by_id.keys()))
    context_genre_set = set(context_genres)

    scored: list[tuple[float, Anime, str]] = []
    for aid, anime in candidates_by_id.items():
        genres = genres_by_aid.get(aid, [])
        base_score = min(float(anime.trending or 0), 200.0) + float(anime.avg_score or 0.0) * 6.0 + min(float(anime.popularity or 0) / 5000.0, 20.0)
        reason = "Trending now" if (anime.trending or 0) > 0 else "Popular catalog pick"
        score = base_score

        if context_anime_id is not None and aid == context_anime_id:
            score += 500.0
            reason = "Featured in this post"
        else:
            shared_ctx = [g for g in genres if g in context_genre_set]
            if shared_ctx:
                score += 170.0 + 40.0 * len(shared_ctx)
                reason = f"Related · {shared_ctx[0]}"

            title_tokens = _extract_sidebar_tokens(anime.title_romaji, anime.title_english)
            if context_tokens and title_tokens.intersection(context_tokens):
                score += 120.0
                if not shared_ctx:
                    reason = "Matches discussion"

        user_genre_overlap = [(g, preferred_genres[g]) for g in genres if g in preferred_genres]
        if user_genre_overlap:
            user_genre_overlap.sort(key=lambda item: item[1], reverse=True)
            score += sum(min(w, 4.0) * 35.0 for _, w in user_genre_overlap)
            if reason in ("Trending now", "Popular catalog pick"):
                reason = f"For you · {user_genre_overlap[0][0]}"

        if aid in watchlist_ids and aid != context_anime_id:
            score -= 10.0

        scored.append((score, anime, reason))

    scored.sort(key=lambda item: item[0], reverse=True)
    result: list[SidebarAnimeItem] = []
    for _, anime, reason in scored[:limit]:
        result.append(
            SidebarAnimeItem(
                id=anime.id,
                title_romaji=anime.title_romaji,
                title_english=anime.title_english,
                cover_image_large=anime.cover_image_large,
                cover_image_medium=anime.cover_image_medium,
                format=anime.format,
                episodes=anime.episodes,
                avg_score=anime.avg_score,
                trending=anime.trending or 0,
                genres=genres_by_aid.get(anime.id, [])[:3],
                reason=reason,
            )
        )
    return result


async def _build_suggested_sidebar_posts(
    db: AsyncSession,
    viewer: Optional[User],
    *,
    current_post: Optional[FeedPost],
    context_genres: list[str],
    context_tokens: set[str],
    preferred_genres: dict[str, float],
    blocked_ids: set[int],
    following_ids: set[int],
    limit: int,
) -> list[FeedPostCardResponse]:
    """Select and rank Suggested Posts aligned with current post + viewer taste."""
    stmt = (
        select(FeedPost)
        .options(*FEED_POST_LOAD_OPTIONS)
        .execution_options(populate_existing=True)
        .where(FeedPost.status == "published")
    )
    if current_post is not None:
        stmt = stmt.where(FeedPost.id != current_post.id)
    if blocked_ids:
        stmt = stmt.where(~FeedPost.author_id.in_(blocked_ids))

    stmt = stmt.order_by(
        desc(FeedPost.likes_count * 3 + FeedPost.reposts_count * 4 + FeedPost.comments_count * 2),
        desc(FeedPost.created_at),
    ).limit(45)

    candidates = (await db.execute(stmt)).scalars().all()
    if not candidates:
        return []

    candidate_aids = [p.linked_anime_id for p in candidates if p.linked_anime_id is not None]
    genres_by_aid = await _load_anime_genres_map(db, candidate_aids)
    context_genre_set = set(context_genres)
    now = datetime.now(timezone.utc)

    scored: list[tuple[float, FeedPost]] = []
    for post in candidates:
        age_hours = 0.0
        created = post.created_at
        if created is not None:
            if created.tzinfo is None:
                created = created.replace(tzinfo=timezone.utc)
            age_hours = max((now - created).total_seconds() / 3600.0, 0.0)

        engagement = (
            float(post.likes_count or 0) * 3.0
            + float(post.reposts_count or 0) * 4.0
            + float(post.comments_count or 0) * 2.5
            + float(post.bookmarks_count or 0) * 2.0
        )
        freshness = max(48.0 - min(age_hours, 48.0), 0.0) * 0.6
        score = engagement + freshness

        if current_post is not None:
            if (
                current_post.linked_anime_id is not None
                and post.linked_anime_id == current_post.linked_anime_id
            ):
                score += 140.0
            if (
                current_post.category_tag
                and post.category_tag == current_post.category_tag
            ):
                score += 45.0
            if post.post_type == current_post.post_type:
                score += 20.0
            cand_genres = genres_by_aid.get(post.linked_anime_id or -1, [])
            score += 28.0 * len(context_genre_set.intersection(cand_genres))
            if context_tokens:
                cand_tokens = _extract_sidebar_tokens(post.title, post.body)
                score += 14.0 * min(len(context_tokens.intersection(cand_tokens)), 4)

        if post.author_id in following_ids:
            score += 40.0
        if post.linked_anime_id is not None and preferred_genres:
            for g in genres_by_aid.get(post.linked_anime_id, []):
                if g in preferred_genres:
                    score += min(preferred_genres[g], 3.0) * 18.0

        scored.append((score, post))

    scored.sort(key=lambda item: item[0], reverse=True)
    selected = [post for _, post in scored[:limit]]

    post_ids = [p.id for p in selected]
    author_ids = list({p.author_id for p in selected})
    anime_ids = [p.linked_anime_id for p in selected if p.linked_anime_id is not None]
    interaction_map, viewer_following_ids = await _viewer_maps(db, viewer, post_ids, author_ids)
    polls_map = await community_v2_service.load_polls_for_posts(db, post_ids, viewer)
    genres_map = await _load_anime_genres_map(db, anime_ids)

    return [
        _to_card_response(
            p,
            interaction_map.get(p.id, {}),
            p.author_id in viewer_following_ids,
            viewer=viewer,
            polls=polls_map.get(p.id, []),
            anime_genres_map=genres_map,
        )
        for p in selected
    ]


async def get_community_sidebar(
    db: AsyncSession,
    viewer: Optional[User],
    post_id: Optional[int] = None,
    trending_limit: int = 6,
    posts_limit: int = 5,
) -> CommunitySidebarResponse:
    """Return personalized Trending Anime + Suggested Posts for the 3-column desktop layout."""
    current_post: Optional[FeedPost] = None
    context_genres: list[str] = []
    context_tokens: set[str] = set()

    if post_id is not None:
        current_post = (
            await db.execute(
                select(FeedPost)
                .options(selectinload(FeedPost.linked_anime))
                .execution_options(populate_existing=True)
                .where(FeedPost.id == post_id)
            )
        ).scalar_one_or_none()
        if current_post is not None:
            can_read = current_post.status == "published" or (
                viewer is not None
                and (viewer.id == current_post.author_id or _can_moderate_community(viewer))
            )
            if not can_read:
                current_post = None

    if current_post is not None:
        if current_post.linked_anime_id is not None:
            genres_map = await _load_anime_genres_map(db, [current_post.linked_anime_id])
            context_genres = genres_map.get(current_post.linked_anime_id, [])
        linked_title = (
            current_post.linked_anime.title_english or current_post.linked_anime.title_romaji
            if current_post.linked_anime
            else None
        )
        context_tokens = _extract_sidebar_tokens(
            current_post.title,
            current_post.body,
            linked_title,
        )

    preferred_genres, watchlist_ids, blocked_ids, following_ids = (
        await _load_viewer_sidebar_signals(db, viewer)
    )

    trending_anime = await _build_trending_sidebar_anime(
        db,
        context_anime_id=current_post.linked_anime_id if current_post else None,
        context_genres=context_genres,
        context_tokens=context_tokens,
        preferred_genres=preferred_genres,
        watchlist_ids=watchlist_ids,
        limit=trending_limit,
    )
    suggested_posts = await _build_suggested_sidebar_posts(
        db,
        viewer,
        current_post=current_post,
        context_genres=context_genres,
        context_tokens=context_tokens,
        preferred_genres=preferred_genres,
        blocked_ids=blocked_ids,
        following_ids=following_ids,
        limit=posts_limit,
    )
    return CommunitySidebarResponse(
        trending_anime=trending_anime,
        suggested_posts=suggested_posts,
    )
