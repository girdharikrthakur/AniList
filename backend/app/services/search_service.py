import asyncio
import difflib
import hashlib
import json
import logging
import re
import threading
import time
import weakref
from typing import Any, Awaitable, Callable, Dict, List, Optional, Tuple
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import noload, selectinload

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
from app.services.search_fuzzy import (
    PreparedTitle,
    extract_core_query,
    normalize_search_text,
    prepare_search_query,
    prepare_titles,
    score_prepared_titles,
)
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
_quick_index_cache_key = "catalog:quick_search_index:v3"
_title_corpus_locks: weakref.WeakKeyDictionary[asyncio.AbstractEventLoop, asyncio.Lock] = weakref.WeakKeyDictionary()
_taxonomy_cache_locks: weakref.WeakKeyDictionary[asyncio.AbstractEventLoop, asyncio.Lock] = weakref.WeakKeyDictionary()
_search_write_locks: weakref.WeakKeyDictionary[asyncio.AbstractEventLoop, asyncio.Lock] = weakref.WeakKeyDictionary()
_lock_guard = threading.Lock()


def _get_loop_lock(
    registry: weakref.WeakKeyDictionary[asyncio.AbstractEventLoop, asyncio.Lock],
) -> asyncio.Lock:
    loop = asyncio.get_running_loop()
    with _lock_guard:
        lock = registry.get(loop)
        if lock is None:
            lock = asyncio.Lock()
            registry[loop] = lock
        return lock


