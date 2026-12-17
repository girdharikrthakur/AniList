import asyncio
from datetime import date, datetime, timedelta, timezone
import json
import logging
from math import ceil
from typing import Any, Dict, List, Optional, Tuple
from sqlalchemy import and_, asc, delete, desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.cache import cache_service
from app.core.time_utils import utc_now
from app.db.query_utils import escape_like
from app.models.admin import SystemSetting
from app.models.anime import AiringScheduleEntry, Anime, AnimeStudio
from app.models.sync_log import SyncLog
from app.models.user import User
from app.schemas.admin import (
    AdminScheduleSlotUpsert,
    AdminUpcomingListResponse,
    AdminWeeklyScheduleResponse,
    SyncLogResponse,
    UpcomingAnimeItem,
    UpcomingKpiSummary,
    UpcomingSyncStatusResponse,
    UpcomingSyncTriggerResponse,
    WeeklyScheduleCacheMeta,
    WeeklyScheduleDayBucket,
    WeeklyScheduleSlotItem,
)
from app.services.anime_service import AnimeService
from app.services.audio_streaming_service import AudioStreamingService, sort_languages
from app.services.sync.anilist_client import anilist_client
from app.services.sync.request_manager import RequestPriority
from app.services.sync.source_logger import SourceLogger
from app.services.sync_version_service import SyncVersionService

logger = logging.getLogger("anitrack.upcoming_schedule")

DAILY_CACHE_TTL_SECONDS = 86400  # 24 hours
DEFAULT_DAILY_SYNC_HOUR_UTC = 3  # 03:00 UTC

SETTING_SYNC_HOUR_UTC = "upcoming_weekly_sync_hour_utc"
SETTING_LAST_SYNC_DATE = "upcoming_weekly_last_sync_date"
SETTING_LAST_SYNC_META = "upcoming_weekly_last_sync_meta"

CACHE_KEY_WEEKLY_SLOTS = "catalog:weekly_schedule_slots:v1"
CACHE_KEY_WEEKLY_SLOTS_META = "catalog:weekly_schedule_meta:v1"
CACHE_PREFIX_ADMIN_WEEKLY = "admin:weekly_schedule:"
CACHE_KEY_UPCOMING_KPIS = "admin:upcoming_kpis:v1"
LOCK_KEY_DAILY_SYNC = "lock:daily_upcoming_schedule_sync"

_in_process_sync_lock = asyncio.Lock()

WEEKDAY_NAMES = [
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
    "Friday",
    "Saturday",
    "Sunday",
]


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _utc_iso(dt: Optional[datetime]) -> Optional[str]:
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat().replace("+00:00", "Z")


def _parse_next_airing(raw_json: Optional[str]) -> Tuple[Optional[int], Optional[int]]:
    if not raw_json:
        return None, None
    try:
        parsed = json.loads(raw_json)
        if not isinstance(parsed, dict):
            return None, None
        ep = parsed.get("episode")
        airing_at = parsed.get("airingAt") or parsed.get("airing_at")
        ep_int = int(ep) if isinstance(ep, (int, float)) else None
        airing_int = int(airing_at) if isinstance(airing_at, (int, float)) else None
        return ep_int, airing_int
    except Exception:
        return None, None


