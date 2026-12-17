from datetime import datetime, timezone
from typing import Dict, List, Optional
from fastapi import HTTPException, status
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.time_utils import ensure_utc, utc_now
from app.db.query_utils import escape_like
from app.models.anime import Anime, AnimeGenre
from app.models.watchlist import Watchlist, WatchlistHistory
from app.schemas.watchlist import (
    WatchlistCreate,
    WatchlistImportItem,
    WatchlistImportResult,
    WatchlistListResponse,
    WatchlistResponse,
    WatchlistStatsResponse,
    WatchlistUpdate,
)
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client


class WatchlistService:
    @staticmethod
    def _to_watchlist_response(entry: Watchlist) -> WatchlistResponse:
        return WatchlistResponse(
            id=entry.id,
            user_id=entry.user_id,
            anime_id=entry.anime_id,
            status=entry.status,
            progress=entry.progress,
            total_rewatches=entry.total_rewatches,
            score=entry.score,
            notes=entry.notes,
            is_private=entry.is_private,
            started_at=entry.started_at,
            completed_at=entry.completed_at,
            updated_at=entry.updated_at,
            anilist_entry_id=getattr(entry, "anilist_entry_id", None),
            anilist_updated_at=getattr(entry, "anilist_updated_at", None),
            sync_status=getattr(entry, "sync_status", "LOCAL_ONLY") or "LOCAL_ONLY",
            last_synced_at=getattr(entry, "last_synced_at", None),
            anime=AnimeService._to_list_item(entry.anime),
        )

    @staticmethod
    async def get_user_watchlist(
        db: AsyncSession,
        user_id: int,
        status_filter: Optional[str] = None,
        sort: str = "updated_at",
        order: str = "desc",
        limit: Optional[int] = None,
        offset: int = 0,
    ) -> WatchlistListResponse:
        """Fetch user's watchlist entries with SQL aggregates and optional pagination."""
        base_query = (
            select(Watchlist)
            .where(Watchlist.user_id == user_id)
            .options(
                selectinload(Watchlist.anime).selectinload(Anime.genres),
                selectinload(Watchlist.anime).selectinload(Anime.streaming_links),
                selectinload(Watchlist.anime).selectinload(Anime.audio_tracks),
            )
        )

        if status_filter:
            base_query = base_query.where(Watchlist.status == status_filter.upper())

        # Sort order
        if sort == "score":
            sort_col = Watchlist.score
        elif sort == "progress":
            sort_col = Watchlist.progress
        else:
            sort_col = Watchlist.updated_at

        if order == "asc":
            base_query = base_query.order_by(sort_col.asc())
        else:
            base_query = base_query.order_by(desc(sort_col))

        if offset > 0:
            base_query = base_query.offset(offset)
        if limit is not None:
            base_query = base_query.limit(limit)

        res = await db.execute(base_query)
        entries = res.scalars().all()

        # Aggregate counts & stats in SQL rather than scanning full lists when paginated
        all_stmt = (
            select(
                Watchlist.status,
                func.count(Watchlist.id),
                func.sum(Watchlist.progress),
            )
            .where(Watchlist.user_id == user_id)
            .group_by(Watchlist.status)
        )
        all_res = await db.execute(all_stmt)
        agg_rows = all_res.all()
        by_status = {row[0]: int(row[1]) for row in agg_rows}
        total_all = sum(by_status.values())
        episodes_watched = sum(int(row[2] or 0) for row in agg_rows)

        if status_filter:
            filtered_total = by_status.get(status_filter.upper(), len(entries))
            scores = [e.score for e in entries if e.score is not None]
            mean_score = round(sum(scores) / len(scores), 2) if scores else None
            total = filtered_total if limit is not None else len(entries)
            episodes_val = sum(e.progress for e in entries) if limit is None else episodes_watched
        else:
            score_stmt = select(func.avg(Watchlist.score)).where(
                Watchlist.user_id == user_id,
                Watchlist.score.is_not(None),
            )
            avg_score = (await db.execute(score_stmt)).scalar_one_or_none()
            mean_score = round(float(avg_score), 2) if avg_score is not None else None
            total = total_all if limit is not None else len(entries)
            episodes_val = episodes_watched

        response_items: List[WatchlistResponse] = [
            WatchlistService._to_watchlist_response(e) for e in entries
        ]

        return WatchlistListResponse(
            items=response_items,
            total=total,
            by_status=by_status,
            mean_score=mean_score,
            episodes_watched=episodes_val,
        )

    @staticmethod
    async def _resolve_target_anime(db: AsyncSession, anime_ref_id: int) -> Optional[Anime]:
        """Resolve anime by local primary key first, then fallback by AniList ID."""
        stmt_a = (
            select(Anime)
            .where(Anime.id == anime_ref_id, Anime.is_deleted.is_(False))
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.streaming_links),
                selectinload(Anime.audio_tracks),
            )
        )
        anime = (await db.execute(stmt_a)).scalar_one_or_none()
        if anime is not None:
            return anime
        stmt_al = (
            select(Anime)
            .where(Anime.anilist_id == anime_ref_id, Anime.is_deleted.is_(False))
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.streaming_links),
                selectinload(Anime.audio_tracks),
            )
        )
        return (await db.execute(stmt_al)).scalar_one_or_none()

    @staticmethod
    async def add_to_watchlist(
        db: AsyncSession,
        user_id: int,
        data: WatchlistCreate,
    ) -> WatchlistResponse:
        """Add an anime to the user's watchlist."""
        anime = await WatchlistService._resolve_target_anime(db, data.anime_id)
        if not anime:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime with ID {data.anime_id} does not exist",
            )

        resolved_anime_id = int(anime.id)

        # Check duplicate
        stmt_exist = select(Watchlist).where(
            Watchlist.user_id == user_id,
            Watchlist.anime_id == resolved_anime_id,
        )
        res_exist = await db.execute(stmt_exist)
        if res_exist.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Anime is already in your watchlist. Update it instead.",
            )

        normalized_status = data.status.upper()
        progress = data.progress
        available_eps = AnimeService._compute_available_episodes(anime)
        max_progress = available_eps if available_eps is not None else anime.episodes
        if max_progress is not None:
            if normalized_status == "COMPLETED" and progress < max_progress:
                progress = max_progress
            elif progress > max_progress:
                progress = max_progress
            if (
                anime.episodes
                and progress >= anime.episodes
                and (available_eps is None or available_eps >= anime.episodes)
                and normalized_status not in ("COMPLETED", "REWATCHING")
            ):
                normalized_status = "COMPLETED"

        started_at = ensure_utc(data.started_at) or (
            utc_now() if normalized_status in ("WATCHING", "REWATCHING") else None
        )
        completed_at = ensure_utc(data.completed_at) or (
            utc_now() if normalized_status == "COMPLETED" else None
        )

        entry = Watchlist(
            user_id=user_id,
            anime_id=resolved_anime_id,
            status=normalized_status,
            progress=progress,
            total_rewatches=data.total_rewatches,
            score=data.score,
            notes=data.notes,
            is_private=data.is_private,
            started_at=started_at,
            completed_at=completed_at,
            sync_status="LOCAL_ONLY",
        )
        db.add(entry)
        try:
            await db.commit()
            await db.refresh(entry)
        except Exception:
            await db.rollback()
            raise

        entry.anime = anime
        from app.services.sync.anilist_watchlist_sync import AniListWatchlistSyncService
        await AniListWatchlistSyncService.push_entry_if_linked(db, entry)

        return WatchlistService._to_watchlist_response(entry)

    @staticmethod
    async def update_watchlist_entry(
        db: AsyncSession,
        user_id: int,
        anime_id: int,
        data: WatchlistUpdate,
    ) -> WatchlistResponse:
        """Update status, episodes progress, or score for an anime in user watchlist."""
        stmt = (
            select(Watchlist)
            .where(
                Watchlist.user_id == user_id,
                Watchlist.anime_id == anime_id,
            )
            .options(
                selectinload(Watchlist.anime).selectinload(Anime.genres),
                selectinload(Watchlist.anime).selectinload(Anime.streaming_links),
                selectinload(Watchlist.anime).selectinload(Anime.audio_tracks),
            )
        )
        res = await db.execute(stmt)
        entry = res.scalar_one_or_none()

        if not entry:
            target = await WatchlistService._resolve_target_anime(db, anime_id)
            if target:
                entry = (
                    await db.execute(
                        select(Watchlist)
                        .where(
                            Watchlist.user_id == user_id,
                            Watchlist.anime_id == target.id,
                        )
                        .options(
                            selectinload(Watchlist.anime).selectinload(Anime.genres),
                            selectinload(Watchlist.anime).selectinload(Anime.streaming_links),
                            selectinload(Watchlist.anime).selectinload(Anime.audio_tracks),
                        )
                    )
                ).scalar_one_or_none()

        if not entry:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="This anime is not in your watchlist",
            )

        available_eps = AnimeService._compute_available_episodes(entry.anime)
        max_progress = available_eps if available_eps is not None else entry.anime.episodes
        explicit_status = data.status.upper() if data.status else None
        was_rewatching = entry.status == "REWATCHING"

        # Log history if progress or status changed
        if explicit_status and explicit_status != entry.status:
            history = WatchlistHistory(
                watchlist_id=entry.id,
                field_changed="status",
                old_value=entry.status,
                new_value=explicit_status,
            )
            db.add(history)
            entry.status = explicit_status
            if entry.status in ("WATCHING", "REWATCHING") and not entry.started_at:
                entry.started_at = utc_now()
            if entry.status == "REWATCHING" and entry.completed_at is not None:
                # Clear previous completion timestamp during active rewatch until final episode completes again
                pass
            if entry.status == "COMPLETED":
                if not entry.completed_at or was_rewatching:
                    entry.completed_at = utc_now()
                if was_rewatching and data.total_rewatches is None:
                    entry.total_rewatches = (entry.total_rewatches or 0) + 1
                if max_progress is not None and entry.progress < max_progress:
                    entry.progress = max_progress

        if data.progress is not None and data.progress != entry.progress:
            capped_progress = (
                min(data.progress, max_progress)
                if max_progress is not None
                else data.progress
            )
            if capped_progress != entry.progress:
                history = WatchlistHistory(
                    watchlist_id=entry.id,
                    field_changed="progress",
                    old_value=str(entry.progress),
                    new_value=str(capped_progress),
                )
                db.add(history)
                entry.progress = capped_progress
                if entry.status == "PLAN_TO_WATCH" and entry.progress > 0:
                    entry.status = "WATCHING"
                    if not entry.started_at:
                        entry.started_at = utc_now()

            # If progress reaches all total episodes, auto-set to COMPLETED
            # (unless caller explicitly put this entry into REWATCHING on this same request)
            if (
                explicit_status != "REWATCHING"
                and entry.anime.episodes
                and entry.progress >= entry.anime.episodes
                and (available_eps is None or available_eps >= entry.anime.episodes)
            ):
                if entry.status == "REWATCHING" and data.total_rewatches is None:
                    entry.total_rewatches = (entry.total_rewatches or 0) + 1
                entry.status = "COMPLETED"
                if not entry.completed_at or was_rewatching:
                    entry.completed_at = utc_now()

        if data.score is not None and data.score != entry.score:
            db.add(
                WatchlistHistory(
                    watchlist_id=entry.id,
                    field_changed="score",
                    old_value="" if entry.score is None else str(entry.score),
                    new_value=str(data.score),
                )
            )
            entry.score = data.score
        if data.notes is not None:
            entry.notes = data.notes
        if data.is_private is not None:
            entry.is_private = data.is_private
        if data.total_rewatches is not None:
            entry.total_rewatches = data.total_rewatches
        if data.clear_started_at:
            entry.started_at = None
        elif data.started_at is not None:
            entry.started_at = ensure_utc(data.started_at)
        if data.clear_completed_at:
            entry.completed_at = None
        elif data.completed_at is not None:
            entry.completed_at = ensure_utc(data.completed_at)

        entry.updated_at = utc_now()
        if entry.sync_status == "SYNCED":
            entry.sync_status = "PENDING_PUSH"
        try:
            await db.commit()
            await db.refresh(entry)
        except Exception:
            await db.rollback()
            raise

        from app.services.sync.anilist_watchlist_sync import AniListWatchlistSyncService
        await AniListWatchlistSyncService.push_entry_if_linked(db, entry)

        return WatchlistService._to_watchlist_response(entry)

    @staticmethod
    async def delete_watchlist_entry(db: AsyncSession, user_id: int, anime_id: int) -> None:
        """Remove anime from user's watchlist."""
        stmt = select(Watchlist).where(
            Watchlist.user_id == user_id,
            Watchlist.anime_id == anime_id,
        )
        res = await db.execute(stmt)
        entry = res.scalar_one_or_none()
        if not entry:
            target = await WatchlistService._resolve_target_anime(db, anime_id)
            if target:
                entry = (
                    await db.execute(
                        select(Watchlist).where(
                            Watchlist.user_id == user_id,
                            Watchlist.anime_id == target.id,
                        )
                    )
                ).scalar_one_or_none()
        if not entry:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Anime not found in watchlist",
            )
        remote_entry_id = entry.anilist_entry_id
        await db.delete(entry)
        try:
            await db.commit()
        except Exception:
            await db.rollback()
            raise

        if remote_entry_id:
            from app.services.sync.anilist_watchlist_sync import AniListWatchlistSyncService
            await AniListWatchlistSyncService.delete_remote_if_linked(
                db, user_id, remote_entry_id
            )

    @staticmethod
    async def get_user_stats(db: AsyncSession, user_id: int) -> WatchlistStatsResponse:
        """Aggregate breakdown of user anime viewing habits in SQL."""
        total_anime, total_episodes, total_minutes, avg_score = (
            await db.execute(
                select(
                    func.count(Watchlist.id),
                    func.coalesce(func.sum(Watchlist.progress), 0),
                    func.coalesce(
                        func.sum(Watchlist.progress * func.coalesce(Anime.duration, 24)),
                        0,
                    ),
                    func.avg(Watchlist.score),
                )
                .select_from(Watchlist)
                .outerjoin(Anime, Anime.id == Watchlist.anime_id)
                .where(Watchlist.user_id == user_id)
            )
        ).one()

        hours_watched = round(float(total_minutes or 0) / 60.0, 1)
        days_watched = round(hours_watched / 24.0, 2)
        mean_score = round(float(avg_score), 2) if avg_score is not None else None

        by_status: Dict[str, int] = {
            str(st): int(cnt)
            for st, cnt in (
                await db.execute(
                    select(Watchlist.status, func.count(Watchlist.id))
                    .where(Watchlist.user_id == user_id)
                    .group_by(Watchlist.status)
                )
            ).all()
        }
        by_format: Dict[str, int] = {
            str(fmt): int(cnt)
            for fmt, cnt in (
                await db.execute(
                    select(Anime.format, func.count(Watchlist.id))
                    .select_from(Watchlist)
                    .join(Anime, Anime.id == Watchlist.anime_id)
                    .where(Watchlist.user_id == user_id, Anime.format.is_not(None))
                    .group_by(Anime.format)
                )
            ).all()
        }
        by_genre: Dict[str, int] = {
            str(genre): int(cnt)
            for genre, cnt in (
                await db.execute(
                    select(AnimeGenre.genre, func.count(Watchlist.id))
                    .select_from(Watchlist)
                    .join(AnimeGenre, AnimeGenre.anime_id == Watchlist.anime_id)
                    .where(Watchlist.user_id == user_id)
                    .group_by(AnimeGenre.genre)
                )
            ).all()
        }

        return WatchlistStatsResponse(
            total_anime=int(total_anime or 0),
            total_episodes=int(total_episodes or 0),
            days_watched=days_watched,
            hours_watched=hours_watched,
            mean_score=mean_score,
            by_status=by_status,
            by_genre=by_genre,
            by_format=by_format,
        )

    @staticmethod
    async def import_watchlist(
        db: AsyncSession,
        user_id: int,
        items: List[WatchlistImportItem],
    ) -> WatchlistImportResult:
        """Bulk import anime watchlist entries with batched lookups and chunked commits."""
        imported = 0
        skipped = 0
        errors: List[str] = []

        if not items:
            return WatchlistImportResult(imported_count=0, failed_count=0, errors=[])

        req_anime_ids = {int(it.anime_id) for it in items if it.anime_id}
        req_anilist_ids = {int(it.anilist_id) for it in items if it.anilist_id}
        req_mal_ids = {int(it.mal_id) for it in items if it.mal_id}

        anime_by_id: Dict[int, Anime] = {}
        anime_by_anilist: Dict[int, Anime] = {}
        anime_by_mal: Dict[int, Anime] = {}

        or_clauses = []
        if req_anime_ids:
            or_clauses.append(Anime.id.in_(req_anime_ids))
        if req_anilist_ids:
            or_clauses.append(Anime.anilist_id.in_(req_anilist_ids))
        if req_mal_ids:
            or_clauses.append(Anime.mal_id.in_(req_mal_ids))
        if or_clauses:
            preloaded = (
                await db.execute(
                    select(Anime).where(Anime.is_deleted.is_(False), or_(*or_clauses))
                )
            ).scalars().all()
            for a in preloaded:
                anime_by_id[a.id] = a
                if a.anilist_id:
                    anime_by_anilist[a.anilist_id] = a
                if a.mal_id:
                    anime_by_mal[a.mal_id] = a

        existing_wl: Dict[int, Watchlist] = {
            e.anime_id: e
            for e in (
                await db.execute(
                    select(Watchlist).where(Watchlist.user_id == user_id)
                )
            ).scalars().all()
        }

        for it in items:
            try:
                anime = None
                if it.anime_id:
                    anime = anime_by_id.get(int(it.anime_id))
                elif it.anilist_id:
                    anime = anime_by_anilist.get(int(it.anilist_id))
                    if anime is None:
                        anime = await AnimeService.get_or_sync_by_anilist_id(db, it.anilist_id)
                elif it.mal_id:
                    anime = anime_by_mal.get(int(it.mal_id))

                if not anime and it.title:
                    stmt = select(Anime).where(
                        Anime.is_deleted.is_(False),
                        Anime.title_romaji.ilike(f"%{escape_like(it.title.strip())}%", escape="\\"),
                    )
                    res = await db.execute(stmt)
                    anime = res.scalars().first()

                if not anime and it.title:
                    search_res = await anilist_client.search(it.title, page=1, per_page=1)
                    if search_res:
                        try:
                            async with db.begin_nested():
                                anime = await AnimeService.upsert_from_anilist(
                                    db, search_res[0], commit=False
                                )
                        except Exception:
                            anime = None

                if not anime:
                    skipped += 1
                    continue

                anime_by_id[anime.id] = anime
                entry = existing_wl.get(anime.id)
                normalized_status = it.status.upper()
                item_progress = (
                    min(it.progress, anime.episodes)
                    if anime.episodes
                    else it.progress
                )

                if entry is None:
                    entry = Watchlist(
                        user_id=user_id,
                        anime_id=anime.id,
                        status=normalized_status,
                        progress=item_progress,
                        total_rewatches=it.total_rewatches,
                        score=it.score,
                        notes=it.notes,
                        is_private=it.is_private,
                    )
                    db.add(entry)
                    existing_wl[anime.id] = entry
                else:
                    entry.status = normalized_status
                    entry.progress = max(entry.progress, item_progress)
                    if it.total_rewatches:
                        entry.total_rewatches = max(entry.total_rewatches or 0, it.total_rewatches)
                    if it.score is not None:
                        entry.score = it.score
                    if it.notes is not None:
                        entry.notes = it.notes
                    if it.is_private:
                        entry.is_private = True

                imported += 1
            except Exception as e:
                skipped += 1
                errors.append(f"{it.title or it.anime_id}: {str(e)}")

        if imported:
            await db.commit()

        return WatchlistImportResult(imported_count=imported, failed_count=skipped, errors=errors[:5])
