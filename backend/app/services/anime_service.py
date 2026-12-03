import asyncio
from datetime import date, datetime, timedelta
import json
import logging
import re
import time
from typing import Any, Dict, List, Optional, Tuple, Union
from urllib.parse import urlparse
from sqlalchemy import delete, desc, func, inspect as sa_inspect, or_, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.config import settings
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.models.admin import EditorialCuration
from app.models.anime import Anime, AnimeGenre, AnimeImage, AnimeStudio, AnimeTag, Studio
from app.models.character import Character, VoiceActor
from app.models.episode import Episode
from app.models.rating import AnimeRating
from app.models.streaming import StreamingLink
from app.models.watchlist import Watchlist
from app.schemas.anime import (
    AnimeListItem,
    AnimePagination,
    GenreCountItem,
    HeroSlideItem,
    TagCountItem,
    TopByYearGroup,
    UpcomingBundleResponse,
    UpcomingRailItem,
)
from app.schemas.rating import AniTrackRatingResponse
from app.services.sync.anilist_client import anilist_client
from app.services.sync.http_pool import http_pool
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger
from app.services.sync_version_service import SyncVersionService
from app.services.hindi_dub_service import HindiDubService
from app.services.storage.manager import (
    create_storage_provider,
    get_storage_config,
    cache_image_asset,
    is_already_cached,
    trigger_auto_cache,
)
from fastapi import HTTPException, status

logger = logging.getLogger(__name__)

_refresh_lock_dict: Dict[int, asyncio.Lock] = {}
_episodes_lock_dict: Dict[int, asyncio.Lock] = {}
_refresh_global_lock = asyncio.Lock()
_bg_tasks: set[asyncio.Task] = set()
_bg_cooldowns: Dict[str, float] = {}


async def _get_episodes_lock(anime_id: int) -> asyncio.Lock:
    async with _refresh_global_lock:
        lock = _episodes_lock_dict.get(anime_id)
        if lock is None:
            lock = asyncio.Lock()
            _episodes_lock_dict[anime_id] = lock
        return lock


def _schedule_bg_sync_task(
    dedupe_key: str,
    coro_factory: Any,
    cooldown_s: float = 120.0,
) -> bool:
    """Spawn a deduplicated background sync task with per-key cooldown; returns True if scheduled."""
    if getattr(settings, "APP_ENV", "").lower() == "test":
        return False
    now = time.monotonic()
    last = _bg_cooldowns.get(dedupe_key)
    if last is not None and (now - last) < cooldown_s:
        return False
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        return False

    if len(_bg_cooldowns) > 2048:
        cutoff = now - cooldown_s
        stale_keys = [k for k, ts in _bg_cooldowns.items() if ts < cutoff]
        for k in stale_keys[:1024]:
            _bg_cooldowns.pop(k, None)

    _bg_cooldowns[dedupe_key] = now

    async def _runner() -> None:
        try:
            await coro_factory()
        except Exception as exc:
            logger.debug("Background sync task (%s) skipped/failed: %s", dedupe_key, exc)

    task = loop.create_task(_runner())
    _bg_tasks.add(task)
    task.add_done_callback(_bg_tasks.discard)
    return True

async def _get_anime_refresh_lock(anime_id: int) -> asyncio.Lock:
    """Provide a thread/coroutine-safe lock per anime to serialize concurrent upstream syncs."""
    async with _refresh_global_lock:
        if anime_id not in _refresh_lock_dict:
            _refresh_lock_dict[anime_id] = asyncio.Lock()
        return _refresh_lock_dict[anime_id]

def _clean_short_description(description: Optional[str], max_len: int = 160) -> Optional[str]:
    if not description:
        return None
    clean = re.sub(r"<[^>]+>", "", description).strip()
    clean = " ".join(clean.split())
    if len(clean) > max_len:
        return clean[:max_len].rsplit(" ", 1)[0] + "..."
    return clean


def _clean_title_candidate(title: Optional[str]) -> Optional[str]:
    if not title:
        return None
    cleaned = str(title).strip()
    if cleaned.lower() in {"", "unknown", "n/a", "none", "null", "tba"}:
        return None
    return cleaned


def _pick_valid_title(*candidates: Optional[str], fallback: str = "TBA Release") -> str:
    for candidate in candidates:
        cleaned = _clean_title_candidate(candidate)
        if cleaned:
            return cleaned
    return fallback


def _resolve_hero_titles(
    title_english: Optional[str],
    title_romaji: Optional[str],
    title_native: Optional[str],
    *,
    fallback: str = "TBA Release",
) -> Tuple[str, Optional[str]]:
    primary = _pick_valid_title(title_english, title_romaji, title_native, fallback=fallback)
    secondary = _clean_title_candidate(title_romaji) or _clean_title_candidate(title_native)
    if secondary == primary:
        secondary = _clean_title_candidate(title_native)
    if secondary == primary:
        secondary = None
    return primary, secondary

_ANILIST_CANONICAL_GENRES: Dict[str, str] = {
    "action": "Action",
    "adventure": "Adventure",
    "comedy": "Comedy",
    "drama": "Drama",
    "ecchi": "Ecchi",
    "fantasy": "Fantasy",
    "horror": "Horror",
    "mahou shoujo": "Mahou Shoujo",
    "mecha": "Mecha",
    "music": "Music",
    "mystery": "Mystery",
    "psychological": "Psychological",
    "romance": "Romance",
    "sci-fi": "Sci-Fi",
    "slice of life": "Slice of Life",
    "sports": "Sports",
    "supernatural": "Supernatural",
    "thriller": "Thriller",
}


def _resolve_online_genre_and_tag(
    genre: Optional[str],
    tags: Optional[Union[str, List[str]]],
) -> Tuple[Optional[str], Optional[str], Optional[str]]:
    """Map rail genre/tags to canonical AniList genre, tag, and keyword fallback."""
    al_genre: Optional[str] = None
    al_tag: Optional[str] = None
    keyword: Optional[str] = None

    if genre and genre.strip():
        g_clean = genre.strip()
        canonical = _ANILIST_CANONICAL_GENRES.get(g_clean.lower())
        if canonical:
            al_genre = canonical
        else:
            # Non-genre categories (e.g. Isekai, Vampires, Cyberpunk, Crime) map to AniList tags/keywords
            al_tag = g_clean[:-1] if g_clean.lower() == "vampires" else g_clean
            keyword = g_clean

    tag_items: List[str] = []
    if tags:
        if isinstance(tags, str):
            tag_items = [t.strip() for t in tags.split(",") if t.strip()]
        else:
            tag_items = [t.strip() for t in tags if t and t.strip()]

    if not al_tag and tag_items:
        al_tag = tag_items[0]
    if not keyword and tag_items:
        keyword = tag_items[0]
    if not keyword and genre and genre.strip():
        keyword = genre.strip()

    return al_genre, al_tag, keyword


async def _enrich_catalog_from_online(
    db: AsyncSession,
    *,
    fetch_page: int,
    per_page: int,
    genre: Optional[str],
    tags: Optional[Union[str, List[str]]],
    format: Optional[str],
    status: Optional[str],
    season: Optional[str],
    season_year: Optional[int],
    sort: List[str],
    online_timeout: Optional[float] = None,
) -> Tuple[int, bool]:
    """Fetch matching catalog entries from AniList (genre/tag/search) and Jikan fallback."""
    al_genre, al_tag, keyword = _resolve_online_genre_and_tag(genre, tags)
    upserted = 0
    anilist_has_next = False

    async def _fetch_anilist(coro: Any) -> Tuple[List[Dict[str, Any]], bool]:
        if online_timeout is not None and online_timeout > 0:
            return await asyncio.wait_for(coro, timeout=online_timeout)
        return await coro

    catalog_media, anilist_has_next = await _fetch_anilist(
        anilist_client.get_catalog_page(
            page=fetch_page,
            per_page=per_page,
            genre=al_genre,
            tag=al_tag,
            format=format,
            status=status,
            season=season,
            season_year=season_year,
            sort=sort,
        )
    )

    if not catalog_media and keyword:
        catalog_media, anilist_has_next = await _fetch_anilist(
            anilist_client.get_catalog_page(
                page=fetch_page,
                per_page=per_page,
                search=keyword,
                format=format,
                status=status,
                season=season,
                season_year=season_year,
                sort=sort,
            )
        )

    for m in catalog_media:
        try:
            await AnimeService.upsert_from_anilist(db, m)
            upserted += 1
        except Exception as e:
            await db.rollback()
            logger.warning(f"Failed to upsert catalog anime: {e}")

    if upserted == 0 and keyword and fetch_page == 1:
        try:
            jikan_coro = jikan_client.search_anime(
                query=keyword,
                page=1,
                per_page=min(per_page, 25),
                format=format,
                status=status,
            )
            jikan_items, _ = (
                await asyncio.wait_for(jikan_coro, timeout=online_timeout)
                if (online_timeout is not None and online_timeout > 0)
                else await jikan_coro
            )
            for jm in jikan_items:
                try:
                    await AnimeService.upsert_from_provider(db, jm, commit=True)
                    upserted += 1
                except Exception as e:
                    await db.rollback()
                    logger.warning(f"Failed to upsert Jikan catalog fallback anime: {e}")
        except Exception as e:
            logger.warning(f"Jikan catalog enrichment fallback failed: {e}")

    return upserted, anilist_has_next


def _normalize_franchise(title: Optional[str]) -> str:
    if not title:
        return ""
    t = title.strip().lower()
    t = re.sub(
        r'[:\-–—]\s*(season\s*\d+|part\s*\d+|the final.*|shippuuden|shippuden|sennen kessen.*|2nd season|3rd season|4th season|second season|.*arc|.*stage|the movie.*|edgerunners.*)',
        '',
        t,
        flags=re.IGNORECASE,
    )
    t = re.sub(
        r'\s+(season\s*\d+|\d+(st|nd|rd|th)\s+season|second\s+season|\bii\b|\biii\b|\biv\b|\bv\b|\b\d+\b)$',
        '',
        t,
        flags=re.IGNORECASE,
    )
    return t.strip()

CACHE_TTL_WEEKLY = timedelta(days=7)
CACHE_TTL_AIRING = CACHE_TTL_WEEKLY
CACHE_TTL_FINISHED = CACHE_TTL_WEEKLY
CACHE_TTL_UPCOMING = CACHE_TTL_WEEKLY


