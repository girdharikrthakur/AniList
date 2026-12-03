import json
import logging
import math
import re
from datetime import datetime, timezone
from typing import Any, Optional
from fastapi import HTTPException, status
from sqlalchemy import case, desc, func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.models.anime import Anime
from app.models.community import FeedPost, PostComment, PostInteraction, UserFollow
from app.models.user import User
from app.schemas.community import (
    FeedPostCardResponse,
    FeedPostPaginationResponse,
    FollowToggleResponse,
    InteractionToggleResponse,
    LinkedAnimeSnippet,
    PostAuthorSummary,
    PostCommentResponse,
    PostCreateRequest,
    PostDetailResponse,
    PostReviewRequest,
    PostStyleSchema,
    PostUpdateRequest,
)

logger = logging.getLogger("anitrack.community")

PUBLISH_AUTHORITY_ROLES = {"moderator", "admin", "super_admin"}
EDITORIAL_AUTHOR_ROLES = {"catalog_editor", "moderator", "admin", "super_admin"}
SOCIAL_SAFE_BLOCK_TYPES = frozenset({"paragraph", "image", "youtube", "spoiler", "quote", "anime_card"})
_VALID_POST_STATUSES = frozenset({"published", "draft", "pending_review", "rejected", "all"})

_YT_REGEX = re.compile(
    r"^https?://(?:www\.|m\.)?(?:youtube\.com/(?:watch\?.*v=|embed/|shorts/|live/)|youtu\.be/)([A-Za-z0-9_-]{11})"
)


def _can_moderate_community(user: User) -> bool:
    return user.role in PUBLISH_AUTHORITY_ROLES or "posts:moderate" in user.permissions


def _can_publish_editorial(user: User) -> bool:
    return user.role in EDITORIAL_AUTHOR_ROLES or "posts:publish" in user.permissions


def _can_view_non_public(user: User) -> bool:
    return _can_moderate_community(user) or _can_publish_editorial(user)


def _validate_social_post_blocks(user: User, blocks: list[dict[str, Any]]) -> None:
    """Restrict rich editorial block types to staff or users with posts:publish permission."""
    if _can_publish_editorial(user):
        return
    image_count = 0
    for blk in blocks:
        btype = str(blk.get("type") or "").strip().lower()
        if btype not in SOCIAL_SAFE_BLOCK_TYPES:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Rich editorial blocks require posts:publish permission or a staff editorial role.",
            )
        if btype == "image":
            image_count += 1
    if image_count > 4:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Social posts support up to 4 attached images.",
        )


def _escape_like(value: str) -> str:
    return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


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
) -> FeedPostCardResponse:
    blocks = _parse_json_list(post.content_blocks_json)
    style = _parse_style(post.style_json)
    author = PostAuthorSummary(
        id=post.author.id,
        username=post.author.username,
        avatar_url=post.author.avatar_url,
        role=post.author.role,
    )
    linked = None
    if post.linked_anime is not None:
        linked = LinkedAnimeSnippet(
            id=post.linked_anime.id,
            title_romaji=post.linked_anime.title_romaji,
            title_english=post.linked_anime.title_english,
            cover_image_large=post.linked_anime.cover_image_large,
            format=post.linked_anime.format,
            avg_score=post.linked_anime.avg_score,
        )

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
    )


