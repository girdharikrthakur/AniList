import asyncio
from datetime import datetime, timedelta

from app.core.time_utils import utc_now
import json
import logging
import time
from typing import Any, Dict, FrozenSet, List, Optional, Tuple

from fastapi import HTTPException
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.db.database import async_session_factory
from app.models.anime import Anime, AnimeIntegrityAudit, AnimeStudio
from app.models.character import Character
from app.models.sync_log import SyncLog
from app.services.storage.local_provider import LocalStorageProvider
from app.services.storage.manager import (
    create_storage_provider,
    extract_cached_object_key,
    get_storage_config,
    is_already_cached,
)
from app.services.sync.online_fetch_service import FetchScope, anime_online_fetch_service
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger("anitrack.catalog_integrity")

_PRINT_SOURCE_ORIGINS = frozenset(
    {"MANGA", "LIGHT_NOVEL", "NOVEL", "WEB_NOVEL", "ONE_SHOT"}
)
_SUPPORTED_MODES = frozenset(
    {"full", "verify_only", "repair_storage", "heal_missing", "banners_only", "integrity_only"}
)


class CatalogIntegrityService:
    """Enterprise catalog auditor and resumable self-healing orchestrator.

    Verifies both local DB relational completeness and physical object-storage integrity across local
    filesystem or S3/R2 buckets, persists audit checkpoints in ``anime_integrity_audits`` with
    exponential backoff, and delegates repairs cleanly through ``anime_online_fetch_service`` at
    background priority.
    """

    def __init__(self) -> None:
        self._lock = asyncio.Lock()
        self._task: Optional[asyncio.Task] = None
        self._stop_watchdog_task: Optional[asyncio.Task] = None
        self._stop_event: Optional[asyncio.Event] = None
        self.is_running = False
        self.should_stop = False
        self.mode = "full"
        self.rpm = 45
        self.total_candidates = 0
        self.scanned_count = 0
        self.healed_count = 0
        self.healthy_count = 0
        self.failed_count = 0
        self.banners_recovered = 0
        self.episodes_healed = 0
        self.stills_healed = 0
        self.cast_healed = 0
        self.relations_healed = 0
        self.trailers_healed = 0
        self.corrupted_files_fixed = 0
        self.current_anime_id: Optional[int] = None
        self.current_anime_title: Optional[str] = None
        self.start_time: Optional[float] = None
        self.last_error: Optional[str] = None

    def get_status(self) -> Dict[str, Any]:
        """Return live telemetry for the running or completed integrity sweep."""
        elapsed = round(time.time() - self.start_time, 1) if self.start_time and self.is_running else 0.0
        pct = (
            round((self.scanned_count / self.total_candidates) * 100.0, 1)
            if self.total_candidates > 0
            else 0.0
        )
        return {
            "is_running": self.is_running,
            "stop_requested": bool(self.should_stop and self.is_running),
            "mode": self.mode,
            "rpm": self.rpm,
            "total_candidates": self.total_candidates,
            "scanned_count": self.scanned_count,
            "healed_count": self.healed_count,
            "healthy_count": self.healthy_count,
            "failed_count": self.failed_count,
            "banners_recovered": self.banners_recovered,
            "episodes_healed": self.episodes_healed,
            "stills_healed": self.stills_healed,
            "cast_healed": self.cast_healed,
            "relations_healed": self.relations_healed,
            "trailers_healed": self.trailers_healed,
            "corrupted_files_fixed": self.corrupted_files_fixed,
            "current_anime_id": self.current_anime_id,
            "current_anime_title": self.current_anime_title,
            "elapsed_seconds": elapsed,
            "percent_complete": pct,
            "last_error": self.last_error,
        }

    async def start(
        self,
        *,
        mode: str = "full",
        max_rpm: int = 45,
        target_ids: Optional[List[int]] = None,
        limit: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Start an autonomous resumable verification/repair job if idle."""
        normalized_mode = mode if mode in _SUPPORTED_MODES else "full"
        async with self._lock:
            if self.is_running:
                return {"status": "already_running", "progress": self.get_status()}

            self.is_running = True
            self.should_stop = False
            self._stop_event = asyncio.Event()
            if self._stop_watchdog_task and not self._stop_watchdog_task.done():
                self._stop_watchdog_task.cancel()
            self._stop_watchdog_task = None
            self.mode = normalized_mode
            self.rpm = max(15, min(max_rpm, 120))
            self.total_candidates = 0
            self.scanned_count = 0
            self.healed_count = 0
            self.healthy_count = 0
            self.failed_count = 0
            self.banners_recovered = 0
            self.episodes_healed = 0
            self.stills_healed = 0
            self.cast_healed = 0
            self.relations_healed = 0
            self.trailers_healed = 0
            self.corrupted_files_fixed = 0
            self.current_anime_id = None
            self.current_anime_title = None
            self.start_time = time.time()
            self.last_error = None

            self._task = asyncio.create_task(
                self._worker_loop(
                    mode=normalized_mode,
                    max_rpm=self.rpm,
                    target_ids=target_ids,
                    limit=limit,
                )
            )
            return {"status": "started", "progress": self.get_status()}

    async def stop(self) -> Dict[str, Any]:
        """Request immediate cooperative stop and fall back to task cancellation if blocked."""
        if not self.is_running:
            self.should_stop = False
            return {"status": "idle", "progress": self.get_status()}

        self.should_stop = True
        if self._stop_event is not None:
            self._stop_event.set()

        active_task = self._task
        if active_task and not active_task.done():
            # Give cooperative checks a brief window to commit the active item cleanly;
            # if a network call is stalled, cancel the worker task automatically.
            if self._stop_watchdog_task is None or self._stop_watchdog_task.done():
                async def _cancel_if_still_running() -> None:
                    try:
                        await asyncio.sleep(3.0)
                        if self.is_running and self.should_stop and active_task and not active_task.done():
                            logger.warning("Integrity worker did not yield within 3s; cancelling task.")
                            active_task.cancel()
                    except asyncio.CancelledError:
                        pass

                self._stop_watchdog_task = asyncio.create_task(_cancel_if_still_running())

        return {"status": "stopping", "progress": self.get_status()}

    @staticmethod
    def _parse_relations(relations_json: Optional[str]) -> Tuple[List[Dict[str, Any]], bool]:
        if not relations_json:
            return [], False
        try:
            parsed = json.loads(relations_json)
            if not isinstance(parsed, list):
                return [], True
            is_legacy = any(
                not isinstance(edge, dict) or not edge.get("media_type")
                for edge in parsed
            )
            return parsed, is_legacy
        except Exception:
            return [], True

    async def _inspect_storage_assets(
        self,
        anime: Anime,
        *,
        storage_enabled: bool,
        public_base: Optional[str],
        provider: Optional[Any],
        local_fallback_provider: LocalStorageProvider,
        verify_storage: bool,
    ) -> Tuple[List[Dict[str, str]], int, bool, bool, bool, bool]:
        """Inspect cached object existence (>0 bytes) across artwork, stills, episodes, and cast."""
        broken_assets: List[Dict[str, str]] = []
        uncached_count = 0
        sem = asyncio.Semaphore(8)

        async def _check_url(kind: str, url: Optional[str]) -> Tuple[bool, bool]:
            """Return (is_cached_url, is_physically_valid)."""
            nonlocal uncached_count
            if not url:
                return False, True
            if not is_already_cached(url, public_base):
                uncached_count += 1
                if storage_enabled:
                    broken_assets.append({"kind": kind, "url": url, "reason": "uncached_external"})
                    return False, False
                return False, True

            object_key = extract_cached_object_key(url, public_base)
            if not object_key:
                return True, True

            if not verify_storage:
                return True, True

            probe_provider = provider
            if probe_provider is None and ("/media/cached/" in url.lower() or url.lower().startswith("media/cached/")):
                probe_provider = local_fallback_provider

            if probe_provider is None:
                return True, True

            try:
                async with sem:
                    info = await asyncio.to_thread(probe_provider.head_object, object_key)
            except Exception as exc:
                broken_assets.append({"kind": kind, "key": object_key, "url": url, "reason": f"probe_error:{exc}"})
                return True, False

            if not info:
                broken_assets.append({"kind": kind, "key": object_key, "url": url, "reason": "missing_object"})
                return True, False
            if int(info.get("content_length", 0) or 0) <= 0:
                broken_assets.append({"kind": kind, "key": object_key, "url": url, "reason": "zero_byte_object"})
                return True, False
            return True, True

        cover_large_cached, cover_large_ok = await _check_url("cover_large", anime.cover_image_large)
        cover_med_cached, cover_med_ok = await _check_url("cover_medium", anime.cover_image_medium)
        banner_cached, banner_ok = await _check_url("banner", anime.banner_image)

        checks: List[Tuple[str, str]] = []
        for img in anime.images or []:
            if img.image_url:
                checks.append(("still", img.image_url))
        for ep in (anime.episodes_list or [])[:60]:
            if ep.thumbnail_url:
                checks.append(("episode_thumb", ep.thumbnail_url))
        for char in (anime.characters or [])[:30]:
            if char.image_url:
                checks.append(("character", char.image_url))
            for va in char.voice_actors or []:
                if va.image_url:
                    checks.append(("voice_actor", va.image_url))

        if checks:
            await asyncio.gather(*[_check_url(k, u) for k, u in checks])

        if storage_enabled:
            artwork_cached = bool(
                cover_large_cached
                and cover_large_ok
                and cover_med_ok
                and (not anime.banner_image or (banner_cached and banner_ok))
            )
            cover_large_cached = cover_large_cached and cover_large_ok
            cover_med_cached = cover_med_cached and cover_med_ok
            banner_flag = (banner_cached and banner_ok) if anime.banner_image else True
        else:
            cover_large_cached = cover_large_cached and cover_large_ok
            cover_med_cached = cover_med_cached and cover_med_ok
            banner_flag = banner_ok if (anime.banner_image and banner_cached) else (not anime.banner_image)
            artwork_cached = bool(anime.cover_image_large and cover_large_ok and cover_med_ok and banner_ok)

        return broken_assets, uncached_count, artwork_cached, cover_large_cached, cover_med_cached, banner_flag

    async def audit_anime(
        self,
        db: AsyncSession,
        anime_id: int,
        *,
        verify_storage: bool = True,
        persist: bool = True,
    ) -> Dict[str, Any]:
        """Audit DB completeness and physical storage health for a single anime."""
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )
        stmt = (
            select(Anime)
            .where(Anime.id == anime_id)
            .options(*base_options)
            .execution_options(populate_existing=True)
        )
        anime = (await db.execute(stmt)).scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        config = await get_storage_config(db)
        storage_enabled = bool(config.get("enabled", False))
        public_base = config.get("public_base_url")
        provider = create_storage_provider(config) if storage_enabled else None
        local_fallback = LocalStorageProvider(public_base_url=public_base)

        (
            broken_assets,
            uncached_count,
            artwork_ok,
            cover_large_cached,
            cover_med_cached,
            banner_cached,
        ) = await self._inspect_storage_assets(
            anime,
            storage_enabled=storage_enabled,
            public_base=public_base,
            provider=provider,
            local_fallback_provider=local_fallback,
            verify_storage=verify_storage,
        )

        # DB Completeness Checks
        critical_missing: List[str] = []
        optional_missing: List[str] = []

        if not (anime.description or "").strip():
            critical_missing.append("description")
        if not anime.genres:
            critical_missing.append("genres")
        if not anime.is_custom and not anime.studios:
            critical_missing.append("studios")
        if not anime.is_custom and not (anime.original_source or "").strip():
            critical_missing.append("original_source")
        if not (anime.cover_image_large or "").strip():
            critical_missing.append("cover_image_large")
        if not (anime.banner_image or "").strip():
            optional_missing.append("banner_image")

        stills_count = len(anime.images or [])
        screenshots_ok = stills_count >= 3 or (stills_count > 0 and anime.is_custom)
        if not anime.is_custom and not screenshots_ok:
            optional_missing.append("screenshots")

        eps_count = len(anime.episodes_list or [])
        expected_eps = anime.episodes
        is_unreleased = (anime.status or "").upper() == "NOT_YET_RELEASED"
        episodes_ok = True if (anime.is_custom or is_unreleased) else (eps_count >= (expected_eps or 1))
        if not episodes_ok:
            critical_missing.append("episodes")

        chars_count = len(anime.characters or [])
        characters_ok = (chars_count >= 4) or (anime.is_custom and chars_count > 0) or is_unreleased
        if not characters_ok:
            critical_missing.append("characters")

        parsed_rels, relations_is_legacy = self._parse_relations(anime.relations_json)
        relations_count = len(parsed_rels)
        has_relations = relations_count > 0 and not relations_is_legacy
        if relations_is_legacy:
            critical_missing.append("relations_legacy_schema")
        elif not anime.is_custom and relations_count == 0:
            optional_missing.append("relations")

        if not anime.is_custom:
            if anime.imdb_rating is None and not anime.imdb_id:
                optional_missing.append("imdb_metrics")
            if not anime.themes_json:
                optional_missing.append("themes")
            if not anime.trailer_url:
                optional_missing.append("trailer")

        orig_upper = (anime.original_source or "").strip().upper()
        continuation_ok = True
        if orig_upper in _PRINT_SOURCE_ORIGINS:
            continuation_ok = bool(
                anime.manga_start_chapter
                or anime.manga_adapted_range
                or anime.manga_adaptation_notes
                or anime.manga_read_url
            )
            if not continuation_ok:
                optional_missing.append("continuation")

        missing_fields = critical_missing + optional_missing

        # Weighted completeness score (0 - 100)
        score = 0.0
        if (anime.description or "").strip() and anime.genres and (anime.cover_image_large or "").strip():
            score += 20.0
        if anime.is_custom or (anime.studios and (anime.original_source or "").strip()):
            score += 10.0
        if (anime.banner_image or "").strip():
            score += 10.0
        if episodes_ok:
            score += 20.0
        if characters_ok:
            score += 10.0
        if not relations_is_legacy and (relations_count > 0 or anime.is_custom):
            score += 10.0
        if anime.is_custom or (anime.themes_json or anime.imdb_rating is not None or anime.trailer_url):
            score += 10.0
        storage_verified = len(broken_assets) == 0 and (not storage_enabled or uncached_count == 0)
        if storage_verified:
            score += 10.0

        db_verified = len(critical_missing) == 0
        if db_verified and storage_verified and not missing_fields:
            integrity_status = "HEALTHY"
        elif db_verified and storage_verified:
            integrity_status = "PARTIAL"
        else:
            integrity_status = "NEEDS_REPAIR"

        streams_count = len(anime.streaming_links or [])
        streaming_ok = streams_count > 0
        is_fully_cached = bool(
            artwork_ok
            and (screenshots_ok or anime.is_custom)
            and (episodes_ok or anime.is_custom)
            and (characters_ok or anime.is_custom)
            and (has_relations or anime.is_custom)
            and len(broken_assets) == 0
        )

        now = utc_now()
        if persist:
            await self._upsert_audit_checkpoint(
                db,
                anime_id=anime.id,
                status=integrity_status,
                completeness_score=round(score, 1),
                db_verified=db_verified,
                storage_verified=storage_verified,
                missing_fields=missing_fields,
                broken_assets=broken_assets,
                uncached_count=uncached_count,
                audited_at=now,
                clear_failure=(integrity_status in {"HEALTHY", "PARTIAL"}),
            )

        return {
            "anime_id": anime.id,
            "title": anime.title_english or anime.title_romaji,
            "artwork": {
                "cover_large_cached": cover_large_cached,
                "cover_medium_cached": cover_med_cached,
                "banner_cached": banner_cached,
                "cover_large_url": anime.cover_image_large,
                "banner_url": anime.banner_image,
                "is_cached": artwork_ok,
            },
            "screenshots": {
                "total_cached": stills_count,
                "expected": 12,
                "is_cached": screenshots_ok,
            },
            "episodes": {
                "total_cached": eps_count,
                "expected": expected_eps,
                "is_cached": episodes_ok,
            },
            "characters": {
                "total_cached": chars_count,
                "expected": None,
                "is_cached": characters_ok,
            },
            "relations": {
                "total_cached": relations_count,
                "expected": None,
                "is_cached": has_relations,
            },
            "streaming": {
                "total_cached": streams_count,
                "expected": None,
                "is_cached": streaming_ok,
            },
            "dynamic_metrics": {
                "avg_score": anime.avg_score,
                "imdb_rating": anime.imdb_rating,
                "imdb_votes": anime.imdb_votes,
                "popularity": anime.popularity,
                "trending": anime.trending,
                "status": anime.status,
                "episodes": anime.episodes,
                "last_synced_at": anime.fetched_at,
            },
            "is_fully_cached": is_fully_cached,
            "integrity_status": integrity_status,
            "completeness_score": round(score, 1),
            "db_verified": db_verified,
            "storage_verified": storage_verified,
            "continuation_ok": continuation_ok,
            "storage_enabled": storage_enabled,
            "uncached_assets_count": uncached_count,
            "missing_fields": missing_fields,
            "broken_assets": broken_assets[:50],
            "last_audited_at": now,
        }

    async def _upsert_audit_checkpoint(
        self,
        db: AsyncSession,
        *,
        anime_id: int,
        status: str,
        completeness_score: float,
        db_verified: bool,
        storage_verified: bool,
        missing_fields: List[str],
        broken_assets: List[Dict[str, str]],
        uncached_count: int,
        audited_at: datetime,
        repaired_at: Optional[datetime] = None,
        clear_failure: bool = True,
        error_msg: Optional[str] = None,
        commit: bool = True,
    ) -> None:
        res = await db.execute(
            select(AnimeIntegrityAudit).where(AnimeIntegrityAudit.anime_id == anime_id)
        )
        row = res.scalars().first()
        if row is None:
            row = AnimeIntegrityAudit(anime_id=anime_id)

        row.status = status
        row.completeness_score = completeness_score
        row.db_verified = db_verified
        row.storage_verified = storage_verified
        row.missing_fields_json = json.dumps(missing_fields)
        row.broken_assets_json = json.dumps(broken_assets[:50])
        row.uncached_assets_count = uncached_count
        row.last_audited_at = audited_at
        if repaired_at is not None:
            row.last_repaired_at = repaired_at

        if error_msg:
            row.consecutive_failures = int(row.consecutive_failures or 0) + 1
            row.last_error = error_msg[:1000]
            backoff_minutes = min(1440, 5 * (2 ** min(row.consecutive_failures - 1, 8)))
            row.next_retry_at = audited_at + timedelta(minutes=backoff_minutes)
        elif clear_failure:
            row.consecutive_failures = 0
            row.last_error = None
            row.next_retry_at = None

        db.add(row)
        db.info["_skip_sync_domains"] = {"catalog"}
        if commit:
            await db.commit()
        else:
            await db.flush()

    @staticmethod
    def _infer_repair_scopes(audit_result: Dict[str, Any], mode: str) -> FrozenSet[str]:
        """Select minimal FetchScopes required so healthy fields do not consume API quota."""
        missing = set(audit_result.get("missing_fields") or [])
        has_broken_storage = bool(audit_result.get("broken_assets"))

        if mode == "repair_storage":
            if has_broken_storage:
                return frozenset({FetchScope.MEDIA_CACHE, FetchScope.ARTWORK})
            return frozenset()

        if mode == "banners_only":
            if "banner_image" in missing or any(
                a.get("kind") == "banner" for a in (audit_result.get("broken_assets") or [])
            ):
                return frozenset({FetchScope.ARTWORK, FetchScope.STILLS, FetchScope.MEDIA_CACHE})
            return frozenset()

        if mode == "integrity_only":
            scopes = set()
            if has_broken_storage:
                scopes.add(FetchScope.MEDIA_CACHE)
                scopes.add(FetchScope.ARTWORK)
            if "relations_legacy_schema" in missing or "original_source" in missing:
                scopes.add(FetchScope.RELATIONS)
            if "continuation" in missing:
                scopes.add(FetchScope.CONTINUATION)
            return frozenset(scopes)

        scopes: set[str] = set()
        if missing & {"description", "genres", "studios", "characters", "cover_image_large"}:
            scopes.add(FetchScope.METADATA)
        if "banner_image" in missing:
            scopes.add(FetchScope.ARTWORK)
        if "screenshots" in missing:
            scopes.add(FetchScope.STILLS)
        if "episodes" in missing:
            scopes.add(FetchScope.EPISODES)
        if missing & {"relations", "relations_legacy_schema", "original_source"}:
            scopes.add(FetchScope.RELATIONS)
        if missing & {"imdb_metrics", "themes", "trailer"}:
            scopes.add(FetchScope.THEMES_AND_RATINGS)
        if "continuation" in missing:
            scopes.add(FetchScope.CONTINUATION)
        if has_broken_storage or (missing & {"cover_image_large", "banner_image", "screenshots"}):
            scopes.add(FetchScope.MEDIA_CACHE)
        return frozenset(scopes)

    async def get_catalog_summary(self, db: AsyncSession) -> Dict[str, Any]:
        """Aggregate catalog-wide DB/storage audit metrics alongside live rate-limit telemetry."""
        total_active = (
            await db.execute(select(func.count(Anime.id)).where(Anime.is_deleted.is_(False)))
        ).scalar() or 0

        rows = (
            await db.execute(
                select(
                    AnimeIntegrityAudit.status,
                    func.count(AnimeIntegrityAudit.anime_id),
                    func.avg(AnimeIntegrityAudit.completeness_score),
                )
                .join(Anime, Anime.id == AnimeIntegrityAudit.anime_id)
                .where(Anime.is_deleted.is_(False))
                .group_by(AnimeIntegrityAudit.status)
            )
        ).all()

        counts_by_status: Dict[str, int] = {}
        weighted_score_sum = 0.0
        audited_total = 0
        for status_val, cnt, avg_score in rows:
            c = int(cnt or 0)
            counts_by_status[status_val] = c
            audited_total += c
            weighted_score_sum += float(avg_score or 0.0) * c

        storage_verified_count = (
            await db.execute(
                select(func.count(AnimeIntegrityAudit.anime_id))
                .join(Anime, Anime.id == AnimeIntegrityAudit.anime_id)
                .where(
                    Anime.is_deleted.is_(False),
                    AnimeIntegrityAudit.storage_verified.is_(True),
                )
            )
        ).scalar() or 0

        avg_completeness = round(weighted_score_sum / audited_total, 1) if audited_total > 0 else 0.0
        return {
            "total_active_anime": int(total_active),
            "audited_count": audited_total,
            "unaudited_count": max(0, int(total_active) - audited_total),
            "healthy_count": counts_by_status.get("HEALTHY", 0),
            "partial_count": counts_by_status.get("PARTIAL", 0),
            "needs_repair_count": counts_by_status.get("NEEDS_REPAIR", 0),
            "failed_count": counts_by_status.get("FAILED", 0),
            "storage_verified_count": int(storage_verified_count),
            "average_completeness_score": avg_completeness,
            "job_status": self.get_status(),
            "rate_limits": upstream_request_manager.get_metrics(),
        }

    async def _select_candidate_ids(
        self,
        *,
        mode: str,
        target_ids: Optional[List[int]],
        limit: Optional[int],
    ) -> List[int]:
        now = utc_now()
        async with async_session_factory() as db:
            if target_ids:
                stmt = (
                    select(Anime.id)
                    .where(Anime.is_deleted.is_(False), Anime.id.in_(target_ids))
                    .order_by(desc(Anime.popularity))
                )
                return [r[0] for r in (await db.execute(stmt)).all()]

            stmt = (
                select(Anime.id)
                .outerjoin(AnimeIntegrityAudit, Anime.id == AnimeIntegrityAudit.anime_id)
                .where(Anime.is_deleted.is_(False))
            )
            if mode == "banners_only":
                stmt = stmt.where(or_(Anime.banner_image.is_(None), Anime.banner_image == ""))
            elif mode == "verify_only":
                stale_cutoff = now - timedelta(hours=24)
                stmt = stmt.where(
                    or_(
                        AnimeIntegrityAudit.anime_id.is_(None),
                        AnimeIntegrityAudit.last_audited_at.is_(None),
                        AnimeIntegrityAudit.last_audited_at < stale_cutoff,
                    )
                )
            elif mode == "full":
                # Full sweep intentionally re-checks all active titles, including HEALTHY entries
                # and titles waiting on retry cooldowns.
                pass
            else:
                stmt = stmt.where(
                    or_(
                        AnimeIntegrityAudit.anime_id.is_(None),
                        AnimeIntegrityAudit.status.in_(["PENDING", "NEEDS_REPAIR", "PARTIAL", "FAILED"]),
                    ),
                    or_(
                        AnimeIntegrityAudit.next_retry_at.is_(None),
                        AnimeIntegrityAudit.next_retry_at <= now,
                    ),
                )

            stmt = stmt.order_by(
                AnimeIntegrityAudit.last_audited_at.is_not(None),
                desc(Anime.popularity),
            )
            if limit and limit > 0:
                stmt = stmt.limit(limit)
            return [r[0] for r in (await db.execute(stmt)).all()]

    async def _wait_interruptible(self, delay_sec: float) -> None:
        if self.should_stop or delay_sec <= 0:
            return
        if self._stop_event is None:
            await asyncio.sleep(delay_sec)
            return
        try:
            await asyncio.wait_for(self._stop_event.wait(), timeout=delay_sec)
        except asyncio.TimeoutError:
            pass

    async def _process_candidate(self, anime_id: int, *, mode: str) -> None:
        async with async_session_factory() as db:
            audit_before = await self.audit_anime(db, anime_id, verify_storage=True, persist=True)
            self.current_anime_id = anime_id
            self.current_anime_title = audit_before.get("title")

        if self.should_stop or mode == "verify_only":
            if mode == "verify_only" and audit_before["integrity_status"] == "HEALTHY":
                self.healthy_count += 1
            return

        repair_scopes = self._infer_repair_scopes(audit_before, mode)
        if not repair_scopes:
            if audit_before["integrity_status"] == "HEALTHY":
                self.healthy_count += 1
            return

        # Yield immediately if primary upstream is congested during background sweeps
        if (
            upstream_request_manager.is_source_congested("anilist", max_queue_depth=8)
            and FetchScope.METADATA in repair_scopes
        ):
            async with async_session_factory() as db:
                await self._upsert_audit_checkpoint(
                    db,
                    anime_id=anime_id,
                    status=audit_before["integrity_status"],
                    completeness_score=audit_before["completeness_score"],
                    db_verified=audit_before["db_verified"],
                    storage_verified=audit_before["storage_verified"],
                    missing_fields=audit_before["missing_fields"],
                    broken_assets=audit_before["broken_assets"],
                    uncached_count=audit_before["uncached_assets_count"],
                    audited_at=utc_now(),
                    clear_failure=False,
                    error_msg="deferred_anilist_congested",
                )
            return

        fetch_res = await anime_online_fetch_service.fetch_and_ingest_anime(
            None,
            anime_id=anime_id,
            scopes=repair_scopes,
            cache_media=(FetchScope.MEDIA_CACHE in repair_scopes),
            force_refresh=False,
            priority=RequestPriority.BACKGROUND,
            commit=True,
            stop_check=lambda: self.should_stop,
        )

        async with async_session_factory() as db:
            audit_after = await self.audit_anime(db, anime_id, verify_storage=True, persist=False)
            now = utc_now()
            failed_err = "; ".join(fetch_res.errors[:2]) if fetch_res.status == "ERROR" else None
            await self._upsert_audit_checkpoint(
                db,
                anime_id=anime_id,
                status=audit_after["integrity_status"],
                completeness_score=audit_after["completeness_score"],
                db_verified=audit_after["db_verified"],
                storage_verified=audit_after["storage_verified"],
                missing_fields=audit_after["missing_fields"],
                broken_assets=audit_after["broken_assets"],
                uncached_count=audit_after["uncached_assets_count"],
                audited_at=now,
                repaired_at=now if (fetch_res.sources_used or fetch_res.media_cached_count > 0) else None,
                clear_failure=(failed_err is None),
                error_msg=failed_err,
            )

        if fetch_res.status == "ERROR":
            self.failed_count += 1
        elif fetch_res.sources_used or fetch_res.media_cached_count > 0:
            self.healed_count += 1
            if "banner_image" in audit_before["missing_fields"] and "banner_image" not in audit_after["missing_fields"]:
                self.banners_recovered += 1
            if "episodes" in audit_before["missing_fields"] and audit_after["episodes"]["is_cached"]:
                self.episodes_healed += 1
            if "screenshots" in audit_before["missing_fields"] and audit_after["screenshots"]["is_cached"]:
                self.stills_healed += 1
            if FetchScope.RELATIONS in fetch_res.scopes_applied:
                self.relations_healed += 1
            if "trailer" in audit_before["missing_fields"] and "trailer" not in audit_after["missing_fields"]:
                self.trailers_healed += 1
            if len(audit_after["broken_assets"]) < len(audit_before["broken_assets"]):
                self.corrupted_files_fixed += len(audit_before["broken_assets"]) - len(audit_after["broken_assets"])

        if audit_after["integrity_status"] == "HEALTHY":
            self.healthy_count += 1

    async def _write_sync_log(self, *, mode: str, started_at: datetime, stopped: bool) -> None:
        try:
            async with async_session_factory() as log_db:
                log_db.add(
                    SyncLog(
                        job_name=f"catalog_integrity_{mode}",
                        status="PARTIAL" if stopped else "SUCCESS",
                        items_synced=self.healed_count if mode != "verify_only" else self.scanned_count,
                        started_at=started_at,
                        completed_at=utc_now(),
                    )
                )
                await log_db.commit()
        except Exception as log_exc:
            logger.debug("Could not persist catalog integrity SyncLog: %s", log_exc)

    async def _worker_loop(
        self,
        *,
        mode: str,
        max_rpm: int,
        target_ids: Optional[List[int]],
        limit: Optional[int],
    ) -> None:
        started_at = utc_now()
        delay_sec = 0.05 if mode == "verify_only" else max(0.5, 60.0 / max_rpm)
        was_cancelled = False
        try:
            candidate_ids = await self._select_candidate_ids(
                mode=mode, target_ids=target_ids, limit=limit
            )
            self.total_candidates = len(candidate_ids)

            for anime_id in candidate_ids:
                if self.should_stop:
                    break
                try:
                    await self._process_candidate(anime_id, mode=mode)
                except asyncio.CancelledError:
                    was_cancelled = True
                    raise
                except Exception as exc:
                    self.failed_count += 1
                    self.last_error = str(exc)
                    logger.warning("Catalog integrity error for anime %s: %s", anime_id, exc)
                self.scanned_count += 1
                if self.should_stop:
                    break
                await self._wait_interruptible(delay_sec)

            await self._write_sync_log(mode=mode, started_at=started_at, stopped=self.should_stop)
        except asyncio.CancelledError:
            was_cancelled = True
            logger.info("Catalog integrity sweep task cancelled cleanly.")
        except Exception as top_exc:
            self.last_error = str(top_exc)
            logger.error("Catalog integrity sweep failed: %s", top_exc, exc_info=True)
        finally:
            if was_cancelled and self.should_stop:
                try:
                    await asyncio.shield(
                        self._write_sync_log(mode=mode, started_at=started_at, stopped=True)
                    )
                except Exception:
                    pass
            if self._stop_watchdog_task and not self._stop_watchdog_task.done():
                self._stop_watchdog_task.cancel()
            self._stop_watchdog_task = None
            stopped_by_user = bool(was_cancelled or self.should_stop)
            self.is_running = False
            self.should_stop = False
            self.current_anime_id = None
            self.current_anime_title = None
            SourceLogger.fire_and_forget(
                "background_sync",
                f"catalog_integrity_{mode}",
                "PARTIAL" if stopped_by_user else ("SUCCESS" if not self.last_error else "FAILED"),
                item_identifier=f"scanned:{self.scanned_count}",
                error_message=self.last_error,
                request_meta={
                    "scanned": self.scanned_count,
                    "healed": self.healed_count,
                    "healthy": self.healthy_count,
                    "failed": self.failed_count,
                    "cancelled": was_cancelled,
                },
            )


catalog_integrity_service = CatalogIntegrityService()
