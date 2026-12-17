import json
import logging
from typing import Any, Optional
from fastapi import HTTPException, UploadFile, status
from sqlalchemy import desc, func, literal, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.uploads import (
    ALLOWED_IMAGE_EXTENSIONS,
    delete_uploaded_image_asset,
    save_sanitized_image,
)
from app.dependencies import invalidate_user_auth_cache
from app.db.query_utils import escape_like
from app.models.anime import Anime
from app.models.community import (
    CommunityTierList,
    CommunityTierListInteraction,
    FeedPost,
    PostComment,
    PostInteraction,
    UserBlock,
    UserFollow,
)
from app.models.user import User
from app.models.watchlist import Watchlist
from app.schemas.community import (
    CommunityTierListResponse,
    FeedPostCardResponse,
    PinProfilePostResponse,
    PublicCreatorProfileResponse,
    SuggestedCreatorItem,
    TierListAnimeItem,
    TierListRow,
    UserFollowListItem,
    UserFollowListResponse,
    UserProfileAnimeEntry,
    UserProfileMediaItem,
    UserProfileReplyItem,
    UserProfileTabResponse,
    UserProfileUpdateRequest,
)
from app.services import community_service, community_v2_service

logger = logging.getLogger("anitrack.user_profile")

_BANNER_MAX_BYTES = 8 * 1024 * 1024


async def _assert_profiles_enabled(db: AsyncSession) -> None:
    enabled = await community_v2_service.is_flag_enabled(
        db, "community_public_profiles_enabled", True
    )
    if not enabled:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Public user profiles are disabled by an administrator.",
        )


async def _resolve_target_user(
    db: AsyncSession,
    identifier: str,
    viewer: Optional[User],
) -> User:
    raw = (identifier or "").strip()
    clean = raw.lstrip("@").strip()
    if not clean:
        raise HTTPException(status_code=404, detail="User not found")

    if clean.lower() == "me":
        if viewer is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Authentication required to view your profile",
            )
        stmt = select(User).where(User.id == viewer.id, User.is_active.is_(True))
    elif clean.isdigit():
        stmt = select(User).where(User.id == int(clean), User.is_active.is_(True))
    else:
        stmt = select(User).where(
            func.lower(User.username) == clean.lower(),
            User.is_active.is_(True),
        )

    user = (await db.execute(stmt)).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    return user


async def _get_block_flags(
    db: AsyncSession,
    viewer: Optional[User],
    target_user_id: int,
) -> tuple[bool, bool]:
    if viewer is None or viewer.id == target_user_id:
        return False, False
    rows = (
        await db.execute(
            select(UserBlock.blocker_id, UserBlock.blocked_id).where(
                or_(
                    (UserBlock.blocker_id == viewer.id) & (UserBlock.blocked_id == target_user_id),
                    (UserBlock.blocker_id == target_user_id) & (UserBlock.blocked_id == viewer.id),
                )
            )
        )
    ).all()
    viewer_blocked = any(r[0] == viewer.id for r in rows)
    blocked_by_target = any(r[0] == target_user_id for r in rows)
    return viewer_blocked, blocked_by_target


async def _get_viewer_excluded_ids(db: AsyncSession, viewer: Optional[User]) -> set[int]:
    if viewer is None:
        return set()
    rows = (
        await db.execute(
            select(UserBlock.blocker_id, UserBlock.blocked_id).where(
                or_(UserBlock.blocker_id == viewer.id, UserBlock.blocked_id == viewer.id)
            )
        )
    ).all()
    excluded: set[int] = set()
    for blocker_id, blocked_id in rows:
        if blocker_id != viewer.id:
            excluded.add(blocker_id)
        if blocked_id != viewer.id:
            excluded.add(blocked_id)
    return excluded


async def _hydrate_posts_to_cards(
    db: AsyncSession,
    posts: list[FeedPost],
    viewer: Optional[User],
) -> list[FeedPostCardResponse]:
    if not posts:
        return []
    post_ids = [p.id for p in posts]
    author_ids = list({p.author_id for p in posts})
    anime_ids = list({p.linked_anime_id for p in posts if p.linked_anime_id is not None})

    interaction_map, following_ids = await community_service._viewer_maps(
        db, viewer, post_ids, author_ids
    )
    polls_map = await community_v2_service.load_polls_for_posts(db, post_ids, viewer)
    genres_map = (
        await community_service._load_anime_genres_map(db, anime_ids) if anime_ids else {}
    )
    return [
        community_service._to_card_response(
            p,
            interaction_map.get(p.id, {}),
            p.author_id in following_ids,
            viewer=viewer,
            polls=polls_map.get(p.id, []),
            anime_genres_map=genres_map,
        )
        for p in posts
    ]


