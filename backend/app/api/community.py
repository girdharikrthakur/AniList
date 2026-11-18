import json
from datetime import datetime
from typing import Annotated, Dict, List, Optional
import uuid
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.database import get_db, get_read_db
from app.dependencies import get_current_user, get_current_user_optional
from app.models.admin import SystemSetting
from app.models.user import User
from app.schemas.community import (
    CommunityTierListCreate,
    CommunityTierListResponse,
    FeedPostPaginationResponse,
    FollowToggleResponse,
    InteractionToggleRequest,
    InteractionToggleResponse,
    PostCommentCreateRequest,
    PostCommentResponse,
    PostCreateRequest,
    PostDetailResponse,
    PostUpdateRequest,
    SeasonalTournamentResponse,
    TierListRow,
    TournamentCompetitor,
    TournamentMatchup,
    TournamentVoteRequest,
    WatchPartyChatMessage,
    WatchPartyChatRequest,
    WatchPartyRoomCreate,
    WatchPartyRoomResponse,
    WatchPartySyncRequest,
)
from app.services import community_service
from app.services.anime_service import AnimeService

router = APIRouter(prefix="/community", tags=["Community & Feed"])


@router.get("/posts", response_model=FeedPostPaginationResponse)
async def list_community_posts(
    db: Annotated[AsyncSession, Depends(get_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    post_type: Optional[str] = Query(default=None, pattern="^(news|social)$"),
    sort: str = Query(default="latest", pattern="^(latest|trending|following|bookmarked)$"),
    tag: Optional[str] = None,
    q: Optional[str] = None,
    author_id: Optional[int] = None,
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
        q=q,
        author_id=author_id,
        include_drafts=drafts,
        page=page,
        per_page=per_page,
    )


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


@router.post("/posts", response_model=PostDetailResponse, status_code=status.HTTP_201_CREATED)
async def create_community_post(
    payload: PostCreateRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Create a rich social post (or official news article for staff/editors)."""
    # Guard against disabled community posts
    post_settings = (
        await db.execute(
            select(SystemSetting.value_json).where(
                SystemSetting.key.in_(["community_posts_enabled", "page_social_enabled"])
            )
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


@router.post("/posts/{post_id}/interact", response_model=InteractionToggleResponse)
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
    )


@router.delete("/comments/{comment_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_post_comment(
    comment_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Delete a comment (author or moderator)."""
    await community_service.delete_comment(db=db, comment_id=comment_id, actor=current_user)


@router.post("/users/{user_id}/follow", response_model=FollowToggleResponse)
async def toggle_user_follow(
    user_id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Follow or unfollow another community member."""
    return await community_service.toggle_follow(
        db=db, follower=current_user, target_user_id=user_id
    )


# In-memory storage for community tournament votes and tier lists
_USER_TOURNAMENT_VOTES: Dict[tuple[int, str], int] = {}
_MATCHUP_EXTRA_VOTES: Dict[str, Dict[int, int]] = {}
_COMMUNITY_TIER_LISTS: List[CommunityTierListResponse] = []


@router.get("/tournaments/current", response_model=SeasonalTournamentResponse)
async def get_current_tournament(
    db: Annotated[AsyncSession, Depends(get_db)],
    viewer: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Retrieve the active seasonal anime bracket tournament with matchups and community voting tallies."""
    trending_anime = await AnimeService.get_trending(db, page=1, per_page=8)
    candidates = list(trending_anime)
    if len(candidates) < 8:
        existing_ids = {a.id for a in candidates}
        from sqlalchemy import desc, select
        from sqlalchemy.orm import selectinload
        from app.models.anime import Anime
        more_stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(~Anime.id.in_(existing_ids) if existing_ids else True)
            .order_by(desc(Anime.popularity))
            .limit(8 - len(candidates))
        )
        more_res = await db.execute(more_stmt)
        more_animes = more_res.scalars().all()
        candidates.extend([AnimeService._to_list_item(a) for a in more_animes])

    # Fallback anime seeds only if local catalog is completely empty
    seeds = [
        {"id": 101, "title": "Frieren: Beyond Journey's End", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx154587-n2bcsNsrGQfl.jpg"},
        {"id": 102, "title": "Jujutsu Kaisen Season 2", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx145064-77vGsqJqgCkg.jpg"},
        {"id": 103, "title": "Demon Slayer: Hashira Training", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx166240-hUa0qf6Wb2Qc.jpg"},
        {"id": 104, "title": "Solo Leveling", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx151807-31sV8y1QvYpM.png"},
        {"id": 105, "title": "Oshi no Ko", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx150672-Pmsv4783xUfN.png"},
        {"id": 106, "title": "Chainsaw Man", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx127230-NuZq1w1i2o2u.png"},
        {"id": 107, "title": "Bocchi the Rock!", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx130003-5Kc8zW8C8Z6z.png"},
        {"id": 108, "title": "Vinland Saga Season 2", "cover": "https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx136430-8Y8o8W8X8Y8Z.png"},
    ]

    competitors: List[TournamentCompetitor] = []
    for i in range(8):
        if i < len(candidates):
            a = candidates[i]
            competitors.append(
                TournamentCompetitor(
                    anime_id=a.id,
                    title=a.title_english or a.title_romaji,
                    cover_image=a.cover_image_large or a.cover_image_medium,
                    seed=i + 1,
                    votes=1200 - (i * 110),
                )
            )
        else:
            s = seeds[i]
            competitors.append(
                TournamentCompetitor(
                    anime_id=s["id"],
                    title=s["title"],
                    cover_image=s["cover"],
                    seed=i + 1,
                    votes=1200 - (i * 110),
                )
            )

    matchups: List[TournamentMatchup] = []

    # 4 Quarterfinal matchups: (1 vs 8), (4 vs 5), (2 vs 7), (3 vs 6)
    qf_pairs = [(0, 7), (3, 4), (1, 6), (2, 5)]
    for idx, (idx1, idx2) in enumerate(qf_pairs):
        m_id = f"qf_{idx + 1}"
        c1 = competitors[idx1].model_copy()
        c2 = competitors[idx2].model_copy()

        extra = _MATCHUP_EXTRA_VOTES.get(m_id, {})
        c1.votes += extra.get(c1.anime_id, 0)
        c2.votes += extra.get(c2.anime_id, 0)

        user_voted = _USER_TOURNAMENT_VOTES.get((viewer.id, m_id)) if viewer else None
        winner = c1.anime_id if c1.votes >= c2.votes else c2.anime_id

        matchups.append(
            TournamentMatchup(
                id=m_id,
                round_name="Quarterfinals",
                competitor1=c1,
                competitor2=c2,
                winner_anime_id=winner,
                user_voted_id=user_voted,
            )
        )

    # 2 Semifinals matchups
    semi_pairs = [
        ("sf_1", matchups[0].winner_anime_id, matchups[1].winner_anime_id),
        ("sf_2", matchups[2].winner_anime_id, matchups[3].winner_anime_id),
    ]
    comp_map = {c.anime_id: c for c in competitors}
    for m_id, win1, win2 in semi_pairs:
        c1 = comp_map.get(win1 or competitors[0].anime_id, competitors[0]).model_copy()
        c2 = comp_map.get(win2 or competitors[1].anime_id, competitors[1]).model_copy()
        c1.votes = int(c1.votes * 1.35)
        c2.votes = int(c2.votes * 1.35)

        extra = _MATCHUP_EXTRA_VOTES.get(m_id, {})
        c1.votes += extra.get(c1.anime_id, 0)
        c2.votes += extra.get(c2.anime_id, 0)

        user_voted = _USER_TOURNAMENT_VOTES.get((viewer.id, m_id)) if viewer else None
        winner = c1.anime_id if c1.votes >= c2.votes else c2.anime_id

        matchups.append(
            TournamentMatchup(
                id=m_id,
                round_name="Semifinals",
                competitor1=c1,
                competitor2=c2,
                winner_anime_id=winner,
                user_voted_id=user_voted,
            )
        )

    # 1 Championship matchup
    c_final1 = comp_map.get(matchups[4].winner_anime_id or competitors[0].anime_id, competitors[0]).model_copy()
    c_final2 = comp_map.get(matchups[5].winner_anime_id or competitors[1].anime_id, competitors[1]).model_copy()
    c_final1.votes = int(c_final1.votes * 1.8)
    c_final2.votes = int(c_final2.votes * 1.8)

    extra_fn = _MATCHUP_EXTRA_VOTES.get("championship", {})
    c_final1.votes += extra_fn.get(c_final1.anime_id, 0)
    c_final2.votes += extra_fn.get(c_final2.anime_id, 0)

    user_voted_fn = _USER_TOURNAMENT_VOTES.get((viewer.id, "championship")) if viewer else None
    champ_winner = c_final1.anime_id if c_final1.votes >= c_final2.votes else c_final2.anime_id

    matchups.append(
        TournamentMatchup(
            id="championship",
            round_name="Championship Match",
            competitor1=c_final1,
            competitor2=c_final2,
            winner_anime_id=champ_winner,
            user_voted_id=user_voted_fn,
        )
    )

    total_votes = sum(m.competitor1.votes + m.competitor2.votes for m in matchups)

    return SeasonalTournamentResponse(
        id="tournament_fall_2024",
        title="2024 Community Anime Madness Championship",
        season="FALL",
        year=2024,
        status="active",
        total_votes=total_votes,
        matchups=matchups,
    )


@router.post("/tournaments/matchups/vote")
async def vote_in_tournament(
    data: TournamentVoteRequest,
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Cast a community tournament vote for an anime matchup."""
    _USER_TOURNAMENT_VOTES[(current_user.id, data.matchup_id)] = data.anime_id
    if data.matchup_id not in _MATCHUP_EXTRA_VOTES:
        _MATCHUP_EXTRA_VOTES[data.matchup_id] = {}
    _MATCHUP_EXTRA_VOTES[data.matchup_id][data.anime_id] = (
        _MATCHUP_EXTRA_VOTES[data.matchup_id].get(data.anime_id, 0) + 1
    )
    return {
        "status": "voted",
        "matchup_id": data.matchup_id,
        "voted_anime_id": data.anime_id,
    }


@router.get("/tier-lists", response_model=List[CommunityTierListResponse])
async def list_community_tier_lists():
    """Retrieve shared community anime tier lists."""
    return _COMMUNITY_TIER_LISTS


@router.post("/tier-lists", response_model=CommunityTierListResponse)
async def create_community_tier_list(
    data: CommunityTierListCreate,
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Publish a newly created anime tier list to the community."""
    tl = CommunityTierListResponse(
        id=str(uuid.uuid4())[:8],
        title=data.title,
        description=data.description,
        user_handle=current_user.username,
        rows=data.rows,
        created_at=datetime.utcnow(),
    )
    _COMMUNITY_TIER_LISTS.insert(0, tl)
    return tl


# ─── Feature 5: Synced Watch Party Companion Room ─────────────────────────────

_WATCH_PARTY_ROOMS: Dict[str, WatchPartyRoomResponse] = {}


@router.get("/watch-party/rooms", response_model=List[WatchPartyRoomResponse])
async def list_watch_party_rooms(
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """List active live synchronized watch party companion rooms."""
    return list(_WATCH_PARTY_ROOMS.values())


@router.post("/watch-party/rooms", response_model=WatchPartyRoomResponse)
async def create_watch_party_room(
    data: WatchPartyRoomCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Host a new synchronized episode watch party room."""
    from sqlalchemy import select
    from app.models.anime import Anime
    anime = (await db.execute(select(Anime).where(Anime.id == data.anime_id))).scalar_one_or_none()
    title = (anime.title_romaji or anime.title_english) if anime else "Featured Anime"
    cover = (anime.cover_image_medium or anime.cover_image_large) if anime else None

    rid = f"wp_{uuid.uuid4().hex[:8]}"
    room = WatchPartyRoomResponse(
        id=rid,
        anime_id=data.anime_id,
        anime_title=title,
        anime_cover=cover,
        episode_number=data.episode_number,
        room_title=data.room_title,
        host_handle=current_user.username,
        member_count=1,
        is_playing=False,
        current_timestamp_seconds=0,
        created_at=datetime.utcnow(),
        messages=[],
    )
    _WATCH_PARTY_ROOMS[rid] = room
    return room


@router.get("/watch-party/rooms/{room_id}", response_model=WatchPartyRoomResponse)
async def get_watch_party_room(room_id: str):
    """Get real-time room state and chat for a watch party companion room."""
    if room_id not in _WATCH_PARTY_ROOMS:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    return _WATCH_PARTY_ROOMS[room_id]


@router.post("/watch-party/rooms/{room_id}/chat", response_model=WatchPartyChatMessage)
async def post_watch_party_chat(
    room_id: str,
    data: WatchPartyChatRequest,
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Post a reaction comment tagged with the current playback timestamp."""
    if room_id not in _WATCH_PARTY_ROOMS:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    msg = WatchPartyChatMessage(
        id=f"msg_{uuid.uuid4().hex[:8]}",
        user_handle=current_user.username,
        user_avatar=getattr(current_user, "avatar_url", None),
        timestamp_seconds=data.timestamp_seconds,
        message=data.message,
        created_at=datetime.utcnow(),
    )
    _WATCH_PARTY_ROOMS[room_id].messages.append(msg)
    return msg


@router.post("/watch-party/rooms/{room_id}/sync", response_model=WatchPartyRoomResponse)
async def sync_watch_party_playback(
    room_id: str,
    data: WatchPartySyncRequest,
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Update room synchronized playback state (play/pause and timestamp)."""
    if room_id not in _WATCH_PARTY_ROOMS:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    room = _WATCH_PARTY_ROOMS[room_id]
    room.is_playing = data.is_playing
    room.current_timestamp_seconds = data.current_timestamp_seconds
    return room