class UpcomingScheduleService:
    """
    Two-tier cached service & daily one-time sync coordinator for:
    1. Upcoming Anime Catalog (`status == NOT_YET_RELEASED`)
    2. 7-Day Weekly Airing Schedule (`AiringScheduleEntry` L2 + `CacheService` 24h L1)
    """

    @staticmethod
    async def invalidate_caches() -> None:
        """Evict all upcoming & weekly schedule caches across L1 Redis/memory."""
        await cache_service.delete(
            CACHE_KEY_WEEKLY_SLOTS,
            CACHE_KEY_WEEKLY_SLOTS_META,
            CACHE_KEY_UPCOMING_KPIS,
            "catalog:upcoming_bundle:f18=True",
            "catalog:upcoming_bundle:f18=False",
            "catalog:upcoming_bundle",
            "admin:dashboard_stats",
        )
        await cache_service.delete_prefix(CACHE_PREFIX_ADMIN_WEEKLY)
        await cache_service.delete_prefix("catalog:schedule:")

    @staticmethod
    async def _get_setting(db: AsyncSession, key: str) -> Optional[str]:
        res = await db.execute(
            select(SystemSetting.value_json).where(SystemSetting.key == key)
        )
        raw = res.scalar_one_or_none()
        if raw is None:
            return None
        try:
            parsed = json.loads(raw)
            if isinstance(parsed, str):
                return parsed
        except Exception:
            pass
        return raw

    @staticmethod
    async def _upsert_setting(
        db: AsyncSession, key: str, value: str, description: str
    ) -> None:
        encoded = value if value.startswith(("{", "[")) else json.dumps(value)
        res = await db.execute(select(SystemSetting).where(SystemSetting.key == key))
        row = res.scalar_one_or_none()
        if row:
            row.value_json = encoded
            if description:
                row.description = description
        else:
            db.add(SystemSetting(key=key, value_json=encoded, description=description))

    @staticmethod
    async def get_configured_sync_hour_utc(db: AsyncSession) -> int:
        raw = await UpcomingScheduleService._get_setting(db, SETTING_SYNC_HOUR_UTC)
        try:
            if raw is not None:
                return max(0, min(23, int(raw)))
        except (TypeError, ValueError):
            pass
        return DEFAULT_DAILY_SYNC_HOUR_UTC

    @staticmethod
    def _compute_next_sync_iso(sync_hour_utc: int, synced_today: bool) -> str:
        now = _utc_now()
        candidate = datetime(
            now.year, now.month, now.day, sync_hour_utc, 0, 0, tzinfo=timezone.utc
        )
        if synced_today or candidate <= now:
            candidate = candidate + timedelta(days=1)
        return _utc_iso(candidate) or ""

    @staticmethod
    async def get_sync_cache_meta(
        db: AsyncSession,
        *,
        cache_source: str = "db",
        cached_at: Optional[str] = None,
        expires_at: Optional[str] = None,
    ) -> WeeklyScheduleCacheMeta:
        sync_hour_utc = await UpcomingScheduleService.get_configured_sync_hour_utc(db)
        last_date = await UpcomingScheduleService._get_setting(db, SETTING_LAST_SYNC_DATE)
        raw_meta = await UpcomingScheduleService._get_setting(db, SETTING_LAST_SYNC_META)

        meta_dict: Dict[str, Any] = {}
        if raw_meta:
            try:
                parsed = json.loads(raw_meta)
                if isinstance(parsed, dict):
                    meta_dict = parsed
            except Exception:
                meta_dict = {}

        today_utc = _utc_now().strftime("%Y-%m-%d")
        last_status = str(meta_dict.get("status") or ("SUCCESS" if last_date else "NEVER"))
        synced_today = bool(last_date == today_utc and last_status == "SUCCESS")

        # Also check cached meta stored in L1 if caller didn't pass timestamps
        if cached_at is None:
            l1_meta = await cache_service.get_json(CACHE_KEY_WEEKLY_SLOTS_META)
            if isinstance(l1_meta, dict):
                cached_at = l1_meta.get("cached_at")
                expires_at = l1_meta.get("expires_at")
                if cache_source == "db":
                    cache_source = "redis_or_memory"

        return WeeklyScheduleCacheMeta(
            cache_source=cache_source,
            cached_at=cached_at,
            expires_at=expires_at,
            ttl_seconds=DAILY_CACHE_TTL_SECONDS,
            last_daily_sync_at=meta_dict.get("last_synced_at"),
            last_daily_sync_date=last_date,
            last_daily_sync_status=last_status,
            synced_today=synced_today,
            next_scheduled_sync_at=UpcomingScheduleService._compute_next_sync_iso(
                sync_hour_utc, synced_today
            ),
            sync_hour_utc=sync_hour_utc,
            upcoming_synced_count=int(meta_dict.get("upcoming_synced") or 0),
            schedule_synced_count=int(meta_dict.get("schedule_synced") or 0),
        )

    @staticmethod
    async def get_upcoming_kpis(db: AsyncSession) -> UpcomingKpiSummary:
        async def _compute() -> Dict[str, int]:
            rows = (
                await db.execute(
                    select(
                        Anime.id,
                        Anime.start_date,
                        Anime.season_year,
                        Anime.popularity,
                        Anime.is_custom,
                    ).where(
                        Anime.status == "NOT_YET_RELEASED",
                        Anime.is_deleted.is_(False),
                    )
                )
            ).all()

            total = len(rows)
            confirmed = 0
            season_locked = 0
            tba = 0
            custom_cnt = 0
            for _, s_date, s_year, _, is_cust in rows:
                if is_cust:
                    custom_cnt += 1
                if s_date is not None:
                    confirmed += 1
                elif s_year is not None:
                    season_locked += 1
                else:
                    tba += 1

            now_ts = int(_utc_now().timestamp())
            end_ts = now_ts + (7 * 86400)
            sched_count = (
                await db.execute(
                    select(func.count(AiringScheduleEntry.id)).where(
                        AiringScheduleEntry.airing_at >= now_ts - 21600,
                        AiringScheduleEntry.airing_at < end_ts,
                    )
                )
            ).scalar() or 0

            return {
                "total_upcoming": total,
                "confirmed_date": confirmed,
                "season_locked": season_locked,
                "tba_or_production": tba,
                "custom_count": custom_cnt,
                "weekly_schedule_count": int(sched_count),
            }

        data = await cache_service.get_or_set_singleflight(
            CACHE_KEY_UPCOMING_KPIS, ttl_seconds=300, factory=_compute
        )
        return UpcomingKpiSummary(**data)

    @staticmethod
    async def list_upcoming_anime(
        db: AsyncSession,
        *,
        q: Optional[str] = None,
        readiness: str = "all",
        format: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        sort_by: str = "soonest",
        page: int = 1,
        per_page: int = 24,
    ) -> AdminUpcomingListResponse:
        conditions = [
            Anime.status == "NOT_YET_RELEASED",
            Anime.is_deleted.is_(False),
        ]

        if q and q.strip():
            term = f"%{escape_like(q.strip())}%"
            conditions.append(
                or_(
                    Anime.title_romaji.ilike(term, escape="\\"),
                    Anime.title_english.ilike(term, escape="\\"),
                    Anime.title_native.ilike(term, escape="\\"),
                )
            )

        if readiness == "confirmed_date":
            conditions.append(Anime.start_date.is_not(None))
        elif readiness == "season_locked":
            conditions.append(Anime.start_date.is_(None))
            conditions.append(Anime.season_year.is_not(None))
        elif readiness == "tba":
            conditions.append(Anime.start_date.is_(None))
            conditions.append(Anime.season_year.is_(None))
        elif readiness == "custom":
            conditions.append(Anime.is_custom.is_(True))

        if format and format.strip() and format.upper() != "ALL":
            conditions.append(Anime.format == format.strip().upper())

        if season and season.strip() and season.upper() != "ALL":
            conditions.append(Anime.season == season.strip().upper())

        if season_year is not None:
            conditions.append(Anime.season_year == season_year)

        count_stmt = select(func.count(Anime.id)).where(*conditions)
        total = (await db.execute(count_stmt)).scalar() or 0

        stmt = (
            select(Anime)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            )
            .where(*conditions)
        )

        if sort_by == "soonest":
            stmt = stmt.order_by(
                Anime.start_date.is_(None),
                asc(Anime.start_date),
                Anime.season_year.is_(None),
                asc(Anime.season_year),
                desc(Anime.popularity),
            )
        elif sort_by == "updated_desc":
            stmt = stmt.order_by(desc(Anime.updated_at), desc(Anime.id))
        elif sort_by == "title_asc":
            stmt = stmt.order_by(asc(Anime.title_romaji))
        else:  # popularity_desc
            stmt = stmt.order_by(desc(Anime.popularity), desc(Anime.id))

        offset = (page - 1) * per_page
        rows = (await db.execute(stmt.offset(offset).limit(per_page))).scalars().all()

        items: List[UpcomingAnimeItem] = []
        for a in rows:
            tag, status_key = AnimeService._compute_upcoming_release_tag(a)
            ep_num, airing_ts = _parse_next_airing(a.next_airing_episode_json)
            studios = [
                rel.studio.name
                for rel in (a.studios or [])
                if rel.studio and rel.studio.name
            ]
            items.append(
                UpcomingAnimeItem(
                    id=a.id,
                    anilist_id=a.anilist_id,
                    mal_id=a.mal_id,
                    title_romaji=a.title_romaji,
                    title_english=a.title_english,
                    title_native=a.title_native,
                    description=a.description,
                    cover_image_large=a.cover_image_large,
                    cover_image_medium=a.cover_image_medium,
                    banner_image=a.banner_image,
                    status=a.status,
                    format=a.format,
                    episodes=a.episodes,
                    duration=a.duration,
                    season=a.season,
                    season_year=a.season_year,
                    start_date=a.start_date,
                    end_date=a.end_date,
                    avg_score=a.avg_score,
                    popularity=a.popularity,
                    broadcast_day=a.broadcast_day,
                    broadcast_time=a.broadcast_time,
                    next_airing_episode=ep_num,
                    next_airing_at=airing_ts,
                    release_tag=tag,
                    release_status=status_key,
                    trailer_url=a.trailer_url,
                    source=a.source,
                    is_custom=a.is_custom,
                    genres=[g.genre for g in (a.genres or [])],
                    studios=studios,
                    updated_at=a.updated_at,
                )
            )

        kpis = await UpcomingScheduleService.get_upcoming_kpis(db)
        total_pages = max(1, ceil(total / per_page)) if per_page > 0 else 1

        return AdminUpcomingListResponse(
            items=items,
            total=total,
            page=page,
            per_page=per_page,
            total_pages=total_pages,
            kpis=kpis,
        )

    @staticmethod
    async def _load_weekly_slots_from_db(db: AsyncSession) -> List[Dict[str, Any]]:
        """Build normalized 7-day schedule slots from L2 DB (`AiringScheduleEntry` + `next_airing_episode_json`)."""
        now_utc = _utc_now()
        now_ts = int(now_utc.timestamp())
        window_start = now_ts - (24 * 3600)
        window_end = now_ts + (8 * 86400)

        entries = (
            await db.execute(
                select(AiringScheduleEntry)
                .options(
                    selectinload(AiringScheduleEntry.anime).selectinload(Anime.genres),
                    selectinload(AiringScheduleEntry.anime).selectinload(Anime.audio_tracks),
                    selectinload(AiringScheduleEntry.anime).selectinload(Anime.streaming_links),
                    selectinload(AiringScheduleEntry.anime)
                    .selectinload(Anime.studios)
                    .selectinload(AnimeStudio.studio),
                )
                .where(
                    AiringScheduleEntry.airing_at >= window_start,
                    AiringScheduleEntry.airing_at < window_end,
                )
                .order_by(asc(AiringScheduleEntry.airing_at))
            )
        ).scalars().all()

        anime_ids = [e.anime_id for e in entries if e.anime and not e.anime.is_deleted]
        seen_keys: set[Tuple[int, int]] = set()
        slots: List[Dict[str, Any]] = []

        # Also fold in any anime with next_airing_episode_json in window not yet in AiringScheduleEntry
        extra_animes = (
            await db.execute(
                select(Anime)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.audio_tracks),
                    selectinload(Anime.streaming_links),
                    selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                )
                .where(
                    Anime.is_deleted.is_(False),
                    Anime.next_airing_episode_json.is_not(None),
                )
            )
        ).scalars().all()

        all_anime_ids = list(set(anime_ids + [a.id for a in extra_animes]))
        va_map = (
            await AudioStreamingService.get_va_languages_by_anime_ids(db, all_anime_ids)
            if all_anime_ids
            else {}
        )

        def _build_slot_dict(
            *,
            slot_id: int,
            anime: Anime,
            episode: int,
            airing_at: int,
            anilist_schedule_id: Optional[int],
            is_custom_override: bool,
            source: str,
            synced_at: Optional[datetime],
        ) -> Dict[str, Any]:
            langs = sort_languages(
                [
                    *AudioStreamingService.resolve_available_languages(anime),
                    *va_map.get(anime.id, []),
                ]
            )
            is_dubbed = any(
                l.strip().lower() not in {"japanese", "sub", "raw"} for l in langs
            )
            studios = [
                rel.studio.name
                for rel in (anime.studios or [])
                if rel.studio and rel.studio.name
            ]
            return {
                "id": slot_id,
                "anime_id": anime.id,
                "anilist_id": anime.anilist_id,
                "anilist_schedule_id": anilist_schedule_id,
                "title_romaji": anime.title_romaji,
                "title_english": anime.title_english,
                "cover_image_large": anime.cover_image_large,
                "banner_image": anime.banner_image,
                "format": anime.format,
                "status": anime.status,
                "episodes": anime.episodes,
                "episode": episode,
                "airing_at": airing_at,
                "time_until_airing": max(0, airing_at - now_ts),
                "broadcast_day": anime.broadcast_day,
                "broadcast_time": anime.broadcast_time,
                "avg_score": anime.avg_score,
                "popularity": anime.popularity,
                "genres": [g.genre for g in (anime.genres or [])],
                "studios": studios,
                "available_languages": langs,
                "is_dubbed": is_dubbed,
                "is_custom_override": is_custom_override,
                "is_custom_anime": bool(anime.is_custom),
                "source": source,
                "synced_at": _utc_iso(synced_at),
            }

        for entry in entries:
            a = entry.anime
            if not a or a.is_deleted:
                continue
            seen_keys.add((a.id, entry.episode))
            slots.append(
                _build_slot_dict(
                    slot_id=entry.id,
                    anime=a,
                    episode=entry.episode,
                    airing_at=entry.airing_at,
                    anilist_schedule_id=entry.anilist_schedule_id,
                    is_custom_override=entry.is_custom_override,
                    source=entry.source,
                    synced_at=entry.synced_at,
                )
            )

        for a in extra_animes:
            ep_num, airing_at = _parse_next_airing(a.next_airing_episode_json)
            if not ep_num or not airing_at:
                continue
            if airing_at < window_start or airing_at >= window_end:
                continue
            if (a.id, ep_num) in seen_keys:
                continue
            seen_keys.add((a.id, ep_num))
            slots.append(
                _build_slot_dict(
                    slot_id=-a.id,
                    anime=a,
                    episode=ep_num,
                    airing_at=airing_at,
                    anilist_schedule_id=None,
                    is_custom_override=bool(a.is_custom),
                    source=a.source,
                    synced_at=a.fetched_at or a.updated_at,
                )
            )

        slots.sort(key=lambda s: (s["airing_at"], s["title_romaji"]))
        return slots

    @staticmethod
    async def _get_cached_weekly_slots(
        db: AsyncSession,
    ) -> Tuple[List[Dict[str, Any]], str, Optional[str], Optional[str]]:
        cached = await cache_service.get_json(CACHE_KEY_WEEKLY_SLOTS)
        meta = await cache_service.get_json(CACHE_KEY_WEEKLY_SLOTS_META)
        if isinstance(cached, list):
            return (
                cached,
                "redis_or_memory",
                meta.get("cached_at") if isinstance(meta, dict) else None,
                meta.get("expires_at") if isinstance(meta, dict) else None,
            )

        slots = await UpcomingScheduleService._load_weekly_slots_from_db(db)
        now = _utc_now()
        cached_at = _utc_iso(now)
        expires_at = _utc_iso(now + timedelta(seconds=DAILY_CACHE_TTL_SECONDS))
        await cache_service.set_json(
            CACHE_KEY_WEEKLY_SLOTS, slots, ttl_seconds=DAILY_CACHE_TTL_SECONDS
        )
        await cache_service.set_json(
            CACHE_KEY_WEEKLY_SLOTS_META,
            {"cached_at": cached_at, "expires_at": expires_at},
            ttl_seconds=DAILY_CACHE_TTL_SECONDS,
        )
        return slots, "db_rebuilt", cached_at, expires_at

    @staticmethod
    async def get_weekly_schedule(
        db: AsyncSession,
        *,
        tz_offset_min: int = 0,
        q: Optional[str] = None,
        format: Optional[str] = None,
        dubbed_only: bool = False,
        source_filter: str = "all",
    ) -> AdminWeeklyScheduleResponse:
        clamped_tz = max(-720, min(840, int(tz_offset_min or 0)))
        slots, cache_source, cached_at, expires_at = (
            await UpcomingScheduleService._get_cached_weekly_slots(db)
        )

        now_utc = _utc_now()
        now_ts = int(now_utc.timestamp())
        local_now = now_utc + timedelta(minutes=clamped_tz)
        local_today_start = datetime(
            local_now.year, local_now.month, local_now.day, tzinfo=timezone.utc
        )
        utc_today_start = local_today_start - timedelta(minutes=clamped_tz)

        buckets: List[WeeklyScheduleDayBucket] = []
        bucket_ranges: List[Tuple[int, int, WeeklyScheduleDayBucket]] = []
        for idx in range(7):
            day_local = local_today_start + timedelta(days=idx)
            day_start_ts = int((utc_today_start + timedelta(days=idx)).timestamp())
            day_end_ts = day_start_ts + 86400
            bucket = WeeklyScheduleDayBucket(
                day_index=idx,
                date_iso=day_local.strftime("%Y-%m-%d"),
                weekday=WEEKDAY_NAMES[day_local.weekday()],
                is_today=(idx == 0),
                count=0,
                items=[],
            )
            buckets.append(bucket)
            bucket_ranges.append((day_start_ts, day_end_ts, bucket))

        search_lower = q.strip().lower() if q and q.strip() else None
        fmt_upper = (
            format.strip().upper()
            if format and format.strip() and format.upper() != "ALL"
            else None
        )

        total_slots = 0
        for raw_slot in slots:
            if search_lower:
                t_romaji = (raw_slot.get("title_romaji") or "").lower()
                t_eng = (raw_slot.get("title_english") or "").lower()
                if search_lower not in t_romaji and search_lower not in t_eng:
                    continue
            if fmt_upper and (raw_slot.get("format") or "").upper() != fmt_upper:
                continue
            if dubbed_only and not raw_slot.get("is_dubbed"):
                continue
            if source_filter == "custom" and not (
                raw_slot.get("is_custom_override") or raw_slot.get("is_custom_anime")
            ):
                continue
            if source_filter == "anilist" and (
                raw_slot.get("is_custom_override") or raw_slot.get("is_custom_anime")
            ):
                continue

            airing_at = int(raw_slot.get("airing_at") or 0)
            for start_ts, end_ts, bucket in bucket_ranges:
                if start_ts <= airing_at < end_ts:
                    slot_copy = dict(raw_slot)
                    slot_copy["time_until_airing"] = max(0, airing_at - now_ts)
                    bucket.items.append(WeeklyScheduleSlotItem(**slot_copy))
                    bucket.count += 1
                    total_slots += 1
                    break

        cache_meta = await UpcomingScheduleService.get_sync_cache_meta(
            db,
            cache_source=cache_source,
            cached_at=cached_at,
            expires_at=expires_at,
        )

        return AdminWeeklyScheduleResponse(
            days=buckets,
            total_slots=total_slots,
            tz_offset_min=clamped_tz,
            cache_meta=cache_meta,
        )

    @staticmethod
    async def upsert_schedule_slot(
        db: AsyncSession,
        *,
        anime_id: int,
        data: AdminScheduleSlotUpsert,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> WeeklyScheduleSlotItem:
        anime = (
            await db.execute(
                select(Anime)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.audio_tracks),
                    selectinload(Anime.streaming_links),
                    selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                )
                .where(Anime.id == anime_id, Anime.is_deleted.is_(False))
            )
        ).scalar_one_or_none()
        if not anime:
            from fastapi import HTTPException, status

            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Anime not found"
            )

        now_utc = _utc_now()
        now_ts = int(now_utc.timestamp())

        # Compute broadcast day/time if omitted
        dt_utc = datetime.fromtimestamp(data.airing_at, tz=timezone.utc)
        b_day = data.broadcast_day or WEEKDAY_NAMES[dt_utc.weekday()]
        b_time = data.broadcast_time or dt_utc.strftime("%H:%M")

        anime.broadcast_day = b_day
        anime.broadcast_time = b_time
        anime.next_airing_episode_json = json.dumps(
            {
                "episode": data.episode,
                "airingAt": data.airing_at,
                "timeUntilAiring": max(0, data.airing_at - now_ts),
            }
        )

        existing = (
            await db.execute(
                select(AiringScheduleEntry).where(
                    AiringScheduleEntry.anime_id == anime_id,
                    AiringScheduleEntry.episode == data.episode,
                )
            )
        ).scalar_one_or_none()

        if existing:
            existing.airing_at = data.airing_at
            existing.is_custom_override = data.is_custom_override
            existing.source = "admin"
            existing.synced_at = utc_now()
            slot_row = existing
        else:
            slot_row = AiringScheduleEntry(
                anime_id=anime_id,
                anilist_id=anime.anilist_id,
                anilist_schedule_id=None,
                episode=data.episode,
                airing_at=data.airing_at,
                is_custom_override=data.is_custom_override,
                source="admin",
                synced_at=utc_now(),
            )
            db.add(slot_row)

        await db.commit()
        await db.refresh(slot_row)

        from app.services.admin_service import AdminService

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="schedule.upsert",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Scheduled '{anime.title_romaji}' EP {data.episode} at {dt_utc.isoformat()}",
            changes={
                "episode": data.episode,
                "airing_at": data.airing_at,
                "broadcast_day": b_day,
                "broadcast_time": b_time,
            },
            ip_address=ip_address,
        )
        await SyncVersionService.bump_domains(db, ["catalog"])
        await UpcomingScheduleService.invalidate_caches()

        va_map = await AudioStreamingService.get_va_languages_by_anime_ids(db, [anime.id])
        langs = sort_languages(
            [
                *AudioStreamingService.resolve_available_languages(anime),
                *va_map.get(anime.id, []),
            ]
        )
        is_dubbed = any(
            l.strip().lower() not in {"japanese", "sub", "raw"} for l in langs
        )
        studios = [
            rel.studio.name
            for rel in (anime.studios or [])
            if rel.studio and rel.studio.name
        ]
        return WeeklyScheduleSlotItem(
            id=slot_row.id,
            anime_id=anime.id,
            anilist_id=anime.anilist_id,
            anilist_schedule_id=slot_row.anilist_schedule_id,
            title_romaji=anime.title_romaji,
            title_english=anime.title_english,
            cover_image_large=anime.cover_image_large,
            banner_image=anime.banner_image,
            format=anime.format,
            status=anime.status,
            episodes=anime.episodes,
            episode=slot_row.episode,
            airing_at=slot_row.airing_at,
            time_until_airing=max(0, slot_row.airing_at - now_ts),
            broadcast_day=anime.broadcast_day,
            broadcast_time=anime.broadcast_time,
            avg_score=anime.avg_score,
            popularity=anime.popularity,
            genres=[g.genre for g in (anime.genres or [])],
            studios=studios,
            available_languages=langs,
            is_dubbed=is_dubbed,
            is_custom_override=slot_row.is_custom_override,
            is_custom_anime=bool(anime.is_custom),
            source=slot_row.source,
            synced_at=slot_row.synced_at,
        )

    @staticmethod
    async def delete_schedule_slot(
        db: AsyncSession,
        *,
        slot_id: int,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> None:
        slot = (
            await db.execute(
                select(AiringScheduleEntry).where(AiringScheduleEntry.id == slot_id)
            )
        ).scalar_one_or_none()
        if not slot:
            from fastapi import HTTPException, status

            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Schedule slot not found"
            )
        anime_id = slot.anime_id
        episode = slot.episode
        await db.delete(slot)
        await db.commit()

        from app.services.admin_service import AdminService

        await AdminService.record_audit_log(
            db,
            actor=actor,
            action="schedule.delete",
            target_type="anime",
            target_id=str(anime_id),
            summary=f"Removed schedule slot #{slot_id} (EP {episode}) for anime #{anime_id}",
            ip_address=ip_address,
        )
        await SyncVersionService.bump_domains(db, ["catalog"])
        await UpcomingScheduleService.invalidate_caches()

    @staticmethod
    async def run_daily_sync(
        db: AsyncSession,
        *,
        force: bool = False,
        actor: Optional[User] = None,
        ip_address: Optional[str] = None,
    ) -> UpcomingSyncTriggerResponse:
        """
        Execute the daily one-time Upcoming Anime + 7-Day Weekly Schedule sync.

        When `force=False`, guarantees execution at most once per UTC calendar day.
        When `force=True`, bypasses the daily guard (still serialized with a lock).
        """
        async with _in_process_sync_lock:
            acquired = await cache_service.set_nx(LOCK_KEY_DAILY_SYNC, "1", ttl_seconds=300)
            if not acquired and not force:
                meta = await UpcomingScheduleService.get_sync_cache_meta(db)
                return UpcomingSyncTriggerResponse(
                    status="SKIPPED",
                    skipped=True,
                    reason="A sync is already running.",
                    synced_at=meta.last_daily_sync_at,
                    upcoming_synced=meta.upcoming_synced_count,
                    schedule_synced=meta.schedule_synced_count,
                    cache_meta=meta,
                )

            try:
                now_utc = _utc_now()
                today_utc = now_utc.strftime("%Y-%m-%d")
                last_date = await UpcomingScheduleService._get_setting(
                    db, SETTING_LAST_SYNC_DATE
                )
                raw_meta = await UpcomingScheduleService._get_setting(
                    db, SETTING_LAST_SYNC_META
                )
                prev_status = None
                if raw_meta:
                    try:
                        prev_status = json.loads(raw_meta).get("status")
                    except Exception:
                        prev_status = None

                if not force and last_date == today_utc and prev_status == "SUCCESS":
                    meta = await UpcomingScheduleService.get_sync_cache_meta(db)
                    return UpcomingSyncTriggerResponse(
                        status="SKIPPED",
                        skipped=True,
                        reason="Daily one-time sync has already completed today.",
                        synced_at=meta.last_daily_sync_at,
                        upcoming_synced=meta.upcoming_synced_count,
                        schedule_synced=meta.schedule_synced_count,
                        cache_meta=meta,
                    )

                started_at = utc_now()
                upcoming_synced = 0
                schedule_synced = 0

                # ── Phase 1: Sync Upcoming Anime (NOT_YET_RELEASED) ──────────
                custom_anilist_ids = set(
                    (
                        await db.execute(
                            select(Anime.anilist_id).where(
                                Anime.is_custom.is_(True),
                                Anime.anilist_id.is_not(None),
                            )
                        )
                    )
                    .scalars()
                    .all()
                )

                for page in (1, 2, 3):
                    items = await anilist_client.get_catalog(
                        status="NOT_YET_RELEASED",
                        sort=["POPULARITY_DESC"],
                        page=page,
                        per_page=35,
                    )
                    if not items:
                        break
                    for item in items:
                        al_id = item.get("id")
                        if al_id and al_id in custom_anilist_ids:
                            continue
                        try:
                            await AnimeService.upsert_from_anilist(
                                db, item, commit=False
                            )
                            upcoming_synced += 1
                        except Exception as item_exc:
                            logger.warning(
                                "Upcoming sync item %s failed: %s", al_id, item_exc
                            )
                    if len(items) < 35:
                        break
                    await asyncio.sleep(0.5)

                await db.commit()

                # ── Phase 2: Sync 7-Day Weekly Airing Schedule ────────────────
                utc_day_start = datetime(
                    now_utc.year, now_utc.month, now_utc.day, tzinfo=timezone.utc
                )
                window_start_ts = int((utc_day_start - timedelta(hours=12)).timestamp())
                window_end_ts = int((utc_day_start + timedelta(days=8)).timestamp())

                fetched_schedules: List[Dict[str, Any]] = []
                for page in (1, 2, 3, 4):
                    page_items = await anilist_client.get_airing_schedule(
                        window_start_ts, window_end_ts, page=page, per_page=50
                    )
                    if not page_items:
                        break
                    fetched_schedules.extend(page_items)
                    if len(page_items) < 50:
                        break
                    await asyncio.sleep(0.5)

                # Clear stale non-custom-override entries in window before upserting fresh ones
                if fetched_schedules:
                    await db.execute(
                        delete(AiringScheduleEntry).where(
                            AiringScheduleEntry.is_custom_override.is_(False),
                            AiringScheduleEntry.airing_at >= window_start_ts,
                            AiringScheduleEntry.airing_at < window_end_ts,
                        )
                    )
                    await db.flush()

                seen_al_schedule_ids: set[int] = set()
                seen_anime_ep_pairs: set[Tuple[int, int]] = set()
                existing_overrides = (
                    await db.execute(
                        select(
                            AiringScheduleEntry.anime_id,
                            AiringScheduleEntry.episode,
                        ).where(AiringScheduleEntry.is_custom_override.is_(True))
                    )
                ).all()
                override_pairs = {(row[0], row[1]) for row in existing_overrides}

                for item in fetched_schedules:
                    media = item.get("media") or {}
                    al_id = media.get("id")
                    if not al_id:
                        continue
                    ep_num = int(item.get("episode") or 1)
                    airing_at = int(item.get("airingAt") or 0)
                    al_sched_id = item.get("id")
                    if not airing_at:
                        continue
                    if al_sched_id and al_sched_id in seen_al_schedule_ids:
                        continue

                    anime = (
                        await db.execute(
                            select(Anime).where(Anime.anilist_id == al_id)
                        )
                    ).scalar_one_or_none()
                    if not anime:
                        try:
                            anime = await AnimeService.upsert_from_anilist(
                                db, media, commit=False
                            )
                        except Exception as upsert_exc:
                            logger.warning(
                                "Schedule upsert failed for %s: %s", al_id, upsert_exc
                            )
                            continue
                    elif not anime.is_custom:
                        dt_utc = datetime.fromtimestamp(airing_at, tz=timezone.utc)
                        anime.broadcast_day = anime.broadcast_day or WEEKDAY_NAMES[dt_utc.weekday()]
                        anime.broadcast_time = anime.broadcast_time or dt_utc.strftime("%H:%M")
                        # Update next_airing_episode_json only if newer/empty
                        _, cur_airing = _parse_next_airing(anime.next_airing_episode_json)
                        if cur_airing is None or cur_airing < int(now_utc.timestamp()) or airing_at < cur_airing:
                            anime.next_airing_episode_json = json.dumps(
                                {
                                    "episode": ep_num,
                                    "airingAt": airing_at,
                                    "timeUntilAiring": max(
                                        0, airing_at - int(now_utc.timestamp())
                                    ),
                                }
                            )

                    if (anime.id, ep_num) in override_pairs or (anime.id, ep_num) in seen_anime_ep_pairs:
                        continue

                    if al_sched_id:
                        seen_al_schedule_ids.add(al_sched_id)
                    seen_anime_ep_pairs.add((anime.id, ep_num))

                    db.add(
                        AiringScheduleEntry(
                            anime_id=anime.id,
                            anilist_id=al_id,
                            anilist_schedule_id=al_sched_id,
                            episode=ep_num,
                            airing_at=airing_at,
                            is_custom_override=False,
                            source="anilist",
                            synced_at=utc_now(),
                        )
                    )
                    schedule_synced += 1

                # Prune entries older than 7 days to keep L2 table compact
                prune_cutoff = int((utc_day_start - timedelta(days=7)).timestamp())
                await db.execute(
                    delete(AiringScheduleEntry).where(
                        AiringScheduleEntry.airing_at < prune_cutoff,
                        AiringScheduleEntry.is_custom_override.is_(False),
                    )
                )

                synced_at_iso = _utc_iso(_utc_now()) or ""
                meta_payload = {
                    "last_synced_at": synced_at_iso,
                    "last_sync_date": today_utc,
                    "status": "SUCCESS",
                    "upcoming_synced": upcoming_synced,
                    "schedule_synced": schedule_synced,
                    "forced": force,
                }
                await UpcomingScheduleService._upsert_setting(
                    db,
                    SETTING_LAST_SYNC_DATE,
                    today_utc,
                    "UTC YYYY-MM-DD date of last completed daily upcoming & weekly schedule sync",
                )
                await UpcomingScheduleService._upsert_setting(
                    db,
                    SETTING_LAST_SYNC_META,
                    json.dumps(meta_payload),
                    "Metadata from last daily upcoming & weekly schedule sync",
                )

                db.add(
                    SyncLog(
                        job_name="sync_upcoming_and_weekly_schedule",
                        status="SUCCESS",
                        items_synced=upcoming_synced + schedule_synced,
                        started_at=started_at,
                        completed_at=utc_now(),
                    )
                )
                await db.commit()

                # ── Phase 3: Cache Invalidation & Warm ────────────────────────
                await UpcomingScheduleService.invalidate_caches()
                await UpcomingScheduleService._get_cached_weekly_slots(db)
                await SyncVersionService.bump_domains(db, ["catalog"])

                SourceLogger.fire_and_forget(
                    "background_sync",
                    "sync_upcoming_and_weekly_schedule",
                    "SUCCESS",
                    item_identifier=f"upcoming:{upcoming_synced},schedule:{schedule_synced}",
                    request_meta=meta_payload,
                )

                if actor is not None:
                    from app.services.admin_service import AdminService

                    await AdminService.record_audit_log(
                        db,
                        actor=actor,
                        action="upcoming_schedule.sync",
                        target_type="sync",
                        target_id="sync_upcoming_and_weekly_schedule",
                        summary=(
                            f"Synced {upcoming_synced} upcoming titles and "
                            f"{schedule_synced} weekly schedule slots"
                            f"{' (forced)' if force else ''}"
                        ),
                        changes=meta_payload,
                        ip_address=ip_address,
                    )

                cache_meta = await UpcomingScheduleService.get_sync_cache_meta(
                    db, cache_source="live_sync"
                )
                return UpcomingSyncTriggerResponse(
                    status="SUCCESS",
                    skipped=False,
                    reason=None,
                    synced_at=synced_at_iso,
                    upcoming_synced=upcoming_synced,
                    schedule_synced=schedule_synced,
                    cache_meta=cache_meta,
                )

            except Exception as exc:
                await db.rollback()
                logger.error(
                    "sync_upcoming_and_weekly_schedule failed: %s", exc, exc_info=True
                )
                try:
                    failed_meta = {
                        "last_synced_at": _utc_iso(_utc_now()),
                        "last_sync_date": _utc_now().strftime("%Y-%m-%d"),
                        "status": "FAILED",
                        "upcoming_synced": 0,
                        "schedule_synced": 0,
                        "error": str(exc)[:300],
                    }
                    await UpcomingScheduleService._upsert_setting(
                        db,
                        SETTING_LAST_SYNC_META,
                        json.dumps(failed_meta),
                        "Metadata from last daily upcoming & weekly schedule sync",
                    )
                    db.add(
                        SyncLog(
                            job_name="sync_upcoming_and_weekly_schedule",
                            status="FAILED",
                            items_synced=0,
                            error_msg=str(exc)[:500],
                            started_at=utc_now(),
                            completed_at=utc_now(),
                        )
                    )
                    await db.commit()
                except Exception:
                    await db.rollback()

                SourceLogger.fire_and_forget(
                    "background_sync",
                    "sync_upcoming_and_weekly_schedule",
                    "FAILED",
                    item_identifier="upcoming_schedule",
                    error_message=str(exc)[:300],
                )
                cache_meta = await UpcomingScheduleService.get_sync_cache_meta(db)
                return UpcomingSyncTriggerResponse(
                    status="FAILED",
                    skipped=False,
                    reason=str(exc)[:300],
                    synced_at=cache_meta.last_daily_sync_at,
                    upcoming_synced=0,
                    schedule_synced=0,
                    cache_meta=cache_meta,
                )
            finally:
                await cache_service.delete(LOCK_KEY_DAILY_SYNC)

    @staticmethod
    async def get_sync_status(
        db: AsyncSession, *, limit: int = 10
    ) -> UpcomingSyncStatusResponse:
        cache_meta = await UpcomingScheduleService.get_sync_cache_meta(db)
        logs = (
            await db.execute(
                select(SyncLog)
                .where(SyncLog.job_name == "sync_upcoming_and_weekly_schedule")
                .order_by(desc(SyncLog.started_at))
                .limit(limit)
            )
        ).scalars().all()
        return UpcomingSyncStatusResponse(
            cache_meta=cache_meta,
            recent_logs=[SyncLogResponse.model_validate(l) for l in logs],
        )