def _extract_media_items_from_post(post: FeedPost) -> list[UserProfileMediaItem]:
    items: list[UserProfileMediaItem] = []
    blocks = community_service._parse_json_list(post.content_blocks_json)
    for idx, blk in enumerate(blocks):
        if not isinstance(blk, dict):
            continue
        btype = str(blk.get("type") or "").strip().lower()
        blk_id = str(blk.get("id") or f"p{post.id}_{idx}")
        attrs = blk.get("attributes") if isinstance(blk.get("attributes"), dict) else {}
        caption = blk.get("caption") or attrs.get("caption")
        caption_str = str(caption).strip() if isinstance(caption, str) and caption.strip() else None

        if btype == "gallery":
            slides = attrs.get("images") or attrs.get("slides") or attrs.get("items") or []
            if isinstance(slides, list) and slides:
                valid_slides = [
                    s for s in slides if isinstance(s, dict) and isinstance(s.get("url"), str) and s.get("url").strip()
                ]
                for s_idx, slide in enumerate(valid_slides):
                    s_url = str(slide["url"]).strip()
                    is_vid = s_url.lower().split("?")[0].endswith((".mp4", ".webm"))
                    is_gif = s_url.lower().split("?")[0].endswith(".gif")
                    s_cap = slide.get("caption") or caption_str
                    items.append(
                        UserProfileMediaItem(
                            post_id=post.id,
                            block_id=f"{blk_id}_{s_idx}",
                            media_kind="video" if is_vid else ("gif" if is_gif else "image"),
                            url=s_url,
                            thumbnail_url=slide.get("thumbnail_url") if is_vid else s_url,
                            caption=str(s_cap).strip() if isinstance(s_cap, str) and s_cap.strip() else None,
                            gallery_count=len(valid_slides),
                            created_at=post.created_at,
                        )
                    )
        elif btype == "image":
            url = (blk.get("url") or attrs.get("url") or "").strip()
            if url:
                is_gif = url.lower().split("?")[0].endswith(".gif")
                items.append(
                    UserProfileMediaItem(
                        post_id=post.id,
                        block_id=blk_id,
                        media_kind="gif" if is_gif else "image",
                        url=url,
                        thumbnail_url=url,
                        caption=caption_str,
                        gallery_count=1,
                        created_at=post.created_at,
                    )
                )
        elif btype == "video":
            url = (blk.get("url") or attrs.get("url") or "").strip()
            if url:
                poster = (attrs.get("poster_url") or attrs.get("thumbnail_url") or "").strip() or None
                items.append(
                    UserProfileMediaItem(
                        post_id=post.id,
                        block_id=blk_id,
                        media_kind="video",
                        url=url,
                        thumbnail_url=poster,
                        caption=caption_str,
                        gallery_count=1,
                        created_at=post.created_at,
                    )
                )
        elif btype == "youtube":
            vid = (blk.get("video_id") or attrs.get("video_id") or "").strip()
            if vid:
                thumb = f"https://img.youtube.com/vi/{vid}/hqdefault.jpg"
                items.append(
                    UserProfileMediaItem(
                        post_id=post.id,
                        block_id=blk_id,
                        media_kind="youtube",
                        url=f"https://www.youtube.com/watch?v={vid}",
                        thumbnail_url=thumb,
                        caption=caption_str,
                        gallery_count=1,
                        created_at=post.created_at,
                    )
                )

    if not items and post.cover_image_url:
        c_url = post.cover_image_url.strip()
        if c_url:
            items.append(
                UserProfileMediaItem(
                    post_id=post.id,
                    block_id=f"cover_{post.id}",
                    media_kind="gif" if c_url.lower().split("?")[0].endswith(".gif") else "image",
                    url=c_url,
                    thumbnail_url=c_url,
                    caption=post.title,
                    gallery_count=1,
                    created_at=post.created_at,
                )
            )
    return items


def _has_media_post(post: FeedPost) -> bool:
    return bool(_extract_media_items_from_post(post))


async def _load_public_tier_lists(
    db: AsyncSession,
    user_handle: str,
    viewer: Optional[User],
    *,
    user_id: Optional[int] = None,
    limit: int = 10,
) -> list[CommunityTierListResponse]:
    owner_filter = (
        or_(
            CommunityTierList.user_id == user_id,
            (CommunityTierList.user_id.is_(None))
            & (CommunityTierList.user_handle == user_handle),
        )
        if user_id is not None
        else CommunityTierList.user_handle == user_handle
    )
    rows_models = (
        await db.execute(
            select(CommunityTierList)
            .where(
                owner_filter,
                CommunityTierList.visibility == "public",
                CommunityTierList.is_hidden.is_(False),
            )
            .order_by(CommunityTierList.created_at.desc())
            .limit(limit)
        )
    ).scalars().all()
    if not rows_models:
        return []

    parsed_items: list[tuple[CommunityTierList, list[dict[str, Any]]]] = []
    all_ids: set[int] = set()
    tl_ids: list[str] = []
    for tl in rows_models:
        tl_ids.append(tl.id)
        try:
            raw_rows = json.loads(tl.rows_json or "[]")
            if not isinstance(raw_rows, list):
                raw_rows = []
        except (ValueError, TypeError):
            raw_rows = []
        parsed_items.append((tl, raw_rows))
        for row in raw_rows:
            if isinstance(row, dict):
                for aid in row.get("anime_ids") or []:
                    if isinstance(aid, int):
                        all_ids.add(aid)

    anime_map: dict[int, TierListAnimeItem] = {}
    if all_ids:
        res = await db.execute(
            select(Anime).where(Anime.id.in_(all_ids), Anime.is_deleted.is_(False))
        )
        for a in res.scalars().all():
            anime_map[a.id] = TierListAnimeItem(
                id=a.id,
                title_romaji=a.title_romaji,
                title_english=a.title_english,
                cover_image_large=a.cover_image_large,
                cover_image_medium=a.cover_image_medium,
                format=a.format,
                avg_score=a.avg_score,
            )

    viewer_liked_ids: set[str] = set()
    viewer_bookmarked_ids: set[str] = set()
    if viewer is not None and tl_ids:
        inter_rows = (
            await db.execute(
                select(
                    CommunityTierListInteraction.tier_list_id,
                    CommunityTierListInteraction.kind,
                ).where(
                    CommunityTierListInteraction.user_id == viewer.id,
                    CommunityTierListInteraction.tier_list_id.in_(tl_ids),
                )
            )
        ).all()
        for tid, kind in inter_rows:
            if kind == "like":
                viewer_liked_ids.add(tid)
            elif kind == "bookmark":
                viewer_bookmarked_ids.add(tid)

    out: list[CommunityTierListResponse] = []
    for tl, raw_rows in parsed_items:
        hydrated_rows: list[TierListRow] = []
        for r in raw_rows:
            if not isinstance(r, dict):
                continue
            a_ids = [int(x) for x in (r.get("anime_ids") or []) if isinstance(x, int)]
            hydrated_animes = [anime_map[aid] for aid in a_ids if aid in anime_map]
            hydrated_rows.append(
                TierListRow(
                    tier=str(r.get("tier") or "S"),
                    anime_ids=a_ids,
                    animes=hydrated_animes,
                )
            )
        out.append(
            CommunityTierListResponse(
                id=tl.id,
                title=tl.title,
                description=tl.description,
                user_handle=tl.user_handle,
                visibility=tl.visibility,
                rows=hydrated_rows,
                likes_count=int(getattr(tl, "likes_count", 0) or 0),
                bookmarks_count=int(getattr(tl, "bookmarks_count", 0) or 0),
                comments_count=int(getattr(tl, "comments_count", 0) or 0),
                remixes_count=int(getattr(tl, "remixes_count", 0) or 0),
                remixed_from_id=getattr(tl, "remixed_from_id", None),
                viewer_liked=tl.id in viewer_liked_ids,
                viewer_bookmarked=tl.id in viewer_bookmarked_ids,
                is_featured=bool(getattr(tl, "is_featured", False)),
                is_hidden=bool(getattr(tl, "is_hidden", False)),
                created_at=tl.created_at,
                updated_at=tl.updated_at,
            )
        )
    return out


