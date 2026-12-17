import asyncio
import json
import re
from datetime import datetime, timezone
from typing import Annotated, Any, Dict, List, Optional
import uuid
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, WebSocket, WebSocketDisconnect, status
from sqlalchemy import desc, delete, func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.auth.jwt import decode_access_token
from app.core.cache import cache_service
from app.core.rate_limit import rate_limit_dependency
from app.db.database import async_session_factory, get_db, get_read_db
from app.db.query_utils import escape_like
from app.dependencies import _validate_token_session, get_current_user, get_current_user_optional
from app.models.anime import Anime
from app.models.admin import SystemSetting
from app.models.community import (
    CommunityTierList,
    CommunityTierListInteraction,
    CommunityTournament,
    CommunityTournamentVote,
    WatchPartyMessage,
    WatchPartyRoom,
)
from app.models.user import User
from app.schemas.community import (
    AdminTournamentItem,
    AdminTournamentUpsertRequest,
    BlockedUserItem,
    CommentLikeResponse,
    CommentPinResponse,
    CommunityTierListCreate,
    CommunitySidebarResponse,
    CommunityTierListResponse,
    FeedPostPaginationResponse,
    FollowToggleResponse,
    InteractionToggleRequest,
    InteractionToggleResponse,
    OgLinkPreviewResponse,
    OgLinkUnfurlRequest,
    PaginatedCommentsResponse,
    PinProfilePostRequest,
    PinProfilePostResponse,
    PollResponse,
    PollVoteRequest,
    PostAuthorSummary,
    PostCommentCreateRequest,
    PostCommentResponse,
    PostCommentUpdateRequest,
    PostCreateRequest,
    PostDetailResponse,
    PostUpdateRequest,
    PublicCreatorProfileResponse,
    SeasonalTournamentResponse,
    SuggestedCreatorItem,
    TierListAnimeItem,
    TierListCommentCreate,
    TierListCommentResponse,
    TierListInteractionRequest,
    TierListInteractionResponse,
    TierListRemixRequest,
    TierListRow,
    TournamentCompetitor,
    TournamentMatchup,
    TournamentVoteRequest,
    UserBlockRequest,
    UserBlockStatusResponse,
    UserFollowListResponse,
    UserProfileTabResponse,
    UserProfileUpdateRequest,
    WatchPartyChatMessage,
    WatchPartyChatRequest,
    WatchPartyCoHostRequest,
    WatchPartyKickRequest,
    WatchPartyRoomCreate,
    WatchPartyRoomResponse,
    WatchPartySyncRequest,
)
from app.services import community_service, community_v2_service, og_unfurl_service, user_profile_service
from app.services.anime_service import AnimeService
from app.services.watch_party_ws_manager import watch_party_ws_manager

router = APIRouter(prefix="/community", tags=["Community & Feed"])


