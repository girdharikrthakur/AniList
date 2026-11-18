import json
import math
import re
from datetime import datetime, timezone
from typing import Any, Optional
from fastapi import HTTPException, status
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.dependencies import ADMIN_ROLES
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
    PostStyleSchema,
    PostUpdateRequest,
)

_YT_REGEX = re.compile(
    r"(?:youtube\.com/(?:watch\?.*v=|embed/|shorts/|live/)|youtu\.be/)([A-Za-z0-9_-]{11})"
)


def extract_youtube_id(url_or_id: Optional[str]) -> Optional[str]:
    if not url_or_id:
        return None
    raw = url_or_id.strip()
    if re.fullmatch(r"[A-Za-z0-9_-]{11}", raw):
        return raw
    match = _YT_REGEX.search(raw)
    return match.group(1) if match else None


def _normalize_blocks(blocks: list[dict[str, Any]]) -> list[dict[str, Any]]:
    normalized: list[dict[str, Any]] = []
    for idx, blk in enumerate(blocks):
        if not isinstance(blk, dict):
            continue
        item = dict(blk)
        item.setdefault("id", f"blk_{idx}")
        if item.get("type") == "youtube":
            vid = extract_youtube_id(item.get("video_id") or item.get("url"))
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
            if btype in ("paragraph", "heading", "quote", "callout") and blk.get("text"):
                parts.append(str(blk["text"]).strip())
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
    include_drafts: bool = False,
    page: int = 1,
    per_page: int = 20,
) -> FeedPostPaginationResponse:
    filters = []
    if include_drafts and viewer is not None:
        filters.append(FeedPost.author_id == viewer.id)
        filters.append(FeedPost.status == "draft")
    else:
        filters.append(FeedPost.status == "published")

    if post_type in ("news", "social"):
        filters.append(FeedPost.post_type == post_type)
    if tag and tag.lower() != "all":
        filters.append(FeedPost.category_tag.ilike(tag))
    if author_id:
        filters.append(FeedPost.author_id == author_id)
    if q and q.strip():
        like = f"%{q.strip()}%"
        filters.append(or_(FeedPost.title.ilike(like), FeedPost.body.ilike(like)))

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
    if post.status == "draft":
        if viewer is None or (viewer.id != post.author_id and viewer.role not in ADMIN_ROLES):
            raise HTTPException(status_code=404, detail="Post not found")

    interaction_map, following_ids = await _viewer_maps(db, viewer, [post.id], [post.author_id])
    card = _to_card_response(post, interaction_map.get(post.id, {}), post.author_id in following_ids)

    raw_comments = (
        await db.execute(
            select(PostComment)
            .where(PostComment.post_id == post.id)
            .order_by(PostComment.created_at.asc())
            .offset(comment_offset)
            .limit(comment_limit)
        )
    ).scalars().all()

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
        else:
            top_level.append(node)

    def _prune_deleted_leaves(nodes: list[PostCommentResponse]) -> list[PostCommentResponse]:
        kept: list[PostCommentResponse] = []
        for n in nodes:
            n.replies = _prune_deleted_leaves(n.replies)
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
    can_publish_editorial = author.role in ADMIN_ROLES or "posts:publish" in author.permissions
    if payload.post_type == "news" and not can_publish_editorial:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only staff/editors can publish official News articles",
        )

    blocks = _normalize_blocks(payload.content_blocks)
    plain_body = payload.body.strip()
    if not plain_body and blocks:
        plain_body = _build_excerpt("", blocks, max_len=5000)
    if not payload.title and not plain_body and not blocks:
        raise HTTPException(status_code=400, detail="Post cannot be empty")

    if payload.linked_anime_id is not None:
        anime_exists = (
            await db.execute(select(Anime.id).where(Anime.id == payload.linked_anime_id))
        ).scalar_one_or_none()
        if not anime_exists:
            raise HTTPException(status_code=404, detail="Linked anime not found")

    is_pinned = payload.is_pinned if can_publish_editorial else False

    post = FeedPost(
        author_id=author.id,
        post_type=payload.post_type,
        status=payload.status,
        title=payload.title.strip() if payload.title else None,
        body=plain_body,
        content_blocks_json=json.dumps(blocks),
        style_json=json.dumps(payload.style.model_dump()),
        cover_image_url=payload.cover_image_url.strip() if payload.cover_image_url else None,
        category_tag=payload.category_tag.strip() or "Discussion",
        source_name=payload.source_name.strip() if payload.source_name else None,
        source_url=payload.source_url.strip() if payload.source_url else None,
        linked_anime_id=payload.linked_anime_id,
        is_pinned=is_pinned,
    )
    db.add(post)
    await db.commit()
    await db.refresh(post)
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
    if post.author_id != actor.id and actor.role not in ADMIN_ROLES:
        raise HTTPException(status_code=403, detail="Not permitted to edit this post")

    updates = payload.model_dump(exclude_unset=True)
    for non_null_col in ("status", "body", "category_tag"):
        if non_null_col in updates and updates[non_null_col] is None:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Field '{non_null_col}' cannot be null",
            )

    if "linked_anime_id" in updates and updates["linked_anime_id"] is not None:
        anime_exists = (
            await db.execute(select(Anime.id).where(Anime.id == updates["linked_anime_id"]))
        ).scalar_one_or_none()
        if not anime_exists:
            raise HTTPException(status_code=404, detail="Linked anime not found")

    if "content_blocks" in updates and updates["content_blocks"] is not None:
        blocks = _normalize_blocks(updates.pop("content_blocks"))
        post.content_blocks_json = json.dumps(blocks)
        if not updates.get("body") and not post.body:
            post.body = _build_excerpt("", blocks, max_len=5000)
    if "style" in updates and updates["style"] is not None:
        style_val = updates.pop("style")
        post.style_json = json.dumps(style_val)
    if "is_pinned" in updates:
        if actor.role not in ADMIN_ROLES or updates["is_pinned"] is None:
            updates.pop("is_pinned")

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
    return await get_post_detail(db, post.id, actor)


async def delete_post(db: AsyncSession, post_id: int, actor: User) -> None:
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="Post not found")
    can_moderate = actor.role in ADMIN_ROLES or "posts:moderate" in actor.permissions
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
        else:
            await db.delete(existing)
            if kind == "like":
                post.likes_count = max(0, post.likes_count - 1)
            elif kind == "bookmark":
                post.bookmarks_count = max(0, post.bookmarks_count - 1)
            elif kind == "repost":
                post.reposts_count = max(0, post.reposts_count - 1)
    else:
        db.add(
            PostInteraction(
                post_id=post_id,
                user_id=user.id,
                kind=kind,
                reaction_type=reaction_type,
            )
        )
        if kind == "like":
            post.likes_count += 1
        elif kind == "bookmark":
            post.bookmarks_count += 1
        elif kind == "repost":
            post.reposts_count += 1

    await db.commit()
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
    if comment.author_id != actor.id and actor.role not in ADMIN_ROLES:
        raise HTTPException(status_code=403, detail="Not permitted to delete comment")

    comment.is_deleted = True
    post = (
        await db.execute(select(FeedPost).where(FeedPost.id == comment.post_id))
    ).scalar_one_or_none()
    if post:
        post.comments_count = max(0, post.comments_count - 1)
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
        following = False
    else:
        db.add(UserFollow(follower_id=follower.id, following_id=target_user_id))
        following = True
    await db.commit()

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