async def _get_mutual_followers(
    db: AsyncSession,
    viewer: Optional[User],
    target_user_id: int,
    excluded_ids: set[int],
    *,
    limit: int = 3,
) -> tuple[int, list[UserFollowListItem]]:
    if viewer is None or viewer.id == target_user_id:
        return 0, []

    viewer_following_subq = select(UserFollow.following_id).where(
        UserFollow.follower_id == viewer.id
    )
    stmt = (
        select(User)
        .join(UserFollow, UserFollow.follower_id == User.id)
        .where(
            UserFollow.following_id == target_user_id,
            User.is_active.is_(True),
            User.id.in_(viewer_following_subq),
        )
    )
    if excluded_ids:
        stmt = stmt.where(User.id.notin_(excluded_ids))

    total = int((await db.execute(select(func.count()).select_from(stmt.subquery()))).scalar() or 0)
    if total == 0:
        return 0, []

    sampled = (
        await db.execute(stmt.order_by(User.id.asc()).limit(limit))
    ).scalars().all()
    if not sampled:
        return total, []
    sampled_ids = [u.id for u in sampled]
    follows_viewer_ids = set(
        (
            await db.execute(
                select(UserFollow.follower_id).where(
                    UserFollow.following_id == viewer.id,
                    UserFollow.follower_id.in_(sampled_ids),
                )
            )
        ).scalars().all()
    )

    items = [
        UserFollowListItem(
            id=u.id,
            username=u.username,
            display_name=u.display_name,
            avatar_url=u.avatar_url,
            role=u.role,
            is_verified=bool(u.is_verified),
            bio_snippet=(u.bio[:110].rstrip() + "...") if u.bio and len(u.bio) > 110 else u.bio,
            viewer_following=True,
            follows_viewer=u.id in follows_viewer_ids,
        )
        for u in sampled
    ]
    return total, items


