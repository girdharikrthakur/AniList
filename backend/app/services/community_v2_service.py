import json
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Optional
from fastapi import HTTPException, status
from sqlalchemy import case, delete, desc, func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.db.query_utils import escape_like
from app.models.admin import AdminAuditLog, SystemSetting
from app.models.community import (
    CommunityPoll,
    CommunityPollOption,
    CommunityPollVote,
    CommunityTierList,
    CommunityTierListComment,
    CommunityTierListInteraction,
    FeedPost,
    PostComment,
    PostCommentLike,
    PostInteraction,
    UserBlock,
    UserFollow,
    WatchPartyRoom,
)
from app.models.user import User
from app.schemas.community import (
    AdminCommentModItem,
    AdminTierListModUpdate,
    BlockedUserItem,
    CommentLikeResponse,
    CommentPinResponse,
    PaginatedCommentsResponse,
    PollCreateRequest,
    PollOptionResponse,
    PollResponse,
    PollVoteRequest,
    PostAuthorSummary,
    PostCommentResponse,
    PublicCreatorProfileResponse,
    TierListCommentResponse,
    TierListInteractionResponse,
    UserBlockStatusResponse,
)
from app.services.watch_party_ws_manager import watch_party_ws_manager


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _as_aware_utc(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


async def _get_setting_value(db: AsyncSession, key: str, default: Any) -> Any:
    row = (await db.execute(select(SystemSetting.value_json).where(SystemSetting.key == key))).scalar_one_or_none()
    if row is None:
        return default
    try:
        return json.loads(row)
    except Exception:
        return default


async def is_flag_enabled(db: AsyncSession, key: str, default: bool = True) -> bool:
    val = await _get_setting_value(db, key, default)
    if isinstance(val, bool):
        return val
    return default


async def get_int_setting(db: AsyncSession, key: str, default: int = 15) -> int:
    val = await _get_setting_value(db, key, default)
    if isinstance(val, bool):
        return default
    if isinstance(val, int):
        return max(0, val)
    return default


async def get_blocked_user_ids(db: AsyncSession, viewer_id: Optional[int]) -> set[int]:
    if not viewer_id:
        return set()
    rows = (
        await db.execute(
            select(UserBlock.blocker_id, UserBlock.blocked_id).where(
                or_(UserBlock.blocker_id == viewer_id, UserBlock.blocked_id == viewer_id)
            )
        )
    ).all()
    blocked: set[int] = set()
    for blocker_id, blocked_id in rows:
        if blocker_id != viewer_id:
            blocked.add(int(blocker_id))
        if blocked_id != viewer_id:
            blocked.add(int(blocked_id))
    return blocked


async def has_bidirectional_block(
    db: AsyncSession,
    user_a: Optional[int],
    user_b: Optional[int],
) -> bool:
    if not user_a or not user_b or user_a == user_b:
        return False
    row = (
        await db.execute(
            select(UserBlock.id).where(
                or_(
                    (UserBlock.blocker_id == user_a) & (UserBlock.blocked_id == user_b),
                    (UserBlock.blocker_id == user_b) & (UserBlock.blocked_id == user_a),
                )
            )
        )
    ).scalar_one_or_none()
    return row is not None


async def get_liked_comment_ids(
    db: AsyncSession,
    viewer_id: Optional[int],
    comment_ids: list[int],
) -> set[int]:
    if not viewer_id or not comment_ids:
        return set()
    rows = (
        await db.execute(
            select(PostCommentLike.comment_id).where(
                PostCommentLike.user_id == viewer_id,
                PostCommentLike.comment_id.in_(comment_ids),
            )
        )
    ).scalars().all()
    return set(rows)


def _serialize_poll(
    poll: CommunityPoll,
    viewer_option_ids: list[int],
    viewer: Optional[User],
) -> PollResponse:
    now = _utcnow()
    closes = _as_aware_utc(poll.closes_at)
    is_closed = closes is not None and closes <= now
    is_author_or_mod = viewer is not None and (
        viewer.id == poll.author_id
        or viewer.role in {"moderator", "admin", "super_admin"}
    )
    results_visible = (
        (not poll.blind_until_voted)
        or is_closed
        or bool(viewer_option_ids)
        or is_author_or_mod
    )
    total = max(0, int(poll.total_votes or 0))
    options_out: list[PollOptionResponse] = []
    for opt in sorted(poll.options, key=lambda o: (o.sort_order, o.id)):
        count = max(0, int(opt.votes_count or 0))
        pct = round((count / total) * 100.0, 1) if (results_visible and total > 0) else (0.0 if results_visible else None)
        options_out.append(
            PollOptionResponse(
                id=opt.id,
                label=opt.label,
                sort_order=opt.sort_order,
                votes_count=count if results_visible else None,
                percentage=pct,
            )
        )
    return PollResponse(
        id=poll.id,
        post_id=poll.post_id,
        question=poll.question,
        allow_multiple=bool(poll.allow_multiple),
        blind_until_voted=bool(poll.blind_until_voted),
        closes_at=closes,
        is_closed=is_closed,
        total_votes=total if results_visible else None,
        viewer_voted_option_ids=viewer_option_ids,
        results_visible=results_visible,
        options=options_out,
        created_at=poll.created_at,
    )


async def load_polls_for_posts(
    db: AsyncSession,
    post_ids: list[int],
    viewer: Optional[User],
) -> dict[int, list[PollResponse]]:
    if not post_ids:
        return {}
    polls = (
        await db.execute(
            select(CommunityPoll)
            .options(selectinload(CommunityPoll.options))
            .execution_options(populate_existing=True)
            .where(CommunityPoll.post_id.in_(post_ids))
            .order_by(CommunityPoll.created_at.asc())
        )
    ).scalars().all()
    if not polls:
        return {}

    poll_ids = [p.id for p in polls]
    votes_by_poll: dict[str, list[int]] = {}
    if viewer is not None:
        vote_rows = (
            await db.execute(
                select(CommunityPollVote.poll_id, CommunityPollVote.option_id).where(
                    CommunityPollVote.user_id == viewer.id,
                    CommunityPollVote.poll_id.in_(poll_ids),
                )
            )
        ).all()
        for pid, oid in vote_rows:
            votes_by_poll.setdefault(pid, []).append(oid)

    out: dict[int, list[PollResponse]] = {}
    for poll in polls:
        if poll.post_id is None:
            continue
        out.setdefault(poll.post_id, []).append(
            _serialize_poll(poll, votes_by_poll.get(poll.id, []), viewer)
        )
    return out


async def create_poll_for_post(
    db: AsyncSession,
    post_id: int,
    author: User,
    payload: PollCreateRequest,
    *,
    blocked_terms: list[str],
    commit: bool = True,
) -> PollResponse:
    if not await is_flag_enabled(db, "community_polls_enabled", True):
        raise HTTPException(status_code=403, detail="Community polls are currently disabled by an administrator.")

    seen_labels: set[str] = set()
    clean_labels: list[str] = []
    for opt in payload.options:
        lbl = opt.label.strip()
        if not lbl:
            continue
        if lbl.casefold() in seen_labels:
            continue
        seen_labels.add(lbl.casefold())
        clean_labels.append(lbl[:120])

    if len(clean_labels) < 2:
        raise HTTPException(status_code=422, detail="Polls require at least 2 distinct options.")

    combined = "\n".join([payload.question, *clean_labels]).casefold()
    for term in blocked_terms:
        if term.casefold() in combined:
            raise HTTPException(
                status_code=422,
                detail=f"Poll contains blocked text ('{term}') and cannot be created.",
            )

    closes = _as_aware_utc(payload.closes_at)
    if closes is not None and closes <= _utcnow():
        raise HTTPException(status_code=422, detail="Poll closing time must be in the future.")

    poll = CommunityPoll(
        id=f"poll_{uuid.uuid4().hex[:10]}",
        post_id=post_id,
        author_id=author.id,
        question=payload.question.strip(),
        allow_multiple=bool(payload.allow_multiple),
        blind_until_voted=bool(payload.blind_until_voted),
        closes_at=closes,
        total_votes=0,
    )
    db.add(poll)
    await db.flush()
    for idx, label in enumerate(clean_labels):
        db.add(
            CommunityPollOption(
                poll_id=poll.id,
                label=label,
                sort_order=idx,
                votes_count=0,
            )
        )
    if commit:
        await db.commit()
    else:
        await db.flush()
    poll = (
        await db.execute(
            select(CommunityPoll)
            .options(selectinload(CommunityPoll.options))
            .execution_options(populate_existing=True)
            .where(CommunityPoll.id == poll.id)
        )
    ).scalar_one()
    return _serialize_poll(poll, [], author)


async def vote_poll(
    db: AsyncSession,
    poll_id: str,
    user: User,
    payload: PollVoteRequest,
) -> PollResponse:
    if not await is_flag_enabled(db, "community_polls_enabled", True):
        raise HTTPException(status_code=403, detail="Community polls are currently disabled by an administrator.")

    user_id = int(user.id)
    viewer_role = str(user.role or "user")
    viewer_snapshot = User(id=user_id, role=viewer_role, username=user.username)
    poll = (
        await db.execute(
            select(CommunityPoll)
            .options(selectinload(CommunityPoll.options))
            .execution_options(populate_existing=True)
            .where(CommunityPoll.id == poll_id)
            .with_for_update()
        )
    ).scalar_one_or_none()
    if poll is None:
        raise HTTPException(status_code=404, detail="Poll not found")
    if await has_bidirectional_block(db, user_id, poll.author_id):
        raise HTTPException(status_code=403, detail="Interaction blocked between accounts.")

    closes = _as_aware_utc(poll.closes_at)
    if closes is not None and closes <= _utcnow():
        raise HTTPException(status_code=409, detail="This poll has already closed.")

    valid_option_ids = {opt.id for opt in poll.options}
    selected_ids = list(dict.fromkeys(payload.option_ids))
    if not selected_ids or not all(oid in valid_option_ids for oid in selected_ids):
        raise HTTPException(status_code=422, detail="Invalid poll option selected.")
    if not poll.allow_multiple and len(selected_ids) > 1:
        raise HTTPException(status_code=422, detail="This poll allows only a single choice.")

    new_ids = set(selected_ids)
    single_slot_val = 0 if not poll.allow_multiple else None
    poll_id_val = str(poll.id)

    for attempt in range(2):
        existing_votes = (
            await db.execute(
                select(CommunityPollVote).where(
                    CommunityPollVote.poll_id == poll_id_val,
                    CommunityPollVote.user_id == user_id,
                )
            )
        ).scalars().all()
        old_ids = {v.option_id for v in existing_votes}
        if old_ids == new_ids:
            return _serialize_poll(poll, list(new_ids), viewer_snapshot)

        removed_ids = old_ids - new_ids
        added_ids = new_ids - old_ids
        try:
            for oid in removed_ids:
                del_res = await db.execute(
                    delete(CommunityPollVote).where(
                        CommunityPollVote.poll_id == poll_id_val,
                        CommunityPollVote.user_id == user_id,
                        CommunityPollVote.option_id == oid,
                    )
                )
                if del_res.rowcount == 1:
                    await db.execute(
                        update(CommunityPollOption)
                        .where(CommunityPollOption.id == oid)
                        .values(
                            votes_count=case(
                                (CommunityPollOption.votes_count > 0, CommunityPollOption.votes_count - 1),
                                else_=0,
                            )
                        )
                    )
            for oid in added_ids:
                db.add(
                    CommunityPollVote(
                        poll_id=poll_id_val,
                        option_id=oid,
                        user_id=user_id,
                        single_slot=single_slot_val,
                    )
                )
            await db.flush()
            if added_ids:
                await db.execute(
                    update(CommunityPollOption)
                    .where(CommunityPollOption.id.in_(list(added_ids)))
                    .values(votes_count=CommunityPollOption.votes_count + 1)
                )
            total_votes = (
                await db.execute(
                    select(func.count(CommunityPollVote.id)).where(CommunityPollVote.poll_id == poll_id_val)
                )
            ).scalar() or 0
            await db.execute(
                update(CommunityPoll)
                .where(CommunityPoll.id == poll_id_val)
                .values(total_votes=int(total_votes))
            )
            await db.commit()
            poll = (
                await db.execute(
                    select(CommunityPoll)
                    .options(selectinload(CommunityPoll.options))
                    .execution_options(populate_existing=True)
                    .where(CommunityPoll.id == poll_id_val)
                )
            ).scalar_one()
            return _serialize_poll(poll, list(new_ids), viewer_snapshot)
        except IntegrityError:
            await db.rollback()
            if attempt == 0:
                poll = (
                    await db.execute(
                        select(CommunityPoll)
                        .options(selectinload(CommunityPoll.options))
                        .execution_options(populate_existing=True)
                        .where(CommunityPoll.id == poll_id_val)
                        .with_for_update()
                    )
                ).scalar_one_or_none()
                if poll is None:
                    raise HTTPException(status_code=404, detail="Poll not found")
                continue
            break

    poll = (
        await db.execute(
            select(CommunityPoll)
            .options(selectinload(CommunityPoll.options))
            .execution_options(populate_existing=True)
            .where(CommunityPoll.id == poll_id_val)
        )
    ).scalar_one()
    final_ids = (
        await db.execute(
            select(CommunityPollVote.option_id).where(
                CommunityPollVote.poll_id == poll_id_val,
                CommunityPollVote.user_id == user_id,
            )
        )
    ).scalars().all()
    return _serialize_poll(poll, list(final_ids), viewer_snapshot)


async def toggle_comment_like(
    db: AsyncSession,
    comment_id: int,
    user: User,
) -> CommentLikeResponse:
    if not await is_flag_enabled(db, "community_comment_likes_enabled", True):
        raise HTTPException(status_code=403, detail="Comment likes are currently disabled.")

    comment = (
        await db.execute(
            select(PostComment).where(PostComment.id == comment_id, PostComment.is_deleted.is_(False))
        )
    ).scalar_one_or_none()
    if comment is None:
        raise HTTPException(status_code=404, detail="Comment not found")
    if await has_bidirectional_block(db, user.id, comment.author_id):
        raise HTTPException(status_code=403, detail="Interaction blocked between accounts.")

    existing = (
        await db.execute(
            select(PostCommentLike).where(
                PostCommentLike.comment_id == comment_id,
                PostCommentLike.user_id == user.id,
            )
        )
    ).scalar_one_or_none()

    if existing:
        del_res = await db.execute(
            delete(PostCommentLike).where(
                PostCommentLike.comment_id == comment_id,
                PostCommentLike.user_id == user.id,
            )
        )
        if del_res.rowcount == 1:
            await db.execute(
                update(PostComment)
                .where(PostComment.id == comment_id)
                .values(
                    likes_count=case(
                        (PostComment.likes_count > 0, PostComment.likes_count - 1),
                        else_=0,
                    )
                )
            )
        await db.commit()
        viewer_liked = False
    else:
        try:
            db.add(PostCommentLike(comment_id=comment_id, user_id=user.id))
            await db.flush()
            await db.execute(
                update(PostComment)
                .where(PostComment.id == comment_id)
                .values(likes_count=PostComment.likes_count + 1)
            )
            await db.commit()
            viewer_liked = True
        except IntegrityError:
            await db.rollback()
            viewer_liked = True

    await db.refresh(comment)
    return CommentLikeResponse(
        comment_id=comment.id,
        likes_count=max(0, int(comment.likes_count or 0)),
        viewer_liked=viewer_liked,
    )


async def edit_comment(
    db: AsyncSession,
    comment_id: int,
    actor: User,
    body: str,
    *,
    blocked_terms: list[str],
) -> PostCommentResponse:
    if not await is_flag_enabled(db, "community_comment_editing_enabled", True):
        raise HTTPException(status_code=403, detail="Comment editing is disabled by an administrator.")

    comment = (
        await db.execute(
            select(PostComment).where(PostComment.id == comment_id, PostComment.is_deleted.is_(False))
        )
    ).scalar_one_or_none()
    if comment is None:
        raise HTTPException(status_code=404, detail="Comment not found")

    is_mod = actor.role in {"moderator", "admin", "super_admin"} or "posts:moderate" in actor.permissions
    if comment.author_id != actor.id and not is_mod:
        raise HTTPException(status_code=403, detail="You can only edit your own comments.")

    from app.services.community_text_service import assert_edit_window

    assert_edit_window(actor, comment.created_at, entity_label="comments")

    clean_body = body.strip()
    if not clean_body:
        raise HTTPException(status_code=422, detail="Comment text cannot be empty.")
    low = clean_body.casefold()
    for term in blocked_terms:
        if term.casefold() in low:
            raise HTTPException(
                status_code=422,
                detail=f"Comment contains blocked text ('{term}') and cannot be saved.",
            )

    comment.body = clean_body
    comment.edited_at = _utcnow()
    await db.commit()
    comment = (
        await db.execute(
            select(PostComment)
            .options(
                selectinload(PostComment.author),
                selectinload(PostComment.linked_anime),
            )
            .execution_options(populate_existing=True)
            .where(PostComment.id == comment.id)
        )
    ).scalar_one()
    liked_ids = await get_liked_comment_ids(db, actor.id, [comment.id])
    from app.services.community_service import _load_anime_genres_map, build_linked_anime_snippet

    linked_snippet = None
    if comment.linked_anime is not None:
        gmap = await _load_anime_genres_map(db, [comment.linked_anime.id])
        linked_snippet = build_linked_anime_snippet(
            comment.linked_anime, genres=gmap.get(comment.linked_anime.id, [])
        )
    return PostCommentResponse(
        id=comment.id,
        post_id=comment.post_id,
        parent_id=comment.parent_id,
        body=comment.body,
        media_url=comment.media_url,
        media_type=comment.media_type,
        linked_anime=linked_snippet,
        likes_count=comment.likes_count,
        viewer_liked=comment.id in liked_ids,
        is_pinned=bool(comment.is_pinned),
        edited_at=comment.edited_at,
        is_deleted=False,
        created_at=comment.created_at,
        author=PostAuthorSummary(
            id=comment.author.id,
            username=comment.author.username,
            avatar_url=comment.author.avatar_url,
            role=comment.author.role,
            is_pro=bool(getattr(comment.author, "is_pro", False)),
        ),
        replies=[],
    )


async def toggle_pin_comment(
    db: AsyncSession,
    comment_id: int,
    actor: User,
) -> CommentPinResponse:
    if not await is_flag_enabled(db, "community_comment_pinning_enabled", True):
        raise HTTPException(status_code=403, detail="Comment pinning is disabled by an administrator.")

    comment = (
        await db.execute(
            select(PostComment).where(PostComment.id == comment_id, PostComment.is_deleted.is_(False))
        )
    ).scalar_one_or_none()
    if comment is None:
        raise HTTPException(status_code=404, detail="Comment not found")
    if comment.parent_id is not None:
        raise HTTPException(status_code=422, detail="Only top-level comments can be pinned.")

    post = (await db.execute(select(FeedPost).where(FeedPost.id == comment.post_id))).scalar_one_or_none()
    if post is None:
        raise HTTPException(status_code=404, detail="Post not found")

    is_mod = actor.role in {"moderator", "admin", "super_admin"} or "posts:moderate" in actor.permissions
    if post.author_id != actor.id and not is_mod:
        raise HTTPException(status_code=403, detail="Only the post author or moderators can pin comments.")

    new_pinned = not bool(comment.is_pinned)
    if new_pinned:
        await db.execute(
            update(PostComment)
            .where(PostComment.post_id == comment.post_id, PostComment.is_pinned.is_(True))
            .values(is_pinned=False)
        )
    comment.is_pinned = new_pinned
    await db.commit()
    return CommentPinResponse(comment_id=comment.id, is_pinned=new_pinned)


async def load_comments_tree(
    db: AsyncSession,
    post_id: int,
    viewer: Optional[User],
    *,
    limit: int = 50,
    offset: int = 0,
    blocked_ids: Optional[set[int]] = None,
) -> tuple[list[PostCommentResponse], int, bool, Optional[int]]:
    if blocked_ids is None:
        blocked_ids = await get_blocked_user_ids(db, viewer.id if viewer else None)

    total_root_stmt = select(func.count(PostComment.id)).where(
        PostComment.post_id == post_id,
        PostComment.parent_id.is_(None),
    )
    if blocked_ids:
        total_root_stmt = total_root_stmt.where(~PostComment.author_id.in_(list(blocked_ids)))
    total_roots = int((await db.execute(total_root_stmt)).scalar() or 0)

    root_stmt = (
        select(PostComment)
        .options(
            selectinload(PostComment.author),
            selectinload(PostComment.linked_anime),
        )
        .execution_options(populate_existing=True)
        .where(
            PostComment.post_id == post_id,
            PostComment.parent_id.is_(None),
        )
    )
    if blocked_ids:
        root_stmt = root_stmt.where(~PostComment.author_id.in_(list(blocked_ids)))

    order_clauses = [desc(PostComment.is_pinned)]
    if viewer is not None:
        order_clauses.append(
            case((PostComment.author_id == viewer.id, 1), else_=0).desc()
        )
    order_clauses.extend([desc(PostComment.created_at), desc(PostComment.id)])

    root_comments = (
        await db.execute(
            root_stmt.order_by(*order_clauses)
            .offset(offset)
            .limit(limit)
        )
    ).scalars().all()

    raw_comments: list[PostComment] = list(root_comments)
    frontier_ids = [c.id for c in root_comments]
    for _ in range(6):
        if not frontier_ids:
            break
        child_stmt = (
            select(PostComment)
            .options(
                selectinload(PostComment.author),
                selectinload(PostComment.linked_anime),
            )
            .execution_options(populate_existing=True)
            .where(
                PostComment.post_id == post_id,
                PostComment.parent_id.in_(frontier_ids),
            )
        )
        if blocked_ids:
            child_stmt = child_stmt.where(~PostComment.author_id.in_(list(blocked_ids)))
        children = (
            await db.execute(child_stmt.order_by(PostComment.created_at.asc(), PostComment.id.asc()))
        ).scalars().all()
        if not children:
            break
        raw_comments.extend(children)
        frontier_ids = [c.id for c in children]

    liked_ids = await get_liked_comment_ids(
        db,
        viewer.id if viewer else None,
        [c.id for c in raw_comments if not c.is_deleted],
    )
    from app.services.community_service import _load_anime_genres_map, build_linked_anime_snippet

    comment_anime_ids = [
        c.linked_anime_id
        for c in raw_comments
        if not c.is_deleted and c.linked_anime_id is not None
    ]
    anime_genres_map = (
        await _load_anime_genres_map(db, comment_anime_ids) if comment_anime_ids else {}
    )

    by_id: dict[int, PostCommentResponse] = {}
    top_level: list[PostCommentResponse] = []
    for c in raw_comments:
        linked_snippet = None
        if not c.is_deleted and getattr(c, "linked_anime", None) is not None:
            linked_snippet = build_linked_anime_snippet(
                c.linked_anime,
                genres=anime_genres_map.get(c.linked_anime.id, []),
            )
        node = PostCommentResponse(
            id=c.id,
            post_id=c.post_id,
            parent_id=c.parent_id,
            body="[deleted comment]" if c.is_deleted else c.body,
            media_url=None if c.is_deleted else getattr(c, "media_url", None),
            media_type=None if c.is_deleted else getattr(c, "media_type", None),
            linked_anime=linked_snippet,
            likes_count=0 if c.is_deleted else c.likes_count,
            viewer_liked=False if c.is_deleted else (c.id in liked_ids),
            is_pinned=False if c.is_deleted else bool(c.is_pinned),
            edited_at=None if c.is_deleted else c.edited_at,
            is_deleted=c.is_deleted,
            created_at=c.created_at,
            author=PostAuthorSummary(
                id=c.author.id,
                username="[deleted]" if c.is_deleted else c.author.username,
                avatar_url=None if c.is_deleted else c.author.avatar_url,
                role=c.author.role,
                is_pro=False if c.is_deleted else bool(getattr(c.author, "is_pro", False)),
            ),
            replies=[],
        )
        by_id[node.id] = node

    for node in by_id.values():
        if node.parent_id and node.parent_id in by_id:
            by_id[node.parent_id].replies.append(node)
        elif node.parent_id is None:
            top_level.append(node)

    def _prune(nodes: list[PostCommentResponse], depth: int = 0) -> list[PostCommentResponse]:
        if depth > 6:
            return [n for n in nodes if not n.is_deleted]
        kept: list[PostCommentResponse] = []
        for n in nodes:
            n.replies = _prune(n.replies, depth + 1)
            if not n.is_deleted or n.replies:
                kept.append(n)
        return kept

    pruned = _prune(top_level)
    fetched_end = offset + len(root_comments)
    has_more = fetched_end < total_roots
    return pruned, total_roots, has_more, (fetched_end if has_more else None)


async def list_post_comments_page(
    db: AsyncSession,
    post_id: int,
    viewer: Optional[User],
    *,
    limit: int = 50,
    offset: int = 0,
) -> PaginatedCommentsResponse:
    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if post is None or post.status != "published":
        is_staff = viewer is not None and (
            viewer.role in {"catalog_editor", "moderator", "admin", "super_admin"}
            or "posts:moderate" in viewer.permissions
            or "posts:publish" in viewer.permissions
        )
        if post is None or viewer is None or (viewer.id != post.author_id and not is_staff):
            raise HTTPException(status_code=404, detail="Post not found")
    if viewer is not None and await has_bidirectional_block(db, viewer.id, post.author_id):
        raise HTTPException(status_code=404, detail="Post not found")

    items, total_roots, has_more, next_offset = await load_comments_tree(
        db, post_id, viewer, limit=limit, offset=offset
    )
    return PaginatedCommentsResponse(
        post_id=post_id,
        items=items,
        total_root_comments=total_roots,
        has_more=has_more,
        next_offset=next_offset,
    )


async def toggle_block_user(
    db: AsyncSession,
    blocker: User,
    target_user_id: int,
    reason: Optional[str] = None,
    *,
    force_block: Optional[bool] = None,
) -> UserBlockStatusResponse:
    if not await is_flag_enabled(db, "community_user_blocking_enabled", True):
        raise HTTPException(status_code=403, detail="User blocking is disabled by an administrator.")
    if blocker.id == target_user_id:
        raise HTTPException(status_code=400, detail="Cannot block yourself")

    target = (await db.execute(select(User).where(User.id == target_user_id))).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="User not found")

    existing = (
        await db.execute(
            select(UserBlock).where(
                UserBlock.blocker_id == blocker.id,
                UserBlock.blocked_id == target_user_id,
            )
        )
    ).scalar_one_or_none()

    if existing and (force_block is False or force_block is None):
        await db.delete(existing)
        await db.commit()
        return UserBlockStatusResponse(user_id=target_user_id, blocked=False)

    if not existing and (force_block is True or force_block is None):
        try:
            db.add(
                UserBlock(
                    blocker_id=blocker.id,
                    blocked_id=target_user_id,
                    reason=reason.strip() if reason else None,
                )
            )
            # Automatically unfollow in both directions cleanly
            existing_follow = (
                await db.execute(
                    select(UserFollow).where(
                        or_(
                            (UserFollow.follower_id == blocker.id) & (UserFollow.following_id == target_user_id),
                            (UserFollow.follower_id == target_user_id) & (UserFollow.following_id == blocker.id),
                        )
                    )
                )
            ).scalars().all()
            for f in existing_follow:
                await db.delete(f)
            await db.commit()
        except IntegrityError:
            await db.rollback()
        return UserBlockStatusResponse(user_id=target_user_id, blocked=True)

    return UserBlockStatusResponse(user_id=target_user_id, blocked=existing is not None)


