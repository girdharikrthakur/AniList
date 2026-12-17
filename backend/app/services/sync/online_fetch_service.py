import asyncio
from dataclasses import dataclass, field
import hashlib
import json
import logging
import time
from typing import Any, Callable, Dict, FrozenSet, List, Optional, Sequence, Tuple

from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.cache import cache_service
from app.core.time_utils import utc_now
from app.db.database import async_session_factory
from app.models.anime import Anime, AnimeImage, AnimeStudio
from app.models.character import Character, VoiceActor
from app.models.episode import Episode
from app.services.storage.manager import (
    build_versioned_object_key,
    cache_image_asset,
    create_storage_provider,
    extract_cached_object_key,
    get_storage_config,
    is_already_cached,
)
from app.services.sync.anilist_client import anilist_client
from app.services.sync.http_pool import http_pool
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.mangaupdates_client import mangaupdates_client
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger
from app.services.sync_version_service import SyncVersionService

logger = logging.getLogger("anitrack.online_fetch")


class FetchScope:
    """Normalized scopes governing what upstream data is fetched during ingestion."""

    METADATA = "metadata"
    ARTWORK = "artwork"
    EPISODES = "episodes"
    STILLS = "stills"
    RELATIONS = "relations"
    THEMES_AND_RATINGS = "themes_and_ratings"
    CONTINUATION = "continuation"
    MEDIA_CACHE = "media_cache"

    ALL: FrozenSet[str] = frozenset(
        {
            METADATA,
            ARTWORK,
            EPISODES,
            STILLS,
            RELATIONS,
            THEMES_AND_RATINGS,
            CONTINUATION,
            MEDIA_CACHE,
        }
    )


@dataclass
class FetchResult:
    """Structured telemetry result for a single-anime online ingestion run."""

    anime_id: Optional[int]
    status: str  # FETCHED, PARTIAL, NOT_FOUND, SKIPPED, ERROR
    sources_used: List[str] = field(default_factory=list)
    scopes_applied: List[str] = field(default_factory=list)
    media_cached_count: int = 0
    errors: List[str] = field(default_factory=list)
    duration_ms: float = 0.0


@dataclass
class BatchFetchResult:
    """Aggregated telemetry for a rate-paced batch ingestion run."""

    total_requested: int
    succeeded: int = 0
    partial: int = 0
    failed: int = 0
    skipped: int = 0
    media_cached_total: int = 0
    errors: List[str] = field(default_factory=list)
    duration_ms: float = 0.0


@dataclass(frozen=True)
class _AnimeSnapshot:
    id: int
    anilist_id: Optional[int]
    mal_id: Optional[int]
    title_romaji: str
    title_english: Optional[str]
    format: Optional[str]
    season_year: Optional[int]
    episodes: Optional[int]
    is_custom: bool
    original_source: Optional[str]
    cover_image_large: Optional[str]
    cover_image_medium: Optional[str]
    banner_image: Optional[str]
    trailer_url: Optional[str]
    age_rating: Optional[str]
    imdb_rating: Optional[float]
    themes_json: Optional[str]
    relations_json: Optional[str]
    manga_start_chapter: Optional[str]
    manga_adapted_range: Optional[str]
    manga_verification_source: Optional[str]


def _snapshot_from_anime(anime: Anime) -> _AnimeSnapshot:
    return _AnimeSnapshot(
        id=int(anime.id),
        anilist_id=anime.anilist_id,
        mal_id=anime.mal_id,
        title_romaji=anime.title_romaji or "",
        title_english=anime.title_english,
        format=anime.format,
        season_year=anime.season_year,
        episodes=anime.episodes,
        is_custom=bool(anime.is_custom),
        original_source=anime.original_source,
        cover_image_large=anime.cover_image_large,
        cover_image_medium=anime.cover_image_medium,
        banner_image=anime.banner_image,
        trailer_url=anime.trailer_url,
        age_rating=anime.age_rating,
        imdb_rating=anime.imdb_rating,
        themes_json=anime.themes_json,
        relations_json=anime.relations_json,
        manga_start_chapter=anime.manga_start_chapter,
        manga_adapted_range=anime.manga_adapted_range,
        manga_verification_source=anime.manga_verification_source,
    )