_title_corpus_cache: List[Tuple[int, int, Tuple[PreparedTitle, ...]]] = []
_title_corpus_by_id: Dict[int, int] = {}
_title_corpus_sig: Optional[Tuple[int, int]] = None
_title_corpus_built_at: float = 0.0
_title_corpus_gen: int = 0
_taxonomy_cache: Optional[Tuple[Dict[str, str], Dict[str, str]]] = None
_taxonomy_cache_at: float = 0.0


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
    include_tags: Optional[List[str]] = None,
    exclude_tags: Optional[List[str]] = None,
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
                synced_ids, _ = await SearchService._fetch_and_sync_remote(
                    db=bg_db,
                    query=query,
                    page=page,
                    per_page=per_page,
                    genre=genre,
                    parsed_genres=parsed_genres,
                    tag=tag,
                    include_tags=include_tags,
                    exclude_tags=exclude_tags,
                    format=format,
                    status=status,
                    season=season,
                    min_score=min_score,
                    year=year,
                    sort=sort,
                    priority=RequestPriority.BACKGROUND,
                )
                if synced_ids:
                    await cache_service.delete_prefix(_quick_index_cache_key)
                    await cache_service.delete(cache_key)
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
        upsert_fn: Optional[Callable[..., Awaitable[Anime]]] = None,
        *,
        source_type: Optional[str] = None,
    ) -> List[int]:
        """Persist remote search results via lightweight batch SQL lookup + single commit."""
        if not remote_items:
            return []
        resolved_source = source_type
        if resolved_source is None:
            resolved_source = (
                "anilist"
                if (upsert_fn is None or upsert_fn is AnimeService.upsert_from_anilist)
                else "provider"
            )

        synced_ids: List[int] = []
        corpus_deltas: List[Tuple[int, int, Tuple[str, ...]]] = []
        async with _get_loop_lock(_search_write_locks):
            # Release any prior read-only snapshot on db so SQLite doesn't fail upgrading READ -> WRITE.
            try:
                if db.in_transaction():
                    await db.rollback()
            except Exception:
                pass
            for attempt in range(3):
                try:
                    synced_ids, corpus_deltas = await AnimeService.upsert_search_results_fast(
                        db,
                        remote_items,
                        source_type=resolved_source,
                    )
                    if synced_ids:
                        await db.commit()
                    break
                except Exception as e:
                    if "database is locked" in str(e).lower() and attempt < 2:
                        try:
                            await db.rollback()
                        except Exception:
                            pass
                        await asyncio.sleep(0.12 * (attempt + 1))
                        continue
                    try:
                        await db.rollback()
                    except Exception:
                        pass
                    logger.warning(f"Failed to upsert search batch into DB: {e}")
                    return []

        if synced_ids:
            SearchService._upsert_corpus_deltas(corpus_deltas)
            await cache_service.delete_prefix(_quick_index_cache_key)
            AnimeService.schedule_search_post_enrich(synced_ids)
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
        is_disconnected: Optional[Callable[[], Awaitable[bool]]] = None,
    ) -> Tuple[List[int], bool]:
        """Query remote providers with tight interactive deadlines & hedged fallback concurrency."""
        clean_query = query.strip() if query and query.strip() else None
        is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"

        # Negative caching check scoped to query + full filter signature (VULN-05)
        miss_cache_key: Optional[str] = None
        if clean_query:
            miss_sig = json.dumps(
                {
                    "q": clean_query.lower(),
                    "p": page,
                    "pp": per_page,
                    "g": genre,
                    "gs": parsed_genres,
                    "t": tag,
                    "it": include_tags or [],
                    "et": exclude_tags or [],
                    "f": format,
                    "st": status,
                    "se": season,
                    "ms": min_score,
                    "y": year,
                    "so": sort,
                },
                sort_keys=True,
                separators=(",", ":"),
            )
            miss_digest = hashlib.sha256(miss_sig.encode("utf-8")).hexdigest()[:24]
            miss_cache_key = f"search_miss:v2:{miss_digest}"
        if miss_cache_key:
            try:
                cached_miss = await cache_service.get_raw(miss_cache_key)
                if cached_miss == "1":
                    return [], False
            except Exception:
                pass

        if is_disconnected is not None and await is_disconnected():
            return [], False

        had_provider_failure = False
        attempted_any = False
        allow_probe = priority == RequestPriority.INTERACTIVE
        core_query = extract_core_query(clean_query) if clean_query else None
        has_distinct_core = bool(
            core_query
            and clean_query
            and core_query != normalize_search_text(clean_query)
            and len(core_query) >= 4
        )
        jikan_allowed = is_test_env or jikan_client.is_enabled

        async def _call_anilist(search_term: Optional[str], timeout_s: float) -> Tuple[str, List[Dict[str, Any]], bool]:
            items, has_next = await asyncio.wait_for(
                anilist_client.get_catalog_page(
                    search=search_term,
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
                    sort=SearchService._resolve_anilist_sort(sort, bool(search_term)),
                    page=page,
                    per_page=per_page,
                    priority=priority,
                    raise_on_error=True,
                ),
                timeout=timeout_s,
            )
            return "anilist", list(items or []), bool(has_next)

        async def _call_jikan(timeout_s: float) -> Tuple[str, List[Dict[str, Any]], bool]:
            items, has_next = await asyncio.wait_for(
                jikan_client.search_anime(
                    query=clean_query,
                    page=page,
                    per_page=per_page,
                    format=format,
                    status=status,
                    min_score=min_score,
                    sort=sort,
                    priority=priority,
                ),
                timeout=timeout_s,
            )
            return "provider", list(items or []), bool(has_next)

        async def _call_kitsu(timeout_s: float) -> Tuple[str, List[Dict[str, Any]], bool]:
            items, has_next = await asyncio.wait_for(
                kitsu_client.search_anime(
                    query=clean_query,
                    page=page,
                    per_page=per_page,
                    format=format,
                    status=status,
                    season=season,
                    year=year,
                    priority=priority,
                    raise_on_error=True,
                ),
                timeout=timeout_s,
            )
            return "provider", list(items or []), bool(has_next)

        # 1. Fast primary AniList probe (with short hedge window before racing fallbacks)
        al_congested = upstream_request_manager.is_source_congested(
            "anilist",
            allow_interactive_probe=allow_probe,
        )
        primary_task: Optional[asyncio.Task[Tuple[str, List[Dict[str, Any]], bool]]] = None
        al_failed = False

        if not al_congested:
            attempted_any = True
            primary_task = asyncio.create_task(_call_anilist(clean_query, 3.2))
            done, _ = await asyncio.wait({primary_task}, timeout=1.05)
            if primary_task in done:
                try:
                    src_type, items, has_next = primary_task.result()
                    if items:
                        if is_disconnected is not None and await is_disconnected():
                            return [], False
                        synced_ids = await SearchService._upsert_remote_batch(
                            db, items, source_type=src_type
                        )
                        return synced_ids, has_next
                except Exception as e:
                    had_provider_failure = True
                    al_failed = True
                    logger.warning(f"AniList search enrichment failed: {e}")
                primary_task = None
        else:
            had_provider_failure = True
            logger.info("AniList circuit breaker/queue congested; failing fast to secondary providers.")

        if is_disconnected is not None and await is_disconnected():
            if primary_task is not None and not primary_task.done():
                primary_task.cancel()
            return [], False

        # 2. Hedged parallel stage: race any still-pending primary + relaxed AniList core + Jikan + Kitsu
        race_entries: List[Tuple[int, str, asyncio.Task[Tuple[str, List[Dict[str, Any]], bool]]]] = []
        if primary_task is not None and not primary_task.done():
            race_entries.append((0, "anilist", primary_task))

        if (
            has_distinct_core
            and not al_congested
            and not al_failed
            and primary_task is None
        ):
            attempted_any = True
            race_entries.append((1, "anilist_core", asyncio.create_task(_call_anilist(core_query, 2.5))))

        if jikan_allowed:
            if not upstream_request_manager.is_source_congested(
                "jikan",
                allow_interactive_probe=allow_probe,
            ):
                attempted_any = True
                race_entries.append((2, "jikan", asyncio.create_task(_call_jikan(2.5))))
            else:
                had_provider_failure = True
                logger.info("Jikan circuit breaker is open; skipping to Kitsu.")

        if not upstream_request_manager.is_source_congested(
            "kitsu",
            allow_interactive_probe=allow_probe,
        ):
            attempted_any = True
            race_entries.append((3, "kitsu", asyncio.create_task(_call_kitsu(2.5))))
        else:
            had_provider_failure = True
            logger.info("Kitsu circuit breaker is open; all remote providers exhausted.")

        if race_entries:
            task_meta = {t: (prio, label) for prio, label, t in race_entries}
            pending = {t for _, _, t in race_entries}
            deadline = time.monotonic() + 2.7
            winner: Optional[Tuple[str, List[Dict[str, Any]], bool]] = None

            while pending and winner is None:
                rem = max(0.05, deadline - time.monotonic())
                done_batch, pending = await asyncio.wait(
                    pending,
                    timeout=rem,
                    return_when=asyncio.FIRST_COMPLETED,
                )
                if not done_batch:
                    had_provider_failure = True
                    break

                completed_with_hits: List[Tuple[int, str, List[Dict[str, Any]], bool]] = []
                for t in done_batch:
                    prio, label = task_meta[t]
                    try:
                        src_type, items, has_next = t.result()
                        if items:
                            completed_with_hits.append((prio, src_type, items, has_next))
                    except Exception as e:
                        had_provider_failure = True
                        logger.warning(f"{label} search provider failed: {e}")

                if completed_with_hits:
                    completed_with_hits.sort(key=lambda x: x[0])
                    _, w_src, w_items, w_has_next = completed_with_hits[0]
                    winner = (w_src, w_items, w_has_next)
                    break

                if time.monotonic() >= deadline:
                    break

            for rem_task in pending:
                if not rem_task.done():
                    rem_task.cancel()

            if winner is not None:
                if is_disconnected is not None and await is_disconnected():
                    return [], False
                w_src, w_items, w_has_next = winner
                synced_ids = await SearchService._upsert_remote_batch(
                    db, w_items, source_type=w_src
                )
                return synced_ids, w_has_next

        # Store short negative cache only on clean zero-match misses (never cache transient provider errors)
        if miss_cache_key and attempted_any and not had_provider_failure:
            try:
                await cache_service.set_raw(miss_cache_key, "1", ttl_seconds=45)
            except Exception:
                pass

        return [], False

    @staticmethod
    def _apply_18_plus_filter(stmt: Any) -> Any:
        adult_genre_subq = select(AnimeGenre.anime_id).where(
            func.lower(AnimeGenre.genre).in_(["hentai", "erotica"])
        )
        adult_tag_subq = select(AnimeTag.anime_id).where(
            func.lower(AnimeTag.name).in_(["hentai", "erotica", "nudity", "nsfw"])
        )
        return stmt.where(
            func.lower(func.coalesce(Anime.age_rating, "")) != "r18+",
            Anime.id.not_in(adult_genre_subq),
            Anime.id.not_in(adult_tag_subq),
        )

    @staticmethod
    def _is_18_plus_anime(anime: Anime) -> bool:
        if (getattr(anime, "age_rating", None) or "").strip().lower() == "r18+":
            return True
        if hasattr(anime, "genres") and any(
            (g.genre or "").strip().lower() in {"hentai", "erotica"} for g in (anime.genres or [])
        ):
            return True
        try:
            from sqlalchemy import inspect as sa_inspect
            state = sa_inspect(anime)
            if "tags" not in state.unloaded and any(
                (t.name or "").strip().lower() in {"hentai", "erotica", "nudity", "nsfw"}
                for t in (anime.tags or [])
            ):
                return True
        except Exception:
            pass
        return False

    @staticmethod
    def _matches_remote_fallback_filters(
        anime: Anime,
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
        filter_18_plus: bool = True,
    ) -> bool:
        """Filter out fallback items whose known metadata explicitly conflicts with active filters."""
        if filter_18_plus and SearchService._is_18_plus_anime(anime):
            return False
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
    def _normalize_dedupe_title(raw: Optional[str]) -> str:
        if not raw:
            return ""
        cleaned = re.sub(r"[^a-z0-9\s]", " ", raw.lower()).strip()
        cleaned = re.sub(r"\s+", " ", cleaned)
        if not cleaned or cleaned in ("unknown", "none", "tba"):
            return ""
        return cleaned

    @classmethod
    def _dedupe_key_for_record(
        cls,
        *,
        title_romaji: Optional[str],
        title_english: Optional[str],
        season_year: Optional[int],
        fmt: Optional[str],
    ) -> Optional[tuple[str, int, str]]:
        norm_romaji = cls._normalize_dedupe_title(title_romaji)
        norm_english = cls._normalize_dedupe_title(title_english)
        primary_title = norm_romaji or norm_english
        if not primary_title:
            return None
        return (primary_title, int(season_year or 0), (fmt or "").strip().upper())

    @classmethod
    def _dedupe_quick_index_rows(cls, items: List[QuickIndexItem]) -> List[QuickIndexItem]:
        best_by_key: Dict[tuple[str, int, str], int] = {}
        kept: List[Optional[QuickIndexItem]] = []

        def _score(item: QuickIndexItem) -> tuple[int, int, int]:
            return (
                1 if item.anilist_id else 0,
                1 if item.genres else 0,
                int(round((item.avg_score or 0) * 10)),
            )

        for item in items:
            key = cls._dedupe_key_for_record(
                title_romaji=item.title_romaji,
                title_english=item.title_english,
                season_year=item.season_year,
                fmt=item.format,
            )
            if key is None:
                kept.append(item)
                continue
            existing_idx = best_by_key.get(key)
            if existing_idx is None:
                best_by_key[key] = len(kept)
                kept.append(item)
            else:
                prev = kept[existing_idx]
                if prev is not None and _score(item) > _score(prev):
                    kept[existing_idx] = item

        return [item for item in kept if item is not None]

    @classmethod
    def _dedupe_anime_models(cls, items: List[Anime]) -> List[Anime]:
        best_by_key: Dict[tuple[str, int, str], int] = {}
        kept: List[Optional[Anime]] = []

        def _score(anime: Anime) -> tuple[int, int, int, int]:
            has_genres = bool(getattr(anime, "genres", None))
            return (
                1 if anime.anilist_id else 0,
                1 if has_genres else 0,
                1 if anime.mal_id else 0,
                int(anime.popularity or 0),
            )

        for anime in items:
            key = cls._dedupe_key_for_record(
                title_romaji=anime.title_romaji,
                title_english=anime.title_english,
                season_year=anime.season_year,
                fmt=anime.format,
            )
            if key is None:
                kept.append(anime)
                continue
            existing_idx = best_by_key.get(key)
            if existing_idx is None:
                best_by_key[key] = len(kept)
                kept.append(anime)
            else:
                prev = kept[existing_idx]
                if prev is not None and _score(anime) > _score(prev):
                    kept[existing_idx] = anime

        return [anime for anime in kept if anime is not None]

    @staticmethod
    async def get_quick_index(
        db: AsyncSession,
        limit: int = 1200,
        filter_18_plus: bool = True,
    ) -> QuickIndexResponse:
        """Return a lightweight in-memory catalog index of top popular anime for 0ms client-side search."""
        qi_cache_key = f"{_quick_index_cache_key}:f18_{filter_18_plus}:{limit}"
        try:
            cached = await cache_service.get_json(qi_cache_key)
            if cached:
                return QuickIndexResponse(**cached)
        except Exception:
            pass

        async with _search_semaphore:
            stmt = (
                select(Anime)
                .options(
                    selectinload(Anime.genres),
                    selectinload(Anime.audio_tracks),
                    selectinload(Anime.streaming_links),
                )
                .where(Anime.is_deleted.is_(False))
                .order_by(desc(Anime.popularity))
                .limit(limit)
            )
            if filter_18_plus:
                stmt = SearchService._apply_18_plus_filter(stmt)
            rows = (await db.execute(stmt)).scalars().all()
            anime_ids = [r.id for r in rows]
            from app.services.audio_streaming_service import AudioStreamingService, sort_languages

            va_map = (
                await AudioStreamingService.get_va_languages_by_anime_ids(db, anime_ids)
                if anime_ids
                else {}
            )

            raw_items = []
            for r in rows:
                langs = sort_languages([
                    *AudioStreamingService.resolve_available_languages(r),
                    *va_map.get(r.id, []),
                ])
                rel_tag = None
                if r.status == "NOT_YET_RELEASED":
                    rel_tag, _ = AnimeService._compute_upcoming_release_tag(r)
                raw_items.append(
                    QuickIndexItem(
                        id=r.id,
                        anilist_id=r.anilist_id,
                        title_romaji=r.title_romaji,
                        title_english=r.title_english,
                        title_native=r.title_native,
                        cover_image_medium=r.cover_image_medium,
                        cover_image_large=r.cover_image_large,
                        format=r.format,
                        status=r.status,
                        episodes=r.episodes,
                        available_episodes=AnimeService._compute_available_episodes(r),
                        season=r.season,
                        season_year=r.season_year,
                        aired_string=AnimeService.format_aired_string(
                            getattr(r, "start_date", None),
                            getattr(r, "end_date", None),
                            r.status,
                            r.format,
                            r.season,
                            r.season_year,
                        ),
                        release_tag=rel_tag,
                        avg_score=r.avg_score,
                        popularity=r.popularity,
                        genres=[g.genre for g in (r.genres or [])],
                        available_languages=langs,
                        is_adult=(getattr(r, "age_rating", None) or "").strip().lower() == "r18+",
                    )
                )
            items = SearchService._dedupe_quick_index_rows(raw_items)
            resp = QuickIndexResponse(items=items, total=len(items))
            try:
                await cache_service.set_json(qi_cache_key, resp.model_dump(mode="json"), ttl_seconds=300)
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
        filter_18_plus: bool = True,
    ) -> Any:
        if filter_18_plus:
            stmt = SearchService._apply_18_plus_filter(stmt)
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
            import difflib

            alias_hits = difflib.get_close_matches(
                q_lower,
                [k for k in _LOCALIZED_GENRE_ALIASES if len(k) >= 5],
                n=1,
                cutoff=0.80,
            )
            if alias_hits:
                return _LOCALIZED_GENRE_ALIASES[alias_hits[0]], None

        # Cached DB genres/tags map (avoids repeated SELECT DISTINCT on every typo lookup)
        global _taxonomy_cache, _taxonomy_cache_at
        now = time.monotonic()
        if _taxonomy_cache is not None and (now - _taxonomy_cache_at) < 180.0:
            g_map, t_map = _taxonomy_cache
        else:
            async with _get_loop_lock(_taxonomy_cache_locks):
                if _taxonomy_cache is not None and (time.monotonic() - _taxonomy_cache_at) < 180.0:
                    g_map, t_map = _taxonomy_cache
                else:
                    g_rows = (await db.execute(select(AnimeGenre.genre).distinct())).scalars().all()
                    g_map = {g.lower(): g for g in g_rows if g}
                    t_rows = (await db.execute(select(AnimeTag.name).distinct())).scalars().all()
                    t_map = {t.lower(): t for t in t_rows if t}
                    _taxonomy_cache = (g_map, t_map)
                    _taxonomy_cache_at = time.monotonic()

        g_hits = difflib.get_close_matches(q_lower, list(g_map.keys()), n=1, cutoff=0.75)
        if g_hits:
            return g_map[g_hits[0]], None

        t_hits = difflib.get_close_matches(q_lower, list(t_map.keys()), n=1, cutoff=0.78)
        if t_hits:
            return None, t_map[t_hits[0]]

        return None, None

    @staticmethod
    def invalidate_title_corpus() -> None:
        global _title_corpus_cache, _title_corpus_by_id, _title_corpus_sig, _title_corpus_built_at, _title_corpus_gen, _taxonomy_cache, _taxonomy_cache_at
        _title_corpus_gen += 1
        _title_corpus_cache = []
        _title_corpus_by_id = {}
        _title_corpus_sig = None
        _title_corpus_built_at = 0.0
        _taxonomy_cache = None
        _taxonomy_cache_at = 0.0

    @staticmethod
    def _upsert_corpus_deltas(deltas: List[Tuple[int, int, Tuple[str, ...]]]) -> None:
        """Incrementally merge newly synced titles into the pre-normalized corpus without full reload."""
        global _title_corpus_sig, _title_corpus_built_at
        if not deltas or not _title_corpus_cache:
            return
        max_id = _title_corpus_sig[1] if _title_corpus_sig else 0
        added = 0
        for aid, pop, raw_titles in deltas:
            prepared = prepare_titles(raw_titles)
            if not prepared:
                continue
            existing_idx = _title_corpus_by_id.get(aid)
            if existing_idx is not None and 0 <= existing_idx < len(_title_corpus_cache):
                _title_corpus_cache[existing_idx] = (aid, pop, prepared)
            else:
                _title_corpus_by_id[aid] = len(_title_corpus_cache)
                _title_corpus_cache.append((aid, pop, prepared))
                added += 1
            if aid > max_id:
                max_id = aid
        if _title_corpus_sig is not None:
            _title_corpus_sig = (_title_corpus_sig[0] + added, max_id)
            _title_corpus_built_at = time.monotonic()

    @staticmethod
    async def _get_title_corpus(
        db: AsyncSession,
    ) -> List[Tuple[int, int, Tuple[PreparedTitle, ...]]]:
        """Load pre-normalized non-deleted title + synonym index for <15ms fuzzy matching."""
        global _title_corpus_cache, _title_corpus_by_id, _title_corpus_sig, _title_corpus_built_at

        now = time.monotonic()
        if (
            _title_corpus_sig is not None
            and _title_corpus_cache
            and (now - _title_corpus_built_at) < 120.0
        ):
            return _title_corpus_cache

        sig_row = (
            await db.execute(
                select(
                    func.count(Anime.id),
                    func.coalesce(func.max(Anime.id), 0),
                ).where(Anime.is_deleted.is_(False))
            )
        ).first()
        sig = (int(sig_row[0] or 0), int(sig_row[1] or 0)) if sig_row else (0, 0)

        if _title_corpus_sig == sig and _title_corpus_cache:
            _title_corpus_built_at = time.monotonic()
            return _title_corpus_cache

        gen_snapshot = _title_corpus_gen
        async with _get_loop_lock(_title_corpus_locks):
            now_inner = time.monotonic()
            if (
                _title_corpus_sig == sig
                and _title_corpus_cache
                and (now_inner - _title_corpus_built_at) < 120.0
            ):
                return _title_corpus_cache

            rows = (
                await db.execute(
                    select(
                        Anime.id,
                        Anime.popularity,
                        Anime.title_romaji,
                        Anime.title_english,
                        Anime.title_native,
                        Anime.synonyms_json,
                    )
                    .where(Anime.is_deleted.is_(False))
                    .order_by(desc(Anime.popularity))
                )
            ).all()

            parsed: List[Tuple[int, int, Tuple[PreparedTitle, ...]]] = []
            by_id: Dict[int, int] = {}
            for aid, pop, romaji, english, native, syn_json in rows:
                titles: List[str] = []
                for t in (romaji, english, native):
                    if t:
                        titles.append(t)
                if syn_json:
                    try:
                        syn_list = json.loads(syn_json)
                        if isinstance(syn_list, list):
                            titles.extend(str(s) for s in syn_list if s)
                    except Exception:
                        pass
                prepared = prepare_titles(titles)
                if prepared:
                    int_aid = int(aid)
                    by_id[int_aid] = len(parsed)
                    parsed.append((int_aid, int(pop or 0), prepared))

            if gen_snapshot != _title_corpus_gen:
                return parsed

            _title_corpus_cache = parsed
            _title_corpus_by_id = by_id
            _title_corpus_sig = sig
            _title_corpus_built_at = time.monotonic()
            return _title_corpus_cache

    @staticmethod
    async def _fuzzy_title_match_ids(
        db: AsyncSession,
        clean_query: str,
        limit: int = 60,
    ) -> List[int]:
        """Full-catalog multi-token fuzzy, typo, stem, and missing-word matcher."""
        q_clean = clean_query.strip()
        if len(q_clean) < 3:
            return []

        pq = prepare_search_query(q_clean)
        if pq is None:
            return []

        corpus = await SearchService._get_title_corpus(db)
        scored: List[Tuple[float, int, int]] = []
        for aid, pop, prepared_titles in corpus:
            rel = score_prepared_titles(pq, prepared_titles)
            if rel > 0.0:
                scored.append((rel, pop, aid))

        scored.sort(key=lambda item: (round(item[0], 2), item[1]), reverse=True)
        return [aid for _, _, aid in scored[:limit]]

    @staticmethod
    def _base_anime_select() -> Any:
        return (
            select(Anime)
            .where(Anime.is_deleted.is_(False))
            .options(
                selectinload(Anime.genres),
                selectinload(Anime.streaming_links),
                selectinload(Anime.audio_tracks),
            )
        )

    @staticmethod
    async def _query_fts_ids(db: AsyncSession, clean_query: str) -> List[int]:
        fts_query = _sanitize_fts_query(clean_query)
        if not fts_query:
            return []
        try:
            bind = db.get_bind()
            is_sqlite = getattr(getattr(bind, "dialect", None), "name", "") == "sqlite"
        except Exception:
            is_sqlite = False
        if not is_sqlite:
            return []
        try:
            from sqlalchemy import text
            fts_stmt = text(
                "SELECT anime_id FROM anime_fts WHERE anime_fts MATCH :query LIMIT 120"
            )
            fts_res = await db.execute(fts_stmt, {"query": fts_query})
            return [row[0] for row in fts_res.fetchall()]
        except Exception:
            return []

    @staticmethod
    async def _build_filtered_search_stmt(
        db: AsyncSession,
        *,
        clean_query: Optional[str],
        parsed_genres: List[str],
        genre: Optional[str],
        tag: Optional[str],
        parsed_include_tags: List[str],
        parsed_exclude_tags: List[str],
        tag_mode: str,
        min_tag_rank: Optional[int],
        parsed_languages: List[str],
        parsed_platforms: List[str],
        format: Optional[str],
        status: Optional[str],
        season: Optional[str],
        min_score: Optional[float],
        year: Optional[int],
        filter_18_plus: bool = True,
        extra_synced_ids: Optional[List[int]] = None,
    ) -> Any:
        stmt = SearchService._base_anime_select()
        if clean_query:
            term = f"%{_escape_like(clean_query)}%"
            fts_ids = await SearchService._query_fts_ids(db, clean_query)
            if fts_ids:
                query_clauses = [
                    Anime.id.in_(fts_ids),
                    Anime.synonyms_json.ilike(term, escape="\\"),
                    Anime.genres.any(AnimeGenre.genre.ilike(term, escape="\\")),
                    Anime.tags.any(AnimeTag.name.ilike(term, escape="\\")),
                ]
            else:
                query_clauses = [
                    Anime.title_romaji.ilike(term, escape="\\"),
                    Anime.title_english.ilike(term, escape="\\"),
                    Anime.title_native.ilike(term, escape="\\"),
                    Anime.synonyms_json.ilike(term, escape="\\"),
                    Anime.genres.any(AnimeGenre.genre.ilike(term, escape="\\")),
                    Anime.tags.any(AnimeTag.name.ilike(term, escape="\\")),
                ]
            if extra_synced_ids:
                query_clauses.append(Anime.id.in_(extra_synced_ids))
            stmt = stmt.where(or_(*query_clauses))

        return SearchService._apply_catalog_filters(
            stmt,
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
            filter_18_plus=filter_18_plus,
        )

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
        force_online: bool = False,
        filter_18_plus: bool = True,
        is_disconnected: Optional[Callable[[], Awaitable[bool]]] = None,
    ) -> SearchResponse:
        """Search anime across local DB and remote providers (AniList, Jikan, Kitsu) with anti-DDoS concurrency guards."""
        t0 = time.perf_counter()
        clean_query = query.strip()[:200] if query and query.strip() else None
        cache_key = (
            f"catalog:search_cache:{clean_query}:{page}:{per_page}:{genre}:{genres}:{tag}:"
            f"{include_tags}:{exclude_tags}:{tag_mode}:{min_tag_rank}:{audio_languages}:{platforms}:"
            f"{format}:{status}:{season}:{min_score}:{year}:{sort}:f18_{filter_18_plus}"
        )
        if not force_online:
            try:
                cached_result = await cache_service.get_json(cache_key)
                if cached_result:
                    latency_ms = (time.perf_counter() - t0) * 1000
                    logger.debug(
                        "cache_search query=%s page=%s sort=%s latency_ms=%.2f",
                        clean_query or "all",
                        page,
                        sort,
                        latency_ms,
                    )
                    return SearchResponse(**cached_result)
            except Exception:
                pass

        async with _search_semaphore:
            if is_disconnected is not None and await is_disconnected():
                return SearchResponse(
                    query=clean_query or "",
                    items=[],
                    total=0,
                    page=page,
                    per_page=per_page,
                    total_pages=1,
                    has_next=False,
                )
            parsed_genres = [x.strip() for x in genres.split(",") if x.strip()][:5] if genres and genres.strip() else []
            parsed_include_tags = [x.strip() for x in include_tags.split(",") if x.strip()][:8] if include_tags and include_tags.strip() else []
            parsed_exclude_tags = [x.strip() for x in exclude_tags.split(",") if x.strip()][:8] if exclude_tags and exclude_tags.strip() else []
            parsed_languages = [x.strip() for x in audio_languages.split(",") if x.strip()][:6] if audio_languages and audio_languages.strip() else []
            parsed_platforms = [x.strip() for x in platforms.split(",") if x.strip()][:6] if platforms and platforms.strip() else []

            filter_kwargs: Dict[str, Any] = {
                "parsed_genres": parsed_genres,
                "genre": genre,
                "tag": tag,
                "parsed_include_tags": parsed_include_tags,
                "parsed_exclude_tags": parsed_exclude_tags,
                "tag_mode": tag_mode,
                "min_tag_rank": min_tag_rank,
                "parsed_languages": parsed_languages,
                "parsed_platforms": parsed_platforms,
                "format": format,
                "status": status,
                "season": season,
                "min_score": min_score,
                "year": year,
                "filter_18_plus": filter_18_plus,
            }

            base_stmt = await SearchService._build_filtered_search_stmt(
                db,
                clean_query=clean_query,
                **filter_kwargs,
            )

            sort_orders = {
                "score": desc(Anime.avg_score),
                "trending": desc(Anime.trending),
                "year": desc(Anime.season_year),
                "title": Anime.title_romaji.asc(),
            }
            order_clause = sort_orders.get(sort, desc(Anime.popularity))

            count_stmt = select(func.count()).select_from(base_stmt.subquery())
            total = (await db.execute(count_stmt)).scalar_one()

            offset = (page - 1) * per_page
            search_stmt = base_stmt.order_by(order_clause).offset(offset).limit(per_page)
            animes: List[Anime] = list((await db.execute(search_stmt)).scalars().all())
            used_recovery_stmt = False

            # Localized genre alias & fuzzy typo recovery when exact/FTS returns zero matches
            fuzzy_rank: Dict[int, int] = {}
            if clean_query and total == 0:
                resolved_genre, resolved_tag = await SearchService._resolve_localized_or_fuzzy_taxonomy(
                    db, clean_query
                )
                if resolved_genre or resolved_tag:
                    tax_stmt = SearchService._base_anime_select()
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
                        filter_18_plus=filter_18_plus,
                    )
                    count_stmt = select(func.count()).select_from(tax_stmt.subquery())
                    total = (await db.execute(count_stmt)).scalar_one()
                    search_stmt = tax_stmt.order_by(order_clause).offset(offset).limit(per_page)
                    animes = list((await db.execute(search_stmt)).scalars().all())
                    if total > 0:
                        used_recovery_stmt = True

                tried_pre_fuzzy = False
                if total == 0 and len(clean_query) >= 3:
                    tried_pre_fuzzy = True
                    fuzzy_ids = await SearchService._fuzzy_title_match_ids(db, clean_query, limit=60)
                    if fuzzy_ids:
                        fuzzy_rank = {aid: idx for idx, aid in enumerate(fuzzy_ids)}
                        fuzzy_stmt = SearchService._base_anime_select().where(Anime.id.in_(fuzzy_ids))
                        fuzzy_stmt = SearchService._apply_catalog_filters(
                            fuzzy_stmt,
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
                            filter_18_plus=filter_18_plus,
                        )
                        all_fuzzy = list((await db.execute(fuzzy_stmt)).scalars().all())
                        total = len(all_fuzzy)
                        if sort == "popularity":
                            all_fuzzy.sort(key=lambda a: fuzzy_rank.get(a.id, 999999))
                        elif sort == "score":
                            all_fuzzy.sort(key=lambda a: (a.avg_score or 0.0), reverse=True)
                        elif sort == "trending":
                            all_fuzzy.sort(key=lambda a: (a.trending or 0), reverse=True)
                        elif sort == "year":
                            all_fuzzy.sort(key=lambda a: (a.season_year or 0), reverse=True)
                        elif sort == "title":
                            all_fuzzy.sort(key=lambda a: (a.title_romaji or "").lower())
                        animes = all_fuzzy[offset : offset + per_page]
                        if total > 0:
                            used_recovery_stmt = True
            else:
                tried_pre_fuzzy = False

            remote_has_next = False
            bg_sync_scheduled = False
            is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
            short_prefix_typing = bool(clean_query and len(clean_query) < 3 and not force_online and not is_test_env)
            sufficient_local_page = bool(
                not force_online
                and not is_test_env
                and clean_query
                and page == 1
                and len(animes) >= min(per_page, 5)
            )
            needs_remote_sync = force_online or (
                not short_prefix_typing
                and not sufficient_local_page
                and (total == 0 or offset >= total or len(animes) < per_page)
            )
            if needs_remote_sync:
                if not is_test_env and not force_online and len(animes) > 0 and not clean_query:
                    # DB-first: for empty-query browse, return local matches immediately and enrich asynchronously
                    if page == 1:
                        bg_sync_scheduled = _schedule_bg_search_task(
                            cache_key,
                            query=clean_query,
                            page=page,
                            per_page=per_page,
                            genre=genre,
                            parsed_genres=parsed_genres,
                            tag=tag,
                            include_tags=parsed_include_tags,
                            exclude_tags=parsed_exclude_tags,
                            format=format,
                            status=status,
                            season=season,
                            min_score=min_score,
                            year=year,
                            sort=sort,
                        )
                else:
                    pre_sync_ids = [int(a.id) for a in animes]
                    pre_sync_rank = {aid: idx for idx, aid in enumerate(pre_sync_ids)}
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
                        is_disconnected=is_disconnected,
                    )

                    # Rebuild SQL query after remote sync so FTS5 and newly synced online IDs are included
                    replaced_animes = False
                    if synced_ids or (not used_recovery_stmt and force_online):
                        refreshed_stmt = await SearchService._build_filtered_search_stmt(
                            db,
                            clean_query=clean_query,
                            extra_synced_ids=synced_ids or None,
                            **filter_kwargs,
                        )
                        refreshed_count_stmt = select(func.count()).select_from(refreshed_stmt.subquery())
                        refreshed_total = (await db.execute(refreshed_count_stmt)).scalar_one()
                        refreshed_search_stmt = refreshed_stmt.order_by(order_clause).offset(offset).limit(per_page)
                        refreshed_animes = list((await db.execute(refreshed_search_stmt)).scalars().all())
                        if refreshed_total > 0 or not used_recovery_stmt:
                            total = refreshed_total
                            animes = refreshed_animes
                            replaced_animes = True

                    # Re-hydrate pre-sync recovery rows if _upsert_remote_batch rolled back/committed the session
                    if not replaced_animes and pre_sync_ids:
                        reload_res = await db.execute(
                            SearchService._base_anime_select().where(Anime.id.in_(pre_sync_ids))
                        )
                        animes = list(reload_res.scalars().all())
                        animes.sort(key=lambda a: pre_sync_rank.get(int(a.id), 999999))

                    if synced_ids:
                        # Preserve provider matches filtered out only because lightweight catalog responses lack tags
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
                                .where(Anime.id.in_(missing_synced_ids), Anime.is_deleted.is_(False))
                                .options(
                                    selectinload(Anime.genres),
                                    selectinload(Anime.tags),
                                    selectinload(Anime.streaming_links),
                                    selectinload(Anime.audio_tracks),
                                )
                            )
                            by_id = {a.id: a for a in synced_res.scalars().all()}
                            for aid in missing_synced_ids:
                                candidate = by_id.get(aid)
                                if candidate and SearchService._matches_remote_fallback_filters(
                                    candidate,
                                    format=format,
                                    status=status,
                                    season=season,
                                    min_score=min_score,
                                    year=year,
                                    filter_18_plus=filter_18_plus,
                                ):
                                    animes.append(candidate)
                                    seen_ids.add(candidate.id)
                                    if len(animes) >= per_page:
                                        break

                        total = max(total, offset + len(animes))
                    elif clean_query and total == 0 and len(clean_query) >= 3 and not tried_pre_fuzzy:
                        post_fuzzy_ids = await SearchService._fuzzy_title_match_ids(db, clean_query, limit=60)
                        if post_fuzzy_ids:
                            p_rank = {aid: idx for idx, aid in enumerate(post_fuzzy_ids)}
                            p_stmt = SearchService._base_anime_select().where(Anime.id.in_(post_fuzzy_ids))
                            p_stmt = SearchService._apply_catalog_filters(
                                p_stmt,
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
                                filter_18_plus=filter_18_plus,
                            )
                            all_p = list((await db.execute(p_stmt)).scalars().all())
                            if sort == "popularity":
                                all_p.sort(key=lambda a: p_rank.get(a.id, 999999))
                            total = len(all_p)
                            animes = all_p[offset : offset + per_page]
            elif not is_test_env and clean_query and page == 1 and len(clean_query) >= 3:
                # Local DB already filled page 1; still enrich newer/higher-ranked online matches in background
                bg_sync_scheduled = _schedule_bg_search_task(
                    cache_key,
                    query=clean_query,
                    page=page,
                    per_page=per_page,
                    genre=genre,
                    parsed_genres=parsed_genres,
                    tag=tag,
                    include_tags=parsed_include_tags,
                    exclude_tags=parsed_exclude_tags,
                    format=format,
                    status=status,
                    season=season,
                    min_score=min_score,
                    year=year,
                    sort=sort,
                )

            raw_count = len(animes)
            animes = SearchService._dedupe_anime_models(animes)
            if len(animes) < raw_count:
                total = max(len(animes), total - (raw_count - len(animes)))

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
            if len(animes) > 0 and not bg_sync_scheduled:
                try:
                    await cache_service.set_json(cache_key, response.model_dump(mode="json"), ttl_seconds=60)
                except Exception:
                    pass

            latency_ms = (time.perf_counter() - t0) * 1000
            logger.debug(
                "db_search query=%s total=%s matches=%s latency_ms=%.2f",
                clean_query or "all",
                total,
                len(animes),
                latency_ms,
            )

            return response

    @staticmethod
    async def get_suggestions(
        db: AsyncSession,
        query: str,
        limit: int = 5,
        filter_18_plus: bool = True,
        is_disconnected: Optional[Callable[[], Awaitable[bool]]] = None,
    ) -> List[SearchSuggestion]:
        """Fast autocomplete suggestions using local DB with hedged online fallback."""
        t0 = time.perf_counter()
        if not query or len(query.strip()) < 2:
            return []

        clean_query = query.strip()[:200]
        cache_key = f"catalog:sugg_cache:{clean_query}:{limit}:f18_{filter_18_plus}"
        try:
            cached = await cache_service.get_json(cache_key)
            if cached:
                latency_ms = (time.perf_counter() - t0) * 1000
                logger.debug(
                    "cache_autocomplete query=%s limit=%s latency_ms=%.2f",
                    clean_query,
                    limit,
                    latency_ms,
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
                    Anime.title_native.ilike(term, escape="\\"),
                    Anime.synonyms_json.ilike(term, escape="\\"),
                ),
            )
            .order_by(desc(Anime.popularity))
            .limit(limit)
        )
        if filter_18_plus:
            stmt = SearchService._apply_18_plus_filter(stmt)
        res = await db.execute(stmt)
        animes: List[Anime] = list(res.scalars().all())

        if not animes and len(clean_query) >= 3:
            fuzzy_ids = await SearchService._fuzzy_title_match_ids(db, clean_query, limit=limit)
            if fuzzy_ids:
                f_rank = {aid: idx for idx, aid in enumerate(fuzzy_ids)}
                f_stmt = select(Anime).where(Anime.id.in_(fuzzy_ids), Anime.is_deleted.is_(False))
                if filter_18_plus:
                    f_stmt = SearchService._apply_18_plus_filter(f_stmt)
                f_res = await db.execute(f_stmt)
                animes = list(f_res.scalars().all())
                animes.sort(key=lambda a: f_rank.get(a.id, 999999))

        is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
        if (
            (is_test_env or len(clean_query) >= 3)
            and (len(animes) == 0 or (not is_test_env and len(animes) < limit))
        ):
            if is_disconnected is not None and await is_disconnected():
                return [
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

            pre_existing_ids = [int(a.id) for a in animes]
            pre_rank = {aid: idx for idx, aid in enumerate(pre_existing_ids)}
            synced_ids: List[int] = []
            try:
                remote_items = await asyncio.wait_for(
                    anilist_client.search(clean_query, page=1, per_page=limit),
                    timeout=2.4,
                )
                if remote_items:
                    synced_ids = await SearchService._upsert_remote_batch(
                        db, remote_items, source_type="anilist"
                    )
            except Exception as e:
                logger.debug(f"AniList suggestions fallback failed for '{clean_query}': {e}")

            jikan_allowed = is_test_env or jikan_client.is_enabled
            if not synced_ids:
                if is_disconnected is not None and await is_disconnected():
                    return []

                async def _sugg_jikan() -> Tuple[str, List[Dict[str, Any]]]:
                    items, _ = await asyncio.wait_for(
                        jikan_client.search_anime(
                            query=clean_query, page=1, per_page=limit
                        ),
                        timeout=2.0,
                    )
                    return "provider", list(items or [])

                async def _sugg_kitsu() -> Tuple[str, List[Dict[str, Any]]]:
                    items, _ = await asyncio.wait_for(
                        kitsu_client.search_anime(
                            query=clean_query, page=1, per_page=limit
                        ),
                        timeout=2.0,
                    )
                    return "provider", list(items or [])

                fallback_tasks: List[Tuple[int, asyncio.Task[Tuple[str, List[Dict[str, Any]]]]]] = []
                if jikan_allowed:
                    fallback_tasks.append((0, asyncio.create_task(_sugg_jikan())))
                if not is_test_env:
                    fallback_tasks.append((1, asyncio.create_task(_sugg_kitsu())))

                if fallback_tasks:
                    pending = {t for _, t in fallback_tasks}
                    prio_map = {t: prio for prio, t in fallback_tasks}
                    while pending and not synced_ids:
                        done, pending = await asyncio.wait(
                            pending, timeout=2.2, return_when=asyncio.FIRST_COMPLETED
                        )
                        if not done:
                            break
                        hits = []
                        for t in done:
                            try:
                                src_t, items = t.result()
                                if items:
                                    hits.append((prio_map[t], src_t, items))
                            except Exception as e:
                                logger.debug(f"Suggestions fallback failed for '{clean_query}': {e}")
                        if hits:
                            hits.sort(key=lambda x: x[0])
                            _, src_t, items = hits[0]
                            synced_ids = await SearchService._upsert_remote_batch(
                                db, items, source_type=src_t
                            )
                            break
                    for rem in pending:
                        if not rem.done():
                            rem.cancel()

            combined_ids = list(dict.fromkeys([*pre_existing_ids, *synced_ids]))
            if combined_ids:
                rel_stmt = (
                    select(Anime)
                    .where(Anime.id.in_(combined_ids), Anime.is_deleted.is_(False))
                    .order_by(desc(Anime.popularity))
                )
                if filter_18_plus:
                    rel_stmt = SearchService._apply_18_plus_filter(rel_stmt)
                reloaded_res = await db.execute(rel_stmt)
                reloaded = list(reloaded_res.scalars().all())
                reloaded.sort(
                    key=lambda a: (
                        0 if int(a.id) in pre_rank else 1,
                        pre_rank.get(int(a.id), 999999),
                        -int(a.popularity or 0),
                    )
                )
                animes = SearchService._dedupe_anime_models(reloaded)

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
        logger.debug(
            "db_autocomplete query=%s count=%s latency_ms=%.2f",
            clean_query,
            len(results),
            latency_ms,
        )

        return results

    @staticmethod
    async def get_discovery_metadata(
        db: AsyncSession,
        filter_18_plus: bool = True,
    ) -> SearchDiscoveryResponse:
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
            pop_stmt = (
                select(Anime.title_english, Anime.title_romaji)
                .where(Anime.is_deleted.is_(False))
                .order_by(desc(Anime.trending), desc(Anime.popularity))
                .limit(20)
            )
            if filter_18_plus:
                pop_stmt = SearchService._apply_18_plus_filter(pop_stmt)
            pop_res = await db.execute(pop_stmt)
            for title_en, title_ro in pop_res.all():
                title = (title_en or title_ro or "").strip()
                key = title.lower()
                if title and key not in seen_terms:
                    seen_terms.add(key)
                    trending_terms.append(title)
                    if len(trending_terms) >= 10:
                        break

        # 3. Distinct genres ordered by catalog frequency
        genre_stmt = select(AnimeGenre.genre, func.count(AnimeGenre.anime_id).label("cnt"))
        if filter_18_plus:
            genre_stmt = genre_stmt.where(func.lower(AnimeGenre.genre).notin_(["hentai", "erotica"]))
        genre_res = await db.execute(
            genre_stmt
            .group_by(AnimeGenre.genre)
            .order_by(desc("cnt"), AnimeGenre.genre.asc())
            .limit(24)
        )
        genres = [row[0] for row in genre_res.all() if row[0]]

        # 4. Popular tags ordered by catalog frequency
        tag_stmt = select(AnimeTag.name, func.count(AnimeTag.anime_id).label("cnt"))
        if filter_18_plus:
            tag_stmt = tag_stmt.where(
                func.lower(AnimeTag.name).notin_(["hentai", "erotica", "nudity", "nsfw"])
            )
        tag_res = await db.execute(
            tag_stmt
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
        if req.filter_18_plus:
            stmt = SearchService._apply_18_plus_filter(stmt)

        stmt = stmt.order_by(desc(Anime.avg_score), desc(Anime.popularity)).limit(max(req.limit * 3, 20))
        result = await db.execute(stmt)
        candidates = list(result.scalars().all())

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
            if req.filter_18_plus:
                fallback_stmt = SearchService._apply_18_plus_filter(fallback_stmt)
            fb_res = await db.execute(fallback_stmt)
            for a in fb_res.scalars().all():
                if not any(c.id == a.id for c in candidates):
                    candidates.append(a)

        vibe_results: List[VibeAnimeResult] = []
        for a in candidates:
            if req.filter_18_plus and SearchService._is_18_plus_anime(a):
                continue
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