async def list_posts(
    db: AsyncSession,
    viewer: Optional[User],
    post_type: Optional[str] = None,
    sort: str = "latest",
    tag: Optional[str] = None,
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
        filters.append(FeedPost.category_tag.ilike(tag.strip()))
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

    total = (
        await db.execute(select(func.count(FeedPost.id)).where(*filters))
    ).scalar() or 0
    total_pages = max(1, math.ceil(total / per_page))

    stmt = select(FeedPost).where(*filters)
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
    interaction_map, following_ids = await _viewer_maps(db, viewer, post_ids, author_ids)

    cards = [
        _to_card_response(
            p,
            interaction_map.get(p.id, {}),
            p.author_id in following_ids,
            viewer=viewer,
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
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    if post.status != "published":
        is_staff = viewer is not None and _can_view_non_public(viewer)
        if viewer is None or (viewer.id != post.author_id and not is_staff):
            raise HTTPException(status_code=404, detail="Post not found")

    interaction_map, following_ids = await _viewer_maps(db, viewer, [post.id], [post.author_id])
    card = _to_card_response(
        post,
        interaction_map.get(post.id, {}),
        post.author_id in following_ids,
        viewer=viewer,
    )

    root_comments = (
        await db.execute(
            select(PostComment)
            .where(PostComment.post_id == post.id, PostComment.parent_id.is_(None))
            .order_by(PostComment.created_at.asc(), PostComment.id.asc())
            .offset(comment_offset)
            .limit(comment_limit)
        )
    ).scalars().all()

    raw_comments: list[PostComment] = list(root_comments)
    frontier_ids = [c.id for c in root_comments]
    for _ in range(4):
        if not frontier_ids:
            break
        children = (
            await db.execute(
                select(PostComment)
                .where(PostComment.post_id == post.id, PostComment.parent_id.in_(frontier_ids))
                .order_by(PostComment.created_at.asc(), PostComment.id.asc())
            )
        ).scalars().all()
        if not children:
            break
        raw_comments.extend(children)
        frontier_ids = [c.id for c in children]

    by_id: dict[int, PostCommentResponse] = {}
    top_level: list[PostCommentResponse] = []
    for c in raw_comments:
        node = PostCommentResponse(
            id=c.id,
            post_id=c.post_id,
            parent_id=c.parent_id,
            body="[deleted comment]" if c.is_deleted else c.body,
            likes_count=0 if c.is_deleted else c.likes_count,
            is_deleted=c.is_deleted,
            created_at=c.created_at,
            author=PostAuthorSummary(
                id=c.author.id,
                username="[deleted]" if c.is_deleted else c.author.username,
                avatar_url=None if c.is_deleted else c.author.avatar_url,
                role=c.author.role,
            ),
            replies=[],
        )
        by_id[node.id] = node

    for node in by_id.values():
        if node.parent_id and node.parent_id in by_id:
            by_id[node.parent_id].replies.append(node)
        elif node.parent_id is None:
            top_level.append(node)

    def _prune_deleted_leaves(nodes: list[PostCommentResponse], depth: int = 0) -> list[PostCommentResponse]:
        if depth > 6:
            return [n for n in nodes if not n.is_deleted]
        kept: list[PostCommentResponse] = []
        for n in nodes:
            n.replies = _prune_deleted_leaves(n.replies, depth + 1)
            if not n.is_deleted or n.replies:
                kept.append(n)
        return kept

    top_level = _prune_deleted_leaves(top_level)

    full_body = post.body or _build_excerpt("", card.content_blocks, max_len=10000)
    return PostDetailResponse(
        **card.model_dump(),
        body=full_body,
        comments=top_level,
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
    clean_title = payload.title.strip() if payload.title else None
    clean_title = clean_title or None
    plain_body = payload.body.strip()
    if not plain_body and blocks:
        plain_body = _build_excerpt("", blocks, max_len=5000)
    if not clean_title and not plain_body and not blocks:
        raise HTTPException(status_code=400, detail="Post cannot be empty")

    if payload.linked_anime_id is not None:
        anime_exists = (
            await db.execute(select(Anime.id).where(Anime.id == payload.linked_anime_id))
        ).scalar_one_or_none()
        if not anime_exists:
            raise HTTPException(status_code=404, detail="Linked anime not found")

    is_pinned = payload.is_pinned if can_publish_editorial else False
    effective_style = payload.style.model_dump() if can_publish_editorial else PostStyleSchema().model_dump()
    effective_source_name = (
        payload.source_name.strip() if can_publish_editorial and payload.source_name else None
    )
    effective_source_url = (
        payload.source_url.strip() if can_publish_editorial and payload.source_url else None
    )

    # Content Verification & Approval Pipeline:
    # Senior publishing roles (moderator, admin, super_admin) or users with "posts:publish" can publish directly.
    # Regular users, analysts, and junior editors default to "pending_review" (or "draft" if requested).
    requested_status = payload.status
    if requested_status == "draft":
        effective_status = "draft"
        reviewer_id = None
        reviewed_at = None
        review_notes = None
    elif author.role in PUBLISH_AUTHORITY_ROLES or "posts:publish" in author.permissions:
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
    db.add(post)
    await db.commit()
    await db.refresh(post)
    if post.status == "published" and payload.notify_subscribers:
        try:
            from app.services.notification_service import NotificationService

            await NotificationService.notify_published_post(
                db, post, notify_subscribers=True
            )
        except Exception:
            pass
    return await get_post_detail(db, post.id, author)


async def update_post(
    db: AsyncSession,
    post_id: int,
    actor: User,
    payload: PostUpdateRequest,
) -> PostDetailResponse:
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    can_moderate = _can_moderate_community(actor)
    can_publish_editorial = _can_publish_editorial(actor)
    if post.author_id != actor.id and not can_moderate:
        raise HTTPException(status_code=403, detail="Not permitted to edit this post")
    if post.post_type == "news" and not can_publish_editorial and not can_moderate:
        raise HTTPException(status_code=403, detail="Only staff/editors can edit official News articles")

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
            await db.execute(select(Anime.id).where(Anime.id == updates["linked_anime_id"]))
        ).scalar_one_or_none()
        if not anime_exists:
            raise HTTPException(status_code=404, detail="Linked anime not found")

    next_blocks = _parse_json_list(post.content_blocks_json)
    if "content_blocks" in updates and updates["content_blocks"] is not None:
        next_blocks = _normalize_blocks(updates.pop("content_blocks"))
        _validate_social_post_blocks(actor, next_blocks)
        post.content_blocks_json = json.dumps(next_blocks)
        if not updates.get("body") and not post.body:
            post.body = _build_excerpt("", next_blocks, max_len=5000)

    next_title = updates["title"] if "title" in updates else post.title
    next_body = updates["body"] if "body" in updates else post.body
    if not next_title and not (next_body or "").strip() and not next_blocks:
        raise HTTPException(status_code=400, detail="Post cannot be empty")

    if "style" in updates and updates["style"] is not None:
        style_val = updates.pop("style")
        if can_publish_editorial:
            post.style_json = json.dumps(style_val)
    if not can_publish_editorial:
        updates.pop("source_name", None)
        updates.pop("source_url", None)
    if "is_pinned" in updates:
        if not can_moderate or updates["is_pinned"] is None:
            updates.pop("is_pinned")

    # Strict Separation of Duties (Maker != Checker) on content modifications:
    # An author cannot self-publish or self-approve their own submission via update_post,
    # and only users with moderation authority can publish someone else's post.
    is_author = actor.id == post.author_id
    actor_has_authority = ((not is_author) and can_moderate) or (actor.role == "super_admin")

    if not actor_has_authority:
        if updates.get("status") == "draft":
            pass
        elif updates.get("status") == "published" or post.status == "published":
            updates["status"] = "pending_review"
        elif "status" in updates and updates["status"] not in ("draft", "pending_review"):
            updates["status"] = "pending_review"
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
    if post.status == "published" and updates.get("notify_subscribers", True) is True:
        if updates.get("status") == "published":
            try:
                from app.services.notification_service import NotificationService

                await NotificationService.notify_published_post(
                    db, post, notify_subscribers=True
                )
            except Exception as exc:
                logger.warning("Post notification fanout failed for post %s: %s", post.id, exc)
                await db.rollback()
    return await get_post_detail(db, post.id, actor)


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
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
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
            pass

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
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    can_moderate = _can_moderate_community(actor)
    if post.author_id != actor.id and not can_moderate:
        raise HTTPException(status_code=403, detail="Not permitted to delete this post")
    await db.delete(post)
    await db.commit()


async def toggle_interaction(
    db: AsyncSession,
    post_id: int,
    user: User,
    kind: str,
    reaction_type: str = "heart",
) -> InteractionToggleResponse:
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if not post or post.status != "published":
        raise HTTPException(status_code=404, detail="Post not found")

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
            await db.delete(existing)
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
) -> PostCommentResponse:
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if not post or post.status != "published":
        raise HTTPException(status_code=404, detail="Post not found")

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

    comment = PostComment(
        post_id=post_id,
        author_id=user.id,
        parent_id=parent_id,
        body=body.strip(),
    )
    db.add(comment)
    post.comments_count += 1
    await db.commit()
    await db.refresh(comment)

    return PostCommentResponse(
        id=comment.id,
        post_id=comment.post_id,
        parent_id=comment.parent_id,
        body=comment.body,
        likes_count=0,
        is_deleted=False,
        created_at=comment.created_at,
        author=PostAuthorSummary(
            id=user.id,
            username=user.username,
            avatar_url=user.avatar_url,
            role=user.role,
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
    target = (await db.execute(select(User).where(User.id == target_user_id))).scalar_one_or_none()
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
