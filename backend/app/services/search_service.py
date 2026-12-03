import asyncio
import difflib
import logging
import re
import time
from typing import Any, Awaitable, Callable, Dict, List, Optional, Tuple
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.config import settings
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.models.anime import Anime, AnimeGenre, AnimeStudio, AnimeTag
from app.models.audio_track import AnimeAudioTrack
from app.models.character import Character, VoiceActor
from app.models.streaming import StreamingLink
from app.models.admin import SearchTelemetry
from app.schemas.anime import AnimeListItem
from app.services.audio_streaming_service import normalize_language_name
from app.schemas.search import (
    QuickIndexItem,
    QuickIndexResponse,
    SearchDiscoveryResponse,
    SearchResponse,
    SearchSuggestion,
    VibeAnimeResult,
    VibeSearchRequest,
    VibeSearchResponse,
)
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.http_pool import http_pool
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)

_ANILIST_SORT_MAP: Dict[str, List[str]] = {
    "score": ["SCORE_DESC"],
    "trending": ["TRENDING_DESC"],
    "year": ["START_DATE_DESC"],
    "title": ["TITLE_ROMAJI"],
}

_LOCALIZED_GENRE_ALIASES: Dict[str, str] = {
    # Japanese
    "アクション": "Action",
    "アドベンチャー": "Adventure",
    "冒険": "Adventure",
    "コメディ": "Comedy",
    "ドラマ": "Drama",
    "エッチ": "Ecchi",
    "ファンタジー": "Fantasy",
    "ホラー": "Horror",
    "魔法少女": "Mahou Shoujo",
    "メカ": "Mecha",
    "ロボット": "Mecha",
    "音楽": "Music",
    "ミステリー": "Mystery",
    "心理": "Psychological",
    "恋愛": "Romance",
    "ロマンス": "Romance",
    "sf": "Sci-Fi",
    "サイエンスフィクション": "Sci-Fi",
    "日常": "Slice of Life",
    "スポーツ": "Sports",
    "超常現象": "Supernatural",
    "スリラー": "Thriller",
    # Spanish
    "acción": "Action",
    "accion": "Action",
    "aventura": "Adventure",
    "comedia": "Comedy",
    "fantasía": "Fantasy",
    "fantasia": "Fantasy",
    "terror": "Horror",
    "chicas mágicas": "Mahou Shoujo",
    "chicas magicas": "Mahou Shoujo",
    "música": "Music",
    "musica": "Music",
    "misterio": "Mystery",
    "psicológico": "Psychological",
    "psicologico": "Psychological",
    "ciencia ficción": "Sci-Fi",
    "ciencia ficcion": "Sci-Fi",
    "recuentos de la vida": "Slice of Life",
    "deportes": "Sports",
    "sobrenatural": "Supernatural",
    "suspense": "Thriller",
    # Portuguese
    "ação": "Action",
    "acao": "Action",
    "comédia": "Comedy",
    "garota mágica": "Mahou Shoujo",
    "garota magica": "Mahou Shoujo",
    "mistério": "Mystery",
    "ficção científica": "Sci-Fi",
    "ficcao cientifica": "Sci-Fi",
    "cotidiano": "Slice of Life",
    "esportes": "Sports",
    # French
    "aventure": "Adventure",
    "comédie": "Comedy",
    "comedie": "Comedy",
    "drame": "Drama",
    "fantaisie": "Fantasy",
    "horreur": "Horror",
    "magical girl": "Mahou Shoujo",
    "musique": "Music",
    "mystère": "Mystery",
    "mystere": "Mystery",
    "psychologique": "Psychological",
    "science-fiction": "Sci-Fi",
    "science fiction": "Sci-Fi",
    "tranche de vie": "Slice of Life",
    "sport": "Sports",
    "surnaturel": "Supernatural",
    # Hindi
    "एक्शन": "Action",
    "रोमांच": "Adventure",
    "कॉमेडी": "Comedy",
    "ड्रामा": "Drama",
    "एच्ची": "Ecchi",
    "फ़ैंटेसी": "Fantasy",
    "फैंटेसी": "Fantasy",
    "हॉरर": "Horror",
    "जादुई लड़की": "Mahou Shoujo",
    "मेका": "Mecha",
    "संगीत": "Music",
    "रहस्य": "Mystery",
    "मनोवैज्ञानिक": "Psychological",
    "रोमांस": "Romance",
    "साइ-फ़ाई": "Sci-Fi",
    "साइ-फाई": "Sci-Fi",
    "स्लाइस ऑफ़ लाइफ़": "Slice of Life",
    "खेल": "Sports",
    "अलौकिक": "Supernatural",
    "थ्रिलर": "Thriller",
}

_search_semaphore = asyncio.Semaphore(15)
_quick_index_cache_key = "catalog:quick_search_index"


def _escape_like(val: str, escape_char: str = "\\") -> str:
    """Escape SQL LIKE wildcards (% and _) to prevent wildcard denial-of-service scans."""
    return (
        val.replace(escape_char, escape_char * 2)
        .replace("%", f"{escape_char}%")
        .replace("_", f"{escape_char}_")
    )


def _sanitize_fts_query(val: str) -> str:
    """Sanitize user query string into safe SQLite FTS5 prefix match tokens."""
    cleaned = re.sub(r'[^\w\s]', ' ', val).strip()
    tokens = [t for t in cleaned.split() if t]
    if not tokens:
        return ""
    return " ".join(f'"{t}"*' for t in tokens[:10])


_search_write_lock = asyncio.Lock()
_bg_search_tasks: set[asyncio.Task] = set()
_bg_search_cooldowns: Dict[str, float] = {}