async def get_full_user_profile(
    db: AsyncSession,
    identifier: str,
    viewer: Optional[User],
) -> PublicCreatorProfileResponse:
    await _assert_profiles_enabled(db)
    user = await _resolve_target_user(db, identifier, viewer)
    viewer_blocked, blocked_by_target = await _get_block_flags(db, viewer, user.id)
    is_self = viewer is not None and viewer.id == user.id

    if viewer_blocked or blocked_by_target:
        b_followers_subq = (
            select(func.count(UserFollow.id))
            .join(User, User.id == UserFollow.follower_id)
            .where(UserFollow.following_id == user.id, User.is_active.is_(True))
            .scalar_subquery()
        )
        b_following_subq = (
            select(func.count(UserFollow.id))
            .join(User, User.id == UserFollow.following_id)
            .where(UserFollow.follower_id == user.id, User.is_active.is_(True))
            .scalar_subquery()
        )
        b_posts_subq = (
            select(func.count(FeedPost.id))
            .where(FeedPost.author_id == user.id, FeedPost.status == "published")
            .scalar_subquery()
        )
        b_tiers_subq = (
            select(func.count(CommunityTierList.id))
            .where(
                or_(
                    CommunityTierList.user_id == user.id,
                    (CommunityTierList.user_id.is_(None))
                    & (CommunityTierList.user_handle == user.username),
                ),
                CommunityTierList.visibility == "public",
                CommunityTierList.is_hidden.is_(False),
            )
            .scalar_subquery()
        )
        b_followers, b_following, b_posts, b_tiers = (
            await db.execute(select(b_followers_subq, b_following_subq, b_posts_subq, b_tiers_subq))
        ).one()
        return PublicCreatorProfileResponse(
            id=user.id,
            username=user.username,
            display_name=user.display_name,
            avatar_url=user.avatar_url,
            role=user.role,
            is_verified=bool(user.is_verified),
            profile_accent=user.profile_accent or "indigo",
            joined_at=user.created_at,
            followers_count=int(b_followers or 0),
            following_count=int(b_following or 0),
            posts_count=int(b_posts or 0),
            tier_lists_count=int(b_tiers or 0),
            is_self=False,
            viewer_following=False,
            follows_viewer=False,
            viewer_blocked=viewer_blocked,
            is_blocked_by_target=blocked_by_target,
        )

    followers_subq = (
        select(func.count(UserFollow.id))
        .join(User, User.id == UserFollow.follower_id)
        .where(UserFollow.following_id == user.id, User.is_active.is_(True))
        .scalar_subquery()
    )
    following_subq = (
        select(func.count(UserFollow.id))
        .join(User, User.id == UserFollow.following_id)
        .where(UserFollow.follower_id == user.id, User.is_active.is_(True))
        .scalar_subquery()
    )
    posts_subq = (
        select(func.count(FeedPost.id))
        .where(FeedPost.author_id == user.id, FeedPost.status == "published")
        .scalar_subquery()
    )
    replies_subq = (
        select(func.count(PostComment.id))
        .join(FeedPost, FeedPost.id == PostComment.post_id)
        .where(
            PostComment.author_id == user.id,
            PostComment.is_deleted.is_(False),
            FeedPost.status == "published",
        )
        .scalar_subquery()
    )
    likes_visible = is_self or bool(user.show_likes_publicly)
    likes_subq = (
        select(func.count(PostInteraction.id))
        .join(FeedPost, FeedPost.id == PostInteraction.post_id)
        .where(
            PostInteraction.user_id == user.id,
            PostInteraction.kind == "like",
            FeedPost.status == "published",
        )
        .scalar_subquery()
        if likes_visible
        else literal(0)
    )
    tier_lists_subq = (
        select(func.count(CommunityTierList.id))
        .where(
            or_(
                CommunityTierList.user_id == user.id,
                (CommunityTierList.user_id.is_(None))
                & (CommunityTierList.user_handle == user.username),
            ),
            CommunityTierList.visibility == "public",
            CommunityTierList.is_hidden.is_(False),
        )
        .scalar_subquery()
    )
    (
        followers_count,
        following_count,
        posts_count,
        replies_count,
        likes_count,
        tier_lists_count,
    ) = (
        await db.execute(
            select(
                followers_subq,
                following_subq,
                posts_subq,
                replies_subq,
                likes_subq,
                tier_lists_subq,
            )
        )
    ).one()
    followers_count = int(followers_count or 0)
    following_count = int(following_count or 0)
    posts_count = int(posts_count or 0)
    replies_count = int(replies_count or 0)
    likes_count = int(likes_count or 0)
    tier_lists_count = int(tier_lists_count or 0)

    published_posts_for_media = (
        await db.execute(
            select(
                FeedPost.id,
                FeedPost.title,
                FeedPost.cover_image_url,
                FeedPost.content_blocks_json,
                FeedPost.created_at,
            )
            .where(FeedPost.author_id == user.id, FeedPost.status == "published")
            .order_by(FeedPost.created_at.desc())
            .limit(120)
        )
    ).all()
    all_media_items: list[UserProfileMediaItem] = []
    for p in published_posts_for_media:
        all_media_items.extend(_extract_media_items_from_post(p))
    media_count = len(all_media_items)
    recent_media_previews = all_media_items[:6]

    viewer_following = False
    follows_viewer = False
    if viewer is not None and not is_self:
        rel_rows = (
            await db.execute(
                select(UserFollow.follower_id, UserFollow.following_id).where(
                    or_(
                        (UserFollow.follower_id == viewer.id) & (UserFollow.following_id == user.id),
                        (UserFollow.follower_id == user.id) & (UserFollow.following_id == viewer.id),
                    )
                )
            )
        ).all()
        viewer_following = any(r[0] == viewer.id and r[1] == user.id for r in rel_rows)
        follows_viewer = any(r[0] == user.id and r[1] == viewer.id for r in rel_rows)

    pinned_post_card: Optional[FeedPostCardResponse] = None
    effective_pinned_id = user.pinned_post_id
    if effective_pinned_id is not None:
        pinned_row = (
            await db.execute(
                select(FeedPost)
                .options(*community_service.FEED_POST_LOAD_OPTIONS)
                .execution_options(populate_existing=True)
                .where(
                    FeedPost.id == effective_pinned_id,
                    FeedPost.author_id == user.id,
                    FeedPost.status == "published",
                )
            )
        ).scalar_one_or_none()
        if pinned_row is not None:
            cards = await _hydrate_posts_to_cards(db, [pinned_row], viewer)
            pinned_post_card = cards[0] if cards else None
        else:
            effective_pinned_id = None

    recent_posts_page = await community_service.list_posts(
        db=db,
        viewer=viewer,
        author_id=user.id,
        status_filter="published",
        sort="latest",
        page=1,
        per_page=10,
    )
    public_tier_lists = await _load_public_tier_lists(db, user.username, viewer, limit=10)

    excluded_ids = await _get_viewer_excluded_ids(db, viewer)
    mutual_count, mutual_items = await _get_mutual_followers(
        db, viewer, user.id, excluded_ids, limit=3
    )

    return PublicCreatorProfileResponse(
        id=user.id,
        username=user.username,
        display_name=user.display_name,
        avatar_url=user.avatar_url,
        banner_url=user.banner_url,
        role=user.role,
        is_verified=bool(user.is_verified),
        bio=user.bio,
        location=user.location,
        website_url=user.website_url,
        profile_accent=user.profile_accent or "indigo",
        joined_at=user.created_at,
        followers_count=int(followers_count),
        following_count=int(following_count),
        posts_count=int(posts_count),
        replies_count=int(replies_count),
        media_count=int(media_count),
        likes_count=int(likes_count),
        tier_lists_count=int(tier_lists_count),
        pinned_post_id=effective_pinned_id,
        pinned_post=pinned_post_card,
        is_self=is_self,
        viewer_following=viewer_following,
        follows_viewer=follows_viewer,
        viewer_blocked=False,
        is_blocked_by_target=False,
        show_likes_publicly=bool(user.show_likes_publicly),
        show_watchlist_publicly=bool(user.show_watchlist_publicly),
        mutual_followers_count=mutual_count,
        mutual_followers=mutual_items,
        recent_media_previews=recent_media_previews,
        recent_posts=recent_posts_page.items,
        public_tier_lists=public_tier_lists,
    )