class AnimeOnlineFetchService:
    """Unified multi-source anime ingestion gateway with priority-enforced rate governance.

    Consolidates AniList, Kitsu, Jikan, IMDb, MangaUpdates, and CDN media caching behind a single
    contract that separates network I/O from short DB transactions and respects UpstreamRequestManager
    priorities, circuit breakers, and negative caching.
    """

    def __init__(self) -> None:
        self._inflight_locks: Dict[str, asyncio.Lock] = {}

    def _lock_for(self, key: str) -> asyncio.Lock:
        lock = self._inflight_locks.get(key)
        if lock is None:
            if len(self._inflight_locks) > 512:
                idle_keys = [k for k, lk in self._inflight_locks.items() if not lk.locked()][:256]
                for k in idle_keys:
                    self._inflight_locks.pop(k, None)
            lock = asyncio.Lock()
            self._inflight_locks[key] = lock
        return lock

    @staticmethod
    def _is_stopped(stop_check: Optional[Callable[[], bool]]) -> bool:
        return bool(stop_check and stop_check())

    @staticmethod
    def _should_skip_source(source: str, priority: int) -> bool:
        """Yield background traffic cleanly when a source circuit breaker is open or queue is saturated."""
        if http_pool.breaker(source).is_open:
            return True
        if int(priority) >= int(RequestPriority.BACKGROUND):
            return upstream_request_manager.is_source_congested(source, max_queue_depth=10)
        return False

    async def fetch_anime_with_fallback(
        self,
        db: AsyncSession,
        *,
        anilist_id: Optional[int] = None,
        mal_id: Optional[int] = None,
        title: Optional[str] = None,
        season_year: Optional[int] = None,
        format: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
        commit: bool = True,
    ) -> Optional[Anime]:
        """Waterfall lookup across AniList -> Kitsu -> Jikan, merging into local catalog without duplicates."""
        from app.services.anime_service import AnimeService

        if anilist_id and not self._should_skip_source("anilist", priority):
            try:
                al_data = await anilist_client.get_anime_by_id(anilist_id, priority=priority)
                if al_data:
                    return await AnimeService.upsert_from_anilist(db, al_data, commit=commit)
            except Exception as exc:
                logger.warning("Tier 1 (AniList id=%s) lookup failed: %s", anilist_id, exc)
        elif title and title.strip() and not self._should_skip_source("anilist", priority):
            try:
                hits = await anilist_client.search(title.strip(), page=1, per_page=3, priority=priority)
                if hits and hits[0].get("id"):
                    al_full = await anilist_client.get_anime_by_id(hits[0]["id"], priority=priority)
                    if al_full:
                        return await AnimeService.upsert_from_anilist(db, al_full, commit=commit)
            except Exception as exc:
                logger.warning("Tier 1 (AniList title='%s') lookup failed: %s", title, exc)

        query = (title or "").strip()
        if not query and anilist_id:
            existing = await AnimeService.resolve_existing_anime(db, anilist_id=anilist_id, mal_id=mal_id)
            if existing:
                query = (existing.title_romaji or existing.title_english or "").strip()
                season_year = season_year or existing.season_year
                format = format or existing.format

        if not query:
            return None

        if not self._should_skip_source("kitsu", priority):
            try:
                kitsu_items, _ = await kitsu_client.search_anime(
                    query=query,
                    page=1,
                    per_page=5,
                    format=format,
                    year=season_year,
                    priority=priority,
                )
                if kitsu_items:
                    best = dict(kitsu_items[0])
                    if anilist_id and not best.get("anilist_id"):
                        best["anilist_id"] = anilist_id
                    if mal_id and not best.get("mal_id"):
                        best["mal_id"] = mal_id
                    return await AnimeService.upsert_from_provider(db, best, commit=commit)
            except Exception as exc:
                logger.warning("Tier 2 (Kitsu '%s') fallback failed: %s", query, exc)

        if jikan_client.is_enabled and not self._should_skip_source("jikan", priority):
            try:
                jikan_items, _ = await jikan_client.search_anime(
                    query=query,
                    page=1,
                    per_page=5,
                    format=format,
                    priority=priority,
                )
                if jikan_items:
                    best = dict(jikan_items[0])
                    if anilist_id and not best.get("anilist_id"):
                        best["anilist_id"] = anilist_id
                    if mal_id and not best.get("mal_id"):
                        best["mal_id"] = mal_id
                    return await AnimeService.upsert_from_provider(db, best, commit=commit)
            except Exception as exc:
                logger.warning("Tier 3 (Jikan '%s') fallback failed: %s", query, exc)

        return None

    async def _fetch_anilist_core(
        self,
        snap: Optional[_AnimeSnapshot],
        *,
        anilist_id: Optional[int],
        title: Optional[str],
        priority: int,
    ) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
        """Fetch primary AniList payload with circuit-breaker checks outside open transactions."""
        target_al_id = anilist_id or (snap.anilist_id if snap else None)
        if self._should_skip_source("anilist", priority):
            return None, "anilist_congested"
        try:
            if target_al_id:
                data = await anilist_client.get_anime_by_id(target_al_id, priority=priority)
                return data, None
            if title and title.strip():
                hits = await anilist_client.search(title.strip(), page=1, per_page=3, priority=priority)
                if hits and hits[0].get("id"):
                    data = await anilist_client.get_anime_by_id(hits[0]["id"], priority=priority)
                    return data, None
            return None, None
        except Exception as exc:
            return None, f"anilist:{exc}"

    async def _fetch_supplemental_payload(
        self,
        snap: _AnimeSnapshot,
        scopes: FrozenSet[str],
        priority: int,
        force_refresh: bool,
        stop_check: Optional[Callable[[], bool]] = None,
    ) -> Dict[str, Any]:
        """Collect supplemental Kitsu, IMDb, Jikan, AniList relations, and MangaUpdates payloads."""
        sources_used: List[str] = []
        errors: List[str] = []
        images: List[Dict[str, str]] = []
        anime_updates: Dict[str, Any] = {}
        relations_list: Optional[List[Dict[str, Any]]] = None

        def _empty_result() -> Dict[str, Any]:
            return {
                "anime_updates": anime_updates,
                "images": images,
                "relations_list": relations_list,
                "sources_used": sources_used,
                "errors": errors,
            }

        if self._is_stopped(stop_check):
            return _empty_result()

        search_title = snap.title_english or snap.title_romaji
        want_art_or_enrich = bool(
            scopes & {FetchScope.ARTWORK, FetchScope.STILLS, FetchScope.THEMES_AND_RATINGS}
        )

        kitsu_needed = (
            want_art_or_enrich
            and (force_refresh or not snap.banner_image or not snap.trailer_url or not snap.age_rating)
            and not self._should_skip_source("kitsu", priority)
        )
        if kitsu_needed and snap.title_romaji:
            try:
                k_info = await kitsu_client.get_anime_info(snap.title_romaji, priority=priority)
                if k_info:
                    sources_used.append("kitsu")
                    if not snap.age_rating and k_info.get("age_rating"):
                        anime_updates["age_rating"] = k_info["age_rating"]
                    if k_info.get("age_rating_guide"):
                        anime_updates["age_rating_guide"] = k_info["age_rating_guide"]
                    if not snap.trailer_url and k_info.get("youtube_video_id"):
                        anime_updates["trailer_url"] = (
                            f"https://www.youtube.com/watch?v={k_info['youtube_video_id']}"
                        )
                        anime_updates["trailer_site"] = "youtube"
                    if (force_refresh or not snap.banner_image) and k_info.get("cover_image"):
                        anime_updates.setdefault("_fresh_banner", k_info["cover_image"])
            except Exception as exc:
                errors.append(f"kitsu_info:{exc}")

            if self._is_stopped(stop_check):
                return _empty_result()

            if FetchScope.STILLS in scopes or not anime_updates.get("_fresh_banner"):
                try:
                    k_shots = await kitsu_client.get_screenshots(snap.title_romaji, priority=priority)
                    if k_shots:
                        sources_used.append("kitsu")
                        for s in k_shots:
                            if s:
                                images.append({"image_url": s, "source": "kitsu", "image_type": "screenshot"})
                        if not anime_updates.get("_fresh_banner") and not snap.banner_image and k_shots[0]:
                            anime_updates["_fresh_banner"] = k_shots[0]
                except Exception as exc:
                    errors.append(f"kitsu_shots:{exc}")

        if self._is_stopped(stop_check):
            return _empty_result()

        if (
            (FetchScope.THEMES_AND_RATINGS in scopes or FetchScope.STILLS in scopes)
            and (force_refresh or snap.imdb_rating is None)
            and not self._should_skip_source("imdb", priority)
            and search_title
        ):
            try:
                imdb_info = await imdb_client.get_imdb_details(
                    search_title, snap.season_year, priority=priority
                )
                if isinstance(imdb_info, dict) and (imdb_info.get("imdb_id") or imdb_info.get("imdb_rating")):
                    sources_used.append("imdb")
                    if imdb_info.get("imdb_id"):
                        anime_updates["imdb_id"] = imdb_info["imdb_id"]
                    if imdb_info.get("imdb_rating") is not None:
                        anime_updates["imdb_rating"] = imdb_info["imdb_rating"]
                    if imdb_info.get("imdb_votes"):
                        anime_updates["imdb_votes"] = imdb_info["imdb_votes"]
                    for st in imdb_info.get("stills") or []:
                        if st:
                            images.append({"image_url": st, "source": "imdb", "image_type": "still"})
            except Exception as exc:
                errors.append(f"imdb:{exc}")

        if self._is_stopped(stop_check):
            return _empty_result()

        if snap.mal_id and jikan_client.is_enabled and not self._should_skip_source("jikan", priority):
            if FetchScope.STILLS in scopes or (FetchScope.ARTWORK in scopes and not snap.banner_image):
                try:
                    j_pics = await jikan_client.get_pictures(snap.mal_id, priority=priority)
                    if j_pics:
                        sources_used.append("jikan")
                        for jp in j_pics[:12]:
                            if jp:
                                images.append({"image_url": jp, "source": "jikan", "image_type": "screenshot"})
                        if not snap.banner_image and not anime_updates.get("_fresh_banner"):
                            anime_updates["_fresh_banner"] = j_pics[0]
                except Exception as exc:
                    errors.append(f"jikan_pictures:{exc}")

            if self._is_stopped(stop_check):
                return _empty_result()

            if FetchScope.THEMES_AND_RATINGS in scopes and (force_refresh or not snap.themes_json):
                try:
                    j_themes = await jikan_client.get_themes(snap.mal_id, priority=priority)
                    if j_themes and (j_themes.get("openings") or j_themes.get("endings")):
                        sources_used.append("jikan")
                        anime_updates["themes_json"] = json.dumps(j_themes)
                except Exception as exc:
                    errors.append(f"jikan_themes:{exc}")

        if self._is_stopped(stop_check):
            return _empty_result()

        if FetchScope.RELATIONS in scopes:
            from app.services.anime_service import AnimeService

            relations_list = []
            if snap.anilist_id and not self._should_skip_source("anilist", priority):
                try:
                    al_extra = await anilist_client.get_relations_and_airing(
                        snap.anilist_id, priority=priority
                    )
                    if al_extra:
                        sources_used.append("anilist")
                        if al_extra.get("source") and not snap.original_source:
                            anime_updates["original_source"] = al_extra["source"]
                        if al_extra.get("nextAiringEpisode"):
                            anime_updates["next_airing_episode_json"] = json.dumps(
                                al_extra["nextAiringEpisode"]
                            )
                        edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                        relations_list = AnimeService._serialize_anilist_relation_edges(edges)
                except Exception as exc:
                    errors.append(f"anilist_relations:{exc}")

            if (
                not self._is_stopped(stop_check)
                and snap.mal_id
                and jikan_client.is_enabled
                and not self._should_skip_source("jikan", priority)
            ):
                try:
                    j_rels = await jikan_client.get_relations(snap.mal_id, priority=priority)
                    if j_rels:
                        sources_used.append("jikan")
                        for r in j_rels:
                            rel_type = r.get("relation", "Related")
                            for entry in r.get("entry", []):
                                mal_rel_id = entry.get("mal_id")
                                if mal_rel_id and not any(
                                    x.get("mal_id") == mal_rel_id for x in relations_list
                                ):
                                    raw_type = (entry.get("type") or "").upper()
                                    relations_list.append(
                                        {
                                            "relation": rel_type,
                                            "title": entry.get("name", "Unknown"),
                                            "mal_id": mal_rel_id,
                                            "media_type": raw_type if raw_type in {"ANIME", "MANGA"} else None,
                                            "type": entry.get("type"),
                                            "url": entry.get("url"),
                                        }
                                    )
                except Exception as exc:
                    errors.append(f"jikan_relations:{exc}")

        if self._is_stopped(stop_check):
            return _empty_result()

        # MangaUpdates chapter continuation (respects admin_verified lock; skipped for non-print origins)
        if (
            FetchScope.CONTINUATION in scopes
            and snap.manga_verification_source != "admin_verified"
            and (force_refresh or (not snap.manga_start_chapter and not snap.manga_adapted_range))
            and not self._should_skip_source("mangaupdates", priority)
        ):
            try:
                effective_source = anime_updates.get("original_source") or snap.original_source
                rels_for_mu = relations_list
                if rels_for_mu is None and snap.relations_json:
                    try:
                        rels_for_mu = json.loads(snap.relations_json)
                    except Exception:
                        rels_for_mu = None

                source_manga_title: Optional[str] = None
                for rel in rels_for_mu or []:
                    if isinstance(rel, dict) and (rel.get("media_type") or "").upper() == "MANGA":
                        source_manga_title = rel.get("title")
                        break

                mu_updates = await mangaupdates_client.fetch_continuation_for_anime(
                    anime_id=snap.id,
                    title_romaji=snap.title_romaji,
                    title_english=snap.title_english,
                    source_manga_title=source_manga_title,
                    original_source=effective_source,
                    anime_format=snap.format,
                    relations=rels_for_mu,
                    priority=priority,
                )
                if mu_updates:
                    sources_used.append("mangaupdates")
                    anime_updates.update({k: v for k, v in mu_updates.items() if v is not None})
            except Exception as exc:
                errors.append(f"mangaupdates:{exc}")

        return _empty_result()

    async def _cache_media_assets(
        self,
        db: AsyncSession,
        anime_id: int,
        *,
        fresh_cover_large: Optional[str],
        fresh_cover_medium: Optional[str],
        fresh_banner: Optional[str],
        priority: int,
        stop_check: Optional[Callable[[], bool]] = None,
    ) -> int:
        """Verify existing cached objects (>0 bytes) and cache missing/corrupt assets via media_cdn pool."""
        if self._is_stopped(stop_check):
            return 0
        config = await get_storage_config(db)
        if not config.get("enabled", False):
            return 0

        provider = create_storage_provider(config)
        public_base = config.get("public_base_url")
        http_client = http_pool.get_client("media_cdn", timeout=15.0, follow_redirects=False)

        stmt = (
            select(Anime)
            .where(Anime.id == anime_id)
            .options(
                selectinload(Anime.characters).selectinload(Character.voice_actors),
                selectinload(Anime.images),
                selectinload(Anime.episodes_list),
            )
            .execution_options(populate_existing=True)
        )
        anime = (await db.execute(stmt)).scalars().first()
        if not anime:
            return 0

        async def _ensure_cached(
            current_url: Optional[str],
            fallback_source_url: Optional[str],
            key_builder: Callable[[str], str],
        ) -> Optional[str]:
            if self._is_stopped(stop_check):
                return None
            if current_url and is_already_cached(current_url, public_base):
                existing_key = extract_cached_object_key(current_url, public_base)
                if existing_key:
                    info = await asyncio.to_thread(provider.head_object, existing_key)
                    if info and info.get("content_length", 0) > 0:
                        return None
                source_url = fallback_source_url if (fallback_source_url and not is_already_cached(fallback_source_url, public_base)) else None
            else:
                source_url = current_url or fallback_source_url

            if not source_url or is_already_cached(source_url, public_base):
                return None

            obj_key = key_builder(source_url)
            cached = await cache_image_asset(
                source_url,
                obj_key,
                provider,
                http_client=http_client,
                priority=priority,
            )
            return cached if (cached and cached != current_url) else None

        cached_count = 0

        new_cover_large = await _ensure_cached(
            anime.cover_image_large,
            fresh_cover_large,
            lambda u: build_versioned_object_key("covers", f"{anime.id}_large", u),
        )
        if new_cover_large:
            anime.cover_image_large = new_cover_large
            cached_count += 1

        if anime.cover_image_medium == anime.cover_image_large and new_cover_large:
            anime.cover_image_medium = new_cover_large
        elif not self._is_stopped(stop_check):
            new_cover_med = await _ensure_cached(
                anime.cover_image_medium,
                fresh_cover_medium,
                lambda u: build_versioned_object_key("covers", f"{anime.id}_medium", u),
            )
            if new_cover_med:
                anime.cover_image_medium = new_cover_med
                cached_count += 1

        if not self._is_stopped(stop_check):
            new_banner = await _ensure_cached(
                anime.banner_image,
                fresh_banner,
                lambda u: build_versioned_object_key("banners", anime.id, u),
            )
            if new_banner:
                anime.banner_image = new_banner
                cached_count += 1

        for char in (anime.characters or [])[:30]:
            if self._is_stopped(stop_check):
                break
            if char.image_url and not is_already_cached(char.image_url, public_base):
                new_cu = await cache_image_asset(
                    char.image_url,
                    build_versioned_object_key("characters", char.id, char.image_url),
                    provider,
                    http_client=http_client,
                    priority=priority,
                )
                if new_cu:
                    char.image_url = new_cu
                    db.add(char)
                    cached_count += 1
            for va in char.voice_actors or []:
                if self._is_stopped(stop_check):
                    break
                if va.image_url and not is_already_cached(va.image_url, public_base):
                    new_vu = await cache_image_asset(
                        va.image_url,
                        build_versioned_object_key("voice_actors", va.id, va.image_url),
                        provider,
                        http_client=http_client,
                        priority=priority,
                    )
                    if new_vu:
                        va.image_url = new_vu
                        db.add(va)
                        cached_count += 1

        for img in anime.images or []:
            if self._is_stopped(stop_check):
                break
            if img.image_url and not is_already_cached(img.image_url, public_base):
                img_hash = hashlib.md5(img.image_url.encode("utf-8")).hexdigest()[:12]
                new_su = await cache_image_asset(
                    img.image_url,
                    f"stills/{anime.id}_{img_hash}.jpg",
                    provider,
                    http_client=http_client,
                    priority=priority,
                )
                if new_su:
                    img.image_url = new_su
                    db.add(img)
                    cached_count += 1

        for ep in anime.episodes_list or []:
            if self._is_stopped(stop_check):
                break
            if ep.thumbnail_url and not is_already_cached(ep.thumbnail_url, public_base):
                new_eu = await cache_image_asset(
                    ep.thumbnail_url,
                    build_versioned_object_key("episodes", ep.id, ep.thumbnail_url),
                    provider,
                    http_client=http_client,
                    priority=priority,
                )
                if new_eu:
                    ep.thumbnail_url = new_eu
                    db.add(ep)
                    cached_count += 1

        db.add(anime)
        return cached_count

    async def fetch_and_ingest_anime(
        self,
        db: Optional[AsyncSession] = None,
        *,
        anime_id: Optional[int] = None,
        anilist_id: Optional[int] = None,
        mal_id: Optional[int] = None,
        title: Optional[str] = None,
        season_year: Optional[int] = None,
        format: Optional[str] = None,
        scopes: FrozenSet[str] = FetchScope.ALL,
        cache_media: bool = True,
        force_refresh: bool = False,
        priority: int = RequestPriority.BACKGROUND,
        commit: bool = True,
        stop_check: Optional[Callable[[], bool]] = None,
    ) -> FetchResult:
        """Fetch, merge, and optionally cache all online metadata & assets for one anime.

        Ensures upstream HTTP calls execute outside open write locks when no caller session is pinned,
        and respects UpstreamRequestManager rate limits and circuit breakers across all sources.
        """
        t0 = time.perf_counter()
        if self._is_stopped(stop_check):
            return FetchResult(
                anime_id=anime_id,
                status="SKIPPED",
                duration_ms=round((time.perf_counter() - t0) * 1000, 2),
            )
        lock_key = f"id:{anime_id}" if anime_id else (f"al:{anilist_id}" if anilist_id else f"title:{title}")

        async with self._lock_for(lock_key):
            return await self._run_fetch_and_ingest(
                db,
                t0=t0,
                anime_id=anime_id,
                anilist_id=anilist_id,
                mal_id=mal_id,
                title=title,
                season_year=season_year,
                format=format,
                scopes=scopes,
                cache_media=cache_media,
                force_refresh=force_refresh,
                priority=priority,
                commit=commit,
                stop_check=stop_check,
            )

    async def _run_fetch_and_ingest(
        self,
        db: Optional[AsyncSession],
        *,
        t0: float,
        anime_id: Optional[int],
        anilist_id: Optional[int],
        mal_id: Optional[int],
        title: Optional[str],
        season_year: Optional[int],
        format: Optional[str],
        scopes: FrozenSet[str],
        cache_media: bool,
        force_refresh: bool,
        priority: int,
        commit: bool,
        stop_check: Optional[Callable[[], bool]] = None,
    ) -> FetchResult:
        from app.services.anime_service import AnimeService

        sources_used: List[str] = []
        errors: List[str] = []
        scopes_applied: List[str] = []
        media_cached_count = 0

        async def _load_existing(session: AsyncSession) -> Optional[Anime]:
            if anime_id is not None:
                res = await session.execute(select(Anime).where(Anime.id == anime_id))
                return res.scalars().first()
            return await AnimeService.resolve_existing_anime(session, anilist_id=anilist_id, mal_id=mal_id)

        # Phase 1: Short read to snapshot current state before network calls
        if db is not None:
            existing = await _load_existing(db)
        else:
            async with async_session_factory() as read_db:
                existing = await _load_existing(read_db)

        if (existing and existing.is_custom) or self._is_stopped(stop_check):
            return FetchResult(
                anime_id=int(existing.id) if existing else anime_id,
                status="SKIPPED",
                duration_ms=round((time.perf_counter() - t0) * 1000, 2),
            )

        snap = _snapshot_from_anime(existing) if existing else None

        # Phase 2A: Core metadata fetch (outside DB lock when session is unmanaged)
        al_data: Optional[Dict[str, Any]] = None
        fresh_cover_large: Optional[str] = None
        fresh_cover_medium: Optional[str] = None
        fresh_banner: Optional[str] = None

        if FetchScope.METADATA in scopes or snap is None:
            al_data, al_err = await self._fetch_anilist_core(
                snap, anilist_id=anilist_id, title=title, priority=priority
            )
            if al_err:
                errors.append(al_err)
            if al_data:
                sources_used.append("anilist")
                scopes_applied.append(FetchScope.METADATA)
                cover_obj = al_data.get("coverImage") or {}
                fresh_cover_large = cover_obj.get("extraLarge") or cover_obj.get("large")
                fresh_cover_medium = cover_obj.get("medium")
                fresh_banner = al_data.get("bannerImage")
            elif snap is None and not self._is_stopped(stop_check):
                # Try waterfall fallback via Kitsu/Jikan when AniList misses on new import
                if db is not None:
                    created = await self.fetch_anime_with_fallback(
                        db,
                        anilist_id=anilist_id,
                        mal_id=mal_id,
                        title=title,
                        season_year=season_year,
                        format=format,
                        priority=priority,
                        commit=commit,
                    )
                else:
                    async with async_session_factory() as write_db:
                        created = await self.fetch_anime_with_fallback(
                            write_db,
                            anilist_id=anilist_id,
                            mal_id=mal_id,
                            title=title,
                            season_year=season_year,
                            format=format,
                            priority=priority,
                            commit=True,
                        )
                if created is None:
                    return FetchResult(
                        anime_id=None,
                        status="NOT_FOUND",
                        errors=errors,
                        duration_ms=round((time.perf_counter() - t0) * 1000, 2),
                    )
                snap = _snapshot_from_anime(created)
                sources_used.append(created.source or "provider")
                scopes_applied.append(FetchScope.METADATA)

        # Upsert core AniList data briefly if fetched
        if al_data is not None:
            if db is not None:
                persisted = await AnimeService.upsert_from_anilist(db, al_data, commit=False)
                snap = _snapshot_from_anime(persisted)
            else:
                async with async_session_factory() as write_db:
                    persisted = await AnimeService.upsert_from_anilist(write_db, al_data, commit=True)
                    snap = _snapshot_from_anime(persisted)

        if snap is None:
            return FetchResult(
                anime_id=None,
                status="NOT_FOUND",
                errors=errors,
                duration_ms=round((time.perf_counter() - t0) * 1000, 2),
            )

        # Phase 2B: Supplemental external sources (Kitsu, IMDb, Jikan, AniList relations, MangaUpdates)
        supplemental = await self._fetch_supplemental_payload(
            snap, scopes, priority, force_refresh, stop_check=stop_check
        )
        sources_used.extend(supplemental["sources_used"])
        errors.extend(supplemental["errors"])
        supp_updates: Dict[str, Any] = dict(supplemental["anime_updates"])
        if not fresh_banner and supp_updates.get("_fresh_banner"):
            fresh_banner = supp_updates.pop("_fresh_banner")
        else:
            supp_updates.pop("_fresh_banner", None)

        # Phase 3: Persist supplemental updates, episodes, stills & media cache in isolated transaction(s)
        async def _persist_all(session: AsyncSession) -> int:
            nonlocal media_cached_count
            target_res = await session.execute(
                select(Anime)
                .where(Anime.id == snap.id)
                .options(selectinload(Anime.images))
                .execution_options(populate_existing=True)
            )
            target = target_res.scalars().first()
            if not target:
                return 0

            for col, val in supp_updates.items():
                if col == "manga_verification_source" and target.manga_verification_source == "admin_verified":
                    continue
                if hasattr(target, col) and val is not None:
                    setattr(target, col, val)

            if not target.banner_image and fresh_banner:
                target.banner_image = fresh_banner

            existing_img_urls = {img.image_url for img in (target.images or []) if img.image_url}
            for img_dict in supplemental["images"]:
                u = img_dict.get("image_url")
                if u and u not in existing_img_urls:
                    existing_img_urls.add(u)
                    new_img = AnimeImage(
                        anime_id=target.id,
                        image_url=u,
                        image_type=img_dict.get("image_type", "screenshot"),
                        source=img_dict.get("source", "external"),
                        is_custom=False,
                    )
                    session.add(new_img)
                    target.images.append(new_img)
            if supplemental["images"]:
                scopes_applied.append(FetchScope.STILLS)

            rels_list = supplemental["relations_list"]
            if rels_list:
                target.relations_json = json.dumps(rels_list)
                scopes_applied.append(FetchScope.RELATIONS)

            if any(k.startswith("manga_") for k in supp_updates):
                scopes_applied.append(FetchScope.CONTINUATION)

            if FetchScope.EPISODES in scopes and not self._is_stopped(stop_check):
                try:
                    await AnimeService.get_episodes(
                        db=session,
                        anime_id=target.id,
                        force_refresh=force_refresh,
                        priority=priority,
                    )
                    scopes_applied.append(FetchScope.EPISODES)
                except Exception as ep_exc:
                    errors.append(f"episodes:{ep_exc}")

            if cache_media and FetchScope.MEDIA_CACHE in scopes and not self._is_stopped(stop_check):
                media_cached_count = await self._cache_media_assets(
                    session,
                    target.id,
                    fresh_cover_large=fresh_cover_large,
                    fresh_cover_medium=fresh_cover_medium,
                    fresh_banner=fresh_banner,
                    priority=priority,
                    stop_check=stop_check,
                )
                if media_cached_count > 0:
                    scopes_applied.append(FetchScope.MEDIA_CACHE)

            target.fetched_at = utc_now()
            session.add(target)
            if commit:
                await session.commit()
            else:
                await session.flush()
            return media_cached_count

        if db is not None:
            await _persist_all(db)
        else:
            async with async_session_factory() as write_db:
                await _persist_all(write_db)

        try:
            await cache_service.delete(f"anime_ext:{snap.id}", f"anime_detail:{snap.id}")
            if db is not None and commit:
                await SyncVersionService.bump_domains(db, ["catalog"])
        except Exception:
            pass

        unique_sources = list(dict.fromkeys(sources_used))
        unique_scopes = list(dict.fromkeys(scopes_applied))
        status = "FETCHED" if not errors else ("PARTIAL" if unique_sources or media_cached_count > 0 else "ERROR")
        duration_ms = round((time.perf_counter() - t0) * 1000, 2)

        SourceLogger.log_local_query(
            action="online_fetch_ingest",
            item_identifier=f"anime:{snap.id}",
            latency_ms=duration_ms,
            request_meta={
                "status": status,
                "sources": unique_sources,
                "scopes": unique_scopes,
                "media_cached": media_cached_count,
                "errors_count": len(errors),
            },
        )
        return FetchResult(
            anime_id=snap.id,
            status=status,
            sources_used=unique_sources,
            scopes_applied=unique_scopes,
            media_cached_count=media_cached_count,
            errors=errors,
            duration_ms=duration_ms,
        )

    async def sync_by_ids(
        self,
        anime_ids: Sequence[int],
        *,
        scopes: FrozenSet[str] = FetchScope.ALL,
        cache_media: bool = True,
        priority: int = RequestPriority.BACKGROUND,
        max_rpm: int = 45,
        stop_check: Optional[Callable[[], bool]] = None,
    ) -> BatchFetchResult:
        """Rate-paced batch ingestion over a list of anime IDs using isolated per-item sessions."""
        t0 = time.perf_counter()
        result = BatchFetchResult(total_requested=len(anime_ids))
        delay_s = max(0.25, 60.0 / max(15, min(max_rpm, 120)))

        for idx, aid in enumerate(anime_ids):
            if stop_check and stop_check():
                result.skipped += len(anime_ids) - idx
                break
            try:
                item_res = await self.fetch_and_ingest_anime(
                    None,
                    anime_id=aid,
                    scopes=scopes,
                    cache_media=cache_media,
                    force_refresh=False,
                    priority=priority,
                    commit=True,
                )
                result.media_cached_total += item_res.media_cached_count
                if item_res.status == "FETCHED":
                    result.succeeded += 1
                elif item_res.status == "PARTIAL":
                    result.partial += 1
                    result.errors.extend(item_res.errors[:2])
                elif item_res.status in ("SKIPPED", "NOT_FOUND"):
                    result.skipped += 1
                else:
                    result.failed += 1
                    result.errors.extend(item_res.errors[:2])
            except Exception as exc:
                result.failed += 1
                result.errors.append(f"anime:{aid}:{exc}")
            await asyncio.sleep(delay_s)

        result.duration_ms = round((time.perf_counter() - t0) * 1000, 2)
        return result


anime_online_fetch_service = AnimeOnlineFetchService()