def _schedule_bg_search_task(
    cache_key: str,
    *,
    query: Optional[str],
    page: int,
    per_page: int,
    genre: Optional[str],
    parsed_genres: List[str],
    tag: Optional[str],
    format: Optional[str],
    status: Optional[str],
    season: Optional[str],
    min_score: Optional[float],
    year: Optional[int],
    sort: str,
) -> bool:
    if getattr(settings, "APP_ENV", "").lower() == "test":
        return False
    if upstream_request_manager.is_source_congested("anilist") and upstream_request_manager.is_source_congested("kitsu"):
        return False
    now = time.monotonic()
    last = _bg_search_cooldowns.get(cache_key)
    if last is not None and (now - last) < 120.0:
        return False
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        return False

    if len(_bg_search_cooldowns) > 1024:
        cutoff = now - 120.0
        for k in [k for k, ts in _bg_search_cooldowns.items() if ts < cutoff][:512]:
            _bg_search_cooldowns.pop(k, None)

    _bg_search_cooldowns[cache_key] = now

    async def _runner() -> None:
        try:
            async with async_session_factory() as bg_db:
                await SearchService._fetch_and_sync_remote(
                    db=bg_db,
                    query=query,
                    page=page,
                    per_page=per_page,
                    genre=genre,
                    parsed_genres=parsed_genres,
                    tag=tag,
                    format=format,
                    status=status,
                    season=season,
                    min_score=min_score,
                    year=year,
                    sort=sort,
                    priority=RequestPriority.BACKGROUND,
                )
        except Exception as exc:
            logger.debug("Background search sync skipped/failed: %s", exc)

    task = loop.create_task(_runner())
    _bg_search_tasks.add(task)
    task.add_done_callback(_bg_search_tasks.discard)
    return True