async def list_blocked_users(db: AsyncSession, viewer: User) -> list[BlockedUserItem]:
    rows = (
        await db.execute(
            select(UserBlock, User)
            .join(User, User.id == UserBlock.blocked_id)
            .where(UserBlock.blocker_id == viewer.id)
            .order_by(UserBlock.created_at.desc())
        )
    ).all()
    return [
        BlockedUserItem(
            id=u.id,
            username=u.username,
            avatar_url=u.avatar_url,
            reason=b.reason,
            created_at=b.created_at,
        )
        for b, u in rows
    ]


async def get_public_creator_profile(
    db: AsyncSession,
    identifier: str,
    viewer: Optional[User],
) -> PublicCreatorProfileResponse:
    if identifier.isdigit():
        user = (await db.execute(select(User).where(User.id == int(identifier)))).scalar_one_or_none()
    else:
        user = (
            await db.execute(select(User).where(func.lower(User.username) == identifier.strip().lower()))
        ).scalar_one_or_none()
    if user is None or not user.is_active:
        raise HTTPException(status_code=404, detail="Creator not found")

    followers_count = int(
        (await db.execute(select(func.count(UserFollow.id)).where(UserFollow.following_id == user.id))).scalar() or 0
    )
    following_count = int(
        (await db.execute(select(func.count(UserFollow.id)).where(UserFollow.follower_id == user.id))).scalar() or 0
    )
    posts_count = int(
        (
            await db.execute(
                select(func.count(FeedPost.id)).where(
                    FeedPost.author_id == user.id,
                    FeedPost.status == "published",
                )
            )
        ).scalar()
        or 0
    )
    tier_lists_count = int(
        (
            await db.execute(
                select(func.count(CommunityTierList.id)).where(
                    or_(
                        CommunityTierList.user_id == user.id,
                        CommunityTierList.user_handle == user.username,
                    ),
                    CommunityTierList.visibility == "public",
                    CommunityTierList.is_hidden.is_(False),
                )
            )
        ).scalar()
        or 0
    )

    viewer_following = False
    viewer_blocked = False
    if viewer is not None and viewer.id != user.id:
        viewer_following = (
            await db.execute(
                select(UserFollow.id).where(
                    UserFollow.follower_id == viewer.id,
                    UserFollow.following_id == user.id,
                )
            )
        ).scalar_one_or_none() is not None
        viewer_blocked = (
            await db.execute(
                select(UserBlock.id).where(
                    UserBlock.blocker_id == viewer.id,
                    UserBlock.blocked_id == user.id,
                )
            )
        ).scalar_one_or_none() is not None

    bio = None
    if user.preferences_json:
        try:
            prefs = json.loads(user.preferences_json)
            if isinstance(prefs, dict):
                raw_bio = prefs.get("bio")
                if isinstance(raw_bio, str) and raw_bio.strip():
                    bio = raw_bio.strip()[:300]
        except Exception:
            bio = None

    from app.services import community_service
    from app.api.community import _hydrate_tier_lists

    posts_page = await community_service.list_posts(
        db=db,
        viewer=viewer,
        author_id=user.id,
        status_filter="published",
        page=1,
        per_page=6,
    )

    tl_models = list(
        (
            await db.execute(
                select(CommunityTierList)
                .where(
                    or_(
                        CommunityTierList.user_id == user.id,
                        CommunityTierList.user_handle == user.username,
                    ),
                    CommunityTierList.visibility == "public",
                    CommunityTierList.is_hidden.is_(False),
                )
                .order_by(CommunityTierList.created_at.desc())
                .limit(6)
            )
        )
        .scalars()
        .all()
    )
    tl_items = await _hydrate_tier_lists(db, tl_models, viewer=viewer)

    return PublicCreatorProfileResponse(
        id=user.id,
        username=user.username,
        avatar_url=user.avatar_url,
        role=user.role,
        bio=bio,
        followers_count=followers_count,
        following_count=following_count,
        posts_count=posts_count,
        tier_lists_count=tier_lists_count,
        viewer_following=viewer_following,
        viewer_blocked=viewer_blocked,
        recent_posts=posts_page.items,
        public_tier_lists=tl_items,
    )