@router.post(
    "/unfurl-link",
    response_model=OgLinkPreviewResponse,
    dependencies=[Depends(rate_limit_dependency("community_unfurl", limit=30, window_seconds=60))],
)
async def unfurl_community_link(
    payload: OgLinkUnfurlRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Fetch Open Graph metadata for a shared external webpage with SSRF protections."""
    if not await community_v2_service.is_flag_enabled(db, "community_link_previews_enabled", True):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Site link previews are currently disabled by an administrator.",
        )
    meta = await og_unfurl_service.unfurl_link(payload.url)
    return OgLinkPreviewResponse(**meta)


@router.get("/discover-sidebar", response_model=CommunitySidebarResponse)
async def get_community_discover_sidebar(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    post_id: Optional[int] = Query(default=None, ge=1),
):
    """Return personalized Trending & For You anime and Suggested Posts for desktop sidebars."""
    return await community_service.get_community_sidebar(
        db=db,
        viewer=viewer,
        post_id=post_id,
    )


@router.get("/posts", response_model=FeedPostPaginationResponse)
async def list_community_posts(
    db: Annotated[AsyncSession, Depends(get_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    post_type: Optional[str] = Query(default=None, pattern="^(news|social)$"),
    sort: str = Query(default="latest", pattern="^(latest|trending|following|bookmarked)$"),
    tag: Optional[str] = None,
    hashtag: Optional[str] = None,
    q: Optional[str] = None,
    author_id: Optional[int] = None,
    status: Optional[str] = Query(default=None, pattern="^(published|draft|pending_review|rejected|all)$"),
    drafts: bool = False,
    page: int = Query(default=1, ge=1),
    per_page: int = Query(default=20, ge=1, le=50),
):
    """List Feed/News or Social posts (returns interactions only, no comments)."""
    return await community_service.list_posts(
        db=db,
        viewer=viewer,
        post_type=post_type,
        sort=sort,
        tag=tag,
        hashtag=hashtag,
        q=q,
        author_id=author_id,
        status_filter=status,
        include_drafts=drafts,
        page=page,
        per_page=per_page,
    )


@router.get(
    "/mentions/suggest",
    dependencies=[Depends(rate_limit_dependency("community_mentions_suggest", limit=60, window_seconds=60))],
)
async def suggest_community_mentions(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    q: str = Query(default="", max_length=40),
    limit: int = Query(default=8, ge=1, le=15),
):
    """Instagram-style @mention user autocomplete suggestions."""
    items = await community_service.suggest_mentions(db=db, viewer=viewer, q=q, limit=limit)
    return {"items": items}


@router.get(
    "/hashtags/suggest",
    dependencies=[Depends(rate_limit_dependency("community_hashtags_suggest", limit=60, window_seconds=60))],
)
async def suggest_community_hashtags(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    q: str = Query(default="", max_length=48),
    limit: int = Query(default=8, ge=1, le=20),
):
    """Twitter/X-style #hashtag autocomplete suggestions with post counts."""
    items = await community_service.suggest_hashtags(db=db, q=q, limit=limit)
    return {"items": items}


@router.get("/posts/{post_id}", response_model=PostDetailResponse)
async def get_community_post(
    post_id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    comment_limit: int = Query(50, ge=1, le=200),
    comment_offset: int = Query(0, ge=0),
):
    """Get full-page post details with bounded threaded comments."""
    return await community_service.get_post_detail(
        db=db,
        post_id=post_id,
        viewer=viewer,
        comment_limit=comment_limit,
        comment_offset=comment_offset,
    )


@router.post(
    "/posts",
    response_model=PostDetailResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_dependency("community_create_post", limit=20, window_seconds=60))],
)
async def create_community_post(
    payload: PostCreateRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Create a rich social post (or official news article for staff/editors)."""
    # Guard against disabled community posts; only check page_social_enabled for social posts
    setting_keys = (
        ["community_posts_enabled", "page_social_enabled"]
        if payload.post_type == "social"
        else ["community_posts_enabled"]
    )
    post_settings = (
        await db.execute(
            select(SystemSetting.value_json).where(SystemSetting.key.in_(setting_keys))
        )
    ).scalars().all()
    for s in post_settings:
        try:
            if json.loads(s) is False:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Community post authoring is temporarily disabled by system administrator.",
                )
        except (json.JSONDecodeError, TypeError):
            pass

    return await community_service.create_post(db=db, author=current_user, payload=payload)


@router.patch("/posts/{post_id}", response_model=PostDetailResponse)
async def update_community_post(
    post_id: int,
    payload: PostUpdateRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Edit an existing rich post or draft."""
    return await community_service.update_post(
        db=db, post_id=post_id, actor=current_user, payload=payload
    )


@router.delete("/posts/{post_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_community_post(
    post_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Delete a post (owner or staff)."""
    await community_service.delete_post(db=db, post_id=post_id, actor=current_user)


@router.post(
    "/posts/{post_id}/interact",
    response_model=InteractionToggleResponse,
    dependencies=[Depends(rate_limit_dependency("community_interact", limit=60, window_seconds=60))],
)
async def toggle_post_interaction(
    post_id: int,
    payload: InteractionToggleRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Toggle like/reaction, bookmark, or repost on a post."""
    return await community_service.toggle_interaction(
        db=db,
        post_id=post_id,
        user=current_user,
        kind=payload.kind,
        reaction_type=payload.reaction_type,
    )


@router.post(
    "/posts/{post_id}/comments",
    response_model=PostCommentResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_dependency("community_comment", limit=30, window_seconds=60))],
)
async def create_post_comment(
    post_id: int,
    payload: PostCommentCreateRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Add a comment or nested reply on the full-page post view."""
    return await community_service.add_comment(
        db=db,
        post_id=post_id,
        user=current_user,
        body=payload.body,
        parent_id=payload.parent_id,
        media_url=payload.media_url,
        media_type=payload.media_type,
        linked_anime_id=payload.linked_anime_id,
    )


@router.get("/posts/{post_id}/comments", response_model=PaginatedCommentsResponse)
async def list_post_comments_paginated(
    post_id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
):
    """Retrieve paginated top-level comments and nested replies for a community post."""
    return await community_v2_service.list_post_comments_page(
        db=db, post_id=post_id, viewer=viewer, limit=limit, offset=offset
    )


@router.patch(
    "/comments/{comment_id}",
    response_model=PostCommentResponse,
    dependencies=[Depends(rate_limit_dependency("community_comment_edit", limit=20, window_seconds=60))],
)
async def edit_post_comment(
    comment_id: int,
    payload: PostCommentUpdateRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Edit own comment within the admin-configured time window."""
    policy = await community_service.get_community_moderation_policy(db)
    return await community_v2_service.edit_comment(
        db=db,
        comment_id=comment_id,
        actor=current_user,
        body=payload.body,
        blocked_terms=policy.blocked_post_terms,
    )


@router.post(
    "/comments/{comment_id}/like",
    response_model=CommentLikeResponse,
    dependencies=[Depends(rate_limit_dependency("community_comment_like", limit=60, window_seconds=60))],
)
async def toggle_comment_like(
    comment_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Toggle upvote/like on a post comment."""
    return await community_v2_service.toggle_comment_like(
        db=db, comment_id=comment_id, user=current_user
    )


@router.post(
    "/comments/{comment_id}/pin",
    response_model=CommentPinResponse,
    dependencies=[Depends(rate_limit_dependency("community_comment_pin", limit=20, window_seconds=60))],
)
async def toggle_pin_comment(
    comment_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Pin or unpin a top-level discussion comment (post author or moderator)."""
    return await community_v2_service.toggle_pin_comment(
        db=db, comment_id=comment_id, actor=current_user
    )


@router.delete("/comments/{comment_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_post_comment(
    comment_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Delete a comment (author or moderator)."""
    await community_service.delete_comment(db=db, comment_id=comment_id, actor=current_user)


@router.post(
    "/polls/{poll_id}/vote",
    response_model=PollResponse,
    dependencies=[Depends(rate_limit_dependency("community_poll_vote", limit=30, window_seconds=60))],
)
async def vote_community_poll(
    poll_id: str,
    payload: PollVoteRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Submit or change vote on an interactive post poll."""
    return await community_v2_service.vote_poll(
        db=db, poll_id=poll_id, user=current_user, payload=payload
    )


@router.post(
    "/users/{user_id}/follow",
    response_model=FollowToggleResponse,
    dependencies=[Depends(rate_limit_dependency("community_follow", limit=40, window_seconds=60))],
)
async def toggle_user_follow(
    user_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Follow or unfollow another community member."""
    return await community_service.toggle_follow(
        db=db, follower=current_user, target_user_id=user_id
    )


@router.post(
    "/users/{user_id}/block",
    response_model=UserBlockStatusResponse,
    dependencies=[Depends(rate_limit_dependency("community_block", limit=30, window_seconds=60))],
)
async def toggle_user_block(
    user_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
    payload: Optional[UserBlockRequest] = None,
):
    """Toggle blocking/muting a user across Community views."""
    return await community_v2_service.toggle_block_user(
        db=db,
        blocker=current_user,
        target_user_id=user_id,
        reason=payload.reason if payload else None,
    )


@router.get("/blocks", response_model=List[BlockedUserItem])
async def list_my_blocked_users(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """List accounts muted/blocked by the current viewer."""
    return await community_v2_service.list_blocked_users(db=db, viewer=current_user)


@router.patch(
    "/profiles/me",
    response_model=PublicCreatorProfileResponse,
    dependencies=[Depends(rate_limit_dependency("community_profile_edit", limit=20, window_seconds=60))],
)
async def update_my_public_profile(
    payload: UserProfileUpdateRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Customize the authenticated user's public X-style profile metadata and privacy settings."""
    return await user_profile_service.update_my_profile(
        db=db, current_user=current_user, payload=payload
    )


@router.post(
    "/profiles/me/banner",
    response_model=PublicCreatorProfileResponse,
    dependencies=[Depends(rate_limit_dependency("community_profile_banner", limit=10, window_seconds=60))],
)
async def upload_my_profile_banner(
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
    file: UploadFile = File(...),
):
    """Upload and sanitize a 3:1 cover banner image for the current user's profile."""
    return await user_profile_service.upload_profile_banner(
        db=db, current_user=current_user, file=file
    )


@router.delete(
    "/profiles/me/banner",
    response_model=PublicCreatorProfileResponse,
    dependencies=[Depends(rate_limit_dependency("community_profile_banner", limit=20, window_seconds=60))],
)
async def delete_my_profile_banner(
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Remove custom banner and restore default theme gradient on current user's profile."""
    return await user_profile_service.remove_profile_banner(db=db, current_user=current_user)


@router.get("/profiles/{identifier}", response_model=PublicCreatorProfileResponse)
async def get_creator_profile(
    identifier: str,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Retrieve full X-style creator profile header, mutuals, pinned post, stats, and follow/block state."""
    return await user_profile_service.get_full_user_profile(
        db=db, identifier=identifier, viewer=viewer
    )


@router.get("/profiles/{identifier}/tabs", response_model=UserProfileTabResponse)
async def get_creator_profile_tab(
    identifier: str,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    tab: str = Query(default="posts", pattern="^(posts|replies|media|likes|anime)$"),
    q: Optional[str] = Query(default=None, max_length=120),
    include_own_drafts: bool = Query(default=False),
    page: int = Query(default=1, ge=1, le=200),
    per_page: int = Query(default=20, ge=1, le=30),
):
    """Retrieve paginated content for a creator profile tab (posts, replies, media, likes, anime)."""
    return await user_profile_service.list_profile_tab_items(
        db=db,
        identifier=identifier,
        viewer=viewer,
        tab=tab,
        q=q,
        include_own_drafts=include_own_drafts,
        page=page,
        per_page=per_page,
    )


@router.get("/profiles/{identifier}/connections", response_model=UserFollowListResponse)
async def get_creator_profile_connections(
    identifier: str,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    tab: str = Query(default="followers", pattern="^(followers|following|mutuals)$"),
    page: int = Query(default=1, ge=1, le=200),
    per_page: int = Query(default=20, ge=1, le=50),
):
    """Retrieve paginated followers, following, or mutual connections for a profile."""
    return await user_profile_service.list_connections(
        db=db,
        identifier=identifier,
        viewer=viewer,
        tab=tab,
        page=page,
        per_page=per_page,
    )


@router.get("/creators/suggested", response_model=List[SuggestedCreatorItem])
async def get_suggested_creators(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    limit: int = Query(default=5, ge=1, le=12),
):
    """Retrieve suggested creators for the Who to Follow profile sidebar."""
    return await user_profile_service.list_suggested_creators(
        db=db, viewer=viewer, limit=limit
    )


@router.post(
    "/posts/{post_id}/pin-to-profile",
    response_model=PinProfilePostResponse,
    dependencies=[Depends(rate_limit_dependency("community_profile_pin", limit=20, window_seconds=60))],
)
async def pin_post_to_my_profile(
    post_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
    payload: Optional[PinProfilePostRequest] = None,
):
    """Pin or unpin the author's own published post at the top of their profile."""
    return await user_profile_service.pin_post_to_profile(
        db=db,
        current_user=current_user,
        post_id=post_id,
        pin=payload.pin if payload is not None else None,
    )


async def _sync_legacy_json_if_present(db: AsyncSession) -> None:
    """No-op hook retained only if legacy callers expect schema helpers."""
    return None


def _current_season_year() -> tuple[str, int]:
    now = datetime.now(timezone.utc)
    month = now.month
    if month in (12, 1, 2):
        season = "WINTER"
    elif month in (3, 4, 5):
        season = "SPRING"
    elif month in (6, 7, 8):
        season = "SUMMER"
    else:
        season = "FALL"
    return season, now.year


def _is_tournament_manager(user: Optional[User], state: Any = None) -> bool:
    if user is None:
        return False
    role = str(getattr(user, "role", "user") or "user").lower()
    return role in {"super_admin", "admin"}


async def resolve_tournament_competitors(
    db: AsyncSession,
    anime_ids: List[int],
) -> list[dict[str, Any]]:
    from app.models.anime import Anime

    deduped = list(dict.fromkeys(anime_ids))
    if len(deduped) not in {2, 4, 8}:
        raise HTTPException(
            status_code=400,
            detail="Tournaments require exactly 2, 4, or 8 distinct anime competitors.",
        )

    res = await db.execute(
        select(Anime).where(Anime.id.in_(deduped), Anime.is_deleted.is_(False))
    )
    by_id = {a.id: a for a in res.scalars().all()}
    missing = [aid for aid in deduped if aid not in by_id]
    if missing:
        raise HTTPException(
            status_code=404,
            detail=f"Anime ID(s) not found: {', '.join(str(x) for x in missing)}",
        )

    return [
        {
            "anime_id": by_id[aid].id,
            "title": by_id[aid].title_english or by_id[aid].title_romaji,
            "cover_image": by_id[aid].cover_image_large or by_id[aid].cover_image_medium,
            "seed": idx + 1,
        }
        for idx, aid in enumerate(deduped)
    ]


async def _load_tournament_vote_maps(
    db: AsyncSession,
    tournament_id: str,
    viewer: Optional[User],
) -> tuple[dict[str, dict[str, int]], dict[str, int]]:
    agg_rows = (
        await db.execute(
            select(
                CommunityTournamentVote.matchup_id,
                CommunityTournamentVote.anime_id,
                func.count(CommunityTournamentVote.id),
            )
            .where(CommunityTournamentVote.tournament_id == tournament_id)
            .group_by(CommunityTournamentVote.matchup_id, CommunityTournamentVote.anime_id)
        )
    ).all()
    matchup_votes: dict[str, dict[str, int]] = {}
    for m_id, a_id, cnt in agg_rows:
        matchup_votes.setdefault(str(m_id), {})[str(a_id)] = int(cnt or 0)

    user_votes: dict[str, int] = {}
    if viewer is not None:
        v_rows = (
            await db.execute(
                select(CommunityTournamentVote.matchup_id, CommunityTournamentVote.anime_id).where(
                    CommunityTournamentVote.tournament_id == tournament_id,
                    CommunityTournamentVote.user_id == viewer.id,
                )
            )
        ).all()
        for m_id, a_id in v_rows:
            user_votes[str(m_id)] = int(a_id)
    return matchup_votes, user_votes


def _build_tournament_response(
    t: CommunityTournament,
    matchup_votes: dict[str, dict[str, int]],
    user_votes: dict[str, int],
) -> SeasonalTournamentResponse:
    try:
        raw_comps = json.loads(t.competitors_json or "[]")
    except (ValueError, TypeError):
        raw_comps = []

    if len(raw_comps) < 2:
        return SeasonalTournamentResponse(
            id=t.id,
            title=t.title,
            season=t.season,
            year=t.year,
            status=t.status,
            total_votes=0,
            host_handle=t.host_handle,
            matchups=[],
        )

    competitors = [
        TournamentCompetitor(
            anime_id=int(c["anime_id"]),
            title=str(c["title"]),
            cover_image=c.get("cover_image"),
            seed=int(c.get("seed") or (idx + 1)),
            votes=0,
        )
        for idx, c in enumerate(raw_comps)
    ]
    comp_map = {c.anime_id: c for c in competitors}
    matchups: List[TournamentMatchup] = []

    def _build_matchup(
        m_id: str,
        round_name: str,
        base1: TournamentCompetitor,
        base2: TournamentCompetitor,
    ) -> TournamentMatchup:
        c1 = base1.model_copy()
        c2 = base2.model_copy()
        bucket = matchup_votes.get(m_id) or {}
        c1.votes = max(0, int(bucket.get(str(c1.anime_id), 0)))
        c2.votes = max(0, int(bucket.get(str(c2.anime_id), 0)))
        user_voted = user_votes.get(m_id)
        if c1.votes > c2.votes:
            winner: Optional[int] = c1.anime_id
        elif c2.votes > c1.votes:
            winner = c2.anime_id
        else:
            winner = None
        return TournamentMatchup(
            id=m_id,
            round_name=round_name,
            competitor1=c1,
            competitor2=c2,
            winner_anime_id=winner,
            user_voted_id=user_voted,
        )

    def _advance_slot(m: TournamentMatchup, fallback: TournamentCompetitor) -> TournamentCompetitor:
        if m.winner_anime_id is not None:
            return comp_map.get(m.winner_anime_id, fallback)
        return m.competitor1 if m.competitor1.seed <= m.competitor2.seed else m.competitor2

    if len(competitors) >= 8:
        qf_pairs = [(0, 7), (3, 4), (1, 6), (2, 5)]
        for idx, (idx1, idx2) in enumerate(qf_pairs):
            matchups.append(
                _build_matchup(f"qf_{idx + 1}", "Quarterfinals", competitors[idx1], competitors[idx2])
            )
        semi_pairs = [
            ("sf_1", _advance_slot(matchups[0], competitors[0]), _advance_slot(matchups[1], competitors[1])),
            ("sf_2", _advance_slot(matchups[2], competitors[2]), _advance_slot(matchups[3], competitors[3])),
        ]
        for m_id, c1, c2 in semi_pairs:
            matchups.append(_build_matchup(m_id, "Semifinals", c1, c2))
        matchups.append(
            _build_matchup(
                "championship",
                "Championship Match",
                _advance_slot(matchups[4], competitors[0]),
                _advance_slot(matchups[5], competitors[1]),
            )
        )
    elif len(competitors) >= 4:
        sf_pairs = [(0, 3), (1, 2)]
        for idx, (idx1, idx2) in enumerate(sf_pairs):
            matchups.append(
                _build_matchup(f"sf_{idx + 1}", "Semifinals", competitors[idx1], competitors[idx2])
            )
        matchups.append(
            _build_matchup(
                "championship",
                "Championship Match",
                _advance_slot(matchups[0], competitors[0]),
                _advance_slot(matchups[1], competitors[1]),
            )
        )
    else:
        matchups.append(_build_matchup("championship", "Championship Match", competitors[0], competitors[1]))

    total_votes = sum(m.competitor1.votes + m.competitor2.votes for m in matchups)
    return SeasonalTournamentResponse(
        id=t.id,
        title=t.title,
        season=t.season,
        year=t.year,
        status=t.status,
        total_votes=total_votes,
        host_handle=t.host_handle,
        matchups=matchups,
    )


async def hydrate_tournament_model(
    db: AsyncSession,
    t: CommunityTournament,
    viewer: Optional[User],
) -> SeasonalTournamentResponse:
    matchup_votes, user_votes = await _load_tournament_vote_maps(db, t.id, viewer)
    return _build_tournament_response(t, matchup_votes, user_votes)


async def to_admin_tournament_model(
    db: AsyncSession,
    t: CommunityTournament,
) -> AdminTournamentItem:
    hydrated = await hydrate_tournament_model(db, t, None)
    try:
        raw_comps = json.loads(t.competitors_json or "[]")
    except (ValueError, TypeError):
        raw_comps = []
    competitors = [
        TournamentCompetitor(
            anime_id=int(c["anime_id"]),
            title=str(c["title"]),
            cover_image=c.get("cover_image"),
            seed=int(c.get("seed") or (idx + 1)),
            votes=0,
        )
        for idx, c in enumerate(raw_comps)
    ]
    return AdminTournamentItem(
        id=hydrated.id,
        title=hydrated.title,
        season=hydrated.season,
        year=hydrated.year,
        status=hydrated.status,
        total_votes=hydrated.total_votes,
        competitors=competitors,
        matchups=hydrated.matchups,
        created_at=t.created_at,
    )


@router.get("/tournaments", response_model=List[SeasonalTournamentResponse])
async def list_community_tournaments(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """List public tournaments plus any drafts owned/managed by the current user."""
    stmt = select(CommunityTournament)
    if not _is_tournament_manager(viewer):
        stmt = stmt.where(CommunityTournament.status != "draft")
    rows = list((await db.execute(stmt)).scalars().all())
    rows.sort(
        key=lambda t: (
            0 if t.status == "active" else (1 if t.status == "draft" else 2),
            t.created_at.isoformat() if t.created_at else "",
        )
    )
    return [await hydrate_tournament_model(db, t, viewer) for t in rows]


@router.get("/tournaments/current", response_model=SeasonalTournamentResponse)
async def get_current_tournament(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    tournament_id: Optional[str] = Query(default=None),
):
    """Retrieve the active (or specified) anime bracket tournament with persisted community votes."""
    target: Optional[CommunityTournament] = None
    if tournament_id:
        t_row = (
            await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
        ).scalar_one_or_none()
        if t_row is None or (t_row.status == "draft" and not _is_tournament_manager(viewer)):
            raise HTTPException(status_code=404, detail="Tournament not found")
        target = t_row
    else:
        target = (
            await db.execute(
                select(CommunityTournament)
                .where(CommunityTournament.status == "active")
                .order_by(CommunityTournament.created_at.desc())
                .limit(1)
            )
        ).scalar_one_or_none()
        if target is None:
            target = (
                await db.execute(
                    select(CommunityTournament)
                    .where(CommunityTournament.status == "completed")
                    .order_by(CommunityTournament.created_at.desc())
                    .limit(1)
                )
            ).scalar_one_or_none()
        if target is None and _is_tournament_manager(viewer):
            target = (
                await db.execute(
                    select(CommunityTournament).order_by(CommunityTournament.created_at.desc()).limit(1)
                )
            ).scalar_one_or_none()

    if target is None:
        season, year = _current_season_year()
        return SeasonalTournamentResponse(
            id="none",
            title="No Active Tournament",
            season=season,
            year=year,
            status="empty",
            total_votes=0,
            matchups=[],
        )
    return await hydrate_tournament_model(db, target, viewer)


@router.post("/tournaments", response_model=SeasonalTournamentResponse, status_code=status.HTTP_201_CREATED)
async def create_community_tournament(
    payload: AdminTournamentUpsertRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Create and start a custom 2, 4, or 8 anime bracket tournament (admin only)."""
    if not _is_tournament_manager(current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only administrators can create tournaments.",
        )
    competitors = await resolve_tournament_competitors(db, payload.anime_ids)
    now = datetime.now(timezone.utc)
    t = CommunityTournament(
        id=f"tournament_{uuid.uuid4().hex[:8]}",
        title=payload.title.strip(),
        season=payload.season.strip().upper(),
        year=payload.year,
        status=payload.status,
        host_handle=current_user.username,
        created_by_admin=True,
        competitors_json=json.dumps(competitors),
        created_at=now,
        updated_at=now,
    )
    db.add(t)
    await db.commit()
    await db.refresh(t)
    from app.services.admin_service import AdminService

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.create",
        target_type="tournament",
        target_id=t.id,
        summary=f"Created community tournament '{t.title}'",
        changes={"season": t.season, "year": t.year, "status": t.status},
    )
    return await hydrate_tournament_model(db, t, current_user)


@router.patch("/tournaments/{tournament_id}", response_model=SeasonalTournamentResponse)
async def update_community_tournament(
    tournament_id: str,
    payload: AdminTournamentUpsertRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Edit an existing tournament (allowed for admins)."""
    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")
    if not _is_tournament_manager(current_user):
        raise HTTPException(status_code=403, detail="Only the tournament creator or an admin can edit it")

    competitors = await resolve_tournament_competitors(db, payload.anime_ids)
    try:
        old_ids = [int(c["anime_id"]) for c in json.loads(target.competitors_json or "[]")]
    except (ValueError, TypeError):
        old_ids = []
    new_ids = [int(c["anime_id"]) for c in competitors]
    if old_ids != new_ids:
        await db.execute(
            delete(CommunityTournamentVote).where(CommunityTournamentVote.tournament_id == tournament_id)
        )

    target.title = payload.title.strip()
    target.season = payload.season.strip().upper()
    target.year = payload.year
    target.status = payload.status
    target.competitors_json = json.dumps(competitors)
    target.updated_at = datetime.now(timezone.utc)
    if not target.host_handle:
        target.host_handle = current_user.username
    await db.commit()
    await db.refresh(target)
    from app.services.admin_service import AdminService

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.update",
        target_type="tournament",
        target_id=target.id,
        summary=f"Updated community tournament '{target.title}'",
        changes={"season": target.season, "year": target.year, "status": target.status},
    )
    return await hydrate_tournament_model(db, target, current_user)


@router.post("/tournaments/{tournament_id}/reset-votes", response_model=SeasonalTournamentResponse)
async def reset_community_tournament_votes(
    tournament_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Reset votes on a tournament (allowed for admins)."""
    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")
    if not _is_tournament_manager(current_user):
        raise HTTPException(status_code=403, detail="Only the tournament creator or an admin can reset votes")

    await db.execute(
        delete(CommunityTournamentVote).where(CommunityTournamentVote.tournament_id == tournament_id)
    )
    target.updated_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(target)
    from app.services.admin_service import AdminService

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.reset_votes",
        target_type="tournament",
        target_id=target.id,
        summary=f"Reset votes for community tournament '{target.title}'",
        changes={},
    )
    return await hydrate_tournament_model(db, target, current_user)


@router.delete("/tournaments/{tournament_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_community_tournament(
    tournament_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Delete a tournament (allowed for admins)."""
    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")
    if not _is_tournament_manager(current_user):
        raise HTTPException(status_code=403, detail="Only the tournament creator or an admin can delete it")
    t_title = target.title
    await db.delete(target)
    await db.commit()
    from app.services.admin_service import AdminService

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.delete",
        target_type="tournament",
        target_id=tournament_id,
        summary=f"Deleted community tournament '{t_title}'",
        changes={},
    )


@router.post(
    "/tournaments/matchups/vote",
    dependencies=[Depends(rate_limit_dependency("community_tournament_vote", limit=30, window_seconds=60))],
)
async def vote_in_tournament(
    data: TournamentVoteRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Cast or switch a persisted community tournament vote for an active bracket matchup."""
    if data.tournament_id:
        t = (
            await db.execute(select(CommunityTournament).where(CommunityTournament.id == data.tournament_id))
        ).scalar_one_or_none()
    else:
        t = (
            await db.execute(
                select(CommunityTournament)
                .where(CommunityTournament.status == "active")
                .order_by(CommunityTournament.created_at.desc())
                .limit(1)
            )
        ).scalar_one_or_none()

    if t is None:
        raise HTTPException(status_code=404, detail="Active tournament not found")
    if t.status != "active":
        raise HTTPException(status_code=409, detail="This tournament is no longer accepting votes")

    bracket = await hydrate_tournament_model(db, t, current_user)
    target_matchup = next((m for m in bracket.matchups if m.id == data.matchup_id), None)
    if target_matchup is None:
        raise HTTPException(status_code=404, detail="Tournament matchup not found")
    valid_ids = {target_matchup.competitor1.anime_id, target_matchup.competitor2.anime_id}
    if data.anime_id not in valid_ids:
        raise HTTPException(status_code=400, detail="Anime ID is not a competitor in this matchup")

    existing_vote = (
        await db.execute(
            select(CommunityTournamentVote).where(
                CommunityTournamentVote.tournament_id == t.id,
                CommunityTournamentVote.user_id == current_user.id,
                CommunityTournamentVote.matchup_id == data.matchup_id,
            )
        )
    ).scalar_one_or_none()

    now = datetime.now(timezone.utc)
    if existing_vote is not None:
        if existing_vote.anime_id != data.anime_id:
            existing_vote.anime_id = data.anime_id
            existing_vote.updated_at = now
            await db.commit()
    else:
        db.add(
            CommunityTournamentVote(
                tournament_id=t.id,
                user_id=current_user.id,
                matchup_id=data.matchup_id,
                anime_id=data.anime_id,
                updated_at=now,
            )
        )
        await db.commit()

    return {
        "status": "voted",
        "matchup_id": data.matchup_id,
        "voted_anime_id": data.anime_id,
    }


async def _hydrate_tier_lists(
    db: AsyncSession,
    rows_models: List[CommunityTierList],
    *,
    viewer: Optional[User] = None,
) -> List[CommunityTierListResponse]:
    """Hydrate TierListRow.animes and viewer social flags for saved boards."""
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
        from app.models.anime import Anime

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
                select(CommunityTierListInteraction.tier_list_id, CommunityTierListInteraction.kind).where(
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

    out: List[CommunityTierListResponse] = []
    for tl, raw_rows in parsed_items:
        try:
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
        except Exception:
            continue
    return out


@router.get("/tier-lists", response_model=List[CommunityTierListResponse])
async def list_community_tier_lists(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    scope: str = Query(default="community", pattern="^(community|mine|bookmarked)$"),
    sort: str = Query(default="newest", pattern="^(newest|trending|remixed)$"),
    q: Optional[str] = Query(default=None, max_length=120),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
):
    """Retrieve shared community, bookmarked, or user's saved anime tier lists."""
    if scope == "mine":
        if viewer is None:
            return []
        stmt = (
            select(CommunityTierList)
            .where(
                or_(
                    CommunityTierList.user_id == viewer.id,
                    (CommunityTierList.user_id.is_(None))
                    & (CommunityTierList.user_handle == viewer.username),
                )
            )
            .order_by(CommunityTierList.updated_at.desc())
            .offset(offset)
            .limit(limit)
        )
    elif scope == "bookmarked":
        if viewer is None:
            return []
        bm_ids = select(CommunityTierListInteraction.tier_list_id).where(
            CommunityTierListInteraction.user_id == viewer.id,
            CommunityTierListInteraction.kind == "bookmark",
        )
        stmt = (
            select(CommunityTierList)
            .where(CommunityTierList.id.in_(bm_ids), CommunityTierList.is_hidden.is_(False))
            .order_by(CommunityTierList.updated_at.desc())
            .offset(offset)
            .limit(limit)
        )
    else:
        filters: list[Any] = [
            CommunityTierList.visibility == "public",
            CommunityTierList.is_hidden.is_(False),
        ]
        if viewer is not None:
            blocked_ids = await community_v2_service.get_blocked_user_ids(db, viewer.id)
            if blocked_ids:
                filters.append(
                    or_(
                        CommunityTierList.user_id.is_(None),
                        ~CommunityTierList.user_id.in_(list(blocked_ids)),
                    )
                )
        if q and q.strip():
            like = f"%{escape_like(q.strip())}%"
            filters.append(
                or_(
                    CommunityTierList.title.ilike(like, escape="\\"),
                    CommunityTierList.user_handle.ilike(like, escape="\\"),
                )
            )
        stmt = select(CommunityTierList).where(*filters)
        if sort == "trending":
            stmt = stmt.order_by(
                desc(CommunityTierList.is_featured),
                desc(CommunityTierList.likes_count + CommunityTierList.remixes_count * 2),
                CommunityTierList.created_at.desc(),
            )
        elif sort == "remixed":
            stmt = stmt.order_by(
                desc(CommunityTierList.remixes_count),
                desc(CommunityTierList.likes_count),
                CommunityTierList.created_at.desc(),
            )
        else:
            stmt = stmt.order_by(
                desc(CommunityTierList.is_featured),
                CommunityTierList.created_at.desc(),
            )
        stmt = stmt.offset(offset).limit(limit)
    models = list((await db.execute(stmt)).scalars().all())
    return await _hydrate_tier_lists(db, models, viewer=viewer)


@router.post(
    "/tier-lists",
    response_model=CommunityTierListResponse,
    dependencies=[Depends(rate_limit_dependency("community_tier_list", limit=20, window_seconds=60))],
)
async def create_community_tier_list(
    data: CommunityTierListCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Save or publish an anime tier list (private draft or public community showcase)."""
    if not await community_v2_service.is_flag_enabled(db, "community_tier_list_creation_enabled", True):
        raise HTTPException(status_code=403, detail="Tier list creation is temporarily disabled.")
    policy = await community_service.get_community_moderation_policy(db)
    community_service._assert_no_blocked_terms(
        policy.blocked_post_terms, title=data.title, body=data.description
    )
    now = datetime.now(timezone.utc)
    clean_rows_json = json.dumps(
        [{"tier": r.tier, "anime_ids": list(r.anime_ids)} for r in data.rows]
    )
    tl = CommunityTierList(
        id=str(uuid.uuid4())[:8],
        user_id=current_user.id,
        user_handle=current_user.username,
        title=data.title.strip(),
        description=data.description.strip() if data.description else None,
        visibility=data.visibility,
        rows_json=clean_rows_json,
        created_at=now,
        updated_at=now,
    )
    db.add(tl)
    await db.commit()
    await db.refresh(tl)
    hydrated = await _hydrate_tier_lists(db, [tl], viewer=current_user)
    return hydrated[0]


@router.post(
    "/tier-lists/{tier_list_id}/interact",
    response_model=TierListInteractionResponse,
    dependencies=[Depends(rate_limit_dependency("community_tier_list_interact", limit=60, window_seconds=60))],
)
async def interact_tier_list(
    tier_list_id: str,
    payload: TierListInteractionRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Like or bookmark a public community tier list."""
    return await community_v2_service.toggle_tier_list_interaction(
        db=db, tier_list_id=tier_list_id, user=current_user, kind=payload.kind
    )


@router.get("/tier-lists/{tier_list_id}/comments", response_model=List[TierListCommentResponse])
async def list_tier_list_comments(
    tier_list_id: str,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Fetch discussion comments for a community tier list."""
    return await community_v2_service.list_tier_list_comments(
        db=db, tier_list_id=tier_list_id, viewer=viewer
    )


@router.post(
    "/tier-lists/{tier_list_id}/comments",
    response_model=TierListCommentResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_dependency("community_tier_list_comment", limit=25, window_seconds=60))],
)
async def create_tier_list_comment(
    tier_list_id: str,
    payload: TierListCommentCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Post a discussion comment on a public community tier list."""
    policy = await community_service.get_community_moderation_policy(db)
    return await community_v2_service.add_tier_list_comment(
        db=db,
        tier_list_id=tier_list_id,
        user=current_user,
        body=payload.body,
        blocked_terms=policy.blocked_post_terms,
    )


@router.post(
    "/tier-lists/{tier_list_id}/remix",
    response_model=CommunityTierListResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_dependency("community_tier_list_remix", limit=15, window_seconds=60))],
)
async def remix_community_tier_list(
    tier_list_id: str,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: Optional[TierListRemixRequest] = None,
):
    """Clone an existing public tier list's pool and tiers into a new editable user board."""
    if not await community_v2_service.is_flag_enabled(db, "community_tier_list_social_enabled", True):
        raise HTTPException(status_code=403, detail="Tier list remixing is currently disabled.")
    src = (
        await db.execute(
            select(CommunityTierList).where(
                CommunityTierList.id == tier_list_id,
                CommunityTierList.is_hidden.is_(False),
                or_(
                    CommunityTierList.visibility == "public",
                    CommunityTierList.user_id == current_user.id,
                ),
            )
        )
    ).scalar_one_or_none()
    if src is None:
        raise HTTPException(status_code=404, detail="Source tier list not found")

    now = datetime.now(timezone.utc)
    custom_title = payload.title.strip() if payload and payload.title else f"{src.title[:130]} (Remix)"
    vis = payload.visibility if payload else "private"
    cloned = CommunityTierList(
        id=str(uuid.uuid4())[:8],
        user_id=current_user.id,
        user_handle=current_user.username,
        title=custom_title,
        description=src.description,
        visibility=vis,
        rows_json=src.rows_json,
        remixed_from_id=src.id,
        created_at=now,
        updated_at=now,
    )
    db.add(cloned)
    await db.execute(
        update(CommunityTierList)
        .where(CommunityTierList.id == src.id)
        .values(remixes_count=CommunityTierList.remixes_count + 1)
    )
    await db.commit()
    await db.refresh(cloned)
    hydrated = await _hydrate_tier_lists(db, [cloned], viewer=current_user)
    return hydrated[0]


@router.put("/tier-lists/{tier_list_id}", response_model=CommunityTierListResponse)
async def update_community_tier_list(
    tier_list_id: str,
    data: CommunityTierListCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update an existing saved tier list owned by the current user (or admin)."""
    existing = (
        await db.execute(select(CommunityTierList).where(CommunityTierList.id == tier_list_id))
    ).scalar_one_or_none()
    if existing is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    is_owner = (
        existing.user_id == current_user.id
        if existing.user_id is not None
        else existing.user_handle == current_user.username
    )
    if not is_owner and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(status_code=403, detail="You can only modify your own tier lists")

    policy = await community_service.get_community_moderation_policy(db)
    community_service._assert_no_blocked_terms(
        policy.blocked_post_terms,
        title=data.title.strip(),
        body=data.description.strip() if data.description else "",
    )

    existing.title = data.title.strip()
    existing.description = data.description.strip() if data.description else None
    existing.visibility = data.visibility
    existing.rows_json = json.dumps(
        [{"tier": r.tier, "anime_ids": list(r.anime_ids)} for r in data.rows]
    )
    existing.updated_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(existing)
    hydrated = await _hydrate_tier_lists(db, [existing], viewer=current_user)
    if not hydrated:
        raise HTTPException(status_code=500, detail="Failed to hydrate updated tier list")
    return hydrated[0]


@router.delete("/tier-lists/{tier_list_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_community_tier_list(
    tier_list_id: str,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a saved tier list owned by the current user (or admin)."""
    existing = (
        await db.execute(select(CommunityTierList).where(CommunityTierList.id == tier_list_id))
    ).scalar_one_or_none()
    if existing is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    is_owner = (
        existing.user_id == current_user.id
        if existing.user_id is not None
        else existing.user_handle == current_user.username
    )
    if not is_owner and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(status_code=403, detail="You can only delete your own tier lists")
    await db.delete(existing)
    await db.commit()


# ─── Feature 5: Synced Watch Party Companion Room ─────────────────────────────


def _parse_handle_list(raw: Optional[str]) -> list[str]:
    if not raw:
        return []
    try:
        data = json.loads(raw)
        if isinstance(data, list):
            return [str(x).strip() for x in data if str(x).strip()]
    except Exception:
        pass
    return []


def _is_banned_from_room(room: WatchPartyRoom, user: User) -> bool:
    banned = {h.lower() for h in _parse_handle_list(getattr(room, "banned_handles_json", None))}
    return f"id:{user.id}" in banned or user.username.strip().lower() in banned


def _can_control_watch_room(room: WatchPartyRoom, user: User) -> bool:
    if user.role in {"moderator", "admin", "super_admin"}:
        return True
    if room.host_user_id is not None:
        if room.host_user_id == user.id:
            return True
    elif room.host_handle.strip().lower() == user.username.strip().lower():
        return True
    cohosts = {h.lower() for h in _parse_handle_list(getattr(room, "co_host_handles_json", None))}
    return user.username.strip().lower() in cohosts


def _serialize_watch_party_message(
    m: WatchPartyMessage,
    anime_genres_map: Optional[dict[int, list[str]]] = None,
) -> WatchPartyChatMessage:
    linked_row = getattr(m, "linked_anime", None)
    genres = (
        anime_genres_map.get(linked_row.id, [])
        if anime_genres_map and linked_row is not None
        else []
    )
    return WatchPartyChatMessage(
        id=m.id,
        user_handle=m.user_handle,
        user_avatar=m.user_avatar,
        timestamp_seconds=m.timestamp_seconds,
        message=m.message,
        media_url=getattr(m, "media_url", None),
        media_type=getattr(m, "media_type", None),
        linked_anime=community_service.build_linked_anime_snippet(linked_row, genres=genres),
        created_at=m.created_at,
    )


def _live_room_response(
    room: WatchPartyRoom,
    msgs: List[WatchPartyMessage],
    anime_genres_map: Optional[dict[int, list[str]]] = None,
) -> WatchPartyRoomResponse:
    now = datetime.now(timezone.utc)
    try:
        viewers: dict[str, str] = json.loads(room.active_viewers_json or "{}")
        if not isinstance(viewers, dict):
            viewers = {}
    except (ValueError, TypeError):
        viewers = {}

    active_count = 0
    for ts_str in viewers.values():
        try:
            seen = datetime.fromisoformat(str(ts_str).replace("Z", "+00:00"))
            if seen.tzinfo is None:
                seen = seen.replace(tzinfo=timezone.utc)
            if (now - seen).total_seconds() <= 90:
                active_count += 1
        except Exception:
            continue

    dur = max(60, int(getattr(room, "duration_seconds", 1440) or 1440))
    eff_ts = max(0, int(room.current_timestamp_seconds or 0))
    if room.is_playing and room.synced_at:
        synced_at = room.synced_at if room.synced_at.tzinfo else room.synced_at.replace(tzinfo=timezone.utc)
        elapsed = max(0, int((now - synced_at).total_seconds()))
        eff_ts = min(dur, eff_ts + elapsed)

    return WatchPartyRoomResponse(
        id=room.id,
        anime_id=room.anime_id,
        anime_title=room.anime_title,
        anime_cover=room.anime_cover,
        episode_number=room.episode_number,
        room_title=room.room_title,
        host_handle=room.host_handle,
        co_host_handles=_parse_handle_list(getattr(room, "co_host_handles_json", None)),
        member_count=max(1, active_count),
        is_playing=bool(room.is_playing),
        current_timestamp_seconds=eff_ts,
        duration_seconds=dur,
        companion_youtube_id=getattr(room, "companion_youtube_id", None),
        is_closed=bool(getattr(room, "is_closed", False)),
        created_at=room.created_at,
        messages=[_serialize_watch_party_message(m, anime_genres_map) for m in msgs[-200:]],
    )


async def _load_recent_room_messages(
    db: AsyncSession,
    room_id: str,
    limit: int = 200,
) -> List[WatchPartyMessage]:
    msgs = list(
        (
            await db.execute(
                select(WatchPartyMessage)
                .where(WatchPartyMessage.room_id == room_id)
                .options(selectinload(WatchPartyMessage.linked_anime))
                .execution_options(populate_existing=True)
                .order_by(WatchPartyMessage.created_at.desc())
                .limit(limit)
            )
        )
        .scalars()
        .all()
    )
    msgs.reverse()
    return msgs


async def _load_recent_watch_party_messages_by_room(
    db: AsyncSession,
    room_ids: List[str],
    per_room_limit: int = 200,
) -> tuple[dict[str, List[WatchPartyMessage]], dict[int, list[str]]]:
    if not room_ids:
        return {}, {}
    ranked = (
        select(
            WatchPartyMessage.id.label("id"),
            func.row_number()
            .over(
                partition_by=WatchPartyMessage.room_id,
                order_by=WatchPartyMessage.created_at.desc(),
            )
            .label("rn"),
        )
        .where(WatchPartyMessage.room_id.in_(room_ids))
        .subquery()
    )
    all_msgs = list(
        (
            await db.execute(
                select(WatchPartyMessage)
                .join(ranked, WatchPartyMessage.id == ranked.c.id)
                .where(ranked.c.rn <= per_room_limit)
                .options(selectinload(WatchPartyMessage.linked_anime))
                .execution_options(populate_existing=True)
                .order_by(WatchPartyMessage.created_at.asc())
            )
        )
        .scalars()
        .all()
    )
    msgs_by_room: dict[str, List[WatchPartyMessage]] = {}
    anime_ids: list[int] = []
    for m in all_msgs:
        msgs_by_room.setdefault(m.room_id, []).append(m)
        if getattr(m, "linked_anime_id", None) is not None:
            anime_ids.append(m.linked_anime_id)
    genres_map = (
        await community_service._load_anime_genres_map(db, anime_ids) if anime_ids else {}
    )
    return msgs_by_room, genres_map


async def _serialize_live_room(
    db: AsyncSession,
    room: WatchPartyRoom,
    msgs: List[WatchPartyMessage],
) -> WatchPartyRoomResponse:
    anime_ids = [
        m.linked_anime_id
        for m in msgs[-200:]
        if getattr(m, "linked_anime_id", None) is not None
    ]
    genres_map = (
        await community_service._load_anime_genres_map(db, anime_ids) if anime_ids else {}
    )
    return _live_room_response(room, msgs, anime_genres_map=genres_map)


@router.get("/watch-party/rooms", response_model=List[WatchPartyRoomResponse])
async def list_watch_party_rooms(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """List active live synchronized watch party companion rooms."""
    stmt = (
        select(WatchPartyRoom)
        .where(WatchPartyRoom.is_closed.is_(False))
        .order_by(WatchPartyRoom.created_at.desc())
        .limit(100)
    )
    rooms = list((await db.execute(stmt)).scalars().all())
    if viewer is not None:
        blocked_ids = await community_v2_service.get_blocked_user_ids(db, viewer.id)
        if blocked_ids:
            rooms = [r for r in rooms if r.host_user_id not in blocked_ids]
    if not rooms:
        return []
    room_ids = [r.id for r in rooms]
    msgs_by_room, genres_map = await _load_recent_watch_party_messages_by_room(db, room_ids, per_room_limit=200)
    return [_live_room_response(r, msgs_by_room.get(r.id, []), anime_genres_map=genres_map) for r in rooms]


@router.post(
    "/watch-party/rooms",
    response_model=WatchPartyRoomResponse,
    dependencies=[Depends(rate_limit_dependency("watch_party_create", limit=15, window_seconds=60))],
)
async def create_watch_party_room(
    data: WatchPartyRoomCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Host a new synchronized episode watch party room."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=data.anime_id)
    if anime is None or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")

    policy = await community_service.get_community_moderation_policy(db)
    community_service._assert_no_blocked_terms(policy.blocked_post_terms, title=data.room_title)

    companion_id = data.companion_youtube_url
    if companion_id and not await community_v2_service.is_flag_enabled(db, "community_watch_party_embeds_enabled", True):
        raise HTTPException(status_code=403, detail="Watch party companion embeds are currently disabled.")

    title = anime.title_english or anime.title_romaji or "Featured Anime"
    cover = anime.cover_image_large or anime.cover_image_medium
    now = datetime.now(timezone.utc)
    rid = f"wp_{uuid.uuid4().hex[:8]}"
    room = WatchPartyRoom(
        id=rid,
        anime_id=anime.id,
        anime_title=title[:300],
        anime_cover=cover,
        episode_number=max(1, data.episode_number),
        room_title=data.room_title.strip(),
        host_user_id=current_user.id,
        host_handle=current_user.username,
        is_playing=False,
        current_timestamp_seconds=0,
        duration_seconds=max(60, min(36000, data.duration_seconds)),
        companion_youtube_id=companion_id,
        co_host_handles_json="[]",
        banned_handles_json="[]",
        is_closed=False,
        synced_at=now,
        active_viewers_json=json.dumps({current_user.username: now.isoformat()}),
        created_at=now,
    )
    db.add(room)
    await db.commit()
    await db.refresh(room)
    return _live_room_response(room, [])


@router.get("/watch-party/rooms/{room_id}", response_model=WatchPartyRoomResponse)
async def get_watch_party_room(
    room_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Get real-time room state and chat for a watch party companion room."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None or getattr(room, "is_closed", False):
        raise HTTPException(status_code=404, detail="Watch party room not found")

    if viewer is not None:
        if _is_banned_from_room(room, viewer):
            raise HTTPException(status_code=403, detail="You have been removed from this watch party room.")

        now = datetime.now(timezone.utc)
        try:
            viewers: dict[str, str] = json.loads(room.active_viewers_json or "{}")
            if not isinstance(viewers, dict):
                viewers = {}
        except (ValueError, TypeError):
            viewers = {}
        prev_raw = viewers.get(viewer.username)
        should_save = False
        if prev_raw is None:
            should_save = True
        else:
            try:
                prev_dt = datetime.fromisoformat(str(prev_raw).replace("Z", "+00:00"))
                if prev_dt.tzinfo is None:
                    prev_dt = prev_dt.replace(tzinfo=timezone.utc)
                should_save = (now - prev_dt).total_seconds() >= 20
            except Exception:
                should_save = True
        if should_save:
            viewers[viewer.username] = now.isoformat()
            room.active_viewers_json = json.dumps(viewers)
            await db.commit()
            await db.refresh(room)

    msgs = await _load_recent_room_messages(db, room.id, limit=200)
    if viewer is not None:
        blocked_ids = await community_v2_service.get_blocked_user_ids(db, viewer.id)
        if blocked_ids:
            msgs = [m for m in msgs if m.user_id not in blocked_ids]
    return await _serialize_live_room(db, room, msgs)


@router.post(
    "/watch-party/rooms/{room_id}/chat",
    response_model=WatchPartyChatMessage,
    dependencies=[Depends(rate_limit_dependency("watch_party_chat", limit=45, window_seconds=60))],
)
async def post_watch_party_chat(
    room_id: str,
    data: WatchPartyChatRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Post a reaction comment, animated GIF, or shared Anime card tagged with playback timestamp."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None or getattr(room, "is_closed", False):
        raise HTTPException(status_code=404, detail="Watch party room not found")
    if _is_banned_from_room(room, current_user):
        raise HTTPException(status_code=403, detail="You are banned from chatting in this room.")

    if (data.media_url or data.linked_anime_id is not None) and not await community_v2_service.is_flag_enabled(
        db, "community_gif_chat_enabled", True
    ):
        raise HTTPException(
            status_code=403,
            detail="GIF and Anime card attachments in Watch Party chat are currently disabled by an administrator.",
        )

    policy = await community_service.get_community_moderation_policy(db)
    community_service._assert_no_blocked_terms(policy.blocked_post_terms, body=data.message)

    linked_anime_row: Optional[Anime] = None
    linked_genres: list[str] = []
    if data.linked_anime_id is not None:
        linked_anime_row = await AnimeService.resolve_anime_ref(db=db, anime_id=data.linked_anime_id)
        if linked_anime_row is None or getattr(linked_anime_row, "is_deleted", False):
            raise HTTPException(status_code=404, detail="Linked anime not found")
        gmap = await community_service._load_anime_genres_map(db, [linked_anime_row.id])
        linked_genres = gmap.get(linked_anime_row.id, [])

    now = datetime.now(timezone.utc)
    dur = max(60, int(getattr(room, "duration_seconds", 1440) or 1440))
    msg = WatchPartyMessage(
        id=f"msg_{uuid.uuid4().hex[:8]}",
        room_id=room.id,
        user_id=current_user.id,
        user_handle=current_user.username,
        user_avatar=getattr(current_user, "avatar_url", None),
        timestamp_seconds=max(0, min(dur, data.timestamp_seconds)),
        message=data.message.strip(),
        media_url=data.media_url,
        media_type=data.media_type if data.media_url else None,
        linked_anime_id=linked_anime_row.id if linked_anime_row is not None else None,
        created_at=now,
    )
    db.add(msg)
    try:
        viewers = json.loads(room.active_viewers_json or "{}")
        if not isinstance(viewers, dict):
            viewers = {}
    except (ValueError, TypeError):
        viewers = {}
    viewers[current_user.username] = now.isoformat()
    room.active_viewers_json = json.dumps(viewers)
    await db.commit()
    await db.refresh(msg)
    out = WatchPartyChatMessage(
        id=msg.id,
        user_handle=msg.user_handle,
        user_avatar=msg.user_avatar,
        timestamp_seconds=msg.timestamp_seconds,
        message=msg.message,
        media_url=msg.media_url,
        media_type=msg.media_type,
        linked_anime=community_service.build_linked_anime_snippet(linked_anime_row, genres=linked_genres),
        created_at=msg.created_at,
    )
    await watch_party_ws_manager.broadcast(
        room_id,
        {"type": "chat", "message": out.model_dump(mode="json")},
    )
    return out


@router.post(
    "/watch-party/rooms/{room_id}/sync",
    response_model=WatchPartyRoomResponse,
    dependencies=[Depends(rate_limit_dependency("watch_party_sync", limit=60, window_seconds=60))],
)
async def sync_watch_party_playback(
    room_id: str,
    data: WatchPartySyncRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update room synchronized playback state (host, co-host, or moderator/admin only)."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None or getattr(room, "is_closed", False):
        raise HTTPException(status_code=404, detail="Watch party room not found")
    if not _can_control_watch_room(room, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the watch party host or co-host can control synchronized playback.",
        )

    now = datetime.now(timezone.utc)
    dur = max(60, int(getattr(room, "duration_seconds", 1440) or 1440))
    clamped_ts = max(0, min(dur, data.current_timestamp_seconds))
    room.is_playing = data.is_playing
    room.current_timestamp_seconds = clamped_ts
    room.synced_at = now
    try:
        viewers = json.loads(room.active_viewers_json or "{}")
        if not isinstance(viewers, dict):
            viewers = {}
    except (ValueError, TypeError):
        viewers = {}
    viewers[current_user.username] = now.isoformat()
    room.active_viewers_json = json.dumps(viewers)
    await db.commit()
    await db.refresh(room)
    await watch_party_ws_manager.broadcast(
        room_id,
        {
            "type": "sync",
            "is_playing": room.is_playing,
            "current_timestamp_seconds": clamped_ts,
            "actor": current_user.username,
        },
    )
    msgs = await _load_recent_room_messages(db, room.id, limit=200)
    return await _serialize_live_room(db, room, msgs)


@router.post("/watch-party/rooms/{room_id}/cohosts", response_model=WatchPartyRoomResponse)
async def update_watch_party_cohost(
    room_id: str,
    payload: WatchPartyCoHostRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Grant or revoke co-host playback control inside a Watch Party room (host or admin)."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None or getattr(room, "is_closed", False):
        raise HTTPException(status_code=404, detail="Watch party room not found")
    is_primary_host = (
        room.host_user_id == current_user.id
        if room.host_user_id is not None
        else room.host_handle.lower() == current_user.username.lower()
    )
    if not is_primary_host and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(status_code=403, detail="Only the room host can assign co-hosts.")

    target_handle = payload.username.strip()
    cohosts = _parse_handle_list(getattr(room, "co_host_handles_json", None))
    if payload.action == "add":
        if target_handle.lower() not in {h.lower() for h in cohosts} and target_handle.lower() != room.host_handle.lower():
            cohosts.append(target_handle)
    else:
        cohosts = [h for h in cohosts if h.lower() != target_handle.lower()]

    room.co_host_handles_json = json.dumps(cohosts[:10])
    await db.commit()
    await db.refresh(room)
    await watch_party_ws_manager.broadcast(
        room_id,
        {"type": "cohosts_updated", "co_host_handles": cohosts[:10]},
    )
    msgs = await _load_recent_room_messages(db, room.id, limit=200)
    return await _serialize_live_room(db, room, msgs)


@router.post("/watch-party/rooms/{room_id}/kick", status_code=status.HTTP_204_NO_CONTENT)
async def kick_watch_party_participant(
    room_id: str,
    payload: WatchPartyKickRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Kick and optionally ban a disruptive participant from a Watch Party room (host/co-host/mod)."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None or getattr(room, "is_closed", False):
        raise HTTPException(status_code=404, detail="Watch party room not found")
    if not _can_control_watch_room(room, current_user):
        raise HTTPException(status_code=403, detail="Only room hosts/co-hosts or moderators can remove participants.")
    target = payload.username.strip()
    if target.lower() == room.host_handle.lower():
        raise HTTPException(status_code=400, detail="Cannot kick the primary room host.")

    if payload.ban:
        banned = _parse_handle_list(getattr(room, "banned_handles_json", None))
        if target.lower() not in {b.lower() for b in banned}:
            banned.append(target)
        target_user_id = await db.scalar(
            select(User.id).where(func.lower(User.username) == target.lower())
        )
        if target_user_id is not None:
            id_marker = f"id:{int(target_user_id)}"
            if id_marker not in banned:
                banned.append(id_marker)
        room.banned_handles_json = json.dumps(banned)
    cohosts = [h for h in _parse_handle_list(getattr(room, "co_host_handles_json", None)) if h.lower() != target.lower()]
    room.co_host_handles_json = json.dumps(cohosts)
    await db.commit()
    await watch_party_ws_manager.evict_user(room_id, target, reason="Removed by room moderator")


@router.delete("/watch-party/rooms/{room_id}", status_code=status.HTTP_204_NO_CONTENT)
async def close_watch_party_room(
    room_id: str,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Close an active watch party room (host or admin only)."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    is_host = (
        room.host_user_id == current_user.id
        if room.host_user_id is not None
        else room.host_handle == current_user.username
    )
    if not is_host and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the watch party host or admin can close this room.",
        )
    room.is_closed = True
    room.is_playing = False
    await db.commit()
    await watch_party_ws_manager.close_room(room_id, reason="Room closed by host")


@router.websocket("/watch-party/rooms/{room_id}/ws")
async def watch_party_websocket(websocket: WebSocket, room_id: str):
    """OWASP-hardened room WebSocket: initial frame/cookie auth (never token in query URL), BOLA + sliding rate limit."""
    await websocket.accept()
    user_id: Optional[int] = None
    registered = False
    try:
        # 1. Authenticate via HttpOnly cookie (with Origin allowlist) OR initial JSON auth frame (within 5s)
        cookie_token = websocket.cookies.get("access_token")
        token = None
        if cookie_token:
            from app.config import settings
            ws_origin = (websocket.headers.get("origin") or "").strip().rstrip("/")
            allowed_origins = {o.strip().rstrip("/") for o in (settings.CORS_ORIGINS or []) if o != "*"}
            if ws_origin and allowed_origins and ws_origin not in allowed_origins:
                await websocket.close(code=1008, reason="Cross-origin WebSocket rejected")
                return
            token = cookie_token
        if not token:
            try:
                raw_init = await asyncio.wait_for(websocket.receive_text(), timeout=5.0)
                if len(raw_init) > 4096:
                    await websocket.close(code=1008, reason="Oversized auth frame")
                    return
                init_msg = json.loads(raw_init)
                if isinstance(init_msg, dict) and init_msg.get("type") == "auth":
                    token = str(init_msg.get("token") or "").strip()
            except Exception:
                await websocket.close(code=1008, reason="Authentication handshake required")
                return

        payload = decode_access_token(token) if token else None
        if not payload or not payload.get("sub"):
            await websocket.close(code=1008, reason="Invalid or expired credentials")
            return

        uid = int(payload["sub"])
        async with async_session_factory() as db:
            if not await community_v2_service.is_flag_enabled(db, "community_watch_party_ws_enabled", True):
                await websocket.close(code=1008, reason="Watch party WebSocket disabled by administrator")
                return
            user = (await db.execute(select(User).where(User.id == uid))).scalar_one_or_none()
            if user is None or not user.is_active:
                await websocket.close(code=1008, reason="Account disabled or missing")
                return
            if await _validate_token_session(db, user, payload, strict=False) is None:
                await websocket.close(code=1008, reason="Session expired or revoked")
                return
            room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
            if room is None or getattr(room, "is_closed", False):
                await websocket.close(code=1008, reason="Watch party room unavailable")
                return
            if _is_banned_from_room(room, user):
                await websocket.close(code=1008, reason="Banned from room")
                return
            username = user.username
            avatar = user.avatar_url

        user_id = uid
        await watch_party_ws_manager.register(room_id, uid, username, websocket)
        registered = True
        await websocket.send_text(json.dumps({"type": "authed", "room_id": room_id, "username": username}))

        while True:
            raw_msg = await websocket.receive_text()
            if len(raw_msg) > 16384:
                await websocket.send_text(json.dumps({"type": "error", "detail": "Payload exceeds maximum frame size."}))
                continue

            allowed, _, retry_after = await cache_service.check_rate_limit(
                key=f"rl:ws_wp:{room_id}:{uid}",
                limit=20,
                window_seconds=10,
            )
            if not allowed:
                await websocket.send_text(
                    json.dumps({"type": "error", "detail": f"Rate limit exceeded. Retry in {retry_after}s."})
                )
                continue

            try:
                frame = json.loads(raw_msg)
            except Exception:
                await websocket.send_text(json.dumps({"type": "error", "detail": "Malformed JSON frame."}))
                continue
            if not isinstance(frame, dict):
                continue

            msg_type = str(frame.get("type") or "").strip().lower()
            if msg_type == "ping":
                await websocket.send_text(json.dumps({"type": "pong"}))
                continue

            async with async_session_factory() as db:
                room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
                if room is None or getattr(room, "is_closed", False):
                    await websocket.close(code=1000, reason="Room closed")
                    return
                user_row = (await db.execute(select(User).where(User.id == uid))).scalar_one_or_none()
                if user_row is None or not user_row.is_active:
                    await websocket.close(code=1008, reason="Account restricted")
                    return
                banned = {h.lower() for h in _parse_handle_list(getattr(room, "banned_handles_json", None))}
                if user_row.username.strip().lower() in banned:
                    await websocket.close(code=1008, reason="Banned from room")
                    return

                dur = max(60, int(getattr(room, "duration_seconds", 1440) or 1440))
                if msg_type == "sync":
                    if not _can_control_watch_room(room, user_row):
                        await websocket.send_text(
                            json.dumps({"type": "error", "detail": "Only host or co-host controls playback."})
                        )
                        continue
                    try:
                        req = WatchPartySyncRequest.model_validate(frame)
                    except Exception:
                        await websocket.send_text(json.dumps({"type": "error", "detail": "Invalid sync payload."}))
                        continue
                    clamped_ts = max(0, min(dur, req.current_timestamp_seconds))
                    room.is_playing = req.is_playing
                    room.current_timestamp_seconds = clamped_ts
                    room.synced_at = datetime.now(timezone.utc)
                    await db.commit()
                    await watch_party_ws_manager.broadcast(
                        room_id,
                        {
                            "type": "sync",
                            "is_playing": room.is_playing,
                            "current_timestamp_seconds": clamped_ts,
                            "actor": user_row.username,
                        },
                    )
                elif msg_type == "chat":
                    try:
                        req = WatchPartyChatRequest.model_validate(frame)
                        if (req.media_url or req.linked_anime_id is not None) and not await community_v2_service.is_flag_enabled(
                            db, "community_gif_chat_enabled", True
                        ):
                            await websocket.send_text(
                                json.dumps(
                                    {
                                        "type": "error",
                                        "detail": "GIF and Anime attachments in chat are disabled by an administrator.",
                                    }
                                )
                            )
                            continue
                        policy = await community_service.get_community_moderation_policy(db)
                        community_service._assert_no_blocked_terms(policy.blocked_post_terms, body=req.message)
                    except HTTPException as he:
                        await websocket.send_text(json.dumps({"type": "error", "detail": str(he.detail)}))
                        continue
                    except Exception:
                        await websocket.send_text(json.dumps({"type": "error", "detail": "Invalid chat message."}))
                        continue

                    linked_anime_row: Optional[Anime] = None
                    linked_genres: list[str] = []
                    if req.linked_anime_id is not None:
                        linked_anime_row = await AnimeService.resolve_anime_ref(
                            db=db, anime_id=req.linked_anime_id
                        )
                        if linked_anime_row is None or getattr(linked_anime_row, "is_deleted", False):
                            await websocket.send_text(
                                json.dumps({"type": "error", "detail": "Linked anime not found."})
                            )
                            continue
                        gmap = await community_service._load_anime_genres_map(db, [linked_anime_row.id])
                        linked_genres = gmap.get(linked_anime_row.id, [])

                    now = datetime.now(timezone.utc)
                    chat_msg = WatchPartyMessage(
                        id=f"msg_{uuid.uuid4().hex[:8]}",
                        room_id=room.id,
                        user_id=uid,
                        user_handle=username,
                        user_avatar=avatar,
                        timestamp_seconds=max(0, min(dur, req.timestamp_seconds)),
                        message=req.message.strip(),
                        media_url=req.media_url,
                        media_type=req.media_type if req.media_url else None,
                        linked_anime_id=linked_anime_row.id if linked_anime_row is not None else None,
                        created_at=now,
                    )
                    db.add(chat_msg)
                    await db.commit()
                    await db.refresh(chat_msg)
                    out = WatchPartyChatMessage(
                        id=chat_msg.id,
                        user_handle=chat_msg.user_handle,
                        user_avatar=chat_msg.user_avatar,
                        timestamp_seconds=chat_msg.timestamp_seconds,
                        message=chat_msg.message,
                        media_url=chat_msg.media_url,
                        media_type=chat_msg.media_type,
                        linked_anime=community_service.build_linked_anime_snippet(
                            linked_anime_row, genres=linked_genres
                        ),
                        created_at=chat_msg.created_at,
                    )
                    await watch_party_ws_manager.broadcast(
                        room_id,
                        {"type": "chat", "message": out.model_dump(mode="json")},
                    )
    except WebSocketDisconnect:
        pass
    finally:
        if registered and user_id is not None:
            await watch_party_ws_manager.unregister(room_id, user_id, websocket)


@router.get("/gifs")
async def search_community_gifs(
    _: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    q: str = Query(default="", max_length=80),
    page: int = Query(default=1, ge=1, le=50),
    limit: int = Query(default=24, ge=1, le=36),
    _rl: None = Depends(rate_limit_dependency("community_gifs", limit=30, window_seconds=60)),
):
    """Server-side GIF search/trending proxy (KLIPY / GIPHY) keeping API keys strictly server-side."""
    from app.services.gif_service import GifService

    flag_row = await db.get(SystemSetting, "community_gif_chat_enabled")
    if flag_row and flag_row.value_json:
        try:
            if json.loads(flag_row.value_json) is False:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="GIF search in community chat is currently disabled.",
                )
        except HTTPException:
            raise
        except Exception:
            pass
    return await GifService.search_gifs(db, q=q, page=page, limit=limit)