class SearchService:
    @staticmethod
    def _resolve_anilist_sort(sort: str, has_query: bool) -> List[str]:
        if sort in _ANILIST_SORT_MAP:
            return _ANILIST_SORT_MAP[sort]
        return ["SEARCH_MATCH"] if has_query else ["POPULARITY_DESC"]

    @staticmethod
    async def _upsert_remote_batch(
        db: AsyncSession,
        remote_items: List[Dict[str, Any]],
        upsert_fn: Callable[..., Awaitable[Anime]],
    ) -> List[int]:
        """Persist remote search results individually via savepoints so one bad row does not abort the batch."""
        synced_ids: List[int] = []
        async with _search_write_lock:
            for item in remote_items:
                for attempt in range(3):
                    try:
                        async with db.begin_nested():
                            anime = await upsert_fn(db, item, commit=False)
                        if anime.id and anime.id not in synced_ids:
                            synced_ids.append(anime.id)
                        break
                    except Exception as e:
                        if "database is locked" in str(e).lower() and attempt < 2:
                            await asyncio.sleep(0.15 * (attempt + 1))
                            continue
                        logger.warning(f"Failed to upsert search result anime into DB: {e}")
                        break

            if synced_ids:
                try:
                    await db.commit()
                except Exception as e:
                    await db.rollback()
                    logger.warning(f"Failed to commit synced search results: {e}")
                    return []
        return synced_ids

    @staticmethod
    async def _fetch_and_sync_remote(
        db: AsyncSession,
        query: Optional[str],
        page: int,
        per_page: int,
        genre: Optional[str],
        parsed_genres: List[str],
        tag: Optional[str],
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
        sort: str,
        include_tags: Optional[List[str]] = None,
        exclude_tags: Optional[List[str]] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Tuple[List[int], bool]:
        """Query remote anime providers in priority order: AniList -> Jikan -> Kitsu."""
        clean_query = query.strip() if query and query.strip() else None
        is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"

        # Negative caching check for repeated zero-result queries to prevent upstream exhaustion (VULN-05)
        miss_cache_key = f"search_miss:{clean_query}:{page}" if clean_query else None
        if miss_cache_key:
            try:
                cached_miss = await cache_service.get_raw(miss_cache_key)
                if cached_miss == "1":
                    return [], False
            except Exception:
                pass

        # 1. Primary provider: AniList GraphQL
        try:
            if not http_pool.breaker("anilist").is_open and not upstream_request_manager.is_source_congested("anilist"):
                anilist_items, has_next = await asyncio.wait_for(
                    anilist_client.get_catalog_page(
                        search=clean_query,
                        genre=genre,
                        genres=parsed_genres or None,
                        tag=tag,
                        tag_in=include_tags or None,
                        tag_not_in=exclude_tags or None,
                        format=format,
                        status=status,
                        season=season,
                        season_year=year,
                        min_score=min_score,
                        sort=SearchService._resolve_anilist_sort(sort, bool(clean_query)),
                        page=page,
                        per_page=per_page,
                        priority=priority,
                    ),
                    timeout=3.0,
                )
                if anilist_items:
                    synced_ids = await SearchService._upsert_remote_batch(
                        db, anilist_items, AnimeService.upsert_from_anilist
                    )
                    return synced_ids, has_next
            else:
                logger.info("AniList circuit breaker/queue congested; failing fast to secondary provider.")
        except Exception as e:
            logger.warning(f"AniList search enrichment failed: {e}")

        # 2. Secondary fallback: Jikan (MyAnimeList) — skip in prod when JIKAN_ENABLED=False
        try:
            jikan_allowed = is_test_env or jikan_client.is_enabled
            if jikan_allowed and not http_pool.breaker("jikan").is_open and not upstream_request_manager.is_source_congested("jikan"):
                jikan_items, has_next = await asyncio.wait_for(
                    jikan_client.search_anime(
                        query=clean_query,
                        page=page,
                        per_page=per_page,
                        format=format,
                        status=status,
                        min_score=min_score,
                        sort=sort,
                    ),
                    timeout=3.0,
                )
                if jikan_items:
                    synced_ids = await SearchService._upsert_remote_batch(
                        db, jikan_items, AnimeService.upsert_from_provider
                    )
                    return synced_ids, has_next
            elif jikan_allowed:
                logger.info("Jikan circuit breaker is open; failing fast to tertiary provider.")
        except Exception as e:
            logger.warning(f"Jikan search fallback failed: {e}")

        # 3. Tertiary fallback: Kitsu
        try:
            if not http_pool.breaker("kitsu").is_open and not upstream_request_manager.is_source_congested("kitsu"):
                kitsu_items, has_next = await asyncio.wait_for(
                    kitsu_client.search_anime(
                        query=clean_query,
                        page=page,
                        per_page=per_page,
                        format=format,
                        status=status,
                        season=season,
                        year=year,
                    ),
                    timeout=3.0,
                )
                if kitsu_items:
                    synced_ids = await SearchService._upsert_remote_batch(
                        db, kitsu_items, AnimeService.upsert_from_provider
                    )
                    return synced_ids, has_next
            else:
                logger.info("Kitsu circuit breaker is open; all remote providers exhausted.")
        except Exception as e:
            logger.warning(f"Kitsu search fallback failed: {e}")

        # Store negative cache on zero-match misses
        if miss_cache_key:
            try:
                await cache_service.set_raw(miss_cache_key, "1", ttl_seconds=300)
            except Exception:
                pass

        return [], False

    @staticmethod
    def _matches_remote_fallback_filters(
        anime: Anime,
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
    ) -> bool:
        """Filter out fallback items whose known metadata explicitly conflicts with active filters."""
        if format and anime.format and anime.format.upper() != format.upper():
            return False
        if status and anime.status and anime.status.upper() != status.upper():
            return False
        if season and anime.season and anime.season.upper() != season.upper():
            return False
        if year is not None and anime.season_year is not None and anime.season_year != year:
            return False
        if min_score is not None and anime.avg_score is not None and anime.avg_score < min_score:
            return False
        return True

    @staticmethod
    async def get_quick_index(db: AsyncSession, limit: int = 1200) -> QuickIndexResponse:
        """Return a lightweight in-memory catalog index of top popular anime for 0ms client-side search."""
        try:
            cached = await cache_service.get_json(_quick_index_cache_key)
            if cached:
                return QuickIndexResponse(**cached)
        except Exception:
            pass

        async with _search_semaphore:
            stmt = (
                select(
                    Anime.id,
                    Anime.anilist_id,
                    Anime.title_romaji,
                    Anime.title_english,
                    Anime.cover_image_medium,
                    Anime.cover_image_large,
                    Anime.format,
                    Anime.season_year,
                    Anime.avg_score,
                )
                .where(Anime.is_deleted.is_(False))
                .order_by(desc(Anime.popularity))
                .limit(limit)
            )
            rows = (await db.execute(stmt)).all()
            anime_ids = [r.id for r in rows]
            genres_by_id: Dict[int, List[str]] = {}
            if anime_ids:
                g_rows = (
                    await db.execute(
                        select(AnimeGenre.anime_id, AnimeGenre.genre).where(
                            AnimeGenre.anime_id.in_(anime_ids)
                        )
                    )
                ).all()
                for aid, g_name in g_rows:
                    genres_by_id.setdefault(aid, []).append(g_name)

            items = [
                QuickIndexItem(
                    id=r.id,
                    anilist_id=r.anilist_id,
                    title_romaji=r.title_romaji,
                    title_english=r.title_english,
                    cover_image_medium=r.cover_image_medium,
                    cover_image_large=r.cover_image_large,
                    format=r.format,
                    season_year=r.season_year,
                    avg_score=r.avg_score,
                    genres=genres_by_id.get(r.id, []),
                )
                for r in rows
            ]
            resp = QuickIndexResponse(items=items, total=len(items))
            try:
                await cache_service.set_json(_quick_index_cache_key, resp.model_dump(mode="json"), ttl_seconds=300)
            except Exception:
                pass
            return resp

    @staticmethod
    def _apply_catalog_filters(
        stmt: Any,
        *,
        parsed_genres: List[str],
        genre: Optional[str],
        tag: Optional[str],
        include_tags: Optional[List[str]] = None,
        exclude_tags: Optional[List[str]] = None,
        tag_mode: str = "and",
        min_tag_rank: Optional[int] = None,
        audio_languages: Optional[List[str]] = None,
        platforms: Optional[List[str]] = None,
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
    ) -> Any:
        if parsed_genres:
            for g in parsed_genres:
                stmt = stmt.where(Anime.genres.any(AnimeGenre.genre.ilike(f"%{_escape_like(g)}%", escape="\\")))
        elif genre and genre.strip():
            stmt = stmt.where(Anime.genres.any(AnimeGenre.genre.ilike(f"%{_escape_like(genre.strip())}%", escape="\\")))

        def _tag_predicate(t_val: str):
            cond = AnimeTag.name.ilike(f"%{_escape_like(t_val)}%", escape="\\")
            if min_tag_rank is not None:
                return Anime.tags.any((cond) & ((AnimeTag.rank >= min_tag_rank) | AnimeTag.rank.is_(None)))
            return Anime.tags.any(cond)

        if include_tags:
            if tag_mode == "or":
                stmt = stmt.where(or_(*[_tag_predicate(t) for t in include_tags]))
            else:
                for t in include_tags:
                    stmt = stmt.where(_tag_predicate(t))
        elif tag and tag.strip():
            stmt = stmt.where(_tag_predicate(tag.strip()))

        if exclude_tags:
            for t in exclude_tags:
                stmt = stmt.where(~Anime.tags.any(AnimeTag.name.ilike(f"%{_escape_like(t)}%", escape="\\")))

        if audio_languages:
            lang_clauses = []
            for raw_l in audio_languages:
                norm_l = normalize_language_name(raw_l) or raw_l.strip()
                escaped = f"%{_escape_like(norm_l)}%"
                lang_clauses.append(
                    or_(
                        Anime.audio_tracks.any(AnimeAudioTrack.language.ilike(norm_l, escape="\\")),
                        Anime.characters.any(
                            Character.voice_actors.any(VoiceActor.language.ilike(norm_l, escape="\\"))
                        ),
                        Anime.streaming_links.any(StreamingLink.audio_languages_csv.ilike(escaped, escape="\\")),
                    )
                )
            stmt = stmt.where(or_(*lang_clauses))

        if platforms:
            plat_clauses = [
                Anime.streaming_links.any(StreamingLink.site.ilike(f"%{_escape_like(p)}%", escape="\\"))
                for p in platforms
            ]
            stmt = stmt.where(or_(*plat_clauses))

        if format:
            stmt = stmt.where(Anime.format == format.upper())
        if status:
            stmt = stmt.where(Anime.status == status.upper())
        if season:
            stmt = stmt.where(Anime.season == season.upper())
        if min_score is not None:
            stmt = stmt.where(Anime.avg_score >= min_score)
        if year is not None:
            stmt = stmt.where(Anime.season_year == year)
        return stmt

    @staticmethod
    async def _resolve_localized_or_fuzzy_taxonomy(
        db: AsyncSession,
        clean_query: str,
    ) -> Tuple[Optional[str], Optional[str]]:
        """Resolve localized genre names or typo-tolerant genre/tag matches from DB metadata."""
        q_lower = clean_query.strip().lower()
        if not q_lower:
            return None, None

        alias_genre = _LOCALIZED_GENRE_ALIASES.get(q_lower)
        if alias_genre:
            return alias_genre, None

        if len(q_lower) < 4:
            return None, None

        # Check 1-edit-distance against localized aliases (len >= 5)
        if len(q_lower) >= 5:
            alias_hits = difflib.get_close_matches(
                q_lower,
                [k for k in _LOCALIZED_GENRE_ALIASES if len(k) >= 5],
                n=1,
                cutoff=0.80,
            )
            if alias_hits:
                return _LOCALIZED_GENRE_ALIASES[alias_hits[0]], None

        # Check DB distinct genres
        g_rows = (await db.execute(select(AnimeGenre.genre).distinct())).scalars().all()
        g_map = {g.lower(): g for g in g_rows if g}
        g_hits = difflib.get_close_matches(q_lower, list(g_map.keys()), n=1, cutoff=0.75)
        if g_hits:
            return g_map[g_hits[0]], None

        # Check DB distinct tags
        t_rows = (await db.execute(select(AnimeTag.name).distinct())).scalars().all()
        t_map = {t.lower(): t for t in t_rows if t}
        t_hits = difflib.get_close_matches(q_lower, list(t_map.keys()), n=1, cutoff=0.78)
        if t_hits:
            return None, t_map[t_hits[0]]

        return None, None

    @staticmethod
    async def _fuzzy_title_match_ids(
        db: AsyncSession,
        clean_query: str,
        limit: int = 40,
    ) -> List[int]:
        """Bounded fuzzy fallback for misspelled title queries (>= 4 chars)."""
        q_lower = clean_query.strip().lower()
        if len(q_lower) < 4:
            return []

        rows = (
            await db.execute(
                select(Anime.id, Anime.title_romaji, Anime.title_english)
                .where(Anime.is_deleted.is_(False))
                .order_by(desc(Anime.popularity))
                .limit(1500)
            )
        ).all()

        scored: List[Tuple[float, int]] = []
        for aid, romaji, english in rows:
            best_ratio = 0.0
            for title in (romaji, english):
                if not title:
                    continue
                t_lower = title.lower()
                if abs(len(t_lower) - len(q_lower)) <= 4:
                    best_ratio = max(best_ratio, difflib.SequenceMatcher(None, q_lower, t_lower).ratio())
                for tok in re.split(r"[\s:\-–—/]+", t_lower):
                    if len(tok) < 4 or abs(len(tok) - len(q_lower)) > 3:
                        continue
                    best_ratio = max(best_ratio, difflib.SequenceMatcher(None, q_lower, tok).ratio())
            if best_ratio >= 0.78:
                scored.append((best_ratio, aid))

        scored.sort(key=lambda pair: pair[0], reverse=True)
        return [aid for _, aid in scored[:limit]]

    @staticmethod
    async def search(
        db: AsyncSession,
        query: Optional[str] = None,
        page: int = 1,
        per_page: int = 20,
        genre: Optional[str] = None,
        genres: Optional[str] = None,
        tag: Optional[str] = None,
        include_tags: Optional[str] = None,
        exclude_tags: Optional[str] = None,
        tag_mode: str = "and",
        min_tag_rank: Optional[int] = None,
        audio_languages: Optional[str] = None,
        platforms: Optional[str] = None,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        min_score: Optional[float] = None,
        year: Optional[int] = None,
        sort: str = "popularity",
    ) -> SearchResponse:
        """Search anime across local DB and remote providers (AniList, Jikan, Kitsu) with anti-DDoS concurrency guards."""
        t0 = time.perf_counter()
        clean_query = query.strip()[:60] if query and query.strip() else None
        cache_key = (
            f"catalog:search_cache:{clean_query}:{page}:{per_page}:{genre}:{genres}:{tag}:"
            f"{include_tags}:{exclude_tags}:{tag_mode}:{min_tag_rank}:{audio_languages}:{platforms}:"
            f"{format}:{status}:{season}:{min_score}:{year}:{sort}"
        )
        try:
            cached_result = await cache_service.get_json(cache_key)
            if cached_result:
                latency_ms = (time.perf_counter() - t0) * 1000
                SourceLogger.log_local_query(
                    action="cache_search",
                    item_identifier=f"query:{clean_query or 'all'}",
                    latency_ms=round(latency_ms, 2),
                    request_meta={"page": page, "cached": True, "sort": sort},
                )
                return SearchResponse(**cached_result)
        except Exception:
            pass

        async with _search_semaphore:
            base_stmt = (
                select(Anime)
                .where(Anime.is_deleted.is_(False))
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.streaming_links),
                    selectinload(Anime.audio_tracks),
                )
            )

            if clean_query:
                term = f"%{_escape_like(clean_query)}%"
                fts_ids: List[int] = []
                fts_query = _sanitize_fts_query(clean_query)
                is_sqlite = False
                try:
                    bind = db.get_bind()
                    is_sqlite = getattr(getattr(bind, "dialect", None), "name", "") == "sqlite"
                except Exception:
                    is_sqlite = False
                if fts_query and is_sqlite:
                    try:
                        from sqlalchemy import text
                        fts_stmt = text(
                            "SELECT anime_id FROM anime_fts WHERE anime_fts MATCH :query LIMIT 120"
                        )
                        fts_res = await db.execute(fts_stmt, {"query": fts_query})
                        fts_ids = [row[0] for row in fts_res.fetchall()]
                    except Exception:
                        fts_ids = []

                if fts_ids:
                    base_stmt = base_stmt.where(
                        or_(
                            Anime.id.in_(fts_ids),
                            Anime.genres.any(AnimeGenre.genre.ilike(term, escape="\\")),
                            Anime.tags.any(AnimeTag.name.ilike(term, escape="\\")),
                        )
                    )
                else:
                    base_stmt = base_stmt.where(
                        or_(
                            Anime.title_romaji.ilike(term, escape="\\"),
                            Anime.title_english.ilike(term, escape="\\"),
                            Anime.title_native.ilike(term, escape="\\"),
                            Anime.synonyms_json.ilike(term, escape="\\"),
                            Anime.genres.any(AnimeGenre.genre.ilike(term, escape="\\")),
                            Anime.tags.any(AnimeTag.name.ilike(term, escape="\\")),
                        )
                    )

            parsed_genres = [x.strip() for x in genres.split(",") if x.strip()][:5] if genres and genres.strip() else []
            parsed_include_tags = [x.strip() for x in include_tags.split(",") if x.strip()][:8] if include_tags and include_tags.strip() else []
            parsed_exclude_tags = [x.strip() for x in exclude_tags.split(",") if x.strip()][:8] if exclude_tags and exclude_tags.strip() else []
            parsed_languages = [x.strip() for x in audio_languages.split(",") if x.strip()][:6] if audio_languages and audio_languages.strip() else []
            parsed_platforms = [x.strip() for x in platforms.split(",") if x.strip()][:6] if platforms and platforms.strip() else []

            base_stmt = SearchService._apply_catalog_filters(
                base_stmt,
                parsed_genres=parsed_genres,
                genre=genre,
                tag=tag,
                include_tags=parsed_include_tags,
                exclude_tags=parsed_exclude_tags,
                tag_mode=tag_mode,
                min_tag_rank=min_tag_rank,
                audio_languages=parsed_languages,
                platforms=parsed_platforms,
                format=format,
                status=status,
                season=season,
                min_score=min_score,
                year=year,
            )

            sort_orders = {
                "score": desc(Anime.avg_score),
                "trending": desc(Anime.trending),
                "year": desc(Anime.season_year),
                "title": Anime.title_romaji.asc(),
            }
            order_clause = sort_orders.get(sort, desc(Anime.popularity))

            count_stmt = select(func.count()).select_from(base_stmt.subquery())
            count_res = await db.execute(count_stmt)
            total = count_res.scalar_one()

            offset = (page - 1) * per_page
            search_stmt = base_stmt.order_by(order_clause).offset(offset).limit(per_page)
            res = await db.execute(search_stmt)
            animes: List[Anime] = list(res.scalars().all())

            # Localized genre alias & fuzzy typo recovery when exact/FTS returns zero matches
            if clean_query and total == 0:
                resolved_genre, resolved_tag = await SearchService._resolve_localized_or_fuzzy_taxonomy(
                    db, clean_query
                )
                if resolved_genre or resolved_tag:
                    tax_stmt = (
                        select(Anime)
                        .where(Anime.is_deleted.is_(False))
                        .options(selectinload(Anime.genres))
                    )
                    if resolved_genre:
                        tax_stmt = tax_stmt.where(
                            Anime.genres.any(AnimeGenre.genre.ilike(resolved_genre, escape="\\"))
                        )
                    elif resolved_tag:
                        tax_stmt = tax_stmt.where(
                            Anime.tags.any(AnimeTag.name.ilike(resolved_tag, escape="\\"))
                        )
                    tax_stmt = SearchService._apply_catalog_filters(
                        tax_stmt,
                        parsed_genres=parsed_genres,
                        genre=genre,
                        tag=tag,
                        format=format,
                        status=status,
                        season=season,
                        min_score=min_score,
                        year=year,
                    )
                    count_stmt = select(func.count()).select_from(tax_stmt.subquery())
                    total = (await db.execute(count_stmt)).scalar_one()
                    search_stmt = tax_stmt.order_by(order_clause).offset(offset).limit(per_page)
                    animes = list((await db.execute(search_stmt)).scalars().all())

                if total == 0 and len(clean_query) >= 4:
                    fuzzy_ids = await SearchService._fuzzy_title_match_ids(db, clean_query)
                    if fuzzy_ids:
                        fuzzy_stmt = (
                            select(Anime)
                            .where(Anime.is_deleted.is_(False), Anime.id.in_(fuzzy_ids))
                            .options(selectinload(Anime.genres))
                        )
                        fuzzy_stmt = SearchService._apply_catalog_filters(
                            fuzzy_stmt,
                            parsed_genres=parsed_genres,
                            genre=genre,
                            tag=tag,
                            format=format,
                            status=status,
                            season=season,
                            min_score=min_score,
                            year=year,
                        )
                        count_stmt = select(func.count()).select_from(fuzzy_stmt.subquery())
                        total = (await db.execute(count_stmt)).scalar_one()
                        search_stmt = fuzzy_stmt.order_by(order_clause).offset(offset).limit(per_page)
                        animes = list((await db.execute(search_stmt)).scalars().all())

            remote_has_next = False
            bg_sync_scheduled = False
            is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
            if total == 0 or offset >= total or len(animes) < per_page:
                if not is_test_env and len(animes) > 0:
                    # DB-first: return local matches immediately and enrich missing matches asynchronously
                    if page == 1:
                        bg_sync_scheduled = _schedule_bg_search_task(
                            cache_key,
                            query=clean_query,
                            page=page,
                            per_page=per_page,
                            genre=genre,
                            parsed_genres=parsed_genres,
                            tag=tag,
                            format=format,
                            status=status,
                            season=season,
                            min_score=min_score,
                            year=year,
                            sort=sort,
                        )
                else:
                    synced_ids, remote_has_next = await SearchService._fetch_and_sync_remote(
                        db=db,
                        query=clean_query,
                        page=page,
                        per_page=per_page,
                        genre=genre,
                        parsed_genres=parsed_genres,
                        tag=tag,
                        format=format,
                        status=status,
                        season=season,
                        min_score=min_score,
                        year=year,
                        sort=sort,
                        include_tags=parsed_include_tags,
                        exclude_tags=parsed_exclude_tags,
                    )

                    # Re-execute SQL search after remote sync attempt to ensure fresh, attached instances
                    count_res = await db.execute(count_stmt)
                    total = count_res.scalar_one()
                    res = await db.execute(search_stmt)
                    animes = list(res.scalars().all())

                    if synced_ids:
                        # Preserve provider matches that matched via remote synonyms/aliases rather than SQL ILIKE
                        seen_ids = {a.id for a in animes}
                        missing_synced_ids = [aid for aid in synced_ids if aid not in seen_ids]
                        if (
                            missing_synced_ids
                            and len(animes) < per_page
                            and not parsed_include_tags
                            and not parsed_exclude_tags
                            and not parsed_languages
                            and not parsed_platforms
                        ):
                            synced_res = await db.execute(
                                select(Anime)
                                .where(Anime.id.in_(missing_synced_ids))
                                .options(
                                    selectinload(Anime.genres),
                                    selectinload(Anime.streaming_links),
                                    selectinload(Anime.audio_tracks),
                                )
                            )
                            by_id = {a.id: a for a in synced_res.scalars().all()}
                            for aid in missing_synced_ids:
                                candidate = by_id.get(aid)
                                if candidate and SearchService._matches_remote_fallback_filters(
                                    candidate, format=format, status=status, season=season, min_score=min_score, year=year
                                ):
                                    animes.append(candidate)
                                    seen_ids.add(candidate.id)
                                    if len(animes) >= per_page:
                                        break

                        total = max(total, offset + len(animes))

            total_pages = (total + per_page - 1) // per_page if total > 0 else 1
            has_next = (page < total_pages) or remote_has_next

            response = SearchResponse(
                query=clean_query or "",
                items=[AnimeService._to_list_item(a) for a in animes],
                total=total,
                page=page,
                per_page=per_page,
                total_pages=total_pages,
                has_next=has_next,
            )
            if bg_sync_scheduled:
                object.__setattr__(response, "_bg_sync_scheduled", True)
            if len(animes) > 0:
                try:
                    await cache_service.set_json(cache_key, response.model_dump(mode="json"), ttl_seconds=60)
                except Exception:
                    pass

            latency_ms = (time.perf_counter() - t0) * 1000
            SourceLogger.log_local_query(
                action="db_search",
                item_identifier=f"query:{clean_query or 'all'}",
                latency_ms=round(latency_ms, 2),
                request_meta={
                    "page": page,
                    "per_page": per_page,
                    "total": total,
                    "matches": len(animes),
                    "sort": sort,
                    "genre": genre or genres,
                },
            )

            return response

    @staticmethod
    async def get_suggestions(db: AsyncSession, query: str, limit: int = 5) -> List[SearchSuggestion]:
        """Fast autocomplete suggestions using local DB with in-memory caching and fallback."""
        t0 = time.perf_counter()
        if not query or len(query.strip()) < 2:
            return []

        clean_query = query.strip()[:60]
        cache_key = f"catalog:sugg_cache:{clean_query}:{limit}"
        try:
            cached = await cache_service.get_json(cache_key)
            if cached:
                latency_ms = (time.perf_counter() - t0) * 1000
                SourceLogger.log_local_query(
                    action="cache_autocomplete",
                    item_identifier=f"sugg:{clean_query}",
                    latency_ms=round(latency_ms, 2),
                    request_meta={"limit": limit, "cached": True},
                )
                return [SearchSuggestion(**item) for item in cached]
        except Exception:
            pass

        term = f"%{_escape_like(clean_query)}%"
        stmt = (
            select(Anime)
            .where(
                Anime.is_deleted.is_(False),
                or_(
                    Anime.title_romaji.ilike(term, escape="\\"),
                    Anime.title_english.ilike(term, escape="\\"),
                    Anime.synonyms_json.ilike(term, escape="\\"),
                ),
            )
            .order_by(desc(Anime.popularity))
            .limit(limit)
        )
        res = await db.execute(stmt)
        animes: List[Anime] = list(res.scalars().all())

        if len(animes) == 0:
            synced_ids: List[int] = []
            try:
                remote_items = await anilist_client.search(clean_query, page=1, per_page=limit)
                if remote_items:
                    synced_ids = await SearchService._upsert_remote_batch(
                        db, remote_items, AnimeService.upsert_from_anilist
                    )
            except Exception as e:
                logger.debug(f"AniList suggestions fallback failed for '{clean_query}': {e}")

            if not synced_ids:
                try:
                    jikan_items, _ = await jikan_client.search_anime(
                        query=clean_query, page=1, per_page=limit
                    )
                    if jikan_items:
                        synced_ids = await SearchService._upsert_remote_batch(
                            db, jikan_items, AnimeService.upsert_from_provider
                        )
                except Exception as e:
                    logger.debug(f"Jikan suggestions fallback failed for '{clean_query}': {e}")

            if synced_ids:
                missing_ids = synced_ids
                extra_res = await db.execute(
                    select(Anime).where(Anime.id.in_(missing_ids), Anime.is_deleted.is_(False))
                )
                animes = list(extra_res.scalars().all())

        results = [
            SearchSuggestion(
                id=a.id,
                anilist_id=a.anilist_id,
                title_romaji=a.title_romaji,
                title_english=a.title_english,
                cover_image_medium=a.cover_image_medium,
                format=a.format,
                season_year=a.season_year,
            )
            for a in animes[:limit]
        ]
        if results:
            try:
                await cache_service.set_json(cache_key, [r.model_dump(mode="json") for r in results], ttl_seconds=180)
            except Exception:
                pass

        latency_ms = (time.perf_counter() - t0) * 1000
        SourceLogger.log_local_query(
            action="db_autocomplete",
            item_identifier=f"sugg:{clean_query}",
            latency_ms=round(latency_ms, 2),
            request_meta={"limit": limit, "count": len(results)},
        )

        return results

    @staticmethod
    async def get_discovery_metadata(db: AsyncSession) -> SearchDiscoveryResponse:
        """Aggregate trending search terms, top genres, and popular tags from live DB records."""
        trending_terms: List[str] = []
        seen_terms: set[str] = set()

        # 1. Top recent non-empty search telemetry queries that produced results
        telemetry_res = await db.execute(
            select(SearchTelemetry.query, func.count(SearchTelemetry.id).label("cnt"))
            .where(SearchTelemetry.result_count > 0)
            .group_by(SearchTelemetry.query)
            .order_by(desc("cnt"))
            .limit(10)
        )
        for query_str, _ in telemetry_res.all():
            clean = (query_str or "").strip()
            if not clean or len(clean) < 3 or len(clean) > 50:
                continue
            if re.search(
                r'(\b(select|union|drop|table|from|where|insert|delete|update|alert|script|admin)\b|--|\'|"|<|>|;|=|\btest\b)',
                clean,
                re.IGNORECASE,
            ):
                continue
            key = clean.lower()
            if key not in seen_terms:
                seen_terms.add(key)
                trending_terms.append(clean)

        # 2. Supplement up to 10 items with highest-popularity catalog titles
        if len(trending_terms) < 10:
            pop_res = await db.execute(
                select(Anime.title_english, Anime.title_romaji)
                .order_by(desc(Anime.trending), desc(Anime.popularity))
                .limit(20)
            )
            for title_en, title_ro in pop_res.all():
                title = (title_en or title_ro or "").strip()
                key = title.lower()
                if title and key not in seen_terms:
                    seen_terms.add(key)
                    trending_terms.append(title)
                    if len(trending_terms) >= 10:
                        break

        # 3. Distinct genres ordered by catalog frequency
        genre_res = await db.execute(
            select(AnimeGenre.genre, func.count(AnimeGenre.anime_id).label("cnt"))
            .group_by(AnimeGenre.genre)
            .order_by(desc("cnt"), AnimeGenre.genre.asc())
            .limit(24)
        )
        genres = [row[0] for row in genre_res.all() if row[0]]

        # 4. Popular tags ordered by catalog frequency
        tag_res = await db.execute(
            select(AnimeTag.name, func.count(AnimeTag.anime_id).label("cnt"))
            .group_by(AnimeTag.name)
            .order_by(desc("cnt"), AnimeTag.name.asc())
            .limit(24)
        )
        popular_tags = [row[0] for row in tag_res.all() if row[0]]

        return SearchDiscoveryResponse(
            trending_terms=trending_terms,
            genres=genres,
            popular_tags=popular_tags,
        )

    @staticmethod
    async def vibe_search(
        db: AsyncSession,
        req: VibeSearchRequest,
    ) -> VibeSearchResponse:
        """Find anime matching conversational vibes, emotional moods, and aesthetic atmospheres."""
        raw_vibe = (req.vibe or "").strip()
        vibe_lower = raw_vibe.lower()
        mood_tags = [m.strip().lower() for m in (req.mood_tags or []) if m.strip()]
        combined_text = f"{vibe_lower} {' '.join(mood_tags)}"

        clusters = [
            {
                "id": "cyberpunk",
                "keywords": ["cyberpunk", "neon", "future", "dystop", "matrix", "hacker", "android", "synth", "sci-fi"],
                "genres": ["Sci-Fi", "Action"],
                "tags": ["Cyberpunk", "Dystopian", "Artificial Intelligence", "Post-Apocalyptic"],
                "descriptor": "Neon Dystopia & Cyberpunk Resonance",
            },
            {
                "id": "cozy",
                "keywords": ["cozy", "chill", "wholesome", "comfort", "warm", "coffee", "rain", "iyashikei", "relax", "peaceful", "rural", "found family"],
                "genres": ["Slice of Life", "Comedy"],
                "tags": ["Iyashikei", "Food", "Found Family", "Rural", "Work"],
                "descriptor": "Comforting Soul Food & Warm Found Family",
            },
            {
                "id": "dark_psychological",
                "keywords": ["dark", "psychological", "mind", "thriller", "mystery", "conspiracy", "death", "detective", "suspense", "twisted"],
                "genres": ["Psychological", "Mystery", "Thriller"],
                "tags": ["Mind Games", "Conspiracy", "Detective", "Philosophy", "Crime"],
                "descriptor": "High-Stakes Psychological Mind Games",
            },
            {
                "id": "adrenaline",
                "keywords": ["adrenaline", "hype", "fight", "battle", "shonen", "power", "tournament", "action", "epic", "combative"],
                "genres": ["Action", "Adventure"],
                "tags": ["Martial Arts", "Super Power", "Shounen", "Cultivation"],
                "descriptor": "Pure Adrenaline & Kinetic Hype",
            },
            {
                "id": "melancholy",
                "keywords": ["sad", "tear", "melanchol", "emotional", "cry", "heartbreak", "tragedy", "bittersweet", "lonely"],
                "genres": ["Drama", "Romance"],
                "tags": ["Tragedy", "Coming of Age", "Unrequited Love", "Melodrama"],
                "descriptor": "Bittersweet Tearjerker & Emotional Longing",
            },
            {
                "id": "fantasy_isekai",
                "keywords": ["isekai", "reborn", "another world", "game", "dungeon", "level", "magic", "fantasy", "guild", "sword"],
                "genres": ["Fantasy", "Adventure"],
                "tags": ["Isekai", "Magic", "Reincarnation", "Virtual World", "Monsters"],
                "descriptor": "Epic Otherworldly Odyssey & Magic Realms",
            },
            {
                "id": "romance_fluff",
                "keywords": ["romance", "love", "crush", "fluff", "couple", "dating", "high school", "blushing"],
                "genres": ["Romance", "Comedy"],
                "tags": ["School", "Romantic Subplot", "Love Polygon"],
                "descriptor": "Heartflutter Romance & Wholesome Chemistry",
            },
        ]

        matched_clusters = []
        for c in clusters:
            if any(kw in combined_text for kw in c["keywords"]):
                matched_clusters.append(c)

        if not matched_clusters:
            # Fallback to the first cluster or a generic blend
            matched_clusters = [clusters[1]]

        target_genres = list({g for c in matched_clusters for g in c["genres"]})
        target_tags = list({t for c in matched_clusters for t in c["tags"]})
        primary_descriptor = matched_clusters[0]["descriptor"]

        stmt = (
            select(Anime)
            .where(Anime.is_deleted.is_(False))
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.tags),
                selectinload(Anime.studios).selectinload(AnimeStudio.studio),
            )
            .distinct()
        )
        if target_genres:
            stmt = stmt.join(Anime.genres).filter(AnimeGenre.genre.in_(target_genres))

        stmt = stmt.order_by(desc(Anime.avg_score), desc(Anime.popularity)).limit(max(req.limit * 3, 20))
        result = await db.execute(stmt)
        candidates = result.scalars().all()

        if len(candidates) < req.limit:
            # Fallback: query general catalog to fill up results
            fallback_stmt = (
                select(Anime)
                .where(Anime.is_deleted.is_(False))
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.tags),
                    selectinload(Anime.studios).selectinload(AnimeStudio.studio),
                )
                .order_by(desc(Anime.popularity))
                .limit(req.limit * 2)
            )
            fb_res = await db.execute(fallback_stmt)
            for a in fb_res.scalars().all():
                if not any(c.id == a.id for c in candidates):
                    candidates.append(a)

        vibe_results: List[VibeAnimeResult] = []
        for a in candidates:
            anime_genres = {g.genre for g in a.genres}
            anime_tags = {t.name for t in a.tags}

            genre_overlap = anime_genres.intersection(set(target_genres))
            tag_overlap = anime_tags.intersection(set(target_tags))

            base_score = 75
            base_score += min(len(genre_overlap) * 7, 14)
            base_score += min(len(tag_overlap) * 5, 10)
            if a.avg_score and a.avg_score >= 8.0:
                base_score += min(int((a.avg_score - 8.0) * 10), 5)

            match_score = min(max(base_score, 70), 99)

            reasons: List[str] = []
            if genre_overlap:
                reasons.append(f"Shares genre: {', '.join(list(genre_overlap)[:2])}")
            if tag_overlap:
                reasons.append(f"Aesthetic match: {', '.join(list(tag_overlap)[:2])}")
            if a.avg_score:
                reasons.append(f"Acclaimed rating: {a.avg_score:.1f}/10")
            if not reasons:
                reasons.append("Matches overall atmospheric vibe profile")

            item = AnimeService._to_list_item(a)
            vibe_results.append(
                VibeAnimeResult(
                    anime=item,
                    match_score=match_score,
                    vibe_descriptor=f"{match_score}% {primary_descriptor}",
                    reasons=reasons,
                )
            )

        vibe_results.sort(key=lambda r: r.match_score, reverse=True)
        final_results = vibe_results[: req.limit]

        return VibeSearchResponse(
            interpreted_vibe=raw_vibe or (mood_tags[0] if mood_tags else "Eclectic Anime Vibe"),
            dominant_genres=target_genres[:4],
            matched_tags=target_tags[:4],
            results=final_results,
        )