async def toggle_tier_list_interaction(
    db: AsyncSession,
    tier_list_id: str,
    user: User,
    kind: str,
) -> TierListInteractionResponse:
    if not await is_flag_enabled(db, "community_tier_list_social_enabled", True):
        raise HTTPException(status_code=403, detail="Tier list social interactions are disabled by an administrator.")

    tl = (
        await db.execute(
            select(CommunityTierList).where(
                CommunityTierList.id == tier_list_id,
                CommunityTierList.is_hidden.is_(False),
                or_(
                    CommunityTierList.visibility == "public",
                    CommunityTierList.user_id == user.id,
                ),
            )
        )
    ).scalar_one_or_none()
    if tl is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    if await has_bidirectional_block(db, user.id, tl.user_id):
        raise HTTPException(status_code=403, detail="Interaction blocked between accounts.")

    counter_col = (
        CommunityTierList.likes_count
        if kind == "like"
        else CommunityTierList.bookmarks_count
    )

    existing = (
        await db.execute(
            select(CommunityTierListInteraction).where(
                CommunityTierListInteraction.tier_list_id == tier_list_id,
                CommunityTierListInteraction.user_id == user.id,
                CommunityTierListInteraction.kind == kind,
            )
        )
    ).scalar_one_or_none()

    if existing:
        del_res = await db.execute(
            delete(CommunityTierListInteraction).where(
                CommunityTierListInteraction.tier_list_id == tier_list_id,
                CommunityTierListInteraction.user_id == user.id,
                CommunityTierListInteraction.kind == kind,
            )
        )
        if del_res.rowcount == 1:
            await db.execute(
                update(CommunityTierList)
                .where(CommunityTierList.id == tier_list_id)
                .values({counter_col.key: case((counter_col > 0, counter_col - 1), else_=0)})
            )
        await db.commit()
    else:
        try:
            db.add(
                CommunityTierListInteraction(
                    tier_list_id=tier_list_id,
                    user_id=user.id,
                    kind=kind,
                )
            )
            await db.flush()
            await db.execute(
                update(CommunityTierList)
                .where(CommunityTierList.id == tier_list_id)
                .values({counter_col.key: counter_col + 1})
            )
            await db.commit()
        except IntegrityError:
            await db.rollback()

    await db.refresh(tl)
    rows = (
        await db.execute(
            select(CommunityTierListInteraction.kind).where(
                CommunityTierListInteraction.tier_list_id == tier_list_id,
                CommunityTierListInteraction.user_id == user.id,
            )
        )
    ).scalars().all()
    kinds = set(rows)
    return TierListInteractionResponse(
        tier_list_id=tl.id,
        likes_count=tl.likes_count,
        bookmarks_count=tl.bookmarks_count,
        viewer_liked="like" in kinds,
        viewer_bookmarked="bookmark" in kinds,
    )


