from datetime import datetime, timezone
import logging
from typing import Any, Dict, List, Optional, Tuple
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.anime import Anime
from app.models.user import OAuthAccount
from app.models.watchlist import Watchlist
from app.schemas.watchlist import (
    AniListSyncConflictItem,
    AniListSyncResultResponse,
    WatchlistResponse,
)
from app.services.anime_service import AnimeService
from app.core.time_utils import utc_now
from app.services.auth_service import AuthService
from app.services.sync.anilist_client import AniListAuthError, anilist_client

logger = logging.getLogger("anitrack.anilist_sync")

_LOCAL_TO_ANILIST_STATUS: Dict[str, str] = {
    "WATCHING": "CURRENT",
    "COMPLETED": "COMPLETED",
    "PLAN_TO_WATCH": "PLANNING",
    "DROPPED": "DROPPED",
    "PAUSED": "PAUSED",
    "ON_HOLD": "PAUSED",
    "REWATCHING": "REPEATING",
}

_ANILIST_TO_LOCAL_STATUS: Dict[str, str] = {
    "CURRENT": "WATCHING",
    "COMPLETED": "COMPLETED",
    "PLANNING": "PLAN_TO_WATCH",
    "DROPPED": "DROPPED",
    "PAUSED": "PAUSED",
    "REPEATING": "REWATCHING",
}


def map_local_to_anilist_status(local_status: Optional[str]) -> str:
    return _LOCAL_TO_ANILIST_STATUS.get((local_status or "PLAN_TO_WATCH").upper(), "PLANNING")


def map_anilist_to_local_status(remote_status: Optional[str]) -> str:
    return _ANILIST_TO_LOCAL_STATUS.get((remote_status or "PLANNING").upper(), "PLAN_TO_WATCH")


def _fuzzy_date_to_dict(dt: Optional[datetime]) -> Optional[Dict[str, Optional[int]]]:
    if dt is None:
        return None
    return {"year": dt.year, "month": dt.month, "day": dt.day}


def _parse_fuzzy_date(raw: Optional[Dict[str, Any]]) -> Optional[datetime]:
    if not isinstance(raw, dict):
        return None
    y, m, d = raw.get("year"), raw.get("month"), raw.get("day")
    if not y:
        return None
    try:
        return datetime(int(y), int(m or 1), int(d or 1), tzinfo=timezone.utc)
    except Exception:
        return None