class AnimeService:
    @staticmethod
    def _is_cache_stale(anime: Anime) -> bool:
        """Determine whether the cached anime entry is at least 1 week old and needs a lazy re-sync."""
        if anime.is_custom:
            return False  # Custom anime created by user is never overwritten by API
        if not anime.fetched_at:
            return True

        age = datetime.utcnow() - anime.fetched_at
        return age >= CACHE_TTL_WEEKLY

    @staticmethod
    async def _apply_genres(
        anime: Anime, raw_genres: List[str], db: Optional[AsyncSession] = None
    ) -> None:
        """Append any missing genres onto an Anime instance safely querying DB for concurrency resilience."""
        if not raw_genres:
            return
        existing_genres = {g.genre for g in (anime.genres or [])}
        if db is not None and anime.id:
            try:
                res = await db.execute(select(AnimeGenre.genre).where(AnimeGenre.anime_id == anime.id))
                existing_genres.update(res.scalars().all())
            except Exception as e:
                logger.debug(f"Failed querying existing genres for anime {anime.id}: {e}")
        for g_name in raw_genres:
            if g_name and g_name not in existing_genres:
                existing_genres.add(g_name)
                anime.genres.append(AnimeGenre(anime_id=anime.id, genre=g_name))

    @staticmethod
    async def _apply_tags(
        anime: Anime, raw_tags: List[Dict[str, Any]], db: Optional[AsyncSession] = None
    ) -> None:
        """Append up to 15 missing tags onto an Anime instance safely querying DB for concurrency resilience."""
        if not raw_tags:
            return
        existing_tags = {t.name.strip().lower() for t in (anime.tags or []) if t.name}
        if db is not None and anime.id:
            try:
                res = await db.execute(select(AnimeTag.name).where(AnimeTag.anime_id == anime.id))
                existing_tags.update(t.strip().lower() for t in res.scalars().all() if t)
            except Exception as e:
                logger.debug(f"Failed querying existing tags for anime {anime.id}: {e}")
        for tag in raw_tags[:15]:
            t_name = (tag.get("name") or "").strip()
            if t_name and t_name.lower() not in existing_tags:
                existing_tags.add(t_name.lower())
                anime.tags.append(
                    AnimeTag(
                        name=t_name,
                        rank=tag.get("rank"),
                        is_spoiler=tag.get("isMediaSpoiler", False),
                        category=tag.get("category"),
                        description=tag.get("description"),
                    )
                )

    @staticmethod
    def normalize_title(title: Optional[str], strip_media_tokens: bool = False) -> str:
        """Normalize anime title by lowercasing, stripping punctuation, and collapsing whitespace."""
        if not title:
            return ""
        cleaned = re.sub(r"[^\w\s]", " ", title.lower(), flags=re.UNICODE)
        tokens = [t for t in cleaned.split() if t]
        if strip_media_tokens:
            stop = {"the", "movie", "tv", "ova", "ona", "special"}
            tokens = [t for t in tokens if t not in stop]
        return " ".join(tokens)

    @staticmethod
    async def resolve_existing_anime(
        db: AsyncSession,
        *,
        anilist_id: Optional[int] = None,
        mal_id: Optional[int] = None,
        title_romaji: Optional[str] = None,
        title_english: Optional[str] = None,
        season_year: Optional[int] = None,
        format: Optional[str] = None,
        load_options: Optional[Tuple[Any, ...]] = None,
    ) -> Optional[Anime]:
        """Find an existing Anime row across sources using multi-tier ID and canonical title resolution.

        Hierarchy:
          1. anilist_id direct match
          2. mal_id match (with title compatibility check)
          3. Exact case-insensitive title match
          4. Canonical normalized title match (+/- 1 year or format compatibility)
        """
        if load_options is None:
            load_options = (
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.characters).selectinload(Character.voice_actors),
                selectinload(Anime.streaming_links),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                selectinload(Anime.episodes_list),
            )

        # 1. Match by anilist_id
        if anilist_id is not None:
            stmt = select(Anime).where(Anime.anilist_id == anilist_id).options(*load_options)
            res = await db.execute(stmt)
            match = res.scalar_one_or_none()
            if match:
                return match

        # 2. Match by mal_id
        if mal_id is not None:
            stmt = select(Anime).where(Anime.mal_id == mal_id).options(*load_options)
            res = await db.execute(stmt)
            candidates = res.scalars().all()
            if len(candidates) == 1:
                cand = candidates[0]
                cand_norm = AnimeService.normalize_title(cand.title_romaji)
                req_norm = AnimeService.normalize_title(title_romaji or title_english)
                if (
                    not req_norm
                    or not cand_norm
                    or req_norm in cand_norm
                    or cand_norm in req_norm
                    or (cand.season_year and season_year and abs(cand.season_year - season_year) <= 1)
                ):
                    return cand
            elif len(candidates) > 1:
                req_norm = AnimeService.normalize_title(title_romaji or title_english)
                for cand in candidates:
                    cand_norm = AnimeService.normalize_title(cand.title_romaji)
                    if req_norm and cand_norm and (req_norm == cand_norm or req_norm in cand_norm or cand_norm in req_norm):
                        return cand

        # 3. Match by exact case-insensitive title
        clean_romaji = (title_romaji or "").strip()
        clean_english = (title_english or "").strip()
        title_clauses = []
        if clean_romaji:
            title_clauses.append(func.lower(Anime.title_romaji) == clean_romaji.lower())
            title_clauses.append(func.lower(Anime.title_english) == clean_romaji.lower())
        if clean_english:
            title_clauses.append(func.lower(Anime.title_romaji) == clean_english.lower())
            title_clauses.append(func.lower(Anime.title_english) == clean_english.lower())

        if title_clauses:
            stmt = select(Anime).where(or_(*title_clauses)).options(*load_options)
            res = await db.execute(stmt)
            title_matches = res.scalars().all()
            if len(title_matches) == 1:
                return title_matches[0]
            elif len(title_matches) > 1:
                for tm in title_matches:
                    if season_year and tm.season_year and tm.season_year == season_year:
                        return tm
                    if format and tm.format and tm.format.upper() == format.upper():
                        return tm
                return title_matches[0]

        # 4. Canonical normalized title search (with and without media noise tokens)
        norm_targets = [
            AnimeService.normalize_title(clean_romaji),
            AnimeService.normalize_title(clean_english),
        ]
        norm_targets = [t for t in norm_targets if len(t) >= 4]

        stripped_targets = [
            AnimeService.normalize_title(t, strip_media_tokens=True)
            for t in (clean_romaji, clean_english)
            if t
        ]
        stripped_targets = [t for t in stripped_targets if len(t) >= 4]

        search_tokens = set()
        for t in norm_targets:
            first = t.split()[0]
            if len(first) >= 3:
                search_tokens.add(first)

        for token in search_tokens:
            stmt = (
                select(Anime)
                .where(
                    or_(
                        func.lower(Anime.title_romaji).like(f"%{token.lower()}%"),
                        func.lower(Anime.title_english).like(f"%{token.lower()}%"),
                    )
                )
                .options(*load_options)
                .limit(25)
            )
            res = await db.execute(stmt)
            for cand in res.scalars().all():
                cand_r = AnimeService.normalize_title(cand.title_romaji)
                cand_e = AnimeService.normalize_title(cand.title_english)
                cand_sr = AnimeService.normalize_title(cand.title_romaji, strip_media_tokens=True)
                cand_se = AnimeService.normalize_title(cand.title_english, strip_media_tokens=True)

                year_compat = not season_year or not cand.season_year or abs(cand.season_year - season_year) <= 1
                format_compat = not format or not cand.format or cand.format.upper() == format.upper()

                # Check exact or media-stripped match
                for nt in norm_targets:
                    if nt in (cand_r, cand_e) or (cand_r and nt == cand_r) or (cand_e and nt == cand_e):
                        if year_compat:
                            return cand

                for st in stripped_targets:
                    if st in (cand_sr, cand_se) or (cand_sr and st == cand_sr) or (cand_se and st == cand_se):
                        if year_compat and format_compat:
                            return cand

        return None

    @staticmethod
    async def upsert_from_provider(
        db: AsyncSession, data: Dict[str, Any], commit: bool = False
    ) -> Anime:
        """Persist or update a normalized catalog item from Jikan or Kitsu without duplicating existing entries."""
        title_romaji = (data.get("title_romaji") or data.get("title_english") or "").strip()
        if not title_romaji:
            raise ValueError("Provider payload missing anime title")

        title_english = (data.get("title_english") or "").strip()
        mal_id = data.get("mal_id")
        anilist_id = data.get("anilist_id")
        season_year = data.get("season_year")
        fmt = data.get("format")

        anime = await AnimeService.resolve_existing_anime(
            db,
            anilist_id=anilist_id,
            mal_id=mal_id,
            title_romaji=title_romaji,
            title_english=title_english,
            season_year=season_year,
            format=fmt,
        )

        if not anime:
            anime = Anime(
                anilist_id=anilist_id,
                mal_id=mal_id,
                title_romaji=title_romaji,
                title_english=data.get("title_english"),
                title_native=data.get("title_native"),
                description=data.get("description"),
                cover_image_large=data.get("cover_image_large"),
                cover_image_medium=data.get("cover_image_medium"),
                banner_image=data.get("banner_image"),
                status=data.get("status"),
                format=data.get("format"),
                episodes=data.get("episodes"),
                duration=data.get("duration"),
                season=data.get("season"),
                season_year=data.get("season_year"),
                avg_score=data.get("avg_score"),
                popularity=data.get("popularity"),
                source=data.get("source") or "kitsu",
                is_custom=False,
                fetched_at=datetime.utcnow(),
            )
            anime.genres = []
            anime.tags = []
            db.add(anime)
            await db.flush()
        elif not anime.is_custom:
            if anilist_id and not anime.anilist_id:
                anime.anilist_id = anilist_id
            if mal_id and not anime.mal_id:
                anime.mal_id = mal_id
            anime.title_english = anime.title_english or data.get("title_english")
            anime.title_native = anime.title_native or data.get("title_native")
            anime.description = anime.description or data.get("description")
            if not is_already_cached(anime.cover_image_large):
                anime.cover_image_large = anime.cover_image_large or data.get("cover_image_large")
            if not is_already_cached(anime.cover_image_medium):
                anime.cover_image_medium = anime.cover_image_medium or data.get("cover_image_medium")
            if not is_already_cached(anime.banner_image):
                anime.banner_image = anime.banner_image or data.get("banner_image")
            anime.status = data.get("status") or anime.status
            anime.format = data.get("format") or anime.format
            anime.episodes = data.get("episodes") or anime.episodes
            anime.duration = data.get("duration") or anime.duration
            anime.season = data.get("season") or anime.season
            anime.season_year = data.get("season_year") or anime.season_year
            anime.avg_score = data.get("avg_score") if data.get("avg_score") is not None else anime.avg_score
            anime.popularity = data.get("popularity") or anime.popularity
            anime.fetched_at = datetime.utcnow()

        await AnimeService._apply_genres(anime, data.get("genres") or [], db=db)
        await AnimeService._apply_tags(anime, data.get("tags") or [], db=db)
        try:
            await db.flush()
        except IntegrityError:
            pass
        if commit:
            await db.commit()
        trigger_auto_cache(anime.id)
        return anime

    @staticmethod
    async def upsert_from_anilist(
        db: AsyncSession, data: Dict[str, Any], commit: bool = True
    ) -> Anime:
        """Parse AniList GraphQL Media payload and persist/update in database with multi-source deduplication."""
        anilist_id = data.get("id")
        if not anilist_id:
            raise ValueError("AniList payload missing Media id")

        title_data = data.get("title", {})
        synonyms_raw = data.get("synonyms") or []
        synonym_fallback = synonyms_raw[0] if isinstance(synonyms_raw, list) and synonyms_raw else None
        title_english = _clean_title_candidate(title_data.get("english"))
        title_native = _clean_title_candidate(title_data.get("native"))
        title_romaji = _pick_valid_title(
            title_data.get("romaji"),
            title_english,
            title_native,
            synonym_fallback,
            fallback="TBA Release",
        )
        mal_id = data.get("idMal")
        season_year = data.get("seasonYear")
        fmt = data.get("format")

        # Resolve existing anime across all sources to prevent duplicate insertions
        anime = await AnimeService.resolve_existing_anime(
            db,
            anilist_id=anilist_id,
            mal_id=mal_id,
            title_romaji=title_romaji,
            title_english=title_english,
            season_year=season_year,
            format=fmt,
        )

        cover = data.get("coverImage", {})
        cover_large = cover.get("large")
        cover_medium = cover.get("medium")

        def _parse_fuzzy_date(d: Any) -> Optional[date]:
            if not d or not isinstance(d, dict):
                return None
            year = d.get("year")
            if not year or not isinstance(year, int) or year < 1900:
                return None
            month = d.get("month") or 1
            day = d.get("day") or 1
            try:
                return date(year, month, day)
            except (ValueError, TypeError):
                return None

        al_start_date = _parse_fuzzy_date(data.get("startDate"))
        al_end_date = _parse_fuzzy_date(data.get("endDate"))

        # Parse Trailer
        trailer_data = data.get("trailer") or {}
        trailer_id = trailer_data.get("id")
        trailer_site = trailer_data.get("site")
        trailer_thumbnail = trailer_data.get("thumbnail")
        trailer_url = None
        if trailer_id:
            if trailer_site and trailer_site.lower() == "youtube":
                trailer_url = f"https://www.youtube.com/watch?v={trailer_id}"
            elif trailer_site and trailer_site.lower() == "dailymotion":
                trailer_url = f"https://www.dailymotion.com/video/{trailer_id}"
            elif str(trailer_id).startswith("http"):
                trailer_url = str(trailer_id)

        synonyms_list = data.get("synonyms") or []
        synonyms_json = json.dumps(synonyms_list) if synonyms_list else None

        country_of_origin = data.get("countryOfOrigin")
        original_source = data.get("source")

        is_adult = bool(data.get("isAdult"))
        al_age_rating = "R18+" if is_adult else None
        al_age_guide = "Adults Only (18+)" if is_adult else None

        staff_edges = ((data.get("staff") or {}).get("edges")) or []
        staff_list = []
        seen_staff = set()
        for s_edge in staff_edges:
            s_role = s_edge.get("role") or "Staff"
            s_node = s_edge.get("node") or {}
            s_id = s_node.get("id")
            s_name_obj = s_node.get("name") or {}
            s_name = s_name_obj.get("full")
            if not s_name:
                continue
            key = (s_name.lower().strip(), s_role.lower().strip())
            if key in seen_staff:
                continue
            seen_staff.add(key)
            s_img_obj = s_node.get("image") or {}
            staff_list.append({
                "id": s_id,
                "role": s_role,
                "name": s_name,
                "name_native": s_name_obj.get("native"),
                "image": s_img_obj.get("large"),
            })
        staff_json = json.dumps(staff_list) if staff_list else None

        next_airing = data.get("nextAiringEpisode")
        next_airing_json = json.dumps(next_airing) if next_airing else None

        if not anime:
            anime = Anime(
                anilist_id=anilist_id,
                mal_id=data.get("idMal"),
                title_romaji=title_romaji,
                title_english=title_english,
                title_native=title_native,
                description=data.get("description"),
                cover_image_large=cover_large,
                cover_image_medium=cover_medium,
                banner_image=data.get("bannerImage"),
                status=data.get("status"),
                format=data.get("format"),
                episodes=data.get("episodes"),
                duration=data.get("duration"),
                season=data.get("season"),
                season_year=data.get("seasonYear"),
                start_date=al_start_date,
                end_date=al_end_date,
                avg_score=(data.get("averageScore") / 10.0) if data.get("averageScore") else None,
                popularity=data.get("popularity"),
                trending=data.get("trending"),
                source="anilist",
                is_custom=False,
                fetched_at=datetime.utcnow(),
                trailer_url=trailer_url,
                trailer_site=trailer_site,
                trailer_thumbnail=trailer_thumbnail,
                age_rating=al_age_rating,
                age_rating_guide=al_age_guide,
                country_of_origin=country_of_origin,
                original_source=original_source,
                synonyms_json=synonyms_json,
                staff_json=staff_json,
                next_airing_episode_json=next_airing_json,
            )
            anime.genres = []
            anime.tags = []
            anime.characters = []
            anime.streaming_links = []
            anime.studios = []
            anime.episodes_list = []
            db.add(anime)
            await db.flush()
        else:
            # Update dynamic and missing structural fields
            if anilist_id and not anime.anilist_id:
                anime.anilist_id = anilist_id
            anime.mal_id = anime.mal_id or data.get("idMal")
            anime.title_romaji = _pick_valid_title(
                title_romaji,
                anime.title_romaji,
                title_english,
                title_native,
                fallback="TBA Release",
            )
            anime.title_english = title_english or _clean_title_candidate(anime.title_english)
            anime.title_native = title_native or _clean_title_candidate(anime.title_native)
            anime.description = data.get("description") or anime.description
            if not is_already_cached(anime.cover_image_large):
                anime.cover_image_large = cover_large or anime.cover_image_large
            if not is_already_cached(anime.cover_image_medium):
                anime.cover_image_medium = cover_medium or anime.cover_image_medium
            if not is_already_cached(anime.banner_image):
                anime.banner_image = data.get("bannerImage") or anime.banner_image
            anime.status = data.get("status") or anime.status
            anime.format = data.get("format") or anime.format
            anime.episodes = data.get("episodes") or anime.episodes
            anime.duration = data.get("duration") or anime.duration
            anime.season = data.get("season") or anime.season
            anime.season_year = data.get("seasonYear") or anime.season_year
            if al_start_date:
                anime.start_date = al_start_date
            if al_end_date:
                anime.end_date = al_end_date
            anime.avg_score = (data.get("averageScore") / 10.0) if data.get("averageScore") else anime.avg_score
            anime.popularity = data.get("popularity") or anime.popularity
            anime.trending = data.get("trending") or anime.trending
            if trailer_url:
                anime.trailer_url = trailer_url
                anime.trailer_site = trailer_site
                anime.trailer_thumbnail = trailer_thumbnail
            if al_age_rating:
                anime.age_rating = al_age_rating
                anime.age_rating_guide = al_age_guide
            if country_of_origin:
                anime.country_of_origin = country_of_origin
            if original_source:
                anime.original_source = original_source
            if synonyms_json:
                anime.synonyms_json = synonyms_json
            if staff_json:
                anime.staff_json = staff_json
            if next_airing_json:
                anime.next_airing_episode_json = next_airing_json
            anime.fetched_at = datetime.utcnow()

        await AnimeService._apply_genres(anime, data.get("genres", []) or [], db=db)
        await AnimeService._apply_tags(anime, data.get("tags", []) or [], db=db)
        try:
            async with db.begin_nested():
                await db.flush()
        except IntegrityError:
            pass

        # Update Streaming Links
        raw_links = data.get("externalLinks", [])
        if raw_links:
            from app.services.audio_streaming_service import infer_streaming_region_metadata

            existing_by_site = {s.site: s for s in anime.streaming_links}
            for link in raw_links:
                site = link.get("site")
                url = link.get("url")
                link_type = link.get("type", "STREAMING")
                if not site or not url:
                    continue
                region_meta = infer_streaming_region_metadata(site, url)
                if site in existing_by_site:
                    existing_by_site[site].type = link_type or existing_by_site[site].type
                    existing_by_site[site].url = url
                    if not existing_by_site[site].region_codes and region_meta["region_codes"]:
                        existing_by_site[site].region_codes = region_meta["region_codes"]
                    if region_meta["is_free_with_ads"]:
                        existing_by_site[site].is_free_with_ads = True
                else:
                    new_link = StreamingLink(
                        anime_id=anime.id,
                        site=site,
                        url=url,
                        icon_url=link.get("icon"),
                        color=link.get("color"),
                        type=link_type,
                        region_codes=region_meta["region_codes"],
                        is_free_with_ads=bool(region_meta["is_free_with_ads"]),
                    )
                    existing_by_site[site] = new_link
                    anime.streaming_links.append(new_link)

        # Update Characters and Voice Actors (safely check existing characters in DB)
        char_data = data.get("characters", {}).get("edges", [])
        if char_data:
            stmt_chars = select(Character).where(Character.anime_id == anime.id)
            res_chars = await db.execute(stmt_chars)
            existing_chars = list(res_chars.scalars().all())
            existing_chars_by_cid: Dict[int, Character] = {
                c.anilist_char_id: c for c in existing_chars if c.anilist_char_id
            }

            char_ids = [c.id for c in existing_chars if c.id]
            vas_by_char_id: Dict[int, Dict[Tuple[str, str], VoiceActor]] = {}
            if char_ids:
                stmt_vas = select(VoiceActor).where(VoiceActor.character_id.in_(char_ids))
                res_vas = await db.execute(stmt_vas)
                for va in res_vas.scalars().all():
                    vas_by_char_id.setdefault(va.character_id, {})[
                        (va.name_full.lower().strip(), (va.language or "").lower().strip())
                    ] = va

            for edge in char_data:
                node = edge.get("node", {})
                cid = node.get("id")
                role = edge.get("role", "SUPPORTING")
                c_name = node.get("name", {})
                char_full_name = c_name.get("full", "Unknown")
                fresh_char_image = node.get("image", {}).get("large")

                char = existing_chars_by_cid.get(cid) if cid else None
                if not char:
                    char = Character(
                        anilist_char_id=cid,
                        anime_id=anime.id,
                        name_full=char_full_name,
                        name_native=c_name.get("native"),
                        image_url=fresh_char_image,
                        role=role,
                        favorites=node.get("favourites", 0),
                    )
                    try:
                        async with db.begin_nested():
                            db.add(char)
                            await db.flush()
                        if cid:
                            existing_chars_by_cid[cid] = char
                        vas_by_char_id[char.id] = {}
                    except IntegrityError:
                        continue
                elif fresh_char_image and fresh_char_image != char.image_url and not is_already_cached(char.image_url):
                    char.image_url = fresh_char_image

                existing_vas = vas_by_char_id.setdefault(char.id, {})

                for va in edge.get("voiceActors", []):
                    va_name = va.get("name", {})
                    va_full = va_name.get("full", "Unknown")
                    va_lang = va.get("languageV2", "Japanese")
                    fresh_va_image = va.get("image", {}).get("large")
                    key = (va_full.lower().strip(), va_lang.lower().strip())
                    existing_va = existing_vas.get(key)
                    if existing_va is None:
                        voice_actor = VoiceActor(
                            character_id=char.id,
                            name_full=va_full,
                            image_url=fresh_va_image,
                            language=va_lang,
                        )
                        db.add(voice_actor)
                        existing_vas[key] = voice_actor
                    elif fresh_va_image and fresh_va_image != existing_va.image_url and not is_already_cached(existing_va.image_url):
                        existing_va.image_url = fresh_va_image

        # Enrich with verified official regional dubs & sync AudioTrack records from metadata
        try:
            await HindiDubService.enrich_anime(db, anime)
        except Exception as e:
            logger.warning(f"Failed HindiDubService enrichment during upsert: {e}")
        try:
            from app.services.audio_streaming_service import AudioStreamingService
            await AudioStreamingService.sync_audio_tracks_from_metadata(db, anime)
        except Exception as e:
            logger.warning(f"Failed AudioStreamingService track sync during upsert: {e}")

        # Update Studios (deduplicated by studio.id)
        studio_data = data.get("studios", {}).get("edges", [])
        if studio_data:
            stmt_studios = select(AnimeStudio.studio_id).where(AnimeStudio.anime_id == anime.id)
            res_studios = await db.execute(stmt_studios)
            seen_studio_ids = set(res_studios.scalars().all())
            for s_edge in studio_data:
                s_node = s_edge.get("node", {})
                s_name = s_node.get("name")
                if s_name:
                    stmt_st = select(Studio).where(Studio.name == s_name)
                    st_res = await db.execute(stmt_st)
                    studio = st_res.scalar_one_or_none()
                    if not studio:
                        studio = Studio(
                            name=s_name,
                            is_animation_studio=s_node.get("isAnimationStudio", True),
                        )
                        db.add(studio)
                        await db.flush()

                    if studio.id not in seen_studio_ids:
                        seen_studio_ids.add(studio.id)
                        anime.studios.append(
                            AnimeStudio(
                                anime_id=anime.id,
                                studio_id=studio.id,
                                is_main=s_edge.get("isMain", False),
                            )
                        )
                    elif s_edge.get("isMain", False):
                        # Upgrade to is_main if this edge marks it as main animation studio
                        for a_studio in anime.studios:
                            if a_studio.studio_id == studio.id:
                                a_studio.is_main = True

        # Ingest Franchise Relations (relations_json)
        raw_relations = data.get("relations", {}).get("edges", [])
        if raw_relations and not anime.is_custom:
            relations_list = []
            seen_rel_keys = set()
            for edge in raw_relations:
                node = edge.get("node") or {}
                if not node or node.get("type") not in (None, "ANIME"):
                    continue
                t_obj = node.get("title") or {}
                rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                al_id = node.get("id")
                c_obj = node.get("coverImage") or {}
                avg_sc = node.get("averageScore")
                score_10 = round(avg_sc / 10.0, 1) if avg_sc else None
                key = (rel_type.upper(), al_id or rel_title.lower())
                if key in seen_rel_keys:
                    continue
                seen_rel_keys.add(key)

                upper_rel = rel_type.upper()
                if "PREQUEL" in upper_rel:
                    weight = -2
                elif "PARENT" in upper_rel:
                    weight = -1
                elif "SEQUEL" in upper_rel:
                    weight = 2
                elif "SIDE" in upper_rel or "SPIN" in upper_rel:
                    weight = 1
                elif "SUMMARY" in upper_rel or "COMPILATION" in upper_rel:
                    weight = 3
                else:
                    weight = 4
                is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])

                relations_list.append({
                    "relation": rel_type,
                    "title": rel_title,
                    "anilist_id": al_id,
                    "mal_id": node.get("idMal"),
                    "type": node.get("format"),
                    "status": node.get("status"),
                    "season_year": node.get("seasonYear"),
                    "episodes": node.get("episodes"),
                    "avg_score": score_10,
                    "cover_image": c_obj.get("large") or c_obj.get("medium"),
                    "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                    "story_order_weight": weight,
                    "is_canon": is_canon,
                })
            if relations_list:
                anime.relations_json = json.dumps(relations_list)

        await db.flush()
        if commit:
            await db.commit()
            trigger_auto_cache(anime.id)
            stmt_reload = (
                select(Anime)
                .where(Anime.id == anime.id)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.tags),
                    selectinload(Anime.characters).selectinload(Character.voice_actors),
                    selectinload(Anime.streaming_links),
                    selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                    selectinload(Anime.episodes_list),
                )
            )
            reload_res = await db.execute(stmt_reload)
            return reload_res.scalar_one()
        trigger_auto_cache(anime.id)
        return anime

    @staticmethod
    async def get_or_sync_by_anilist_id(db: AsyncSession, anilist_id: int) -> Optional[Anime]:
        """Fetch anime from local DB; if missing or stale, fetch from AniList."""
        stmt = (
            select(Anime)
            .where(Anime.anilist_id == anilist_id)
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.characters).selectinload(Character.voice_actors),
                selectinload(Anime.streaming_links),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                selectinload(Anime.episodes_list),
            )
        )
        res = await db.execute(stmt)
        anime = res.scalar_one_or_none()

        if not anime or AnimeService._is_cache_stale(anime):
            api_data = await anilist_client.get_anime_by_id(anilist_id)
            if api_data:
                anime = await AnimeService.upsert_from_anilist(db, api_data)

        return anime

    @staticmethod
    async def get_anime_by_anilist_id(
        db: AsyncSession, anilist_id: int, include_deleted: bool = False
    ) -> Optional[Anime]:
        """Fetch anime detail from DB strictly by AniList external ID; dynamically sync if missing."""
        t0 = time.perf_counter()
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )

        stmt = select(Anime).where(Anime.anilist_id == anilist_id).options(*base_options)
        if not include_deleted:
            stmt = stmt.where(Anime.is_deleted.is_(False))
        res = await db.execute(stmt)
        anime = res.scalars().first()

        # If not found in local DB and anilist_id > 0, attempt on-demand multi-source fetch
        if not anime and anilist_id > 0:
            try:
                from app.services.sync.metadata_aggregator import metadata_aggregator
                anime = await metadata_aggregator.fetch_anime_with_fallback(
                    db, anilist_id=anilist_id, commit=True
                )
            except Exception as e:
                logger.warning(f"Failed on-demand multi-source fetch for anilist_id {anilist_id}: {e}")

        if anime and AnimeService._anime_needs_enrichment(anime):
            refreshed = await AnimeService.force_refresh_anime(
                db, anime.id, respect_cooldown=True
            )
            if refreshed:
                anime = refreshed

        if anime:
            try:
                await HindiDubService.enrich_anime(db, anime)
            except Exception as e:
                logger.warning(f"Failed HindiDubService enrichment in get_anime_by_anilist_id: {e}")

        latency_ms = (time.perf_counter() - t0) * 1000
        if anime:
            SourceLogger.log_local_query(
                action="db_anime_detail",
                item_identifier=f"anime:{anime.id}",
                latency_ms=round(latency_ms, 2),
                request_meta={
                    "title": anime.title_english or anime.title_romaji,
                    "anilist_id": anime.anilist_id,
                    "episodes": anime.episodes,
                    "source": "local_sqlite",
                },
            )
        else:
            SourceLogger.log_local_query(
                action="db_anime_detail",
                item_identifier=f"anilist:{anilist_id}",
                latency_ms=round(latency_ms, 2),
                request_meta={
                    "anilist_id": anilist_id,
                    "source": "local_sqlite",
                    "status": "not_found",
                },
            )
        return anime

    @staticmethod
    async def get_anime_by_id(
        db: AsyncSession, anime_id: int, include_deleted: bool = False
    ) -> Optional[Anime]:
        """Fetch anime detail from DB by primary key ID or AniList ID; dynamically sync if missing."""
        t0 = time.perf_counter()
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )

        # 1. Lookup by primary key ID first (strictly isolating soft-deleted records from public endpoints)
        stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
        if not include_deleted:
            stmt = stmt.where(Anime.is_deleted.is_(False))
        res = await db.execute(stmt)
        anime = res.scalars().first()

        # 2. Fallback to AniList ID
        if not anime:
            stmt_anilist = select(Anime).where(Anime.anilist_id == anime_id).options(*base_options)
            if not include_deleted:
                stmt_anilist = stmt_anilist.where(Anime.is_deleted.is_(False))
            res_anilist = await db.execute(stmt_anilist)
            anime = res_anilist.scalars().first()

        # If not found in local DB and anime_id > 0, attempt on-demand multi-source fetch
        if not anime and anime_id > 0:
            is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
            if is_test_env or not upstream_request_manager.is_source_congested("anilist"):
                try:
                    from app.services.sync.metadata_aggregator import metadata_aggregator
                    fetch_coro = metadata_aggregator.fetch_anime_with_fallback(
                        db, anilist_id=anime_id, commit=True
                    )
                    anime = (
                        await fetch_coro
                        if is_test_env
                        else await asyncio.wait_for(fetch_coro, timeout=8.0)
                    )
                except Exception as e:
                    logger.warning(f"Failed on-demand multi-source fetch for anime_id {anime_id}: {e}")

        if anime:
            has_basic_fields = (
                bool(anime.title_romaji)
                and bool(anime.cover_image_large)
                and "lawMgsuXDxIC" not in anime.cover_image_large
            )
            if AnimeService._anime_needs_enrichment(anime):
                if has_basic_fields and getattr(settings, "APP_ENV", "").lower() != "test":
                    # DB-first: serve cached local data immediately and refresh stale entries asynchronously
                    if AnimeService.schedule_bg_refresh_anime(anime.id):
                        setattr(anime, "_bg_sync_scheduled", True)
                else:
                    refreshed = await AnimeService.force_refresh_anime(
                        db, anime.id, respect_cooldown=True
                    )
                    if refreshed:
                        anime = refreshed

        if anime:
            try:
                await HindiDubService.enrich_anime(db, anime)
                setattr(anime, "_hindi_checked", True)
            except Exception as e:
                logger.warning(f"Failed HindiDubService enrichment in get_anime_by_id: {e}")

        latency_ms = (time.perf_counter() - t0) * 1000
        if anime:
            SourceLogger.log_local_query(
                action="db_anime_detail",
                item_identifier=f"anime:{anime.id}",
                latency_ms=round(latency_ms, 2),
                request_meta={
                    "title": anime.title_english or anime.title_romaji,
                    "anilist_id": anime.anilist_id,
                    "episodes": anime.episodes,
                    "source": "local_sqlite",
                },
            )
        else:
            SourceLogger.log_local_query(
                action="db_anime_detail",
                item_identifier=f"anime:{anime_id}",
                latency_ms=round(latency_ms, 2),
                status="NOT_FOUND",
                http_status=404,
                request_meta={"requested_id": anime_id, "found": False},
            )

        return anime

    @staticmethod
    async def resolve_anime_ref(
        db: AsyncSession,
        anime_id: int,
        include_deleted: bool = False,
    ) -> Optional[Anime]:
        """Fast scalar lookup by primary ID or AniList ID without eager-loading 7 tables or calling external APIs."""
        stmt = select(Anime).where(Anime.id == anime_id)
        if not include_deleted:
            stmt = stmt.where(Anime.is_deleted.is_(False))
        anime = (await db.execute(stmt)).scalars().first()
        if anime:
            return anime

        stmt_al = select(Anime).where(Anime.anilist_id == anime_id)
        if not include_deleted:
            stmt_al = stmt_al.where(Anime.is_deleted.is_(False))
        return (await db.execute(stmt_al)).scalars().first()

    @staticmethod
    def schedule_bg_refresh_anime(anime_id: int) -> bool:
        """Queue a deduplicated background refresh for an existing anime."""
        if upstream_request_manager.is_source_congested("anilist"):
            return False

        async def _run() -> None:
            async with async_session_factory() as bg_db:
                await AnimeService.force_refresh_anime(bg_db, anime_id, respect_cooldown=True)

        return _schedule_bg_sync_task(f"bg_refresh:{anime_id}", _run, cooldown_s=300.0)

    @staticmethod
    def schedule_bg_episodes_sync(anime_id: int, per_page: int = 50) -> bool:
        """Queue a deduplicated background episode enrichment for an existing anime."""
        if upstream_request_manager.is_source_congested("kitsu"):
            return False

        async def _run() -> None:
            async with async_session_factory() as bg_db:
                await AnimeService.get_episodes(
                    db=bg_db,
                    anime_id=anime_id,
                    page=1,
                    per_page=per_page,
                    force_refresh=True,
                )

        return _schedule_bg_sync_task(f"bg_episodes:{anime_id}", _run, cooldown_s=300.0)

    @staticmethod
    def schedule_bg_catalog_enrichment(
        *,
        fetch_page: int,
        per_page: int,
        genre: Optional[str] = None,
        tags: Optional[Union[str, List[str]]] = None,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        sort: Optional[List[str]] = None,
    ) -> bool:
        """Queue a deduplicated background catalog enrichment without blocking read endpoints."""
        if upstream_request_manager.is_source_congested("anilist"):
            return False
        key = f"bg_cat:{fetch_page}:{per_page}:{genre}:{tags}:{format}:{status}:{season}:{season_year}:{sort}"

        async def _run() -> None:
            async with async_session_factory() as bg_db:
                upserted, _ = await _enrich_catalog_from_online(
                    bg_db,
                    fetch_page=fetch_page,
                    per_page=per_page,
                    genre=genre,
                    tags=tags,
                    format=format,
                    status=status,
                    season=season,
                    season_year=season_year,
                    sort=sort or ["POPULARITY_DESC"],
                    online_timeout=5.0,
                )
                if upserted > 0:
                    await bg_db.commit()

        return _schedule_bg_sync_task(key, _run, cooldown_s=120.0)

    @staticmethod
    def _anime_needs_enrichment(anime: Anime) -> bool:
        """Return True when a non-custom anime is 1 week old or completely lacks vital initial data.
        
        Strict 7-day rule: If the anime was fetched within the past 7 days, serve directly
        from the local DB without contacting upstream sources. Only re-sync if >= 7 days old
        or completely lacking initial vital data (title or cover image).
        """
        if anime.is_custom:
            return False
        has_dead_cover = bool(
            anime.cover_image_large and "lawMgsuXDxIC" in anime.cover_image_large
        )
        if has_dead_cover or not anime.cover_image_large or not anime.title_romaji:
            return True

        # Strictly respect the 7-day weekly TTL: if fetched within 7 days, serve from DB
        return AnimeService._is_cache_stale(anime)

    @staticmethod
    async def _resolve_missing_anilist_id(
        db: AsyncSession, anime: Anime
    ) -> Optional[int]:
        """Find and bind an AniList ID for Jikan/Kitsu-seeded records missing one."""
        if anime.is_custom or anime.anilist_id is not None:
            return anime.anilist_id

        query = anime.title_english or anime.title_romaji
        if not query or len(query.strip()) < 2:
            return None

        try:
            candidates = await anilist_client.search(query.strip(), page=1, per_page=5)
        except Exception as e:
            logger.debug(f"AniList ID resolution search failed for anime {anime.id}: {e}")
            return None

        if not candidates:
            return None

        norm_targets = {
            t.strip().lower()
            for t in (anime.title_romaji, anime.title_english)
            if isinstance(t, str) and t.strip()
        }
        matched_id: Optional[int] = None
        if anime.mal_id:
            for cand in candidates:
                if cand.get("idMal") == anime.mal_id and cand.get("id"):
                    matched_id = int(cand["id"])
                    break
        if matched_id is None:
            for cand in candidates:
                title_obj = cand.get("title") or {}
                cand_titles = {
                    t.strip().lower()
                    for t in (title_obj.get("romaji"), title_obj.get("english"))
                    if isinstance(t, str) and t.strip()
                }
                if cand.get("id") and (norm_targets & cand_titles):
                    matched_id = int(cand["id"])
                    break

        if matched_id is None:
            return None

        # Guard against unique constraint conflict if another record already owns this anilist_id
        existing_res = await db.execute(
            select(Anime.id).where(Anime.anilist_id == matched_id, Anime.id != anime.id)
        )
        if existing_res.scalar_one_or_none() is not None:
            return None

        anime.anilist_id = matched_id
        await db.flush()
        return matched_id

    @staticmethod
    async def force_refresh_anime(
        db: AsyncSession,
        anime_id: int,
        respect_cooldown: bool = True,
    ) -> Optional[Anime]:
        """Force live synchronization from AniList, IMDb, and Kitsu with per-anime cooldown."""
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )

        refresh_lock = await _get_anime_refresh_lock(anime_id)
        async with refresh_lock:
            stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
            res = await db.execute(stmt)
            anime = res.scalars().first()
            if not anime:
                stmt_al = select(Anime).where(Anime.anilist_id == anime_id).options(*base_options)
                res_al = await db.execute(stmt_al)
                anime = res_al.scalars().first()

            if anime and respect_cooldown:
                cd_key = f"anime_refresh_cd:{anime.id}"
                if await cache_service.get_raw(cd_key):
                    return anime

            if anime and anime.is_custom:
                target_anilist_id = None
            elif anime and anime.anilist_id is None:
                target_anilist_id = await AnimeService._resolve_missing_anilist_id(db, anime)
            else:
                target_anilist_id = anime.anilist_id if anime else anime_id

            api_data = None
            if target_anilist_id and not http_pool.breaker("anilist").is_open:
                try:
                    api_data = await anilist_client.get_anime_by_id(target_anilist_id)
                except Exception as exc:
                    logger.warning(f"AniList refresh failed for {target_anilist_id}: {exc}")

            if api_data:
                # Clear old characters only when fresh character data is present
                if anime and (api_data.get("characters", {}).get("edges")):
                    await db.execute(delete(Character).where(Character.anime_id == anime.id))
                    await db.flush()
                anime = await AnimeService.upsert_from_anilist(db, api_data, commit=False)
            elif anime and not anime.is_custom:
                # Fallback refresh from Kitsu or Jikan if AniList is throttled or failed
                try:
                    from app.services.sync.metadata_aggregator import metadata_aggregator
                    refreshed = await metadata_aggregator.fetch_anime_with_fallback(
                        db,
                        anilist_id=anime.anilist_id,
                        mal_id=anime.mal_id,
                        title=anime.title_romaji or anime.title_english,
                        season_year=anime.season_year,
                        format=anime.format,
                        commit=False,
                    )
                    if refreshed:
                        anime = refreshed
                except Exception as fb_exc:
                    logger.debug(f"Fallback refresh failed for {anime.id}: {fb_exc}")

            if anime:
                # Enrich with IMDb rating, votes, and ID
                try:
                    search_title = anime.title_english or anime.title_romaji
                    imdb_res = await imdb_client.get_imdb_details(search_title, anime.season_year)
                    if isinstance(imdb_res, dict):
                        if imdb_res.get("imdb_id"):
                            anime.imdb_id = imdb_res["imdb_id"]
                        if imdb_res.get("imdb_rating") is not None:
                            anime.imdb_rating = imdb_res["imdb_rating"]
                        if imdb_res.get("imdb_votes"):
                            anime.imdb_votes = imdb_res["imdb_votes"]
                except Exception as e:
                    logger.warning(f"Failed to fetch IMDb details during refresh for {anime.id}: {e}")

                # Heal missing banner/cover images from Kitsu when AniList lacks them
                if not anime.is_custom and (
                    not anime.banner_image
                    or not anime.cover_image_large
                    or "lawMgsuXDxIC" in anime.cover_image_large
                ):
                    try:
                        search_title = anime.title_english or anime.title_romaji
                        k_info = await asyncio.wait_for(
                            kitsu_client.get_anime_info(search_title), timeout=2.5
                        )
                        if k_info:
                            if not anime.banner_image and k_info.get("cover_image"):
                                anime.banner_image = k_info["cover_image"]
                            if (
                                not anime.cover_image_large
                                or "lawMgsuXDxIC" in anime.cover_image_large
                            ) and k_info.get("poster_image"):
                                anime.cover_image_large = k_info["poster_image"]
                    except Exception as e:
                        logger.debug(f"Kitsu visual repair skipped for {anime.id}: {e}")

                anime.fetched_at = datetime.utcnow()
                await db.commit()

                await cache_service.set_raw(f"anime_refresh_cd:{anime.id}", "1", ttl_seconds=3600)
                await cache_service.delete(f"anime_ext:{anime.id}")
                await SyncVersionService.bump_domains(db, ["catalog"])

                # Reload with all relationships from DB so identity-map cache stays fresh
                stmt_reload = (
                    select(Anime)
                    .where(Anime.id == anime.id)
                    .options(*base_options)
                    .execution_options(populate_existing=True)
                )
                reload_res = await db.execute(stmt_reload)
                return reload_res.scalar_one()

            return anime

    @staticmethod
    def _compute_available_episodes(
        anime: Anime,
        next_airing_override: Optional[Dict[str, Any]] = None,
    ) -> Optional[int]:
        """Determine how many episodes are currently available/aired for an anime."""
        status_upper = (anime.status or "").strip().upper()
        if status_upper == "NOT_YET_RELEASED":
            return 0
        if status_upper == "FINISHED":
            return anime.episodes

        total_eps = anime.episodes if (anime.episodes is not None and anime.episodes > 0) else None
        now_ts = int(time.time())

        next_data: Optional[Dict[str, Any]] = next_airing_override
        if next_data is None and getattr(anime, "next_airing_episode_json", None):
            try:
                parsed = json.loads(anime.next_airing_episode_json)
                if isinstance(parsed, dict):
                    next_data = parsed
            except Exception:
                next_data = None

        aired_from_next: Optional[int] = None
        if isinstance(next_data, dict):
            raw_ep = next_data.get("episode")
            raw_air_at = next_data.get("airingAt") or next_data.get("airing_at")
            if raw_ep is not None:
                try:
                    ep_num = int(raw_ep)
                    if ep_num >= 1:
                        if raw_air_at is not None and int(raw_air_at) <= now_ts:
                            aired_from_next = ep_num
                        else:
                            aired_from_next = max(0, ep_num - 1)
                except (TypeError, ValueError):
                    pass

        aired_from_list: Optional[int] = None
        try:
            unloaded = sa_inspect(anime).unloaded
        except Exception:
            unloaded = {"episodes_list"}
        if "episodes_list" not in unloaded and getattr(anime, "episodes_list", None):
            today = date.today()
            aired_nums = [
                ep.number
                for ep in anime.episodes_list
                if ep.air_date is None or ep.air_date <= today
            ]
            aired_from_list = max(aired_nums) if aired_nums else 0

        candidates = [c for c in (aired_from_next, aired_from_list) if c is not None]
        if candidates:
            available = max(candidates)
            return min(available, total_eps) if total_eps is not None else available

        return anime.episodes

    @staticmethod
    def _to_list_item(anime: Anime) -> AnimeListItem:
        """Convert an Anime model to an AnimeListItem schema."""
        from app.services.audio_streaming_service import AudioStreamingService

        clean_english = _clean_title_candidate(anime.title_english)
        clean_native = _clean_title_candidate(anime.title_native)
        clean_romaji = _pick_valid_title(
            anime.title_romaji,
            clean_english,
            clean_native,
            fallback="TBA Release",
        )
        return AnimeListItem(
            id=anime.id,
            anilist_id=anime.anilist_id,
            mal_id=anime.mal_id,
            title_romaji=clean_romaji,
            title_english=clean_english,
            title_native=clean_native,
            cover_image_large=anime.cover_image_large,
            cover_image_medium=anime.cover_image_medium,
            banner_image=anime.banner_image,
            status=anime.status,
            format=anime.format,
            episodes=anime.episodes,
            available_episodes=AnimeService._compute_available_episodes(anime),
            duration=anime.duration,
            season=anime.season,
            season_year=anime.season_year,
            avg_score=anime.avg_score,
            popularity=anime.popularity,
            short_description=_clean_short_description(anime.description),
            genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
            available_languages=AudioStreamingService.resolve_available_languages(anime),
            watch_platforms=AudioStreamingService.resolve_watch_platforms(anime),
        )

    @staticmethod
    async def list_anime(
        db: AsyncSession,
        page: int = 1,
        per_page: int = 20,
        status: Optional[str] = None,
        format: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        genre: Optional[str] = None,
        tags: Optional[Union[str, List[str]]] = None,
        sort: str = "popularity",
        filter_18_plus: bool = True,
        local_only: bool = False,
        unlimited: bool = False,
        online_timeout: Optional[float] = None,
        skip_count: bool = False,
    ) -> AnimePagination:
        """List and filter anime stored in local database with multi-genre & tag union matching."""
        t0 = time.perf_counter()
        query = (
            select(Anime)
            .where(Anime.is_deleted.is_(False))
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.audio_tracks),
                selectinload(Anime.streaming_links),
            )
        )

        if filter_18_plus:
            adult_genre_subq = select(AnimeGenre.anime_id).where(
                func.lower(AnimeGenre.genre).in_(["hentai", "erotica"])
            )
            adult_tag_subq = select(AnimeTag.anime_id).where(
                func.lower(AnimeTag.name).in_(["hentai", "erotica", "nudity", "nsfw"])
            )
            query = query.where(
                Anime.id.not_in(adult_genre_subq),
                Anime.id.not_in(adult_tag_subq),
            )

        if status:
            query = query.where(Anime.status == status.upper())
        if format:
            query = query.where(Anime.format == format.upper())
        if season:
            query = query.where(Anime.season == season.upper())
        if season_year:
            query = query.where(Anime.season_year == season_year)

        filter_clauses = []
        if genre:
            g_clean = genre.strip().lower()
            candidates = {g_clean}
            if g_clean.endswith("s") and len(g_clean) > 3:
                candidates.add(g_clean[:-1])
            elif not g_clean.endswith("s"):
                candidates.add(f"{g_clean}s")

            filter_clauses.extend([
                func.lower(AnimeGenre.genre).in_(candidates),
                func.lower(AnimeTag.name).in_(candidates),
                func.lower(AnimeTag.name).like(f"%{g_clean}%"),
                func.lower(AnimeGenre.genre).like(f"%{g_clean}%"),
            ])

        if tags:
            if isinstance(tags, str):
                tag_list = [t.strip() for t in tags.split(",") if t.strip()]
            else:
                tag_list = [t.strip() for t in tags if t and t.strip()]
            for t_item in tag_list:
                t_clean = t_item.lower()
                filter_clauses.extend([
                    func.lower(AnimeTag.name).like(f"%{t_clean}%"),
                    func.lower(AnimeGenre.genre).like(f"%{t_clean}%"),
                ])

        if filter_clauses:
            query = (
                query.outerjoin(Anime.genres)
                .outerjoin(Anime.tags)
                .where(or_(*filter_clauses))
                .distinct()
            )

        # Sorting
        if sort == "score":
            query = query.order_by(desc(Anime.avg_score))
        elif sort == "trending":
            query = query.order_by(desc(Anime.trending))
        else:
            query = query.order_by(desc(Anime.popularity))

        # Total count (skipped when caller like discover-bundle only needs items slice)
        count_stmt = select(func.count()).select_from(query.subquery())
        if skip_count:
            total = 0
        else:
            total_res = await db.execute(count_stmt)
            total = total_res.scalar_one()

        is_unlimited = bool(unlimited or per_page <= 0)
        strict_local_only = bool(local_only)
        anilist_has_next = False
        anilist_sort = ["POPULARITY_DESC"]
        if sort == "score":
            anilist_sort = ["SCORE_DESC"]
        elif sort == "trending":
            anilist_sort = ["TRENDING_DESC"]

        if is_unlimited:
            res = await db.execute(query)
            animes = res.scalars().all()

            if not strict_local_only and len(animes) < 50:
                try:
                    _, anilist_has_next = await _enrich_catalog_from_online(
                        db,
                        fetch_page=1,
                        per_page=50,
                        genre=genre,
                        tags=tags,
                        format=format,
                        status=status,
                        season=season,
                        season_year=season_year,
                        sort=anilist_sort,
                        online_timeout=online_timeout,
                    )
                    total_res = await db.execute(count_stmt)
                    total = total_res.scalar_one()
                    res = await db.execute(query)
                    animes = res.scalars().all()
                except Exception as e:
                    logger.warning(f"Unlimited catalog online enrichment failed: {e}")

            total_pages = 1
            has_next = anilist_has_next
            effective_per_page = max(len(animes), 1)
        else:
            # Enforce strictly bounded pagination (prevent unbounded catalog memory dumps)
            safe_per_page = max(1, min(per_page, 100))
            offset = (page - 1) * safe_per_page
            page_query = query.offset(offset).limit(safe_per_page)
            res = await db.execute(page_query)
            animes = res.scalars().all()
            if skip_count:
                total = offset + len(animes)

            if not strict_local_only and (total == 0 or offset >= total or len(animes) < safe_per_page):
                is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
                if not is_test_env and len(animes) > 0:
                    # DB-first: return available local rows immediately and enrich gaps asynchronously
                    AnimeService.schedule_bg_catalog_enrichment(
                        fetch_page=page,
                        per_page=safe_per_page,
                        genre=genre,
                        tags=tags,
                        format=format,
                        status=status,
                        season=season,
                        season_year=season_year,
                        sort=anilist_sort,
                    )
                else:
                    # Enrich from online sources if local DB is empty (or in test mode)
                    try:
                        fetch_page = page
                        max_attempts = 3 if is_test_env else 1
                        for _ in range(max_attempts):
                            upserted, anilist_has_next = await _enrich_catalog_from_online(
                                db,
                                fetch_page=fetch_page,
                                per_page=safe_per_page,
                                genre=genre,
                                tags=tags,
                                format=format,
                                status=status,
                                season=season,
                                season_year=season_year,
                                sort=anilist_sort,
                                online_timeout=online_timeout,
                            )
                            if upserted == 0 and not anilist_has_next:
                                break

                            total_res = await db.execute(count_stmt)
                            total = total_res.scalar_one()
                            res = await db.execute(page_query)
                            animes = res.scalars().all()

                            if len(animes) >= safe_per_page or not anilist_has_next:
                                break
                            fetch_page += 1
                    except Exception as e:
                        logger.warning(f"Catalog enrichment failed: {e}")

            total_pages = (total + safe_per_page - 1) // safe_per_page if total > 0 else 1
            has_next = (page < total_pages) or anilist_has_next
            effective_per_page = safe_per_page

        latency_ms = (time.perf_counter() - t0) * 1000
        SourceLogger.log_local_query(
            action="db_catalog_query",
            item_identifier=f"catalog:p{page}_sort_{sort}",
            latency_ms=round(latency_ms, 2),
            request_meta={
                "page": page,
                "per_page": effective_per_page,
                "total": total,
                "returned_count": len(animes),
                "genre": genre,
                "format": format,
                "season": season,
                "season_year": season_year,
            },
        )

        return AnimePagination(
            items=[AnimeService._to_list_item(a) for a in animes],
            total=total,
            page=page,
            per_page=effective_per_page,
            total_pages=total_pages,
            has_next=has_next,
        )

    @staticmethod
    async def get_trending(
        db: AsyncSession,
        page: int = 1,
        per_page: int = 20,
        filter_18_plus: bool = True,
        local_only: bool = False,
        unlimited: bool = False,
        online_timeout: Optional[float] = None,
    ) -> List[AnimeListItem]:
        """Fetch trending anime. Filters for active/modern anime and deduplicates franchises."""
        t0 = time.perf_counter()
        is_unlimited = bool(unlimited or per_page <= 0)
        strict_local_only = bool(local_only)
        safe_per_page = max(1, min(per_page if per_page > 0 else 20, 100))
        target_fetch = 50 if is_unlimited else safe_per_page

        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(
                Anime.is_deleted.is_(False),
                Anime.trending.is_not(None),
                or_(
                    Anime.status.in_(["RELEASING", "NOT_YET_RELEASED"]),
                    Anime.season_year >= 2024,
                ),
            )
        )
        if filter_18_plus:
            adult_genre_subq = select(AnimeGenre.anime_id).where(
                func.lower(AnimeGenre.genre).in_(["hentai", "erotica"])
            )
            stmt = stmt.where(Anime.id.not_in(adult_genre_subq))

        stmt = stmt.order_by(desc(Anime.trending))
        if not is_unlimited:
            stmt = stmt.limit(max(100, safe_per_page * 4))
        res = await db.execute(stmt)
        animes = res.scalars().all()

        if not strict_local_only and len(animes) < target_fetch:
            is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
            if not is_test_env and len(animes) > 0:
                async def _bg_trending() -> None:
                    if upstream_request_manager.is_source_congested("anilist"):
                        return
                    async with async_session_factory() as bg_db:
                        media = await anilist_client.get_trending(page=page, per_page=target_fetch)
                        for m in media:
                            try:
                                await AnimeService.upsert_from_anilist(bg_db, m)
                            except Exception:
                                await bg_db.rollback()
                        await bg_db.commit()

                _schedule_bg_sync_task(f"bg_trending:{page}:{target_fetch}", _bg_trending, cooldown_s=120.0)
            else:
                try:
                    trending_coro = anilist_client.get_trending(page=page, per_page=target_fetch)
                    trending_media = (
                        await asyncio.wait_for(trending_coro, timeout=online_timeout)
                        if (online_timeout is not None and online_timeout > 0)
                        else await trending_coro
                    )
                    for m in trending_media:
                        try:
                            await AnimeService.upsert_from_anilist(db, m)
                        except Exception as e:
                            await db.rollback()
                            logger.warning(f"Failed to upsert trending anime: {e}")

                    res = await db.execute(stmt)
                    animes = res.scalars().all()
                except Exception as e:
                    logger.warning(f"Trending anime enrichment failed: {e}")

        seen_franchises: set[str] = set()
        deduped: List[Anime] = []
        for a in animes:
            title = a.title_english or a.title_romaji or ""
            f_key = _normalize_franchise(title)
            if f_key and f_key in seen_franchises:
                continue
            if f_key:
                seen_franchises.add(f_key)
            deduped.append(a)

        if is_unlimited:
            paged = deduped
        else:
            offset = (page - 1) * safe_per_page
            paged = deduped[offset : offset + safe_per_page]

        latency_ms = (time.perf_counter() - t0) * 1000
        SourceLogger.log_local_query(
            action="db_trending",
            item_identifier=f"trending:p{page}",
            latency_ms=round(latency_ms, 2),
            request_meta={"page": page, "per_page": len(paged) if is_unlimited else safe_per_page, "returned_count": len(paged)},
        )

        return [AnimeService._to_list_item(a) for a in paged]

    @staticmethod
    async def get_featured(db: AsyncSession, filter_18_plus: bool = True) -> List[HeroSlideItem]:
        """Fetch curated hero slideshow items for the home screen (Editorial Pins, Trending, Top Rated, etc.)."""
        featured: List[HeroSlideItem] = []
        seen_ids = set()

        mature_genres = {"hentai", "erotica"}
        def _is_mature(genres_list) -> bool:
            if not filter_18_plus:
                return False
            for g in genres_list:
                val = (g.genre if hasattr(g, "genre") else str(g)).strip().lower()
                if val in mature_genres:
                    return True
            return False

        # 0. Admin-Pinned Editorial Hero Curations
        try:
            pin_stmt = (
                select(EditorialCuration, Anime)
                .join(Anime, EditorialCuration.anime_id == Anime.id)
                .options(selectinload(Anime.genres))
                .where(
                    EditorialCuration.surface == "hero",
                    EditorialCuration.is_active.is_(True),
                    EditorialCuration.is_deleted.is_(False),
                    Anime.is_deleted.is_(False),
                )
                .order_by(EditorialCuration.priority.asc())
            )
            pin_rows = (await db.execute(pin_stmt)).all()
            for cur, anime in pin_rows:
                if anime.id not in seen_ids:
                    g_list = [g.genre for g in anime.genres] if hasattr(anime, "genres") else []
                    if _is_mature(g_list):
                        continue
                    seen_ids.add(anime.id)
                    featured.append(
                        HeroSlideItem(
                            id=anime.id,
                            title=cur.custom_title or anime.title_english or anime.title_romaji,
                            title_secondary=anime.title_romaji if anime.title_english else anime.title_native,
                            short_description=cur.custom_subtitle or _clean_short_description(anime.description),
                            banner_image=cur.custom_banner or anime.banner_image or anime.cover_image_large,
                            cover_image=anime.cover_image_large,
                            avg_score=anime.avg_score,
                            category="CURATED",
                            badge_label="EDITOR'S PICK",
                            format=anime.format,
                            episodes=anime.episodes,
                            genres=g_list,
                        )
                    )
        except Exception:
            pass

        # 1. Trending Now
        stmt_trend = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.trending), desc(Anime.popularity))
            .limit(6)
        )
        res_trend = await db.execute(stmt_trend)
        for anime in res_trend.scalars().all():
            if anime.id not in seen_ids:
                g_list = [g.genre for g in anime.genres] if hasattr(anime, "genres") else []
                if _is_mature(g_list):
                    continue
                seen_ids.add(anime.id)
                slide_title, slide_secondary = _resolve_hero_titles(
                    anime.title_english,
                    anime.title_romaji,
                    anime.title_native,
                )
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=slide_title,
                        title_secondary=slide_secondary,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="TRENDING",
                        badge_label="TRENDING NOW",
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=g_list,
                    )
                )
                if len([f for f in featured if f.category == "TRENDING"]) >= 3:
                    break

        # 2. Highest Rated of All Time
        stmt_top = (
            select(Anime)
            .where(Anime.avg_score.is_not(None))
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.avg_score), desc(Anime.popularity))
            .limit(6)
        )
        res_top = await db.execute(stmt_top)
        for anime in res_top.scalars().all():
            if anime.id not in seen_ids:
                g_list = [g.genre for g in anime.genres] if hasattr(anime, "genres") else []
                if _is_mature(g_list):
                    continue
                seen_ids.add(anime.id)
                score_str = f"{anime.avg_score:.1f}" if anime.avg_score else "Top"
                slide_title, slide_secondary = _resolve_hero_titles(
                    anime.title_english,
                    anime.title_romaji,
                    anime.title_native,
                )
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=slide_title,
                        title_secondary=slide_secondary,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="TOP_RATED",
                        badge_label=f"{score_str} HIGHEST RATED",
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=g_list,
                    )
                )
                if len([f for f in featured if f.category == "TOP_RATED"]) >= 3:
                    break

        # 3. New Episodes Airing
        stmt_airing = (
            select(Anime)
            .where(Anime.status == "RELEASING")
            .options(selectinload(Anime.genres), selectinload(Anime.episodes_list))
            .order_by(desc(Anime.popularity))
            .limit(6)
        )
        res_airing = await db.execute(stmt_airing)
        for anime in res_airing.scalars().all():
            if anime.id not in seen_ids:
                g_list = [g.genre for g in anime.genres] if hasattr(anime, "genres") else []
                if _is_mature(g_list):
                    continue
                seen_ids.add(anime.id)
                latest_ep = len(anime.episodes_list) if hasattr(anime, "episodes_list") and anime.episodes_list else anime.episodes
                ep_label = f"EP {latest_ep} NEW" if latest_ep else "NEW EPISODE"
                slide_title, slide_secondary = _resolve_hero_titles(
                    anime.title_english,
                    anime.title_romaji,
                    anime.title_native,
                )
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=slide_title,
                        title_secondary=slide_secondary,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="NEW_EPISODE",
                        badge_label=ep_label,
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=[g.genre for g in anime.genres] if hasattr(anime, "genres") else [],
                    )
                )

        # 4. Latest Seasonal
        stmt_latest = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .order_by(desc(Anime.season_year), desc(Anime.created_at))
            .limit(6)
        )
        res_latest = await db.execute(stmt_latest)
        for anime in res_latest.scalars().all():
            if anime.id not in seen_ids:
                g_list = [g.genre for g in anime.genres] if hasattr(anime, "genres") else []
                if _is_mature(g_list):
                    continue
                seen_ids.add(anime.id)
                slide_title, slide_secondary = _resolve_hero_titles(
                    anime.title_english,
                    anime.title_romaji,
                    anime.title_native,
                )
                featured.append(
                    HeroSlideItem(
                        id=anime.id,
                        title=slide_title,
                        title_secondary=slide_secondary,
                        short_description=_clean_short_description(anime.description),
                        banner_image=anime.banner_image or anime.cover_image_large,
                        cover_image=anime.cover_image_large,
                        avg_score=anime.avg_score,
                        category="LATEST",
                        badge_label="LATEST RELEASE",
                        format=anime.format,
                        episodes=anime.episodes,
                        genres=g_list,
                    )
                )

        return featured[:8]

    @staticmethod
    def _compute_upcoming_release_tag(anime: Anime) -> Tuple[str, str]:
        """Compute human-friendly release tag and machine status for upcoming anime."""
        if anime.season_year:
            if anime.season:
                s_name = anime.season.capitalize()
                return f"{s_name} {anime.season_year}", "scheduled"
            return str(anime.season_year), "scheduled"

        title = _pick_valid_title(
            anime.title_english,
            anime.title_romaji,
            anime.title_native,
            fallback="",
        ).lower()
        is_sequel_or_high_profile = any(
            k in title
            for k in [
                "season", "2nd", "3rd", "4th", "part", "movie", "arc",
                "shippuden", "final", "brotherhood", "re:", "ii", "iii"
            ]
        ) or (anime.format == "MOVIE") or (anime.popularity is not None and anime.popularity >= 15000)

        if is_sequel_or_high_profile:
            return "In Production", "in_production"
        return "Just Announced", "just_announced"

    @staticmethod
    async def sync_upcoming_anime_if_needed(db: AsyncSession, min_count: int = 40) -> int:
        """Fetch and seed upcoming anticipated anime from AniList if local catalog has few records."""
        count_stmt = select(func.count(Anime.id)).where(Anime.status == "NOT_YET_RELEASED")
        res = await db.execute(count_stmt)
        current_count = res.scalar() or 0

        if current_count >= min_count:
            return 0

        logger.info(f"Upcoming anime count ({current_count}) below threshold ({min_count}). Syncing from AniList...")
        synced = 0
        try:
            for page in [1, 2]:
                items = await anilist_client.get_catalog(
                    status="NOT_YET_RELEASED",
                    sort=["POPULARITY_DESC"],
                    page=page,
                    per_page=30,
                )
                if not items:
                    break
                for item in items:
                    try:
                        await AnimeService.upsert_from_anilist(db, item, commit=False)
                        synced += 1
                    except Exception as e:
                        logger.warning(f"Failed upserting upcoming anime: {e}")
            if synced > 0:
                await db.commit()
                logger.info(f"Successfully synced {synced} upcoming anime titles from AniList.")
            return synced
        except Exception as e:
            logger.error(f"Failed syncing upcoming anime from AniList: {e}")
            return 0

    @staticmethod
    async def get_upcoming_bundle(
        db: AsyncSession,
        force_refresh: bool = False,
        filter_18_plus: bool = True,
    ) -> UpcomingBundleResponse:
        """Fetch structured rails, hero spotlights, and categorized upcoming anime."""
        if force_refresh:
            try:
                items = await anilist_client.get_catalog(
                    status="NOT_YET_RELEASED",
                    sort=["POPULARITY_DESC"],
                    page=1,
                    per_page=35,
                )
                for item in (items or []):
                    try:
                        await AnimeService.upsert_from_anilist(db, item, commit=False)
                    except Exception:
                        pass
                await db.commit()
            except Exception as e:
                logger.warning(f"Failed force refresh upcoming anime: {e}")
        else:
            await AnimeService.sync_upcoming_anime_if_needed(db, min_count=40)

        # Query all NOT_YET_RELEASED anime from local DB
        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(Anime.status == "NOT_YET_RELEASED")
            .order_by(
                desc(Anime.popularity),
                desc(Anime.trending),
                desc(Anime.id),
            )
        )
        res = await db.execute(stmt)
        all_upcoming = res.scalars().all()

        formatted_items: List[AnimeListItem] = []
        for anime in all_upcoming:
            genres_list = [g.genre for g in (anime.genres or [])]
            if filter_18_plus and any(g.strip().lower() in {"hentai", "erotica"} for g in genres_list):
                continue
            tag, status_key = AnimeService._compute_upcoming_release_tag(anime)
            clean_english = _clean_title_candidate(anime.title_english)
            clean_native = _clean_title_candidate(anime.title_native)
            clean_romaji = _pick_valid_title(
                anime.title_romaji,
                clean_english,
                clean_native,
                fallback="TBA Release",
            )
            item = AnimeListItem(
                id=anime.id,
                anilist_id=anime.anilist_id,
                mal_id=anime.mal_id,
                title_romaji=clean_romaji,
                title_english=clean_english,
                title_native=clean_native,
                cover_image_large=anime.cover_image_large,
                cover_image_medium=anime.cover_image_medium,
                banner_image=anime.banner_image,
                status=anime.status,
                format=anime.format,
                episodes=anime.episodes,
                duration=anime.duration,
                season=anime.season,
                season_year=anime.season_year,
                avg_score=anime.avg_score,
                popularity=anime.popularity,
                short_description=_clean_short_description(anime.description),
                genres=genres_list,
                release_tag=tag,
                release_status=status_key,
            )
            formatted_items.append(item)

        # 1. Top 5 for Hero Slides
        hero_slides: List[HeroSlideItem] = []
        for item in formatted_items[:5]:
            banner = item.banner_image or item.cover_image_large
            badge = item.release_tag or "Upcoming"
            primary_title = _pick_valid_title(
                item.title_english,
                item.title_romaji,
                item.title_native,
                fallback="Upcoming Release",
            )
            secondary_title = _clean_title_candidate(item.title_romaji)
            if secondary_title == primary_title:
                secondary_title = None
            hero_slides.append(
                HeroSlideItem(
                    id=item.id,
                    title=primary_title,
                    title_secondary=secondary_title,
                    short_description=item.short_description or "Anticipated upcoming release.",
                    banner_image=banner,
                    cover_image=item.cover_image_large,
                    avg_score=item.avg_score,
                    category="Upcoming Spotlight",
                    badge_label=badge,
                    format=item.format,
                    episodes=item.episodes,
                    genres=item.genres,
                )
            )

        # 2. Discovery Rails
        rails: List[UpcomingRailItem] = []

        # Rail 1: Most Anticipated
        rails.append(
            UpcomingRailItem(
                id="most_anticipated",
                title="Most Anticipated",
                subtitle="Top upcoming anime ranked by community bookmarks & hype",
                icon="trending_up",
                tag="All",
                items=formatted_items[:18],
            )
        )

        # Rail 2: Scheduled Premieres (has season_year)
        scheduled_items = [
            it for it in formatted_items if it.release_status == "scheduled"
        ]
        scheduled_items.sort(key=lambda x: (x.season_year or 9999, x.season or ""))
        if scheduled_items:
            rails.append(
                UpcomingRailItem(
                    id="scheduled_premieres",
                    title="Confirmed Premieres",
                    subtitle="Anime with officially locked release years and seasons",
                    icon="calendar_month",
                    tag="Scheduled",
                    items=scheduled_items[:18],
                )
            )

        # Rail 3: In Active Production
        in_prod_items = [
            it for it in formatted_items if it.release_status == "in_production"
        ]
        if in_prod_items:
            rails.append(
                UpcomingRailItem(
                    id="in_production",
                    title="In Production",
                    subtitle="Animation studios actively producing new episodes and sequels",
                    icon="video_settings",
                    tag="In Production",
                    items=in_prod_items[:18],
                )
            )

        # Rail 4: Just Announced
        just_announced_items = [
            it for it in formatted_items if it.release_status == "just_announced"
        ]
        if just_announced_items:
            rails.append(
                UpcomingRailItem(
                    id="just_announced",
                    title="Just Announced",
                    subtitle="Fresh greenlights and teasers awaiting release windows",
                    icon="campaign",
                    tag="Just Announced",
                    items=just_announced_items[:18],
                )
            )

        # Rail 5: Theatrical Movies
        movie_items = [
            it for it in formatted_items if it.format == "MOVIE"
        ]
        if movie_items:
            rails.append(
                UpcomingRailItem(
                    id="upcoming_movies",
                    title="Theatrical Movies",
                    subtitle="Cinematic anime features heading to theaters & IMAX",
                    icon="theaters",
                    tag="Movies",
                    items=movie_items[:18],
                )
            )

        return UpcomingBundleResponse(
            hero_slides=hero_slides,
            rails=rails,
            total_upcoming=len(formatted_items),
        )

    @staticmethod
    async def get_seasonal(
        db: AsyncSession,
        season: str,
        year: int,
        page: int = 1,
        per_page: int = 20,
        filter_18_plus: bool = True,
        local_only: bool = False,
        unlimited: bool = False,
        online_timeout: Optional[float] = None,
    ) -> List[AnimeListItem]:
        """Fetch seasonal anime."""
        is_unlimited = bool(unlimited or per_page <= 0)
        strict_local_only = bool(local_only)
        safe_per_page = max(1, min(per_page if per_page > 0 else 20, 100))
        target_fetch = 50 if is_unlimited else safe_per_page

        stmt = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(
                Anime.is_deleted.is_(False),
                Anime.season == season.upper(),
                Anime.season_year == year,
            )
        )
        if filter_18_plus:
            adult_genre_subq = select(AnimeGenre.anime_id).where(
                func.lower(AnimeGenre.genre).in_(["hentai", "erotica"])
            )
            stmt = stmt.where(Anime.id.not_in(adult_genre_subq))

        stmt = stmt.order_by(desc(Anime.popularity))
        if not is_unlimited:
            stmt = stmt.offset((page - 1) * safe_per_page).limit(safe_per_page)
        res = await db.execute(stmt)
        animes = res.scalars().all()

        if not strict_local_only and len(animes) < target_fetch:
            is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
            if not is_test_env and len(animes) > 0:
                async def _bg_seasonal() -> None:
                    if upstream_request_manager.is_source_congested("anilist"):
                        return
                    async with async_session_factory() as bg_db:
                        media = await anilist_client.get_seasonal(season, year, page=page, per_page=target_fetch)
                        for m in media:
                            try:
                                await AnimeService.upsert_from_anilist(bg_db, m)
                            except Exception:
                                await bg_db.rollback()
                        await bg_db.commit()

                _schedule_bg_sync_task(
                    f"bg_seasonal:{season.upper()}:{year}:{page}:{target_fetch}",
                    _bg_seasonal,
                    cooldown_s=180.0,
                )
            else:
                # Enrich seasonal catalog from AniList whenever local DB matches are below target count
                try:
                    seasonal_coro = anilist_client.get_seasonal(season, year, page=page, per_page=target_fetch)
                    seasonal_media = (
                        await asyncio.wait_for(seasonal_coro, timeout=online_timeout)
                        if (online_timeout is not None and online_timeout > 0)
                        else await seasonal_coro
                    )
                    for m in seasonal_media:
                        try:
                            await AnimeService.upsert_from_anilist(db, m)
                        except Exception as e:
                            await db.rollback()
                            logger.warning(f"Failed to upsert seasonal anime: {e}")

                    res = await db.execute(stmt)
                    animes = res.scalars().all()
                except Exception as e:
                    logger.warning(f"Seasonal anime seeding failed: {e}")

        return [AnimeService._to_list_item(a) for a in animes]

    @staticmethod
    def _parse_iso_date(raw: Optional[str]) -> Optional[date]:
        if not raw:
            return None
        try:
            return date.fromisoformat(raw[:10])
        except Exception:
            return None

    _NON_STREAMING_SITES = {
        "official site",
        "twitter",
        "x",
        "instagram",
        "facebook",
        "tiktok",
        "discord",
        "reddit",
        "wikipedia",
        "myanimelist",
        "anilist",
        "anidb",
        "anime news network",
        "ann",
        "kitsu",
        "imdb",
        "tumblr",
    }

    _NON_STREAMING_DOMAINS = (
        "twitter.com",
        "x.com",
        "instagram.com",
        "facebook.com",
        "tiktok.com",
        "discord.gg",
        "discord.com",
        "reddit.com",
        "wikipedia.org",
        "myanimelist.net",
        "anilist.co",
        "anidb.net",
        "animenewsnetwork.com",
        "imdb.com",
    )

    @classmethod
    def is_watch_streaming_link(
        cls,
        site: Optional[str],
        url: Optional[str],
        link_type: Optional[str] = None,
    ) -> bool:
        """Return True only for actual streaming watch links, excluding social/info sites."""
        norm_type = (link_type or "").strip().upper()
        if norm_type in {"SOCIAL", "INFO"}:
            return False

        norm_site = (site or "").strip().lower()
        norm_url = (url or "").strip().lower()
        if not norm_url or norm_site in cls._NON_STREAMING_SITES:
            return False
        host = (urlparse(norm_url).hostname or "").removeprefix("www.")
        if host and any(host == d or host.endswith(f".{d}") for d in cls._NON_STREAMING_DOMAINS):
            return False
        return True

    @staticmethod
    def _is_placeholder_episode_title(title: Optional[str], number: int) -> bool:
        if not title or not title.strip():
            return True
        return title.strip().lower() == f"episode {number}"

    @staticmethod
    async def get_episodes(
        db: AsyncSession,
        anime_id: int,
        page: int = 1,
        per_page: int = 50,
        force_refresh: bool = False,
    ) -> List[Episode]:
        """Fetch episodes from local DB; enriches from Kitsu (thumbnails/synopses) and Jikan (canon/filler)."""
        anime_res = await db.execute(select(Anime).where(Anime.id == anime_id))
        anime = anime_res.scalars().first()
        if not anime:
            anime_res = await db.execute(select(Anime).where(Anime.anilist_id == anime_id))
            anime = anime_res.scalars().first()
        if not anime:
            return []

        resolved_anime_id = int(anime.id)

        stmt = (
            select(Episode)
            .where(Episode.anime_id == resolved_anime_id)
            .order_by(Episode.number)
            .offset((page - 1) * per_page)
            .limit(per_page)
        )
        res = await db.execute(stmt)
        episodes = list(res.scalars().all())

        has_episodes = bool(episodes)
        has_placeholder_title = has_episodes and any(
            AnimeService._is_placeholder_episode_title(ep.title, ep.number)
            for ep in episodes
        )
        all_placeholder_titles = has_episodes and all(
            AnimeService._is_placeholder_episode_title(ep.title, ep.number)
            for ep in episodes
        )
        is_partial_placeholder = has_placeholder_title and not all_placeholder_titles
        missing_all_thumbnails = has_episodes and all(
            ep.thumbnail_url is None for ep in episodes
        )
        # Permanent caching for finished anime: Once episodes exist in DB, finished anime is never re-fetched
        is_finished = (anime.status or "").upper() in ("FINISHED", "CANCELLED")
        # Weekly caching: If episodes exist and anime was synced within 7 days, serve from DB
        is_weekly_fresh = bool(
            anime.fetched_at and (datetime.utcnow() - anime.fetched_at) < CACHE_TTL_WEEKLY
        )
        needs_enrichment = (
            page == 1
            and (
                force_refresh
                or (
                    not anime.is_custom
                    and not (is_finished and has_episodes and not has_placeholder_title)
                    and (
                        not has_episodes
                        or is_partial_placeholder
                        or (not is_weekly_fresh and (has_placeholder_title or missing_all_thumbnails))
                    )
                )
            )
        )

        is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
        if needs_enrichment and has_episodes and not force_refresh and not is_test_env:
            # DB-first: serve existing episodes immediately and heal titles/thumbnails in background
            AnimeService.schedule_bg_episodes_sync(anime.id, per_page=per_page)
            needs_enrichment = False

        if needs_enrichment:
            async with await _get_episodes_lock(resolved_anime_id):
                # Re-check DB after acquiring per-anime lock so concurrent writers coalesce cleanly
                if not force_refresh:
                    recheck_res = await db.execute(stmt)
                    recheck_eps = list(recheck_res.scalars().all())
                    recheck_anime = (
                        await db.execute(select(Anime).where(Anime.id == resolved_anime_id))
                    ).scalars().first()
                    if recheck_eps:
                        episodes = recheck_eps
                        recheck_fresh = bool(
                            recheck_anime
                            and recheck_anime.fetched_at
                            and (datetime.utcnow() - recheck_anime.fetched_at) < CACHE_TTL_WEEKLY
                        )
                        recheck_placeholder = any(
                            AnimeService._is_placeholder_episode_title(ep.title, ep.number)
                            for ep in recheck_eps
                        )
                        recheck_partial_placeholder = recheck_placeholder and not all(
                            AnimeService._is_placeholder_episode_title(ep.title, ep.number)
                            for ep in recheck_eps
                        )
                        recheck_no_thumbs = all(ep.thumbnail_url is None for ep in recheck_eps)
                        if not recheck_partial_placeholder and (
                            recheck_fresh or (not recheck_placeholder and not recheck_no_thumbs)
                        ):
                            return episodes

                kitsu_congested = not is_test_env and upstream_request_manager.is_source_congested("kitsu")
                jikan_congested = not anime.mal_id or (not is_test_env and not jikan_client.is_enabled)

                async def _fetch_jikan_eps():
                    if jikan_congested:
                        return []
                    try:
                        return await asyncio.wait_for(jikan_client.get_episodes(anime.mal_id, page=1), timeout=8.0)
                    except Exception:
                        return []

                async def _fetch_kitsu_eps():
                    if kitsu_congested:
                        return []
                    primary_title = anime.title_english or anime.title_romaji
                    alt_titles = [t for t in (anime.title_romaji, anime.title_english) if t and t != primary_title]
                    try:
                        return await asyncio.wait_for(
                            kitsu_client.get_episodes_data(
                                primary_title,
                                limit=max(per_page, 50),
                                alt_titles=alt_titles,
                                expected_episodes=anime.episodes,
                            ),
                            timeout=12.0,
                        )
                    except Exception:
                        return []

                jikan_eps, kitsu_eps = await asyncio.gather(_fetch_jikan_eps(), _fetch_kitsu_eps())

                jikan_map: Dict[int, Dict[str, Any]] = {}
                for ep in jikan_eps:
                    num = ep.get("mal_id")
                    if num:
                        jikan_map[int(num)] = ep

                kitsu_map: Dict[int, Dict[str, Any]] = {
                    int(ep["number"]): ep for ep in kitsu_eps if ep.get("number")
                }

                all_numbers = sorted(set(jikan_map.keys()) | set(kitsu_map.keys()))
                if all_numbers:
                    existing_res = await db.execute(select(Episode).where(Episode.anime_id == resolved_anime_id))
                    existing_by_num = {ep.number: ep for ep in existing_res.scalars().all()}
                    new_episode_rows: List[Dict[str, Any]] = []

                    for num in all_numbers:
                        j = jikan_map.get(num, {})
                        k = kitsu_map.get(num, {})
                        title_val = k.get("title") or j.get("title")
                        air_date_val = AnimeService._parse_iso_date(k.get("air_date") or j.get("aired"))
                        synopsis_val = k.get("synopsis") or j.get("synopsis")
                        thumb_val = k.get("thumbnail_url")
                        filler_val = bool(j.get("filler", False))
                        recap_val = bool(j.get("recap", False))
                        canon_val = "filler" if filler_val else ("recap" if recap_val else "manga_canon")

                        if num in existing_by_num:
                            ep_row = existing_by_num[num]
                            if title_val and AnimeService._is_placeholder_episode_title(ep_row.title, num):
                                ep_row.title = title_val
                            if air_date_val and not ep_row.air_date:
                                ep_row.air_date = air_date_val
                            if synopsis_val and not ep_row.synopsis:
                                ep_row.synopsis = synopsis_val
                            if thumb_val and not ep_row.thumbnail_url:
                                ep_row.thumbnail_url = thumb_val
                            if filler_val:
                                ep_row.is_filler = True
                                ep_row.canon_type = "filler"
                            if recap_val:
                                ep_row.is_recap = True
                                ep_row.canon_type = "recap"
                            if not getattr(ep_row, "canon_type", None):
                                ep_row.canon_type = canon_val
                        else:
                            new_episode_rows.append(
                                {
                                    "anime_id": resolved_anime_id,
                                    "number": num,
                                    "title": title_val,
                                    "air_date": air_date_val,
                                    "is_filler": filler_val,
                                    "is_recap": recap_val,
                                    "canon_type": canon_val,
                                    "synopsis": synopsis_val,
                                    "thumbnail_url": thumb_val,
                                }
                            )

                    if new_episode_rows:
                        bind = db.get_bind()
                        dialect = bind.dialect.name if bind is not None else ""
                        if dialect == "sqlite":
                            await db.execute(
                                sqlite_insert(Episode)
                                .values(new_episode_rows)
                                .on_conflict_do_nothing(index_elements=["anime_id", "number"])
                            )
                        elif dialect == "postgresql":
                            await db.execute(
                                pg_insert(Episode)
                                .values(new_episode_rows)
                                .on_conflict_do_nothing(index_elements=["anime_id", "number"])
                            )
                        else:
                            for row_data in new_episode_rows:
                                db.add(Episode(**row_data))

                try:
                    if all_numbers or not kitsu_congested:
                        anime.fetched_at = datetime.utcnow()
                    await db.commit()
                    if all_numbers:
                        await SyncVersionService.bump_domains(db, ["catalog"])
                        res = await db.execute(stmt)
                        episodes = list(res.scalars().all())
                except Exception as e:
                    await db.rollback()
                    logger.warning(f"Failed committing enriched episodes for {resolved_anime_id}: {e}")
                    res = await db.execute(stmt)
                    episodes = list(res.scalars().all())

        return episodes

    @staticmethod
    async def get_airing_schedule(
        db: AsyncSession,
        day_offset: int = 0,
        tz_offset_min: int = 0,
        watching_only: bool = False,
        dubbed_only: bool = False,
        audio_language: Optional[str] = None,
        user_id: Optional[int] = None,
    ) -> List[Dict[str, Any]]:
        """Fetch timezone-aware airing schedule for a given day offset without fabricating dates."""
        from datetime import timezone
        from app.models.watchlist import Watchlist
        from app.services.audio_streaming_service import AudioStreamingService

        clamped_tz = max(-720, min(840, int(tz_offset_min or 0)))
        now_utc = datetime.utcnow().replace(tzinfo=timezone.utc)
        local_now = now_utc + timedelta(minutes=clamped_tz)
        local_start = datetime(local_now.year, local_now.month, local_now.day, tzinfo=timezone.utc) + timedelta(days=day_offset)
        start_of_day = local_start - timedelta(minutes=clamped_tz)
        end_of_day = start_of_day + timedelta(days=1)

        start_ts = int(start_of_day.timestamp())
        end_ts = int(end_of_day.timestamp())
        now_ts = int(now_utc.timestamp())

        watching_anime_ids: Optional[set[int]] = None
        if watching_only:
            if not user_id:
                return []
            wl_rows = (
                await db.execute(
                    select(Watchlist.anime_id).where(
                        Watchlist.user_id == user_id,
                        Watchlist.status == "WATCHING",
                    )
                )
            ).scalars().all()
            watching_anime_ids = set(wl_rows)
            if not watching_anime_ids:
                return []

        is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
        raw_schedules: List[Dict[str, Any]] = []
        if is_test_env or not upstream_request_manager.is_source_congested("anilist"):
            try:
                raw_schedules = await asyncio.wait_for(
                    anilist_client.get_airing_schedule(start_ts, end_ts, page=1, per_page=40),
                    timeout=3.0 if not is_test_env else 15.0,
                )
            except Exception as e:
                logger.warning(f"Airing schedule online fetch skipped/failed: {e}")

        results: List[Dict[str, Any]] = []

        if not raw_schedules:
            # Real local-DB fallback ONLY for anime with verified next_airing_episode_json timestamps
            local_stmt = (
                select(Anime)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.audio_tracks),
                    selectinload(Anime.streaming_links),
                )
                .where(
                    Anime.is_deleted.is_(False),
                    Anime.next_airing_episode_json.is_not(None),
                )
                .order_by(desc(Anime.trending), desc(Anime.popularity))
                .limit(60)
            )
            local_animes = (await db.execute(local_stmt)).scalars().all()
            for a in local_animes:
                try:
                    ep_info = json.loads(a.next_airing_episode_json or "{}")
                except Exception:
                    continue
                airing_at = ep_info.get("airingAt") or ep_info.get("airing_at")
                ep_num = ep_info.get("episode")
                if not isinstance(airing_at, (int, float)) or not isinstance(ep_num, int):
                    continue
                airing_ts = int(airing_at)
                if airing_ts < start_ts or airing_ts >= end_ts:
                    continue
                if watching_anime_ids is not None and a.id not in watching_anime_ids:
                    continue
                langs = AudioStreamingService.resolve_available_languages(a)
                plats = AudioStreamingService.resolve_watch_platforms(a)
                is_dubbed = any(l.strip().lower() not in {"japanese", "sub", "raw"} for l in langs)
                if dubbed_only and not is_dubbed:
                    continue
                if audio_language and not any(l.strip().lower() == audio_language.strip().lower() for l in langs):
                    continue
                results.append(
                    {
                        "id": a.id,
                        "anime_id": a.id,
                        "anilist_id": a.anilist_id or a.id,
                        "title_romaji": _pick_valid_title(
                            a.title_romaji,
                            a.title_english,
                            a.title_native,
                            fallback="TBA Release",
                        ),
                        "title_english": _clean_title_candidate(a.title_english),
                        "cover_image_large": a.cover_image_large,
                        "cover_image_medium": a.cover_image_medium,
                        "banner_image": a.banner_image,
                        "episode": ep_num,
                        "airing_at": airing_ts,
                        "time_until_airing": max(0, airing_ts - now_ts),
                        "format": a.format,
                        "avg_score": a.avg_score,
                        "genres": [g.genre for g in (a.genres or [])],
                        "available_languages": langs,
                        "watch_platforms": plats,
                        "is_dubbed": is_dubbed,
                    }
                )
            results.sort(key=lambda r: r["airing_at"])
            return results

        for item in raw_schedules:
            media = item.get("media", {})
            anilist_id = media.get("id")
            if not anilist_id:
                continue

            stmt = (
                select(Anime)
                .options(
                    selectinload(Anime.audio_tracks),
                    selectinload(Anime.streaming_links),
                )
                .where(Anime.anilist_id == anilist_id)
            )
            res = await db.execute(stmt)
            anime = res.scalar_one_or_none()
            if not anime:
                try:
                    anime = await AnimeService.upsert_from_anilist(db, media)
                    anime = (
                        await db.execute(
                            select(Anime)
                            .options(
                                selectinload(Anime.audio_tracks),
                                selectinload(Anime.streaming_links),
                            )
                            .where(Anime.id == anime.id)
                        )
                    ).scalar_one()
                except Exception as e:
                    logger.warning(f"Could not upsert schedule anime {anilist_id}: {e}")
                    continue

            if watching_anime_ids is not None and anime.id not in watching_anime_ids:
                continue

            langs = AudioStreamingService.resolve_available_languages(anime)
            plats = AudioStreamingService.resolve_watch_platforms(anime)
            is_dubbed = any(l.strip().lower() not in {"japanese", "sub", "raw"} for l in langs)
            if dubbed_only and not is_dubbed:
                continue
            if audio_language and not any(l.strip().lower() == audio_language.strip().lower() for l in langs):
                continue

            title_obj = media.get("title", {})
            title_romaji = title_obj.get("romaji") or title_obj.get("english") or "Unknown"
            cover = media.get("coverImage", {})

            avg_score = None
            if media.get("averageScore"):
                avg_score = media["averageScore"] / 10.0

            results.append({
                "id": item.get("id"),
                "anime_id": anime.id,
                "anilist_id": anilist_id,
                "title_romaji": title_romaji,
                "title_english": title_obj.get("english"),
                "cover_image_large": cover.get("large"),
                "cover_image_medium": cover.get("medium"),
                "banner_image": media.get("bannerImage"),
                "episode": item.get("episode", 1),
                "airing_at": item.get("airingAt", 0),
                "time_until_airing": item.get("timeUntilAiring", 0),
                "format": media.get("format"),
                "avg_score": avg_score,
                "genres": media.get("genres", []),
                "available_languages": langs,
                "watch_platforms": plats,
                "is_dubbed": is_dubbed,
            })

        try:
            await db.commit()
        except Exception:
            pass

        return results

    @staticmethod
    async def get_genres(db: AsyncSession) -> List[GenreCountItem]:
        """Fetch all genres in the database sorted by anime count."""
        stmt = (
            select(AnimeGenre.genre, func.count(AnimeGenre.anime_id).label("count"))
            .group_by(AnimeGenre.genre)
            .order_by(desc("count"))
        )
        res = await db.execute(stmt)
        return [GenreCountItem(genre=row[0], count=row[1]) for row in res.all()]

    @staticmethod
    async def sync_tag_definitions(db: AsyncSession) -> int:
        """Fetch AniList MediaTagCollection taxonomy and upsert categories/descriptions in tag_definitions."""
        from app.models.anime import TagDefinition

        raw_tags = await anilist_client.get_media_tag_collection()
        if not raw_tags:
            return 0
        existing_rows = {
            t.name: t for t in (await db.execute(select(TagDefinition))).scalars().all()
        }
        updated = 0
        for raw in raw_tags:
            name = (raw.get("name") or "").strip()
            if not name:
                continue
            category = raw.get("category")
            description = raw.get("description")
            is_adult = bool(raw.get("isAdult", False))
            row = existing_rows.get(name)
            if row is None:
                db.add(
                    TagDefinition(
                        name=name,
                        category=category,
                        description=description,
                        is_adult=is_adult,
                    )
                )
                updated += 1
            else:
                if row.category != category or row.description != description or row.is_adult != is_adult:
                    row.category = category
                    row.description = description
                    row.is_adult = is_adult
                    updated += 1
        if updated:
            await db.commit()
        return updated

    @staticmethod
    async def get_tags(db: AsyncSession, limit: int = 50, category: Optional[str] = None) -> List[TagCountItem]:
        """Fetch top narrative/character tags enriched with MediaTagCollection categories & descriptions."""
        from app.models.anime import TagDefinition

        stmt = (
            select(
                AnimeTag.name,
                func.count(AnimeTag.anime_id).label("count"),
                func.max(TagDefinition.category).label("def_category"),
                func.max(TagDefinition.description).label("def_desc"),
                func.max(AnimeTag.category).label("tag_category"),
                func.max(AnimeTag.description).label("tag_desc"),
            )
            .outerjoin(TagDefinition, func.lower(TagDefinition.name) == func.lower(AnimeTag.name))
            .group_by(AnimeTag.name)
            .order_by(desc("count"))
            .limit(limit)
        )
        if category and category.strip():
            cat_like = f"%{category.strip()}%"
            stmt = stmt.where(
                or_(
                    TagDefinition.category.ilike(cat_like),
                    AnimeTag.category.ilike(cat_like),
                )
            )
        res = await db.execute(stmt)
        items = [
            TagCountItem(
                tag=row[0],
                count=row[1],
                category=row[2] or row[4],
                description=row[3] or row[5],
            )
            for row in res.all()
        ]
        # Include synced TagDefinition entries not yet attached to local catalog items if results are sparse
        if len(items) < limit and not category:
            seen_names = {i.tag.lower() for i in items}
            def_stmt = select(TagDefinition).where(TagDefinition.is_adult.is_(False)).limit(limit)
            for td in (await db.execute(def_stmt)).scalars().all():
                if td.name.lower() not in seen_names:
                    items.append(
                        TagCountItem(
                            tag=td.name,
                            count=0,
                            category=td.category,
                            description=td.description,
                        )
                    )
                    seen_names.add(td.name.lower())
                    if len(items) >= limit:
                        break
        return items

    @staticmethod
    async def get_top_by_year(db: AsyncSession, year_or_era: str) -> TopByYearGroup:
        """Fetch top 3 podium anime for a specific year or era."""
        base_query = (
            select(Anime)
            .options(selectinload(Anime.genres))
            .where(
                Anime.avg_score.is_not(None),
                Anime.is_deleted.is_(False),
            )
        )
        if year_or_era.isdigit():
            y = int(year_or_era)
            base_query = base_query.where(Anime.season_year == y)
        elif year_or_era.lower() in ["2010s", "10s"]:
            base_query = base_query.where(Anime.season_year >= 2010, Anime.season_year <= 2019)
        elif year_or_era.lower() in ["classic", "classics", "2000s"]:
            base_query = base_query.where(Anime.season_year < 2010)

        # 0. Check Admin-Pinned Podium Curations for this era
        pinned_by_rank: Dict[int, Anime] = {}
        try:
            cur_stmt = (
                select(EditorialCuration, Anime)
                .join(Anime, EditorialCuration.anime_id == Anime.id)
                .options(selectinload(Anime.genres))
                .where(
                    EditorialCuration.surface == "podium",
                    EditorialCuration.slot_key == year_or_era,
                    EditorialCuration.is_active.is_(True),
                    EditorialCuration.is_deleted.is_(False),
                    Anime.is_deleted.is_(False),
                )
                .order_by(EditorialCuration.priority.asc())
            )
            pinned_rows = (await db.execute(cur_stmt)).all()
            for c, a in pinned_rows:
                r = max(1, min(3, c.priority))
                if r not in pinned_by_rank:
                    pinned_by_rank[r] = a
        except Exception:
            pinned_by_rank = {}

        stmt = base_query.order_by(desc(Anime.avg_score), desc(Anime.popularity)).limit(10)
        res = await db.execute(stmt)
        natural_candidates = list(res.scalars().all())

        total_catalog_count = (await db.execute(select(func.count(Anime.id)))).scalar() or 0
        if total_catalog_count == 0 and len(natural_candidates) < 3:
            # Dynamically fetch top masterworks from AniList only if database is empty
            query_year = None
            if year_or_era.isdigit():
                query_year = int(year_or_era)
            elif year_or_era.lower() in ["2010s", "10s"]:
                query_year = 2016
            elif year_or_era.lower() in ["classic", "classics", "2000s"]:
                query_year = 2006

            remote_items = await anilist_client.get_catalog(
                page=1,
                per_page=12,
                season_year=query_year,
                sort=["SCORE_DESC", "POPULARITY_DESC"],
            )
            for m in remote_items:
                try:
                    await AnimeService.upsert_from_anilist(db, m)
                except Exception:
                    pass
            try:
                await db.commit()
            except Exception:
                pass

            # Re-execute query to return top candidates
            res = await db.execute(stmt)
            natural_candidates = list(res.scalars().all())

        # Construct slots with slot-specific natural defaults and title deduplication
        podium_animes: List[Anime] = []
        used_ids: Set[int] = {a.id for a in pinned_by_rank.values()}

        def _canonical_title(a: Anime) -> str:
            raw = (a.title_english or a.title_romaji or "").strip().lower()
            return re.sub(r"[^\w\s]", "", raw)

        used_titles: Set[str] = {_canonical_title(a) for a in pinned_by_rank.values() if _canonical_title(a)}

        for rank in (1, 2, 3):
            if rank in pinned_by_rank:
                podium_animes.append(pinned_by_rank[rank])
            else:
                assigned = None
                target_idx = rank - 1
                if (
                    target_idx < len(natural_candidates)
                    and natural_candidates[target_idx].id not in used_ids
                ):
                    cand = natural_candidates[target_idx]
                    c_title = _canonical_title(cand)
                    if not c_title or c_title not in used_titles:
                        assigned = cand
                        used_ids.add(cand.id)
                        if c_title:
                            used_titles.add(c_title)

                if not assigned:
                    for cand in natural_candidates:
                        c_title = _canonical_title(cand)
                        if cand.id not in used_ids and (not c_title or c_title not in used_titles):
                            assigned = cand
                            used_ids.add(cand.id)
                            if c_title:
                                used_titles.add(c_title)
                            break

                if not assigned:
                    for cand in natural_candidates:
                        if cand.id not in used_ids:
                            assigned = cand
                            used_ids.add(cand.id)
                            break

                if assigned:
                    podium_animes.append(assigned)

        podium = [AnimeService._to_list_item(a) for a in podium_animes]
        return TopByYearGroup(year_or_era=year_or_era, podium=podium)

    @staticmethod
    async def get_anitrack_rating(
        db: AsyncSession,
        anime_id: int,
        user_id: Optional[int] = None,
    ) -> AniTrackRatingResponse:
        """Fetch community AniTrack rating and optional current user's rating."""
        anime = await AnimeService.resolve_anime_ref(db, anime_id)
        real_anime_id = anime.id if anime else None

        if not real_anime_id:
            return AniTrackRatingResponse(
                anime_id=anime_id,
                anitrack_rating=None,
                total_ratings=0,
                user_rating=None,
            )

        # Community aggregate
        stmt_agg = (
            select(
                func.avg(AnimeRating.rating).label("avg_rating"),
                func.count(AnimeRating.id).label("total_ratings"),
            )
            .where(AnimeRating.anime_id == real_anime_id)
        )
        agg_res = (await db.execute(stmt_agg)).first()
        raw_avg = agg_res[0] if agg_res else None
        total = agg_res[1] if agg_res else 0
        avg_score = round(float(raw_avg), 1) if raw_avg is not None else None

        # User rating
        user_score: Optional[int] = None
        if user_id:
            stmt_user = (
                select(AnimeRating.rating)
                .where(AnimeRating.anime_id == real_anime_id, AnimeRating.user_id == user_id)
            )
            user_score = await db.scalar(stmt_user)

        return AniTrackRatingResponse(
            anime_id=anime_id,
            anitrack_rating=avg_score,
            total_ratings=total,
            user_rating=user_score,
        )

    @staticmethod
    async def set_anitrack_rating(
        db: AsyncSession,
        anime_id: int,
        user_id: int,
        rating: int,
    ) -> AniTrackRatingResponse:
        """Upsert a user's AniTrack rating (1 to 10) for an anime."""
        anime = await AnimeService.resolve_anime_ref(db, anime_id)
        if not anime:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Anime {anime_id} not found",
            )

        real_anime_id = anime.id

        # Upsert rating in anime_ratings
        stmt_existing = (
            select(AnimeRating)
            .where(AnimeRating.anime_id == real_anime_id, AnimeRating.user_id == user_id)
        )
        existing_rating = (await db.execute(stmt_existing)).scalar_one_or_none()

        if existing_rating:
            existing_rating.rating = rating
            existing_rating.updated_at = datetime.utcnow()
        else:
            new_rating = AnimeRating(
                user_id=user_id,
                anime_id=real_anime_id,
                rating=rating,
            )
            db.add(new_rating)

        # Synchronize with Watchlist.score if a watchlist entry exists
        stmt_wl = (
            select(Watchlist)
            .where(Watchlist.anime_id == real_anime_id, Watchlist.user_id == user_id)
        )
        wl_entry = (await db.execute(stmt_wl)).scalar_one_or_none()
        if wl_entry:
            wl_entry.score = float(rating)

        await db.commit()

        return await AnimeService.get_anitrack_rating(db, anime_id, user_id)

    @staticmethod
    async def delete_anitrack_rating(
        db: AsyncSession,
        anime_id: int,
        user_id: int,
    ) -> AniTrackRatingResponse:
        """Remove a user's AniTrack rating for an anime."""
        anime = await AnimeService.resolve_anime_ref(db, anime_id)
        real_anime_id = anime.id if anime else None
        if real_anime_id:
            stmt_del = (
                select(AnimeRating)
                .where(AnimeRating.anime_id == real_anime_id, AnimeRating.user_id == user_id)
            )
            existing = (await db.execute(stmt_del)).scalar_one_or_none()
            if existing:
                await db.delete(existing)
                await db.commit()

        return await AnimeService.get_anitrack_rating(db, anime_id, user_id)
    @staticmethod
    async def get_cache_status(db: AsyncSession, anime_id: int) -> Dict[str, Any]:
        """Audit and compute exact cache status of an anime."""
        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )
        stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
        res = await db.execute(stmt)
        anime = res.scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        config = await get_storage_config(db)
        public_base = config.get("public_base_url")

        # Artwork
        cover_large_cached = is_already_cached(anime.cover_image_large, public_base)
        cover_med_cached = is_already_cached(anime.cover_image_medium, public_base)
        banner_cached = is_already_cached(anime.banner_image, public_base) if anime.banner_image else True
        artwork_ok = cover_large_cached and (banner_cached or not anime.banner_image)

        # Screenshots
        stills_count = len(getattr(anime, "images", []) or [])
        screenshots_ok = stills_count >= 3 or (stills_count > 0 and anime.is_custom)

        # Episodes
        eps_count = len(getattr(anime, "episodes_list", []) or [])
        expected_eps = anime.episodes
        episodes_ok = eps_count >= (expected_eps or 1)

        # Characters
        chars_count = len(getattr(anime, "characters", []) or [])
        characters_ok = chars_count >= 4 or (chars_count > 0 and anime.is_custom)

        # Relations
        has_relations = False
        relations_count = 0
        if getattr(anime, "relations_json", None):
            try:
                parsed_rels = json.loads(anime.relations_json)
                if isinstance(parsed_rels, list):
                    relations_count = len(parsed_rels)
                    has_relations = relations_count > 0
            except Exception:
                pass

        # Streaming
        streams_count = len(getattr(anime, "streaming_links", []) or [])
        streaming_ok = streams_count > 0

        is_fully_cached = bool(
            artwork_ok
            and (screenshots_ok or anime.is_custom)
            and (episodes_ok or anime.is_custom)
            and (characters_ok or anime.is_custom)
            and (has_relations or anime.is_custom)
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
        }

    @staticmethod
    async def catch_everything(db: AsyncSession, anime_id: int) -> Dict[str, Any]:
        """
        Catch Everything Pipeline:
        Permanently ingests, backs up, and caches ALL data for an anime:
        - Covers & Banner into storage & DB
        - Characters & Voice Cast (including profile photos) into storage & DB
        - Full episode guide (synopsis, titles, thumbnails, air dates, fillers) into DB
        - Screenshots & stills (Kitsu, IMDb, Jikan) into storage & DB
        - Franchise relations into DB (relations_json & anime_relations)
        - Theme songs & IMDb ratings/votes into DB
        """
        import hashlib
        import httpx

        t0 = time.perf_counter()

        base_options = (
            selectinload(Anime.genres),
            selectinload(Anime.tags),
            selectinload(Anime.characters).selectinload(Character.voice_actors),
            selectinload(Anime.streaming_links),
            selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            selectinload(Anime.episodes_list),
            selectinload(Anime.images),
        )
        stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
        res = await db.execute(stmt)
        anime = res.scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        config = await get_storage_config(db)
        provider = create_storage_provider(config)
        public_base = config.get("public_base_url")

        # 1. Full AniList details (if anilist_id present) to enrich characters, voice actors, streaming links
        if anime.anilist_id and not anime.is_custom:
            try:
                al_data = await anilist_client.get_anime_by_id(anime.anilist_id)
                if al_data:
                    await AnimeService.upsert_from_anilist(db, al_data, commit=False)
            except Exception as e:
                logger.warning(f"AniList detail fetch error during catch_everything: {e}")

        # 2. Episode guide data (titles, synopses, air dates, filler flags, thumbnails)
        if not anime.is_custom:
            try:
                await AnimeService.get_episodes(db=db, anime_id=anime.id, force_refresh=True)
            except Exception as e:
                logger.warning(f"Episode guide fetch error during catch_everything: {e}")

        # 3. External Screenshots, Stills & IMDb enrichment
        new_images = []
        if not anime.is_custom:
            try:
                k_shots = await kitsu_client.get_screenshots(anime.title_romaji)
                for s in (k_shots or []):
                    if s:
                        new_images.append({"image_url": s, "source": "kitsu", "image_type": "screenshot"})
            except Exception:
                pass

            try:
                search_title = anime.title_english or anime.title_romaji
                imdb_info = await imdb_client.get_imdb_details(search_title, anime.season_year)
                if isinstance(imdb_info, dict):
                    if imdb_info.get("imdb_id"):
                        anime.imdb_id = imdb_info["imdb_id"]
                    if imdb_info.get("imdb_rating") is not None:
                        anime.imdb_rating = imdb_info["imdb_rating"]
                    if imdb_info.get("imdb_votes"):
                        anime.imdb_votes = imdb_info["imdb_votes"]
                    for st in (imdb_info.get("stills") or []):
                        if st:
                            new_images.append({"image_url": st, "source": "imdb", "image_type": "still"})
            except Exception:
                pass

            try:
                k_info = await kitsu_client.get_anime_info(anime.title_romaji)
                if k_info:
                    if not anime.age_rating and k_info.get("age_rating"):
                        anime.age_rating = k_info["age_rating"]
                    if not anime.age_rating_guide and k_info.get("age_rating_guide"):
                        anime.age_rating_guide = k_info["age_rating_guide"]
                    if not anime.trailer_url and k_info.get("youtube_video_id"):
                        anime.trailer_url = f"https://www.youtube.com/watch?v={k_info['youtube_video_id']}"
                        anime.trailer_site = "youtube"
            except Exception:
                pass

            if anime.mal_id:
                try:
                    j_pics = await jikan_client.get_pictures(anime.mal_id)
                    for jp in (j_pics or [])[:12]:
                        if jp:
                            new_images.append({"image_url": jp, "source": "jikan", "image_type": "screenshot"})
                except Exception:
                    pass

                try:
                    j_themes = await jikan_client.get_themes(anime.mal_id)
                    if j_themes:
                        anime.themes_json = json.dumps(j_themes)
                except Exception:
                    pass

        # Persist new stills to anime_images
        existing_imgs = {img.image_url for img in (anime.images or []) if img.image_url}
        for img_dict in new_images:
            u = img_dict.get("image_url")
            if u and u not in existing_imgs:
                existing_imgs.add(u)
                new_img_record = AnimeImage(
                    anime_id=anime.id,
                    image_url=u,
                    image_type=img_dict.get("image_type", "screenshot"),
                    source=img_dict.get("source", "external"),
                    is_custom=False,
                )
                db.add(new_img_record)
                anime.images.append(new_img_record)

        # 4. Franchise Watch Order & Relations
        if not anime.is_custom:
            try:
                relations_list = []
                seen_rel_keys = set()
                if anime.anilist_id:
                    al_extra = await anilist_client.get_relations_and_airing(anime.anilist_id)
                    al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                    for edge in al_edges:
                        node = edge.get("node") or {}
                        if not node or node.get("type") not in (None, "ANIME"):
                            continue
                        t_obj = node.get("title") or {}
                        rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                        rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                        al_id = node.get("id")
                        c_obj = node.get("coverImage") or {}
                        avg_sc = node.get("averageScore")
                        key = (rel_type.upper(), al_id or rel_title.lower())
                        if key not in seen_rel_keys:
                            seen_rel_keys.add(key)
                            relations_list.append({
                                "relation": rel_type,
                                "title": rel_title,
                                "anilist_id": al_id,
                                "mal_id": node.get("idMal"),
                                "type": node.get("format"),
                                "status": node.get("status"),
                                "season_year": node.get("seasonYear"),
                                "episodes": node.get("episodes"),
                                "avg_score": round(avg_sc / 10.0, 1) if avg_sc else None,
                                "cover_image": c_obj.get("large") or c_obj.get("medium"),
                                "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                            })
                if anime.mal_id:
                    j_rels = await jikan_client.get_relations(anime.mal_id)
                    for r in (j_rels or []):
                        rel_type = r.get("relation", "Related")
                        for entry in r.get("entry", []):
                            mal_rel_id = entry.get("mal_id")
                            if mal_rel_id and not any(x.get("mal_id") == mal_rel_id for x in relations_list):
                                relations_list.append({
                                    "relation": rel_type,
                                    "title": entry.get("name", "Unknown"),
                                    "mal_id": mal_rel_id,
                                    "type": entry.get("type"),
                                    "url": entry.get("url"),
                                })
                if relations_list:
                    anime.relations_json = json.dumps(relations_list)
            except Exception as rel_err:
                logger.warning(f"Relations build error during catch_everything: {rel_err}")

        # 5. Download and cache all images into storage (Cover, Banner, Stills, Characters, Voice Actors)
        async with httpx.AsyncClient(timeout=20.0, follow_redirects=True) as http_client:
            # Large Cover
            if anime.cover_image_large and not is_already_cached(anime.cover_image_large, public_base):
                new_cover = await cache_image_asset(anime.cover_image_large, f"covers/{anime.id}_large.jpg", provider, http_client)
                if new_cover:
                    anime.cover_image_large = new_cover

            # Medium Cover
            if anime.cover_image_medium and not is_already_cached(anime.cover_image_medium, public_base):
                if anime.cover_image_medium == anime.cover_image_large:
                    anime.cover_image_medium = anime.cover_image_large
                else:
                    new_med = await cache_image_asset(anime.cover_image_medium, f"covers/{anime.id}_medium.jpg", provider, http_client)
                    if new_med:
                        anime.cover_image_medium = new_med

            # Banner
            if anime.banner_image and not is_already_cached(anime.banner_image, public_base):
                new_banner = await cache_image_asset(anime.banner_image, f"banners/{anime.id}.jpg", provider, http_client)
                if new_banner:
                    anime.banner_image = new_banner

            # Characters & Voice Actors (top 30)
            for char in (anime.characters or [])[:30]:
                if char.image_url and not is_already_cached(char.image_url, public_base):
                    new_c_url = await cache_image_asset(char.image_url, f"characters/{char.id}.jpg", provider, http_client)
                    if new_c_url:
                        char.image_url = new_c_url
                        db.add(char)
                for va in (char.voice_actors or []):
                    if va.image_url and not is_already_cached(va.image_url, public_base):
                        new_va_url = await cache_image_asset(va.image_url, f"voice_actors/{va.id}.jpg", provider, http_client)
                        if new_va_url:
                            va.image_url = new_va_url
                            db.add(va)

            # Stills in anime_images
            for img in (anime.images or []):
                if img.image_url and not is_already_cached(img.image_url, public_base):
                    img_hash = hashlib.md5(img.image_url.encode("utf-8")).hexdigest()[:12]
                    new_img_url = await cache_image_asset(img.image_url, f"stills/{anime.id}_{img_hash}.jpg", provider, http_client)
                    if new_img_url:
                        img.image_url = new_img_url
                        db.add(img)

        anime.fetched_at = datetime.utcnow()
        db.add(anime)
        await db.commit()

        # Invalidate public Redis cache for this anime
        await cache_service.delete(f"anime_ext:{anime.id}")
        await cache_service.delete(f"anime_ext:{anime.id}", f"anime_detail:{anime.id}")

        cache_status = await AnimeService.get_cache_status(db, anime.id)
        latency_ms = (time.perf_counter() - t0) * 1000
        SourceLogger.log_local_query(
            action="catch_everything",
            item_identifier=f"anime:{anime.id}",
            latency_ms=round(latency_ms, 2),
            request_meta={
                "title": anime.title_english or anime.title_romaji,
                "is_fully_cached": cache_status.get("is_fully_cached"),
                "covers_cached": cache_status.get("covers_cached"),
                "banner_cached": cache_status.get("banner_cached"),
                "episodes_count": cache_status.get("episodes_count"),
                "characters_count": cache_status.get("characters_count"),
            },
        )

        return cache_status

    @staticmethod
    async def backfill_relations(db: AsyncSession, limit: int = 50) -> Dict[str, Any]:
        """Backfill relations_json for catalog titles that currently lack franchise relations."""
        from app.services.sync.anilist_client import anilist_client
        stmt = (
            select(Anime)
            .where(Anime.relations_json.is_(None), Anime.anilist_id.is_not(None), Anime.is_custom.is_(False))
            .order_by(desc(Anime.popularity))
            .limit(limit)
        )
        res = await db.execute(stmt)
        candidates = res.scalars().all()
        scanned = len(candidates)
        filled = 0

        for anime in candidates:
            try:
                al_extra = await anilist_client.get_relations_and_airing(anime.anilist_id)
                al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                rels = []
                seen = set()
                for edge in al_edges:
                    node = edge.get("node") or {}
                    if not node or node.get("type") not in (None, "ANIME"):
                        continue
                    t_obj = node.get("title") or {}
                    rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                    rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                    al_id = node.get("id")
                    key = (rel_type.upper(), al_id or rel_title.lower())
                    if key in seen:
                        continue
                    seen.add(key)
                    upper_rel = rel_type.upper()
                    weight = -2 if "PREQUEL" in upper_rel else (-1 if "PARENT" in upper_rel else (2 if "SEQUEL" in upper_rel else (1 if "SIDE" in upper_rel or "SPIN" in upper_rel else (3 if "SUMMARY" in upper_rel or "COMPILATION" in upper_rel else 4))))
                    is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])
                    rels.append({
                        "relation": rel_type,
                        "title": rel_title,
                        "anilist_id": al_id,
                        "mal_id": node.get("idMal"),
                        "type": node.get("format"),
                        "status": node.get("status"),
                        "season_year": node.get("seasonYear"),
                        "episodes": node.get("episodes"),
                        "avg_score": round(node.get("averageScore") / 10.0, 1) if node.get("averageScore") else None,
                        "cover_image": (node.get("coverImage") or {}).get("large") or (node.get("coverImage") or {}).get("medium"),
                        "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                        "story_order_weight": weight,
                        "is_canon": is_canon,
                    })
                if rels:
                    anime.relations_json = json.dumps(rels)
                    db.add(anime)
                    filled += 1
            except Exception as e:
                logger.warning(f"Error backfilling relations for anime {anime.id}: {e}")

        if filled > 0:
            await db.commit()

        return {"scanned": scanned, "filled": filled}

    @staticmethod
    async def refresh_dynamic_metrics(db: AsyncSession, anime_id: int) -> Dict[str, Any]:
        """
        Lightweight fast dynamic metrics refresh:
        Refreshes live scores, popularity, trending rank, IMDb ratings, and broadcast schedules
        WITHOUT touching or re-downloading any media assets.
        """
        stmt = select(Anime).where(Anime.id == anime_id)
        res = await db.execute(stmt)
        anime = res.scalars().first()
        if not anime:
            raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")

        # 1. Fetch fresh scores from AniList
        if anime.anilist_id and not anime.is_custom:
            try:
                al_data = await anilist_client.get_anime_by_id(anime.anilist_id)
                if al_data:
                    avg_sc = al_data.get("averageScore")
                    if avg_sc:
                        anime.avg_score = avg_sc / 10.0
                    anime.popularity = al_data.get("popularity") or anime.popularity
                    anime.trending = al_data.get("trending") or anime.trending
                    anime.status = al_data.get("status") or anime.status
                    anime.episodes = al_data.get("episodes") or anime.episodes
            except Exception as al_err:
                logger.warning(f"Failed AniList dynamic refresh for {anime.id}: {al_err}")

        # 2. Fetch fresh IMDb rating & votes
        if not anime.is_custom:
            try:
                search_title = anime.title_english or anime.title_romaji
                imdb_info = await imdb_client.get_imdb_details(search_title, anime.season_year)
                if isinstance(imdb_info, dict):
                    if imdb_info.get("imdb_id"):
                        anime.imdb_id = imdb_info["imdb_id"]
                    if imdb_info.get("imdb_rating") is not None:
                        anime.imdb_rating = imdb_info["imdb_rating"]
                    if imdb_info.get("imdb_votes"):
                        anime.imdb_votes = imdb_info["imdb_votes"]
            except Exception as imdb_err:
                logger.warning(f"Failed IMDb dynamic refresh for {anime.id}: {imdb_err}")

        # 3. If currently releasing, check for new episode releases
        if anime.status == "RELEASING":
            try:
                await AnimeService.get_episodes(db=db, anime_id=anime.id, force_refresh=True)
            except Exception:
                pass

        anime.fetched_at = datetime.utcnow()
        db.add(anime)
        await db.commit()

        await cache_service.delete(f"anime_ext:{anime.id}", f"anime_detail:{anime.id}")

        return await AnimeService.get_cache_status(db, anime.id)