async def list_tier_list_comments(
    db: AsyncSession,
    tier_list_id: str,
    viewer: Optional[User],
) -> list[TierListCommentResponse]:
    vis_filter = (
        or_(
            CommunityTierList.visibility == "public",
            CommunityTierList.user_id == viewer.id,
        )
        if viewer is not None
        else CommunityTierList.visibility == "public"
    )
    tl_visible = (
        await db.execute(
            select(CommunityTierList.id).where(
                CommunityTierList.id == tier_list_id,
                CommunityTierList.is_hidden.is_(False),
                vis_filter,
            )
        )
    ).scalar_one_or_none()
    if tl_visible is None:
        raise HTTPException(status_code=404, detail="Tier list not found")

    blocked_ids = await get_blocked_user_ids(db, viewer.id if viewer else None)
    stmt = (
        select(CommunityTierListComment)
        .options(selectinload(CommunityTierListComment.author))
        .execution_options(populate_existing=True)
        .where(
            CommunityTierListComment.tier_list_id == tier_list_id,
            CommunityTierListComment.is_deleted.is_(False),
        )
    )
    if blocked_ids:
        stmt = stmt.where(~CommunityTierListComment.author_id.in_(list(blocked_ids)))
    rows = (
        await db.execute(stmt.order_by(CommunityTierListComment.created_at.asc()).limit(100))
    ).scalars().all()
    return [
        TierListCommentResponse(
            id=c.id,
            tier_list_id=c.tier_list_id,
            body=c.body,
            author=PostAuthorSummary(
                id=c.author.id,
                username=c.author.username,
                avatar_url=c.author.avatar_url,
                role=c.author.role,
            ),
            created_at=c.created_at,
        )
        for c in rows
    ]