async def update_my_profile(
    db: AsyncSession,
    current_user: User,
    payload: UserProfileUpdateRequest,
) -> PublicCreatorProfileResponse:
    await _assert_profiles_enabled(db)
    db_user = (
        await db.execute(
            select(User).where(User.id == current_user.id, User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if db_user is None:
        raise HTTPException(status_code=404, detail="User not found")

    policy = await community_service.get_community_moderation_policy(db)
    community_service._assert_no_blocked_terms(
        policy.blocked_post_terms,
        title=payload.display_name,
        body="\n".join(filter(None, [payload.bio, payload.location])),
    )

    fields_set = payload.model_fields_set
    if "display_name" in fields_set:
        db_user.display_name = payload.display_name
    if "bio" in fields_set:
        db_user.bio = payload.bio
    if "location" in fields_set:
        db_user.location = payload.location
    if "website_url" in fields_set:
        db_user.website_url = payload.website_url
    if "profile_accent" in fields_set:
        db_user.profile_accent = payload.profile_accent or "indigo"
    if "show_likes_publicly" in fields_set and payload.show_likes_publicly is not None:
        db_user.show_likes_publicly = payload.show_likes_publicly
    if "show_watchlist_publicly" in fields_set and payload.show_watchlist_publicly is not None:
        db_user.show_watchlist_publicly = payload.show_watchlist_publicly

    await db.commit()
    await invalidate_user_auth_cache(db_user.id)
    return await get_full_user_profile(db, str(db_user.id), db_user)


async def upload_profile_banner(
    db: AsyncSession,
    current_user: User,
    file: UploadFile,
) -> PublicCreatorProfileResponse:
    await _assert_profiles_enabled(db)
    banners_enabled = await community_v2_service.is_flag_enabled(
        db, "community_profile_banners_enabled", True
    )
    if not banners_enabled:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Custom profile banners are disabled by an administrator.",
        )

    db_user = (
        await db.execute(
            select(User).where(User.id == current_user.id, User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if db_user is None:
        raise HTTPException(status_code=404, detail="User not found")

    old_banner_url = db_user.banner_url
    asset = await save_sanitized_image(
        db,
        user_id=db_user.id,
        file=file,
        key_prefix="banners",
        allowed_extensions=ALLOWED_IMAGE_EXTENSIONS,
        max_bytes=_BANNER_MAX_BYTES,
        min_dim=100,
        max_dim=4096,
    )
    db_user.banner_url = asset["url"]
    await db.commit()
    await invalidate_user_auth_cache(db_user.id)

    if old_banner_url and old_banner_url != db_user.banner_url and "/media/" in old_banner_url:
        try:
            await delete_uploaded_image_asset(db, url=old_banner_url)
        except Exception as exc:
            logger.debug("Old banner cleanup skipped: %s", exc)

    return await get_full_user_profile(db, str(db_user.id), db_user)


async def remove_profile_banner(
    db: AsyncSession,
    current_user: User,
) -> PublicCreatorProfileResponse:
    await _assert_profiles_enabled(db)
    db_user = (
        await db.execute(
            select(User).where(User.id == current_user.id, User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if db_user is None:
        raise HTTPException(status_code=404, detail="User not found")

    old_banner_url = db_user.banner_url
    db_user.banner_url = None
    await db.commit()
    await invalidate_user_auth_cache(db_user.id)

    if old_banner_url and "/media/" in old_banner_url:
        try:
            await delete_uploaded_image_asset(db, url=old_banner_url)
        except Exception as exc:
            logger.debug("Banner asset cleanup skipped: %s", exc)

    return await get_full_user_profile(db, str(db_user.id), db_user)


async def pin_post_to_profile(
    db: AsyncSession,
    current_user: User,
    post_id: int,
    *,
    pin: Optional[bool] = None,
) -> PinProfilePostResponse:
    await _assert_profiles_enabled(db)
    db_user = (
        await db.execute(
            select(User).where(User.id == current_user.id, User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if db_user is None:
        raise HTTPException(status_code=404, detail="User not found")

    post = (await db.execute(select(FeedPost).where(FeedPost.id == post_id))).scalar_one_or_none()
    if post is None:
        raise HTTPException(status_code=404, detail="Post not found")
    if post.author_id != db_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only pin your own posts to your profile.",
        )
    if post.status != "published":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only published posts can be pinned to your profile.",
        )

    should_pin = (db_user.pinned_post_id != post_id) if pin is None else bool(pin)
    db_user.pinned_post_id = post_id if should_pin else None
    await db.commit()
    await invalidate_user_auth_cache(db_user.id)
    return PinProfilePostResponse(
        pinned_post_id=db_user.pinned_post_id,
        pinned=db_user.pinned_post_id == post_id,
    )


async def _tab_posts(
    db: AsyncSession,
    user: User,
    viewer: Optional[User],
    q: Optional[str],
    include_own_drafts: bool,
    page: int,
    per_page: int,
) -> UserProfileTabResponse:
    is_self = viewer is not None and viewer.id == user.id
    if include_own_drafts and is_self:
        page_res = await community_service.list_posts(
            db=db,
            viewer=viewer,
            author_id=user.id,
            include_drafts=True,
            q=q,
            sort="latest",
            page=page,
            per_page=per_page,
        )
    else:
        page_res = await community_service.list_posts(
            db=db,
            viewer=viewer,
            author_id=user.id,
            status_filter="published",
            q=q,
            sort="latest",
            page=page,
            per_page=per_page,
        )
    return UserProfileTabResponse(
        tab="posts",
        total=page_res.total,
        page=page_res.page,
        per_page=page_res.per_page,
        has_next=page_res.has_next,
        posts=page_res.items,
    )


async def _tab_replies(
    db: AsyncSession,
    user: User,
    viewer: Optional[User],
    q: Optional[str],
    page: int,
    per_page: int,
) -> UserProfileTabResponse:
    excluded_ids = await _get_viewer_excluded_ids(db, viewer)
    stmt = (
        select(PostComment, FeedPost, User)
        .options(selectinload(PostComment.linked_anime))
        .execution_options(populate_existing=True)
        .join(FeedPost, FeedPost.id == PostComment.post_id)
        .join(User, User.id == FeedPost.author_id)
        .where(
            PostComment.author_id == user.id,
            PostComment.is_deleted.is_(False),
            FeedPost.status == "published",
            User.is_active.is_(True),
        )
    )
    if excluded_ids:
        stmt = stmt.where(FeedPost.author_id.notin_(excluded_ids))
    if q and q.strip():
        pattern = f"%{escape_like(q.strip())}%"
        stmt = stmt.where(
            or_(
                PostComment.body.ilike(pattern, escape="\\"),
                FeedPost.title.ilike(pattern, escape="\\"),
            )
        )

    count_stmt = select(func.count()).select_from(stmt.subquery())
    total = int((await db.execute(count_stmt)).scalar() or 0)

    offset = (page - 1) * per_page
    rows = (
        await db.execute(
            stmt.order_by(PostComment.created_at.desc()).offset(offset).limit(per_page)
        )
    ).all()

    replies: list[UserProfileReplyItem] = []
    for comment, post, post_author in rows:
        excerpt = (post.body or "").strip()
        if len(excerpt) > 140:
            excerpt = excerpt[:139].rstrip() + "..."
        replies.append(
            UserProfileReplyItem(
                id=comment.id,
                post_id=post.id,
                post_title=post.title,
                post_excerpt=excerpt or None,
                post_author_username=post_author.username,
                body=comment.body,
                media_url=comment.media_url,
                media_type=comment.media_type,
                linked_anime=community_service.build_linked_anime_snippet(
                    comment.linked_anime
                ),
                likes_count=int(comment.likes_count or 0),
                created_at=comment.created_at,
                edited_at=comment.edited_at,
            )
        )

    return UserProfileTabResponse(
        tab="replies",
        total=total,
        page=page,
        per_page=per_page,
        has_next=(offset + len(replies)) < total,
        replies=replies,
    )


async def _tab_media(
    db: AsyncSession,
    user: User,
    page: int,
    per_page: int,
) -> UserProfileTabResponse:
    posts = (
        await db.execute(
            select(
                FeedPost.id,
                FeedPost.title,
                FeedPost.cover_image_url,
                FeedPost.content_blocks_json,
                FeedPost.created_at,
            )
            .where(FeedPost.author_id == user.id, FeedPost.status == "published")
            .order_by(FeedPost.created_at.desc())
            .limit(200)
        )
    ).all()
    all_media: list[UserProfileMediaItem] = []
    for p in posts:
        all_media.extend(_extract_media_items_from_post(p))
    total = len(all_media)
    start = (page - 1) * per_page
    sliced = all_media[start : start + per_page]
    return UserProfileTabResponse(
        tab="media",
        total=total,
        page=page,
        per_page=per_page,
        has_next=(start + len(sliced)) < total,
        media_items=sliced,
    )


async def _tab_likes(
    db: AsyncSession,
    user: User,
    viewer: Optional[User],
    page: int,
    per_page: int,
) -> UserProfileTabResponse:
    is_self = viewer is not None and viewer.id == user.id
    if not is_self and not bool(user.show_likes_publicly):
        return UserProfileTabResponse(
            tab="likes",
            is_private=True,
            privacy_message="This user's liked posts are private.",
            total=0,
            page=page,
            per_page=per_page,
            has_next=False,
        )

    excluded_ids = await _get_viewer_excluded_ids(db, viewer)
    stmt = (
        select(FeedPost)
        .options(*community_service.FEED_POST_LOAD_OPTIONS)
        .execution_options(populate_existing=True)
        .join(PostInteraction, PostInteraction.post_id == FeedPost.id)
        .join(User, User.id == FeedPost.author_id)
        .where(
            PostInteraction.user_id == user.id,
            PostInteraction.kind == "like",
            FeedPost.status == "published",
            User.is_active.is_(True),
        )
    )
    if excluded_ids:
        stmt = stmt.where(FeedPost.author_id.notin_(excluded_ids))

    total = int((await db.execute(select(func.count()).select_from(stmt.subquery()))).scalar() or 0)
    offset = (page - 1) * per_page
    posts = (
        await db.execute(
            stmt.order_by(PostInteraction.created_at.desc()).offset(offset).limit(per_page)
        )
    ).scalars().all()
    cards = await _hydrate_posts_to_cards(db, list(posts), viewer)
    return UserProfileTabResponse(
        tab="likes",
        total=total,
        page=page,
        per_page=per_page,
        has_next=(offset + len(cards)) < total,
        posts=cards,
    )


async def _tab_anime(
    db: AsyncSession,
    user: User,
    viewer: Optional[User],
    page: int,
    per_page: int,
) -> UserProfileTabResponse:
    is_self = viewer is not None and viewer.id == user.id
    tier_lists = await _load_public_tier_lists(db, user.username, viewer, user_id=user.id, limit=20)
    if not is_self and not bool(user.show_watchlist_publicly):
        return UserProfileTabResponse(
            tab="anime",
            is_private=True,
            privacy_message="Anime watchlist entries are private; public tier lists are still shown below.",
            total=len(tier_lists),
            page=page,
            per_page=per_page,
            has_next=False,
            tier_lists=tier_lists if page == 1 else [],
        )

    stmt = (
        select(Watchlist, Anime)
        .join(Anime, Anime.id == Watchlist.anime_id)
        .where(Watchlist.user_id == user.id, Anime.is_deleted.is_(False))
    )
    if not is_self:
        stmt = stmt.where(Watchlist.is_private.is_(False))

    total = int((await db.execute(select(func.count()).select_from(stmt.subquery()))).scalar() or 0)
    offset = (page - 1) * per_page
    rows = (
        await db.execute(
            stmt.order_by(desc(Watchlist.score), desc(Watchlist.updated_at))
            .offset(offset)
            .limit(per_page)
        )
    ).all()

    anime_items = [
        UserProfileAnimeEntry(
            anime_id=a.id,
            title_romaji=a.title_romaji,
            title_english=a.title_english,
            cover_image_large=a.cover_image_large,
            cover_image_medium=a.cover_image_medium,
            format=a.format,
            episodes=a.episodes,
            progress=int(w.progress or 0),
            status=w.status,
            score=w.score,
            avg_score=a.avg_score,
        )
        for w, a in rows
    ]
    return UserProfileTabResponse(
        tab="anime",
        is_private=False,
        total=total,
        page=page,
        per_page=per_page,
        has_next=(offset + len(anime_items)) < total,
        anime_items=anime_items,
        tier_lists=tier_lists if page == 1 else [],
    )


async def list_profile_tab_items(
    db: AsyncSession,
    identifier: str,
    viewer: Optional[User],
    *,
    tab: str = "posts",
    q: Optional[str] = None,
    include_own_drafts: bool = False,
    page: int = 1,
    per_page: int = 20,
) -> UserProfileTabResponse:
    await _assert_profiles_enabled(db)
    user = await _resolve_target_user(db, identifier, viewer)
    viewer_blocked, blocked_by_target = await _get_block_flags(db, viewer, user.id)
    if viewer_blocked or blocked_by_target:
        msg = (
            f"You have blocked @{user.username}."
            if viewer_blocked
            else f"@{user.username}'s activity is unavailable."
        )
        return UserProfileTabResponse(
            tab=tab,
            is_private=True,
            privacy_message=msg,
            total=0,
            page=page,
            per_page=per_page,
            has_next=False,
        )

    clean_tab = tab.strip().lower()
    if clean_tab == "posts":
        return await _tab_posts(db, user, viewer, q, include_own_drafts, page, per_page)
    if clean_tab == "replies":
        return await _tab_replies(db, user, viewer, q, page, per_page)
    if clean_tab == "media":
        return await _tab_media(db, user, page, per_page)
    if clean_tab == "likes":
        return await _tab_likes(db, user, viewer, page, per_page)
    if clean_tab == "anime":
        return await _tab_anime(db, user, viewer, page, per_page)
    raise HTTPException(status_code=422, detail="Invalid profile tab")


async def _hydrate_follow_list_users(
    db: AsyncSession,
    users: list[User],
    viewer: Optional[User],
) -> list[UserFollowListItem]:
    if not users:
        return []
    user_ids = [u.id for u in users]
    viewer_following_ids: set[int] = set()
    follows_viewer_ids: set[int] = set()
    if viewer is not None:
        rel_rows = (
            await db.execute(
                select(UserFollow.follower_id, UserFollow.following_id).where(
                    or_(
                        (UserFollow.follower_id == viewer.id) & (UserFollow.following_id.in_(user_ids)),
                        (UserFollow.following_id == viewer.id) & (UserFollow.follower_id.in_(user_ids)),
                    )
                )
            )
        ).all()
        viewer_following_ids = {r[1] for r in rel_rows if r[0] == viewer.id}
        follows_viewer_ids = {r[0] for r in rel_rows if r[1] == viewer.id}

    return [
        UserFollowListItem(
            id=u.id,
            username=u.username,
            display_name=u.display_name,
            avatar_url=u.avatar_url,
            role=u.role,
            is_verified=bool(u.is_verified),
            bio_snippet=(u.bio[:110].rstrip() + "...") if u.bio and len(u.bio) > 110 else u.bio,
            viewer_following=u.id in viewer_following_ids,
            follows_viewer=u.id in follows_viewer_ids,
        )
        for u in users
    ]


async def list_connections(
    db: AsyncSession,
    identifier: str,
    viewer: Optional[User],
    *,
    tab: str = "followers",
    page: int = 1,
    per_page: int = 20,
) -> UserFollowListResponse:
    await _assert_profiles_enabled(db)
    target = await _resolve_target_user(db, identifier, viewer)
    viewer_blocked, blocked_by_target = await _get_block_flags(db, viewer, target.id)
    if viewer_blocked or blocked_by_target:
        return UserFollowListResponse(
            tab=tab, items=[], total=0, page=page, per_page=per_page, has_next=False
        )

    excluded_ids = await _get_viewer_excluded_ids(db, viewer)
    clean_tab = tab.strip().lower()
    if clean_tab not in {"followers", "following", "mutuals"}:
        raise HTTPException(status_code=422, detail="Invalid connections tab")

    if clean_tab == "mutuals":
        if viewer is None:
            return UserFollowListResponse(
                tab="mutuals", items=[], total=0, page=page, per_page=per_page, has_next=False
            )
        if viewer.id == target.id:
            followed_by_me = select(UserFollow.following_id).where(
                UserFollow.follower_id == target.id
            )
            stmt = (
                select(User)
                .join(UserFollow, UserFollow.follower_id == User.id)
                .where(
                    UserFollow.following_id == target.id,
                    User.is_active.is_(True),
                    User.id.in_(followed_by_me),
                )
            )
        else:
            viewer_following = select(UserFollow.following_id).where(
                UserFollow.follower_id == viewer.id
            )
            stmt = (
                select(User)
                .join(UserFollow, UserFollow.follower_id == User.id)
                .where(
                    UserFollow.following_id == target.id,
                    User.is_active.is_(True),
                    User.id.in_(viewer_following),
                )
            )
    elif clean_tab == "followers":
        stmt = (
            select(User)
            .join(UserFollow, UserFollow.follower_id == User.id)
            .where(UserFollow.following_id == target.id, User.is_active.is_(True))
        )
    else:
        stmt = (
            select(User)
            .join(UserFollow, UserFollow.following_id == User.id)
            .where(UserFollow.follower_id == target.id, User.is_active.is_(True))
        )

    if excluded_ids:
        stmt = stmt.where(User.id.notin_(excluded_ids))

    total = int((await db.execute(select(func.count()).select_from(stmt.subquery()))).scalar() or 0)
    offset = (page - 1) * per_page
    users = (
        await db.execute(stmt.order_by(User.id.asc()).offset(offset).limit(per_page))
    ).scalars().all()
    items = await _hydrate_follow_list_users(db, list(users), viewer)
    return UserFollowListResponse(
        tab=clean_tab,
        items=items,
        total=total,
        page=page,
        per_page=per_page,
        has_next=(offset + len(items)) < total,
    )


async def list_suggested_creators(
    db: AsyncSession,
    viewer: Optional[User],
    *,
    limit: int = 5,
) -> list[SuggestedCreatorItem]:
    await _assert_profiles_enabled(db)
    excluded_ids = await _get_viewer_excluded_ids(db, viewer)
    already_following_ids: set[int] = set()
    follows_viewer_ids: set[int] = set()
    if viewer is not None:
        excluded_ids.add(viewer.id)
        already_following_ids = set(
            (
                await db.execute(
                    select(UserFollow.following_id).where(UserFollow.follower_id == viewer.id)
                )
            ).scalars().all()
        )
        excluded_ids.update(already_following_ids)

    posts_subq = (
        select(
            FeedPost.author_id.label("uid"),
            func.count(FeedPost.id).label("posts_count"),
        )
        .where(FeedPost.status == "published")
        .group_by(FeedPost.author_id)
        .subquery()
    )
    followers_subq = (
        select(
            UserFollow.following_id.label("uid"),
            func.count(UserFollow.id).label("followers_count"),
        )
        .group_by(UserFollow.following_id)
        .subquery()
    )

    stmt = (
        select(
            User,
            func.coalesce(posts_subq.c.posts_count, 0).label("p_cnt"),
            func.coalesce(followers_subq.c.followers_count, 0).label("f_cnt"),
        )
        .outerjoin(posts_subq, posts_subq.c.uid == User.id)
        .outerjoin(followers_subq, followers_subq.c.uid == User.id)
        .where(User.is_active.is_(True))
    )
    if excluded_ids:
        stmt = stmt.where(User.id.notin_(excluded_ids))

    rows = (
        await db.execute(
            stmt.order_by(
                desc(User.is_verified),
                desc(func.coalesce(followers_subq.c.followers_count, 0)),
                desc(func.coalesce(posts_subq.c.posts_count, 0)),
                User.id.asc(),
            ).limit(limit)
        )
    ).all()

    if viewer is not None and rows:
        cand_ids = [r[0].id for r in rows]
        follows_viewer_ids = set(
            (
                await db.execute(
                    select(UserFollow.follower_id).where(
                        UserFollow.following_id == viewer.id,
                        UserFollow.follower_id.in_(cand_ids),
                    )
                )
            ).scalars().all()
        )

    return [
        SuggestedCreatorItem(
            id=u.id,
            username=u.username,
            display_name=u.display_name,
            avatar_url=u.avatar_url,
            role=u.role,
            is_verified=bool(u.is_verified),
            bio_snippet=(u.bio[:100].rstrip() + "...") if u.bio and len(u.bio) > 100 else u.bio,
            followers_count=int(f_cnt or 0),
            posts_count=int(p_cnt or 0),
            viewer_following=u.id in already_following_ids,
            follows_viewer=u.id in follows_viewer_ids,
        )
        for u, p_cnt, f_cnt in rows
    ]