class AniListWatchlistSyncService:
    """Two-way synchronization orchestrator between local Watchlist and AniList MediaListCollection."""

    @staticmethod
    async def has_linked_anilist(db: AsyncSession, user_id: int) -> bool:
        acc = (
            await db.execute(
                select(OAuthAccount.id).where(
                    OAuthAccount.user_id == user_id,
                    OAuthAccount.provider == "anilist",
                )
            )
        ).scalar_one_or_none()
        return acc is not None

    @staticmethod
    async def push_entry_if_linked(db: AsyncSession, entry: Watchlist) -> bool:
        """
        Best-effort push of a single Watchlist row to AniList SaveMediaListEntry.
        Returns True if synced cleanly to AniList; marks sync_status='PENDING_PUSH' on failure
        so local edits are preserved and retried on next sync.
        """
        anime = entry.anime
        if anime is None:
            anime = (await db.execute(select(Anime).where(Anime.id == entry.anime_id))).scalar_one_or_none()
        if anime is None or not anime.anilist_id:
            return False

        if not await AniListWatchlistSyncService.has_linked_anilist(db, entry.user_id):
            return False

        try:
            token, _ = await AuthService.get_anilist_access_token(db, entry.user_id)
            saved = await anilist_client.save_media_list_entry(
                token,
                media_id=int(anime.anilist_id),
                entry_id=entry.anilist_entry_id,
                status=map_local_to_anilist_status(entry.status),
                progress=int(entry.progress or 0),
                score=float(entry.score) if entry.score is not None else None,
                repeat=int(entry.total_rewatches or 0),
                notes=entry.notes,
                private=bool(entry.is_private),
                started_at=_fuzzy_date_to_dict(entry.started_at),
                completed_at=_fuzzy_date_to_dict(entry.completed_at),
            )
            entry.anilist_entry_id = saved.get("id") or entry.anilist_entry_id
            entry.anilist_updated_at = saved.get("updatedAt") or int(utc_now().timestamp())
            entry.sync_status = "SYNCED"
            entry.last_synced_at = utc_now()
            await db.commit()
            await db.refresh(entry)
            return True
        except Exception as exc:
            logger.warning(
                "Deferred AniList push for user=%s anime=%s (%s); marked PENDING_PUSH",
                entry.user_id,
                entry.anime_id,
                exc,
            )
            entry.sync_status = "PENDING_PUSH"
            await db.commit()
            await db.refresh(entry)
            return False

    @staticmethod
    async def delete_remote_if_linked(
        db: AsyncSession,
        user_id: int,
        anilist_entry_id: Optional[int],
    ) -> bool:
        """Delete a Watchlist entry on AniList if linked and entry_id is known."""
        if not anilist_entry_id:
            return False
        if not await AniListWatchlistSyncService.has_linked_anilist(db, user_id):
            return False
        try:
            token, _ = await AuthService.get_anilist_access_token(db, user_id)
            return await anilist_client.delete_media_list_entry(token, int(anilist_entry_id))
        except Exception as exc:
            logger.warning("Failed deleting remote AniList entry %s: %s", anilist_entry_id, exc)
            return False

    @staticmethod
    def _apply_remote_to_local(entry: Watchlist, remote: Dict[str, Any]) -> None:
        entry.status = map_anilist_to_local_status(remote.get("status"))
        entry.progress = int(remote.get("progress") or 0)
        raw_score = remote.get("score")
        entry.score = float(raw_score) if raw_score and float(raw_score) > 0 else None
        entry.total_rewatches = int(remote.get("repeat") or 0)
        if remote.get("notes") is not None:
            entry.notes = remote.get("notes")
        if remote.get("private") is not None:
            entry.is_private = bool(remote.get("private"))
        started = _parse_fuzzy_date(remote.get("startedAt"))
        completed = _parse_fuzzy_date(remote.get("completedAt"))
        if started is not None:
            entry.started_at = started
        if completed is not None:
            entry.completed_at = completed
        entry.anilist_entry_id = remote.get("id") or entry.anilist_entry_id
        entry.anilist_updated_at = remote.get("updatedAt") or entry.anilist_updated_at
        entry.sync_status = "SYNCED"
        entry.last_synced_at = utc_now()

    @staticmethod
    async def sync_with_anilist(
        db: AsyncSession,
        user_id: int,
        conflict_policy: str = "detect",
    ) -> AniListSyncResultResponse:
        """
        Perform full bidirectional sync:
        1. Pull user's AniList MediaListCollection (paginated & deduplicated).
        2. Reconcile remote entries against local Watchlist rows with conflict detection.
        3. Push dirty / local-only entries back to AniList via SaveMediaListEntry.
        """
        token, anilist_user_id = await AuthService.get_anilist_access_token(db, user_id)
        try:
            remote_entries = await anilist_client.get_all_media_list_entries(token, anilist_user_id)
        except AniListAuthError as exc:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=str(exc),
                headers={"X-Auth-Scope": "external_oauth"},
            )

        local_rows = (
            await db.execute(
                select(Watchlist)
                .where(Watchlist.user_id == user_id)
                .options(selectinload(Watchlist.anime).selectinload(Anime.genres))
            )
        ).scalars().all()

        local_by_anilist_id: Dict[int, Watchlist] = {}
        for row in local_rows:
            if row.anime and row.anime.anilist_id:
                local_by_anilist_id[int(row.anime.anilist_id)] = row

        result = AniListSyncResultResponse(pulled_count=len(remote_entries))

        for remote in remote_entries:
            media = remote.get("media") or {}
            media_id = remote.get("mediaId") or media.get("id")
            if not media_id:
                continue
            media_id = int(media_id)

            local_entry = local_by_anilist_id.get(media_id)
            if local_entry is None:
                # Upsert local Anime cleanly (deduplicated by anilist_id)
                try:
                    anime = await AnimeService.upsert_from_anilist(
                        db,
                        media if media else {"id": media_id, "title": {"romaji": f"Anime #{media_id}"}},
                        commit=False,
                    )
                    await db.flush()
                except Exception as exc:
                    result.errors.append(f"media:{media_id} upsert failed: {exc}")
                    continue

                # Avoid duplicate insert if a local row pointed to same anime_id
                existing_by_aid = (
                    await db.execute(
                        select(Watchlist).where(
                            Watchlist.user_id == user_id,
                            Watchlist.anime_id == anime.id,
                        )
                    )
                ).scalar_one_or_none()
                if existing_by_aid is None:
                    new_entry = Watchlist(
                        user_id=user_id,
                        anime_id=anime.id,
                    )
                    AniListWatchlistSyncService._apply_remote_to_local(new_entry, remote)
                    db.add(new_entry)
                    local_by_anilist_id[media_id] = new_entry
                    result.created_local += 1
                    continue
                local_entry = existing_by_aid
                local_by_anilist_id[media_id] = local_entry

            remote_updated_at = int(remote.get("updatedAt") or 0)
            remote_status = map_anilist_to_local_status(remote.get("status"))
            remote_progress = int(remote.get("progress") or 0)
            raw_rscore = remote.get("score")
            remote_score = float(raw_rscore) if raw_rscore and float(raw_rscore) > 0 else None

            differs = (
                local_entry.status != remote_status
                or int(local_entry.progress or 0) != remote_progress
                or (local_entry.score or 0.0) != (remote_score or 0.0)
            )
            local_is_dirty = local_entry.sync_status in {"PENDING_PUSH", "LOCAL_ONLY"}

            if not local_is_dirty:
                if differs or local_entry.anilist_updated_at != remote_updated_at:
                    AniListWatchlistSyncService._apply_remote_to_local(local_entry, remote)
                    result.updated_local += 1
                else:
                    local_entry.anilist_entry_id = remote.get("id") or local_entry.anilist_entry_id
                    local_entry.sync_status = "SYNCED"
                    local_entry.last_synced_at = utc_now()
                continue

            # Both dirty locally and changed remotely?
            remote_changed_since_sync = (
                local_entry.anilist_updated_at is not None
                and remote_updated_at > int(local_entry.anilist_updated_at)
                and differs
            ) or (local_entry.sync_status == "LOCAL_ONLY" and differs)

            if remote_changed_since_sync:
                if conflict_policy == "prefer_remote":
                    AniListWatchlistSyncService._apply_remote_to_local(local_entry, remote)
                    result.updated_local += 1
                elif conflict_policy == "highest_progress":
                    if remote_progress > int(local_entry.progress or 0):
                        AniListWatchlistSyncService._apply_remote_to_local(local_entry, remote)
                        result.updated_local += 1
                    else:
                        local_entry.anilist_entry_id = remote.get("id") or local_entry.anilist_entry_id
                        # Leave PENDING_PUSH so Step 3 pushes local
                elif conflict_policy == "prefer_local":
                    local_entry.anilist_entry_id = remote.get("id") or local_entry.anilist_entry_id
                else:
                    local_entry.sync_status = "CONFLICT"
                    local_entry.anilist_entry_id = remote.get("id") or local_entry.anilist_entry_id
                    title = (
                        (local_entry.anime.title_english or local_entry.anime.title_romaji)
                        if local_entry.anime
                        else f"Anime #{local_entry.anime_id}"
                    )
                    result.conflicts.append(
                        AniListSyncConflictItem(
                            anime_id=local_entry.anime_id,
                            anilist_id=media_id,
                            title=title,
                            local_status=local_entry.status,
                            local_progress=int(local_entry.progress or 0),
                            local_score=local_entry.score,
                            remote_status=remote_status,
                            remote_progress=remote_progress,
                            remote_score=remote_score,
                            remote_updated_at=remote_updated_at,
                        )
                    )
            else:
                local_entry.anilist_entry_id = remote.get("id") or local_entry.anilist_entry_id

        await db.commit()

        # Step 3: Push PENDING_PUSH / LOCAL_ONLY local rows to AniList
        push_rows = (
            await db.execute(
                select(Watchlist)
                .where(
                    Watchlist.user_id == user_id,
                    Watchlist.sync_status.in_(["PENDING_PUSH", "LOCAL_ONLY"]),
                )
                .options(selectinload(Watchlist.anime))
            )
        ).scalars().all()

        for entry in push_rows:
            if not entry.anime or not entry.anime.anilist_id:
                continue
            try:
                saved = await anilist_client.save_media_list_entry(
                    token,
                    media_id=int(entry.anime.anilist_id),
                    entry_id=entry.anilist_entry_id,
                    status=map_local_to_anilist_status(entry.status),
                    progress=int(entry.progress or 0),
                    score=float(entry.score) if entry.score is not None else None,
                    repeat=int(entry.total_rewatches or 0),
                    notes=entry.notes,
                    private=bool(entry.is_private),
                    started_at=_fuzzy_date_to_dict(entry.started_at),
                    completed_at=_fuzzy_date_to_dict(entry.completed_at),
                )
                entry.anilist_entry_id = saved.get("id") or entry.anilist_entry_id
                entry.anilist_updated_at = saved.get("updatedAt") or int(utc_now().timestamp())
                entry.sync_status = "SYNCED"
                entry.last_synced_at = utc_now()
                result.pushed_count += 1
                result.updated_remote += 1
            except AniListAuthError as exc:
                await db.rollback()
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc))
            except Exception as exc:
                result.errors.append(f"anime:{entry.anime_id} push failed: {exc}")

        await db.commit()
        return result

    @staticmethod
    async def resolve_conflict(
        db: AsyncSession,
        user_id: int,
        anime_id: int,
        resolution: str,
    ) -> Watchlist:
        """Resolve a conflicted watchlist entry by pulling AniList state or pushing local state."""
        entry = (
            await db.execute(
                select(Watchlist)
                .where(Watchlist.user_id == user_id, Watchlist.anime_id == anime_id)
                .options(selectinload(Watchlist.anime).selectinload(Anime.genres))
            )
        ).scalar_one_or_none()
        if entry is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Watchlist entry not found")
        if not entry.anime or not entry.anime.anilist_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="This anime has no linked AniList ID.",
            )

        token, anilist_user_id = await AuthService.get_anilist_access_token(db, user_id)
        if resolution == "use_anilist":
            remote = await anilist_client.get_media_list_entry(
                token, anilist_user_id, int(entry.anime.anilist_id)
            )
            if remote is None:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Entry was removed on AniList.",
                )
            AniListWatchlistSyncService._apply_remote_to_local(entry, remote)
            await db.commit()
            await db.refresh(entry)
            return entry

        # use_local
        saved = await anilist_client.save_media_list_entry(
            token,
            media_id=int(entry.anime.anilist_id),
            entry_id=entry.anilist_entry_id,
            status=map_local_to_anilist_status(entry.status),
            progress=int(entry.progress or 0),
            score=float(entry.score) if entry.score is not None else None,
            repeat=int(entry.total_rewatches or 0),
            notes=entry.notes,
            private=bool(entry.is_private),
            started_at=_fuzzy_date_to_dict(entry.started_at),
            completed_at=_fuzzy_date_to_dict(entry.completed_at),
        )
        entry.anilist_entry_id = saved.get("id") or entry.anilist_entry_id
        entry.anilist_updated_at = saved.get("updatedAt") or int(utc_now().timestamp())
        entry.sync_status = "SYNCED"
        entry.last_synced_at = utc_now()
        await db.commit()
        await db.refresh(entry)
        return entry