async def add_tier_list_comment(
    db: AsyncSession,
    tier_list_id: str,
    user: User,
    body: str,
    *,
    blocked_terms: list[str],
) -> TierListCommentResponse:
    if not await is_flag_enabled(db, "community_tier_list_social_enabled", True):
        raise HTTPException(status_code=403, detail="Tier list comments are currently disabled.")

    tl = (
        await db.execute(
            select(CommunityTierList).where(
                CommunityTierList.id == tier_list_id,
                CommunityTierList.is_hidden.is_(False),
                or_(
                    CommunityTierList.visibility == "public",
                    CommunityTierList.user_id == user.id,
                ),
            )
        )
    ).scalar_one_or_none()
    if tl is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    if await has_bidirectional_block(db, user.id, tl.user_id):
        raise HTTPException(status_code=403, detail="Interaction blocked between accounts.")

    clean_body = body.strip()
    if not clean_body:
        raise HTTPException(status_code=422, detail="Comment cannot be empty.")
    for term in blocked_terms:
        if term.casefold() in clean_body.casefold():
            raise HTTPException(
                status_code=422,
                detail=f"Comment contains blocked text ('{term}') and cannot be saved.",
            )

    c = CommunityTierListComment(
        tier_list_id=tier_list_id,
        author_id=user.id,
        body=clean_body,
    )
    db.add(c)
    await db.execute(
        update(CommunityTierList)
        .where(CommunityTierList.id == tier_list_id)
        .values(comments_count=CommunityTierList.comments_count + 1)
    )
    await db.commit()
    await db.refresh(c)
    return TierListCommentResponse(
        id=c.id,
        tier_list_id=c.tier_list_id,
        body=c.body,
        author=PostAuthorSummary(
            id=user.id,
            username=user.username,
            avatar_url=user.avatar_url,
            role=user.role,
        ),
        created_at=c.created_at,
    )


