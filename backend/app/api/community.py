import json
import re
from datetime import datetime, timezone
from typing import Annotated, Any, Dict, List, Optional
import uuid
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db, get_read_db
from app.dependencies import get_current_user, get_current_user_optional
from app.models.admin import SystemSetting
from app.models.community import (
    CommunityTierList,
    CommunityTournament,
    CommunityTournamentVote,
    WatchPartyMessage,
    WatchPartyRoom,
)
from app.models.user import User
from app.schemas.community import (
    AdminTournamentItem,
    AdminTournamentUpsertRequest,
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
    TierListAnimeItem,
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
        q=q,
        author_id=author_id,
        status_filter=status,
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
    await db.delete(target)
    await db.commit()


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
) -> List[CommunityTierListResponse]:
    """Hydrate TierListRow.animes from local Anime catalog so saved boards load directly."""
    parsed_items: list[tuple[CommunityTierList, list[dict[str, Any]]]] = []
    all_ids: set[int] = set()
    for tl in rows_models:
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
    scope: str = Query(default="community", pattern="^(community|mine)$"),
):
    """Retrieve shared community or current user's saved anime tier lists with hydrated anime cards."""
    if scope == "mine":
        if viewer is None:
            return []
        stmt = (
            select(CommunityTierList)
            .where(CommunityTierList.user_handle == viewer.username)
            .order_by(CommunityTierList.updated_at.desc())
        )
    else:
        stmt = (
            select(CommunityTierList)
            .where(CommunityTierList.visibility == "public")
            .order_by(CommunityTierList.created_at.desc())
            .limit(300)
        )
    models = list((await db.execute(stmt)).scalars().all())
    return await _hydrate_tier_lists(db, models)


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
    hydrated = await _hydrate_tier_lists(db, [tl])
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
    is_owner = (existing.user_id is not None and existing.user_id == current_user.id) or (
        existing.user_handle == current_user.username
    )
    if not is_owner and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(status_code=403, detail="You can only modify your own tier lists")

    existing.title = data.title.strip()
    existing.description = data.description.strip() if data.description else None
    existing.visibility = data.visibility
    existing.rows_json = json.dumps(
        [{"tier": r.tier, "anime_ids": list(r.anime_ids)} for r in data.rows]
    )
    existing.updated_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(existing)
    hydrated = await _hydrate_tier_lists(db, [existing])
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
    is_owner = (existing.user_id is not None and existing.user_id == current_user.id) or (
        existing.user_handle == current_user.username
    )
    if not is_owner and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(status_code=403, detail="You can only delete your own tier lists")
    await db.delete(existing)
    await db.commit()


# ─── Feature 5: Synced Watch Party Companion Room ─────────────────────────────


def _live_room_response(
    room: WatchPartyRoom,
    msgs: List[WatchPartyMessage],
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
            seen = datetime.fromisoformat(str(ts_str))
            if seen.tzinfo is None:
                seen = seen.replace(tzinfo=timezone.utc)
            if (now - seen).total_seconds() <= 90:
                active_count += 1
        except Exception:
            continue

    eff_ts = max(0, int(room.current_timestamp_seconds or 0))
    if room.is_playing and room.synced_at:
        synced_at = room.synced_at if room.synced_at.tzinfo else room.synced_at.replace(tzinfo=timezone.utc)
        elapsed = max(0, int((now - synced_at).total_seconds()))
        eff_ts += elapsed

    return WatchPartyRoomResponse(
        id=room.id,
        anime_id=room.anime_id,
        anime_title=room.anime_title,
        anime_cover=room.anime_cover,
        episode_number=room.episode_number,
        room_title=room.room_title,
        host_handle=room.host_handle,
        member_count=max(1, active_count),
        is_playing=bool(room.is_playing),
        current_timestamp_seconds=eff_ts,
        created_at=room.created_at,
        messages=[
            WatchPartyChatMessage(
                id=m.id,
                user_handle=m.user_handle,
                user_avatar=m.user_avatar,
                timestamp_seconds=m.timestamp_seconds,
                message=m.message,
                created_at=m.created_at,
            )
            for m in msgs[-200:]
        ],
    )


@router.get("/watch-party/rooms", response_model=List[WatchPartyRoomResponse])
async def list_watch_party_rooms(
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """List active live synchronized watch party companion rooms."""
    rooms = list(
        (await db.execute(select(WatchPartyRoom).order_by(WatchPartyRoom.created_at.desc()).limit(100)))
        .scalars()
        .all()
    )
    if not rooms:
        return []
    room_ids = [r.id for r in rooms]
    all_msgs = list(
        (
            await db.execute(
                select(WatchPartyMessage)
                .where(WatchPartyMessage.room_id.in_(room_ids))
                .order_by(WatchPartyMessage.created_at.asc())
            )
        )
        .scalars()
        .all()
    )
    msgs_by_room: dict[str, List[WatchPartyMessage]] = {}
    for m in all_msgs:
        msgs_by_room.setdefault(m.room_id, []).append(m)
    return [_live_room_response(r, msgs_by_room.get(r.id, [])) for r in rooms]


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
    if room is None:
        raise HTTPException(status_code=404, detail="Watch party room not found")

    if viewer is not None:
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
                prev_dt = datetime.fromisoformat(str(prev_raw))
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

    msgs = list(
        (
            await db.execute(
                select(WatchPartyMessage)
                .where(WatchPartyMessage.room_id == room.id)
                .order_by(WatchPartyMessage.created_at.asc())
                .limit(200)
            )
        )
        .scalars()
        .all()
    )
    return _live_room_response(room, msgs)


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
    """Post a reaction comment tagged with the current playback timestamp."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=404, detail="Watch party room not found")

    now = datetime.now(timezone.utc)
    msg = WatchPartyMessage(
        id=f"msg_{uuid.uuid4().hex[:8]}",
        room_id=room.id,
        user_id=current_user.id,
        user_handle=current_user.username,
        user_avatar=getattr(current_user, "avatar_url", None),
        timestamp_seconds=max(0, data.timestamp_seconds),
        message=data.message.strip(),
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
    return WatchPartyChatMessage(
        id=msg.id,
        user_handle=msg.user_handle,
        user_avatar=msg.user_avatar,
        timestamp_seconds=msg.timestamp_seconds,
        message=msg.message,
        created_at=msg.created_at,
    )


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
    """Update room synchronized playback state (host or admin only)."""
    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    is_host = (room.host_user_id is not None and room.host_user_id == current_user.id) or (
        room.host_handle == current_user.username
    )
    if not is_host and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the watch party host can control synchronized playback.",
        )

    now = datetime.now(timezone.utc)
    room.is_playing = data.is_playing
    room.current_timestamp_seconds = max(0, data.current_timestamp_seconds)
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
    msgs = list(
        (
            await db.execute(
                select(WatchPartyMessage)
                .where(WatchPartyMessage.room_id == room.id)
                .order_by(WatchPartyMessage.created_at.asc())
                .limit(200)
            )
        )
        .scalars()
        .all()
    )
    return _live_room_response(room, msgs)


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
    is_host = (room.host_user_id is not None and room.host_user_id == current_user.id) or (
        room.host_handle == current_user.username
    )
    if not is_host and current_user.role not in {"admin", "super_admin"}:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the watch party host or admin can close this room.",
        )
    await db.delete(room)
    await db.commit()

