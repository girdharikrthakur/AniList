from datetime import datetime
import json
from typing import List, Optional, Tuple
from fastapi import HTTPException, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.anime import Anime
from app.models.scrobble import ScrobbleEvent, ScrobbleProviderMapping
from app.models.user import User
from app.models.watchlist import Watchlist, WatchlistHistory
from app.schemas.scrobble import (
    ScrobbleCandidateItem,
    ScrobbleConfirmRequest,
    ScrobbleEventIngest,
    ScrobbleEventListResponse,
    ScrobbleEventResponse,
    ScrobbleMappingResponse,
)
from app.schemas.watchlist import WatchlistCreate, WatchlistUpdate
from app.services.scrobble.resolver import ScrobbleResolverService, normalize_anime_title
from app.services.watchlist_service import WatchlistService


SERVER_MANAGED_PROVIDERS = {"plex", "jellyfin", "emby"}


class ScrobbleProcessorService:
    """Processes playback scrobble events with threshold guards, idempotency, and revert support."""

    @staticmethod
    def _get_user_scrobble_prefs(user: User) -> Tuple[bool, float, bool, bool]:
        prefs = user.preferences or {}
        enabled = bool(prefs.get("scrobble_enabled", True))
        raw_threshold = prefs.get("scrobble_threshold_percent", 80.0)
        try:
            threshold = float(raw_threshold)
        except (TypeError, ValueError):
            threshold = 80.0
        threshold = max(50.0, min(99.0, threshold))
        auto_complete = bool(prefs.get("scrobble_auto_complete", True))
        allow_rewatch = bool(prefs.get("scrobble_allow_rewatch", False))
        return enabled, threshold, auto_complete, allow_rewatch

    @staticmethod
    async def ingest_event(
        db: AsyncSession,
        user: User,
        payload: ScrobbleEventIngest,
    ) -> ScrobbleEventResponse:
        """Ingest a playback event, enforce security/anti-seek guards, and update watchlist."""
        # 1. Idempotency check by (user_id, idempotency_key)
        existing_stmt = select(ScrobbleEvent).where(
            ScrobbleEvent.user_id == user.id,
            ScrobbleEvent.idempotency_key == payload.idempotency_key,
        )
        existing = (await db.execute(existing_stmt)).scalar_one_or_none()
        if existing is not None:
            if existing.status == "IGNORED_BELOW_THRESHOLD" and payload.watched_seconds > existing.watched_seconds:
                await db.delete(existing)
                await db.flush()
            else:
                return await ScrobbleProcessorService._to_response(db, existing)

        enabled, threshold_pct, auto_complete, allow_rewatch = (
            ScrobbleProcessorService._get_user_scrobble_prefs(user)
        )

        if not enabled:
            event = ScrobbleEvent(
                user_id=user.id,
                provider=payload.provider,
                provider_series_id=payload.provider_series_id,
                provider_url=payload.provider_url,
                raw_title=payload.raw_title,
                season_number=payload.season_number,
                parsed_episode=payload.episode_number,
                progress_percent=payload.progress_percent,
                watched_seconds=payload.watched_seconds,
                duration_seconds=payload.duration_seconds,
                idempotency_key=payload.idempotency_key,
                status="IGNORED_DISABLED",
                reason="Auto-scrobbling is disabled in user preferences",
            )
            return await ScrobbleProcessorService._save_event(db, event)

        # 2. Watch-threshold & anti-seek scrubbing guard
        if payload.progress_percent < threshold_pct:
            event = ScrobbleEvent(
                user_id=user.id,
                provider=payload.provider,
                provider_series_id=payload.provider_series_id,
                provider_url=payload.provider_url,
                raw_title=payload.raw_title,
                season_number=payload.season_number,
                parsed_episode=payload.episode_number,
                progress_percent=payload.progress_percent,
                watched_seconds=payload.watched_seconds,
                duration_seconds=payload.duration_seconds,
                idempotency_key=payload.idempotency_key,
                status="IGNORED_BELOW_THRESHOLD",
                reason=f"Playback {payload.progress_percent:.1f}% is below threshold {threshold_pct:.1f}%",
            )
            return await ScrobbleProcessorService._save_event(db, event)

        if (
            payload.provider not in SERVER_MANAGED_PROVIDERS
            and payload.duration_seconds is not None
            and payload.duration_seconds >= 120
        ):
            min_required_seconds = min(600, int(payload.duration_seconds * 0.45))
            if payload.watched_seconds < min_required_seconds:
                event = ScrobbleEvent(
                    user_id=user.id,
                    provider=payload.provider,
                    provider_series_id=payload.provider_series_id,
                    provider_url=payload.provider_url,
                    raw_title=payload.raw_title,
                    season_number=payload.season_number,
                    parsed_episode=payload.episode_number,
                    progress_percent=payload.progress_percent,
                    watched_seconds=payload.watched_seconds,
                    duration_seconds=payload.duration_seconds,
                    idempotency_key=payload.idempotency_key,
                    status="IGNORED_BELOW_THRESHOLD",
                    reason=(
                        f"Accumulated watch time ({payload.watched_seconds}s) below "
                        f"anti-seek minimum ({min_required_seconds}s)"
                    ),
                )
                return await ScrobbleProcessorService._save_event(db, event)

        # 3. Resolve anime metadata
        resolution = await ScrobbleResolverService.resolve(
            db=db,
            user_id=user.id,
            provider=payload.provider,
            raw_title=payload.raw_title,
            episode_number=payload.episode_number,
            provider_series_id=payload.provider_series_id,
            provider_url=payload.provider_url,
            season_number=payload.season_number,
            anime_id_hint=payload.anime_id_hint,
        )

        if resolution.anime is None:
            cand_json = json.dumps([c.model_dump() for c in resolution.candidates])
            event = ScrobbleEvent(
                user_id=user.id,
                anime_id=None,
                provider=payload.provider,
                provider_series_id=payload.provider_series_id,
                provider_url=payload.provider_url,
                raw_title=payload.raw_title,
                season_number=payload.season_number,
                parsed_episode=payload.episode_number,
                progress_percent=payload.progress_percent,
                watched_seconds=payload.watched_seconds,
                duration_seconds=payload.duration_seconds,
                idempotency_key=payload.idempotency_key,
                status="PENDING_CONFIRMATION",
                confidence=resolution.confidence,
                candidate_anime_ids_json=cand_json,
                reason="Match confidence below auto-apply threshold; awaiting user link",
            )
            return await ScrobbleProcessorService._save_event(
                db, event, candidates_override=resolution.candidates
            )

        anime = resolution.anime
        target_episode = max(1, payload.episode_number - resolution.episode_offset)

        # Guard against sequel episode overflow (e.g. ep 14 matched against 12-ep season 1)
        if anime.episodes and target_episode > anime.episodes:
            cand_json = json.dumps([c.model_dump() for c in resolution.candidates])
            event = ScrobbleEvent(
                user_id=user.id,
                anime_id=anime.id,
                provider=payload.provider,
                provider_series_id=payload.provider_series_id,
                provider_url=payload.provider_url,
                raw_title=payload.raw_title,
                season_number=payload.season_number,
                parsed_episode=payload.episode_number,
                progress_percent=payload.progress_percent,
                watched_seconds=payload.watched_seconds,
                duration_seconds=payload.duration_seconds,
                idempotency_key=payload.idempotency_key,
                status="PENDING_CONFIRMATION",
                confidence=resolution.confidence,
                candidate_anime_ids_json=cand_json,
                reason=(
                    f"Episode {target_episode} exceeds total episodes ({anime.episodes}) "
                    f"for {anime.title_romaji}; confirm season/offset"
                ),
            )
            return await ScrobbleProcessorService._save_event(
                db, event, candidates_override=resolution.candidates
            )

        return await ScrobbleProcessorService._apply_to_watchlist(
            db=db,
            user=user,
            anime=anime,
            payload=payload,
            target_episode=target_episode,
            confidence=resolution.confidence,
            auto_complete=auto_complete,
            allow_rewatch=allow_rewatch,
        )

    @staticmethod
    async def _apply_to_watchlist(
        db: AsyncSession,
        user: User,
        anime: Anime,
        payload: ScrobbleEventIngest,
        target_episode: int,
        confidence: float,
        auto_complete: bool,
        allow_rewatch: bool,
    ) -> ScrobbleEventResponse:
        wl_stmt = select(Watchlist).where(
            Watchlist.user_id == user.id,
            Watchlist.anime_id == anime.id,
        )
        entry = (await db.execute(wl_stmt)).scalar_one_or_none()

        prev_status: Optional[str] = entry.status if entry else None
        prev_progress: Optional[int] = entry.progress if entry else None
        was_created = entry is None

        if entry is None:
            initial_status = (
                "COMPLETED"
                if (auto_complete and anime.episodes and target_episode >= anime.episodes)
                else "WATCHING"
            )
            await WatchlistService.add_to_watchlist(
                db=db,
                user_id=user.id,
                data=WatchlistCreate(
                    anime_id=anime.id,
                    status=initial_status,
                    progress=target_episode,
                ),
            )
        else:
            if entry.status == "COMPLETED" and not allow_rewatch:
                event = ScrobbleEvent(
                    user_id=user.id,
                    anime_id=anime.id,
                    provider=payload.provider,
                    provider_series_id=payload.provider_series_id,
                    provider_url=payload.provider_url,
                    raw_title=payload.raw_title,
                    season_number=payload.season_number,
                    parsed_episode=payload.episode_number,
                    applied_episode=entry.progress,
                    progress_percent=payload.progress_percent,
                    watched_seconds=payload.watched_seconds,
                    duration_seconds=payload.duration_seconds,
                    idempotency_key=payload.idempotency_key,
                    status="IGNORED_DUPLICATE",
                    confidence=confidence,
                    previous_watchlist_status=prev_status,
                    previous_progress=prev_progress,
                    reason="Anime already marked COMPLETED and rewatch scrobbling is disabled",
                )
                return await ScrobbleProcessorService._save_event(db, event)

            if entry.status != "REWATCHING" and target_episode <= entry.progress:
                event = ScrobbleEvent(
                    user_id=user.id,
                    anime_id=anime.id,
                    provider=payload.provider,
                    provider_series_id=payload.provider_series_id,
                    provider_url=payload.provider_url,
                    raw_title=payload.raw_title,
                    season_number=payload.season_number,
                    parsed_episode=payload.episode_number,
                    applied_episode=entry.progress,
                    progress_percent=payload.progress_percent,
                    watched_seconds=payload.watched_seconds,
                    duration_seconds=payload.duration_seconds,
                    idempotency_key=payload.idempotency_key,
                    status="IGNORED_DUPLICATE",
                    confidence=confidence,
                    previous_watchlist_status=prev_status,
                    previous_progress=prev_progress,
                    reason=f"Episode {target_episode} already tracked (current progress: {entry.progress})",
                )
                return await ScrobbleProcessorService._save_event(db, event)

            next_status: Optional[str] = None
            if entry.status in ("PLAN_TO_WATCH", "PAUSED", "DROPPED"):
                next_status = "WATCHING"
            elif entry.status == "COMPLETED" and allow_rewatch:
                next_status = "REWATCHING"

            rewatch_count = entry.total_rewatches
            if (
                entry.status == "REWATCHING"
                and anime.episodes
                and target_episode >= anime.episodes
                and auto_complete
            ):
                rewatch_count = entry.total_rewatches + 1
                next_status = "COMPLETED"

            await WatchlistService.update_watchlist_entry(
                db=db,
                user_id=user.id,
                anime_id=anime.id,
                data=WatchlistUpdate(
                    status=next_status,
                    progress=target_episode,
                    total_rewatches=rewatch_count if rewatch_count != entry.total_rewatches else None,
                ),
            )
            # If user disabled auto_complete and WatchlistService auto-completed, respect preference
            if not auto_complete and anime.episodes and target_episode >= anime.episodes:
                refreshed = (await db.execute(wl_stmt)).scalar_one_or_none()
                if refreshed and refreshed.status == "COMPLETED":
                    refreshed.status = "WATCHING"
                    await db.commit()

        event = ScrobbleEvent(
            user_id=user.id,
            anime_id=anime.id,
            provider=payload.provider,
            provider_series_id=payload.provider_series_id,
            provider_url=payload.provider_url,
            raw_title=payload.raw_title,
            season_number=payload.season_number,
            parsed_episode=payload.episode_number,
            applied_episode=target_episode,
            progress_percent=payload.progress_percent,
            watched_seconds=payload.watched_seconds,
            duration_seconds=payload.duration_seconds,
            idempotency_key=payload.idempotency_key,
            status="APPLIED",
            confidence=confidence,
            previous_watchlist_status=prev_status,
            previous_progress=prev_progress,
            previous_was_created=was_created,
            reason=f"Updated {anime.title_romaji} to episode {target_episode}",
        )
        return await ScrobbleProcessorService._save_event(db, event)

    @staticmethod
    async def confirm_pending_event(
        db: AsyncSession,
        user: User,
        event_id: int,
        req: ScrobbleConfirmRequest,
    ) -> ScrobbleEventResponse:
        """Link a pending confirmation event to a specific anime and apply watchlist progress."""
        stmt = select(ScrobbleEvent).where(
            ScrobbleEvent.id == event_id,
            ScrobbleEvent.user_id == user.id,
        )
        event = (await db.execute(stmt)).scalar_one_or_none()
        if event is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scrobble event not found",
            )
        if event.status != "PENDING_CONFIRMATION":
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Cannot confirm scrobble event in status {event.status}",
            )

        anime = (
            await db.execute(
                select(Anime).where(Anime.id == req.anime_id, Anime.is_deleted.is_(False))
            )
        ).scalar_one_or_none()
        if anime is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Target anime not found",
            )

        if req.save_mapping and event.provider_series_id:
            await ScrobbleProcessorService._upsert_user_mapping(
                db=db,
                user_id=user.id,
                provider=event.provider,
                provider_series_id=event.provider_series_id,
                raw_title=event.raw_title,
                anime_id=anime.id,
                season_number=event.season_number,
                episode_offset=req.episode_offset,
            )

        target_episode = max(1, event.parsed_episode - req.episode_offset)
        _, _, auto_complete, allow_rewatch = ScrobbleProcessorService._get_user_scrobble_prefs(user)

        wl_stmt = select(Watchlist).where(
            Watchlist.user_id == user.id,
            Watchlist.anime_id == anime.id,
        )
        entry = (await db.execute(wl_stmt)).scalar_one_or_none()
        event.previous_watchlist_status = entry.status if entry else None
        event.previous_progress = entry.progress if entry else None
        event.previous_was_created = entry is None

        if entry is None:
            initial_status = (
                "COMPLETED"
                if (auto_complete and anime.episodes and target_episode >= anime.episodes)
                else "WATCHING"
            )
            await WatchlistService.add_to_watchlist(
                db=db,
                user_id=user.id,
                data=WatchlistCreate(
                    anime_id=anime.id,
                    status=initial_status,
                    progress=target_episode,
                ),
            )
        else:
            next_status = "WATCHING" if entry.status in ("PLAN_TO_WATCH", "PAUSED", "DROPPED") else None
            if entry.status == "COMPLETED" and allow_rewatch:
                next_status = "REWATCHING"
            new_progress = max(entry.progress, target_episode) if entry.status != "REWATCHING" else target_episode
            await WatchlistService.update_watchlist_entry(
                db=db,
                user_id=user.id,
                anime_id=anime.id,
                data=WatchlistUpdate(status=next_status, progress=new_progress),
            )

        event.anime_id = anime.id
        event.applied_episode = target_episode
        event.confidence = 1.0
        event.status = "APPLIED"
        event.reason = f"Confirmed and updated {anime.title_romaji} to episode {target_episode}"
        await db.commit()
        await db.refresh(event)
        return await ScrobbleProcessorService._to_response(db, event)

    @staticmethod
    async def revert_event(
        db: AsyncSession,
        user_id: int,
        event_id: int,
    ) -> ScrobbleEventResponse:
        """Undo an APPLIED scrobble event, restoring the exact previous watchlist state."""
        stmt = select(ScrobbleEvent).where(
            ScrobbleEvent.id == event_id,
            ScrobbleEvent.user_id == user_id,
        )
        event = (await db.execute(stmt)).scalar_one_or_none()
        if event is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scrobble event not found",
            )
        if event.status != "APPLIED":
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Only APPLIED events can be reverted (current: {event.status})",
            )

        if event.anime_id is not None:
            wl_stmt = select(Watchlist).where(
                Watchlist.user_id == user_id,
                Watchlist.anime_id == event.anime_id,
            )
            entry = (await db.execute(wl_stmt)).scalar_one_or_none()
            if entry is not None:
                if event.previous_was_created:
                    await db.delete(entry)
                else:
                    if event.previous_progress is not None and entry.progress != event.previous_progress:
                        db.add(
                            WatchlistHistory(
                                watchlist_id=entry.id,
                                field_changed="progress",
                                old_value=str(entry.progress),
                                new_value=str(event.previous_progress),
                            )
                        )
                        entry.progress = event.previous_progress
                    if event.previous_watchlist_status and entry.status != event.previous_watchlist_status:
                        db.add(
                            WatchlistHistory(
                                watchlist_id=entry.id,
                                field_changed="status",
                                old_value=entry.status,
                                new_value=event.previous_watchlist_status,
                            )
                        )
                        entry.status = event.previous_watchlist_status
                        if entry.status != "COMPLETED":
                            entry.completed_at = None
                    entry.updated_at = datetime.utcnow()

        event.status = "REVERTED"
        event.reason = "Reverted by user"
        await db.commit()
        await db.refresh(event)
        return await ScrobbleProcessorService._to_response(db, event)

    @staticmethod
    async def list_events(
        db: AsyncSession,
        user_id: int,
        status_filter: Optional[str] = None,
        limit: int = 50,
        offset: int = 0,
    ) -> ScrobbleEventListResponse:
        base = select(ScrobbleEvent).where(ScrobbleEvent.user_id == user_id)
        if status_filter:
            base = base.where(ScrobbleEvent.status == status_filter.upper())

        total = (
            await db.execute(
                select(func.count(ScrobbleEvent.id)).where(
                    ScrobbleEvent.user_id == user_id,
                    *([ScrobbleEvent.status == status_filter.upper()] if status_filter else []),
                )
            )
        ).scalar_one()

        pending_count = (
            await db.execute(
                select(func.count(ScrobbleEvent.id)).where(
                    ScrobbleEvent.user_id == user_id,
                    ScrobbleEvent.status == "PENDING_CONFIRMATION",
                )
            )
        ).scalar_one()

        rows = (
            await db.execute(
                base.order_by(ScrobbleEvent.created_at.desc(), ScrobbleEvent.id.desc())
                .offset(offset)
                .limit(limit)
            )
        ).scalars().all()

        items = [await ScrobbleProcessorService._to_response(db, row) for row in rows]
        return ScrobbleEventListResponse(
            items=items,
            total=int(total),
            pending_count=int(pending_count),
        )

    @staticmethod
    async def list_mappings(
        db: AsyncSession,
        user_id: int,
    ) -> List[ScrobbleMappingResponse]:
        stmt = (
            select(ScrobbleProviderMapping, Anime.title_romaji)
            .join(Anime, Anime.id == ScrobbleProviderMapping.anime_id)
            .where(ScrobbleProviderMapping.user_id == user_id)
            .order_by(ScrobbleProviderMapping.updated_at.desc())
        )
        rows = (await db.execute(stmt)).all()
        return [
            ScrobbleMappingResponse(
                id=m.id,
                provider=m.provider,
                provider_series_id=m.provider_series_id,
                anime_id=m.anime_id,
                anime_title=title,
                season_number=m.season_number,
                episode_offset=m.episode_offset,
                confidence=m.confidence,
                verified_by_user=m.verified_by_user,
                created_at=m.created_at,
            )
            for m, title in rows
        ]

    @staticmethod
    async def delete_mapping(db: AsyncSession, user_id: int, mapping_id: int) -> None:
        stmt = select(ScrobbleProviderMapping).where(
            ScrobbleProviderMapping.id == mapping_id,
            ScrobbleProviderMapping.user_id == user_id,
        )
        rec = (await db.execute(stmt)).scalar_one_or_none()
        if rec is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scrobble mapping not found",
            )
        await db.delete(rec)
        await db.commit()

    @staticmethod
    async def _upsert_user_mapping(
        db: AsyncSession,
        user_id: int,
        provider: str,
        provider_series_id: str,
        raw_title: str,
        anime_id: int,
        season_number: Optional[int],
        episode_offset: int,
    ) -> None:
        norm_title, _ = normalize_anime_title(raw_title)
        stmt = select(ScrobbleProviderMapping).where(
            ScrobbleProviderMapping.user_id == user_id,
            ScrobbleProviderMapping.provider == provider,
            ScrobbleProviderMapping.provider_series_id == provider_series_id,
        )
        existing = (await db.execute(stmt)).scalar_one_or_none()
        if existing:
            existing.anime_id = anime_id
            existing.normalized_title = norm_title
            existing.season_number = season_number
            existing.episode_offset = episode_offset
            existing.confidence = 1.0
            existing.verified_by_user = True
            existing.updated_at = datetime.utcnow()
        else:
            db.add(
                ScrobbleProviderMapping(
                    user_id=user_id,
                    provider=provider,
                    provider_series_id=provider_series_id,
                    normalized_title=norm_title,
                    anime_id=anime_id,
                    season_number=season_number,
                    episode_offset=episode_offset,
                    confidence=1.0,
                    verified_by_user=True,
                )
            )
        await db.commit()

    @staticmethod
    async def _save_event(
        db: AsyncSession,
        event: ScrobbleEvent,
        candidates_override: Optional[List[ScrobbleCandidateItem]] = None,
    ) -> ScrobbleEventResponse:
        db.add(event)
        try:
            await db.commit()
            await db.refresh(event)
        except IntegrityError:
            await db.rollback()
            existing = (
                await db.execute(
                    select(ScrobbleEvent).where(
                        ScrobbleEvent.user_id == event.user_id,
                        ScrobbleEvent.idempotency_key == event.idempotency_key,
                    )
                )
            ).scalar_one_or_none()
            if existing is not None:
                return await ScrobbleProcessorService._to_response(db, existing)
            raise
        return await ScrobbleProcessorService._to_response(
            db, event, candidates_override=candidates_override
        )

    @staticmethod
    async def _to_response(
        db: AsyncSession,
        event: ScrobbleEvent,
        candidates_override: Optional[List[ScrobbleCandidateItem]] = None,
    ) -> ScrobbleEventResponse:
        anime_title: Optional[str] = None
        anime_cover: Optional[str] = None
        if event.anime_id is not None:
            row = (
                await db.execute(
                    select(Anime.title_romaji, Anime.cover_image_large, Anime.cover_image_medium).where(
                        Anime.id == event.anime_id
                    )
                )
            ).first()
            if row:
                anime_title = row[0]
                anime_cover = row[1] or row[2]

        candidates: List[ScrobbleCandidateItem] = []
        if candidates_override is not None:
            candidates = candidates_override
        elif event.candidate_anime_ids_json:
            try:
                raw_list = json.loads(event.candidate_anime_ids_json)
                if isinstance(raw_list, list):
                    candidates = [ScrobbleCandidateItem(**item) for item in raw_list]
            except Exception:
                candidates = []

        return ScrobbleEventResponse(
            id=event.id,
            user_id=event.user_id,
            anime_id=event.anime_id,
            anime_title=anime_title,
            anime_cover_image=anime_cover,
            provider=event.provider,
            provider_series_id=event.provider_series_id,
            raw_title=event.raw_title,
            season_number=event.season_number,
            parsed_episode=event.parsed_episode,
            applied_episode=event.applied_episode,
            progress_percent=event.progress_percent,
            watched_seconds=event.watched_seconds,
            duration_seconds=event.duration_seconds,
            status=event.status,
            confidence=event.confidence,
            previous_watchlist_status=event.previous_watchlist_status,
            previous_progress=event.previous_progress,
            reason=event.reason,
            candidates=candidates,
            created_at=event.created_at,
        )