async def list_admin_comments(
    db: AsyncSession,
    q: Optional[str] = None,
    limit: int = 50,
) -> list[AdminCommentModItem]:
    stmt = (
        select(PostComment, User.username, FeedPost.title)
        .join(User, User.id == PostComment.author_id)
        .join(FeedPost, FeedPost.id == PostComment.post_id)
        .where(PostComment.is_deleted.is_(False))
    )
    if q and q.strip():
        like = f"%{escape_like(q.strip())}%"
        stmt = stmt.where(
            or_(
                PostComment.body.ilike(like, escape="\\"),
                User.username.ilike(like, escape="\\"),
                FeedPost.title.ilike(like, escape="\\"),
            )
        )
    rows = (
        await db.execute(stmt.order_by(PostComment.created_at.desc()).limit(limit))
    ).all()
    return [
        AdminCommentModItem(
            id=c.id,
            post_id=c.post_id,
            post_title=post_title,
            author_id=c.author_id,
            author_username=username,
            body=c.body,
            likes_count=c.likes_count,
            is_pinned=bool(c.is_pinned),
            created_at=c.created_at,
        )
        for c, username, post_title in rows
    ]


async def admin_update_tier_list(
    db: AsyncSession,
    tier_list_id: str,
    payload: AdminTierListModUpdate,
    actor: User,
    ip_address: Optional[str] = None,
) -> None:
    tl = (await db.execute(select(CommunityTierList).where(CommunityTierList.id == tier_list_id))).scalar_one_or_none()
    if tl is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    changes: dict[str, Any] = {}
    if payload.is_featured is not None:
        tl.is_featured = payload.is_featured
        changes["is_featured"] = payload.is_featured
    if payload.is_hidden is not None:
        tl.is_hidden = payload.is_hidden
        changes["is_hidden"] = payload.is_hidden
    db.add(
        AdminAuditLog(
            actor_id=actor.id,
            actor_username=actor.username,
            action="community.tier_list.moderate",
            target_type="community_tier_list",
            target_id=tier_list_id,
            summary=f"Moderated tier list '{tl.title[:120]}'",
            changes_json=json.dumps(changes),
            ip_address=ip_address,
        )
    )
    await db.commit()


async def admin_close_watch_party_room(
    db: AsyncSession,
    room_id: str,
    actor: User,
    ip_address: Optional[str] = None,
) -> None:
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    room.is_closed = True
    room.is_playing = False
    db.add(
        AdminAuditLog(
            actor_id=actor.id,
            actor_username=actor.username,
            action="community.watch_party.close",
            target_type="watch_party_room",
            target_id=room_id,
            summary=f"Administrator closed watch party room '{room.room_title[:120]}'",
            changes_json=json.dumps({"is_closed": True}),
            ip_address=ip_address,
        )
    )
    await db.commit()
    await watch_party_ws_manager.close_room(room_id, reason="Closed by administrator")
