import asyncio
import logging
import re
import time
from typing import Any, Dict, List, Optional, Tuple
import httpx
from app.config import settings
from app.core.cache import cache_service
from app.services.sync.http_pool import http_pool
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)

_JIKAN_FORMAT_TO_TYPE = {
    "TV": "tv",
    "TV_SHORT": "tv",
    "MOVIE": "movie",
    "OVA": "ova",
    "ONA": "ona",
    "SPECIAL": "special",
    "MUSIC": "music",
}

_JIKAN_STATUS_TO_PARAM = {
    "RELEASING": "airing",
    "FINISHED": "complete",
    "NOT_YET_RELEASED": "upcoming",
}

_JIKAN_REV_STATUS = {
    "Currently Airing": "RELEASING",
    "Finished Airing": "FINISHED",
    "Not yet aired": "NOT_YET_RELEASED",
}

_JIKAN_REV_TYPE = {
    "TV": "TV",
    "Movie": "MOVIE",
    "OVA": "OVA",
    "ONA": "ONA",
    "Special": "SPECIAL",
    "Music": "MUSIC",
}

_JIKAN_SORT_PARAMS = {
    "score": ("score", "desc"),
    "year": ("start_date", "desc"),
    "title": ("title", "asc"),
    "trending": ("members", "desc"),
    "popularity": ("members", "desc"),
}


def _parse_jikan_duration(duration_text: Optional[str]) -> Optional[int]:
    if not duration_text:
        return None
    match = re.search(r"(\d+)\s*min", duration_text)
    return int(match.group(1)) if match else None


def _extract_jikan_year(item: Dict[str, Any]) -> Optional[int]:
    if item.get("year"):
        return int(item["year"])
    aired_from = (item.get("aired") or {}).get("from")
    if isinstance(aired_from, str) and len(aired_from) >= 4 and aired_from[:4].isdigit():
        return int(aired_from[:4])
    return None


def _normalize_jikan_anime(item: Dict[str, Any]) -> Dict[str, Any]:
    images = (item.get("images") or {}).get("jpg") or {}
    genres = [g["name"] for g in (item.get("genres") or []) if isinstance(g, dict) and g.get("name")]
    tags = [
        {"name": t["name"], "rank": None, "isMediaSpoiler": False}
        for t in (item.get("themes") or [])
        if isinstance(t, dict) and t.get("name")
    ]
    raw_score = item.get("score")
    return {
        "mal_id": item.get("mal_id"),
        "title_romaji": item.get("title") or item.get("title_english") or "Unknown",
        "title_english": item.get("title_english"),
        "title_native": item.get("title_japanese"),
        "description": item.get("synopsis"),
        "cover_image_large": images.get("large_image_url") or images.get("image_url"),
        "cover_image_medium": images.get("image_url") or images.get("small_image_url"),
        "status": _JIKAN_REV_STATUS.get(item.get("status") or ""),
        "format": _JIKAN_REV_TYPE.get(item.get("type") or ""),
        "episodes": item.get("episodes"),
        "duration": _parse_jikan_duration(item.get("duration")),
        "season": (item.get("season") or "").upper() or None,
        "season_year": _extract_jikan_year(item),
        "avg_score": float(raw_score) if raw_score is not None else None,
        "popularity": item.get("members"),
        "source": "jikan",
        "genres": genres,
        "tags": tags,
    }


class JikanClient:
    """Async client for querying the Jikan REST API (MyAnimeList data)."""

    def __init__(self, base_url: Optional[str] = None):
        self.base_url = (base_url or settings.JIKAN_REST_URL).rstrip("/")
        self._last_request_time = 0.0
        self._min_interval = 0.35  # Jikan limit: max 3 requests/sec
        self._lock = asyncio.Lock()

    @property
    def is_enabled(self) -> bool:
        """Check whether Jikan queries are enabled (e.g. via local self-hosted container)."""
        return bool(getattr(settings, "JIKAN_ENABLED", False))

    async def _rate_limit(self) -> None:
        """Space outbound Jikan API requests using a monotonic per-client interval lock."""
        async with self._lock:
            now = time.monotonic()
            wait_for = self._min_interval - (now - self._last_request_time)
            if wait_for > 0:
                await asyncio.sleep(wait_for)
            self._last_request_time = time.monotonic()

    def _get_client(self) -> httpx.AsyncClient:
        timeout = float(getattr(settings, "JIKAN_TIMEOUT_SECONDS", 4.0))
        return http_pool.get_client(
            "jikan",
            timeout=timeout,
            headers={
                "User-Agent": "AniTrack/2.0 (compatible; anime catalog)",
                "Accept": "application/json",
            },
        )

    async def _get(
        self,
        url: str,
        params: Optional[Dict[str, Any]] = None,
        action: str = "jikan_get",
        item_identifier: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> httpx.Response:
        client = self._get_client()

        async def _dispatch() -> httpx.Response:
            r = await client.get(url, params=params)
            if r.status_code == 429:
                r.raise_for_status()
            return r

        return await upstream_request_manager.execute(
            "jikan",
            _dispatch,
            priority=priority,
            dedupe_key=item_identifier,
            action_name=action,
        )

    async def get_episodes(
        self,
        mal_id: int,
        page: int = 1,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Fetch episode list for an anime by its MyAnimeList ID."""
        if not self.is_enabled:
            return []
        breaker = http_pool.breaker("jikan")
        item_id = f"mal:{mal_id}"
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "jikan",
                "get_episodes",
                "CIRCUIT_OPEN",
                item_identifier=item_id,
                error_message="Jikan circuit breaker open due to upstream rate limits",
                is_cached=False,
            )
            return []

        cache_key = f"jikan:episodes:{mal_id}:{page}"
        try:
            cached_data = await cache_service.get_json(cache_key)
            if cached_data is not None and isinstance(cached_data, list):
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_episodes",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=0.5,
                    item_identifier=item_id,
                    request_meta={"episodes_count": len(cached_data), "page": page, "cached": True},
                    is_cached=True,
                )
                return cached_data
        except Exception:
            pass

        url = f"{self.base_url}/anime/{mal_id}/episodes"

        async def _compute_jikan_eps() -> Optional[List[Dict[str, Any]]]:
            t0 = time.monotonic()
            try:
                res = await self._get(
                    url,
                    params={"page": page},
                    action="get_episodes",
                    item_identifier=item_id,
                    priority=priority,
                )
                latency_ms = (time.monotonic() - t0) * 1000
                if res.status_code == 200:
                    breaker.record_success()
                    data = res.json().get("data", [])
                    SourceLogger.fire_and_forget(
                        "jikan",
                        "get_episodes",
                        "SUCCESS",
                        http_status=200,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        request_meta={"episodes_count": len(data), "page": page},
                        is_cached=False,
                    )
                    return data
                elif res.status_code == 404:
                    SourceLogger.fire_and_forget(
                        "jikan",
                        "get_episodes",
                        "FAILED",
                        http_status=404,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message=f"Anime {mal_id} not found on MyAnimeList",
                        is_cached=False,
                    )
                    return []
                elif res.status_code == 429:
                    breaker.record_failure(429)
                    SourceLogger.fire_and_forget(
                        "jikan",
                        "get_episodes",
                        "RATE_LIMITED",
                        http_status=429,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message="Jikan 3 req/sec rate limit exceeded (HTTP 429)",
                        is_cached=False,
                    )
                    return None
                else:
                    if res.status_code in (500, 502, 503, 504):
                        breaker.record_failure(res.status_code)
                    SourceLogger.fire_and_forget(
                        "jikan",
                        "get_episodes",
                        "FAILED",
                        http_status=res.status_code,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message=f"Jikan returned HTTP {res.status_code}",
                        is_cached=False,
                    )
                    logger.warning(f"Jikan responded with {res.status_code} for anime {mal_id}")
                    return None
            except Exception as e:
                latency_ms = (time.monotonic() - t0) * 1000
                breaker.record_failure()
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_episodes",
                    "FAILED",
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message=str(e),
                    is_cached=False,
                )
                logger.warning(f"Failed to fetch episodes from Jikan for {mal_id}: {e}")
                return None

        result = await cache_service.get_or_set_singleflight(
            cache_key,
            ttl_seconds=86400,
            factory=_compute_jikan_eps,
        )
        if not isinstance(result, list):
            return []
        if not result:
            try:
                await cache_service.set_json(cache_key, [], ttl_seconds=3600)
            except Exception:
                pass
        return result

    async def get_pictures(
        self,
        mal_id: int,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[str]:
        """Fetch gallery pictures and screenshots for an anime by MyAnimeList ID."""
        if not self.is_enabled:
            return []
        breaker = http_pool.breaker("jikan")
        item_id = f"mal:{mal_id}"
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "jikan",
                "get_pictures",
                "CIRCUIT_OPEN",
                item_identifier=item_id,
                error_message="Jikan circuit breaker open",
            )
            return []
        url = f"{self.base_url}/anime/{mal_id}/pictures"
        t0 = time.monotonic()
        try:
            res = await self._get(
                url,
                action="get_pictures",
                item_identifier=item_id,
                priority=priority,
            )
            latency_ms = (time.monotonic() - t0) * 1000
            if res.status_code == 200:
                breaker.record_success()
                data = res.json().get("data", [])
                pictures = []
                for item in data:
                    jpg = item.get("jpg", {})
                    pic = jpg.get("large_image_url") or jpg.get("image_url")
                    if pic and pic not in pictures:
                        pictures.append(pic)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_pictures",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    request_meta={"pictures_count": len(pictures)},
                )
                return pictures
            if res.status_code == 429:
                breaker.record_failure(429)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_pictures",
                    "RATE_LIMITED",
                    http_status=429,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message="Jikan rate limit exceeded (HTTP 429)",
                )
                return []
            if res.status_code >= 400:
                breaker.record_failure(res.status_code)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_pictures",
                    "FAILED",
                    http_status=res.status_code,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message=f"Jikan pictures returned HTTP {res.status_code}",
                )
            return []
        except Exception as e:
            latency_ms = (time.monotonic() - t0) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "jikan",
                "get_pictures",
                "FAILED",
                latency_ms=latency_ms,
                item_identifier=item_id,
                error_message=str(e),
            )
            logger.warning(f"Failed to fetch pictures from Jikan for {mal_id}: {e}")
            return []

    async def get_relations(
        self,
        mal_id: int,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Fetch prequel, sequel, and franchise relations by MyAnimeList ID."""
        if not self.is_enabled:
            return []
        breaker = http_pool.breaker("jikan")
        item_id = f"mal:{mal_id}"
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "jikan",
                "get_relations",
                "CIRCUIT_OPEN",
                item_identifier=item_id,
                error_message="Jikan circuit breaker open",
            )
            return []
        url = f"{self.base_url}/anime/{mal_id}/relations"
        t0 = time.monotonic()
        try:
            res = await self._get(
                url,
                action="get_relations",
                item_identifier=item_id,
                priority=priority,
            )
            latency_ms = (time.monotonic() - t0) * 1000
            if res.status_code == 200:
                breaker.record_success()
                data = res.json().get("data", [])
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_relations",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    request_meta={"relations_count": len(data)},
                )
                return data
            if res.status_code == 429:
                breaker.record_failure(429)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_relations",
                    "RATE_LIMITED",
                    http_status=429,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message="Jikan rate limit exceeded (HTTP 429)",
                )
                return []
            if res.status_code >= 400:
                breaker.record_failure(res.status_code)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_relations",
                    "FAILED",
                    http_status=res.status_code,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message=f"Jikan relations returned HTTP {res.status_code}",
                )
            return []
        except Exception as e:
            latency_ms = (time.monotonic() - t0) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "jikan",
                "get_relations",
                "FAILED",
                latency_ms=latency_ms,
                item_identifier=item_id,
                error_message=str(e),
            )
            logger.warning(f"Failed to fetch relations from Jikan for {mal_id}: {e}")
            return []

    async def get_themes(
        self,
        mal_id: int,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Dict[str, List[str]]:
        """Fetch Opening (OP) and Ending (ED) theme songs by MyAnimeList ID."""
        if not self.is_enabled:
            return {"openings": [], "endings": []}
        breaker = http_pool.breaker("jikan")
        item_id = f"mal:{mal_id}"
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "jikan",
                "get_themes",
                "CIRCUIT_OPEN",
                item_identifier=item_id,
                error_message="Jikan circuit breaker open",
            )
            return {"openings": [], "endings": []}
        url = f"{self.base_url}/anime/{mal_id}/themes"
        t0 = time.monotonic()
        try:
            res = await self._get(
                url,
                action="get_themes",
                item_identifier=item_id,
                priority=priority,
            )
            latency_ms = (time.monotonic() - t0) * 1000
            if res.status_code == 200:
                breaker.record_success()
                data = res.json().get("data", {})
                openings = data.get("openings") or []
                endings = data.get("endings") or []
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_themes",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    request_meta={"openings_count": len(openings), "endings_count": len(endings)},
                )
                return {
                    "openings": openings,
                    "endings": endings,
                }
            if res.status_code == 429:
                breaker.record_failure(429)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_themes",
                    "RATE_LIMITED",
                    http_status=429,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message="Jikan rate limit exceeded (HTTP 429)",
                )
            elif res.status_code >= 400:
                breaker.record_failure(res.status_code)
                SourceLogger.fire_and_forget(
                    "jikan",
                    "get_themes",
                    "FAILED",
                    http_status=res.status_code,
                    latency_ms=latency_ms,
                    item_identifier=item_id,
                    error_message=f"Jikan themes returned HTTP {res.status_code}",
                )
        except Exception as e:
            latency_ms = (time.monotonic() - t0) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "jikan",
                "get_themes",
                "FAILED",
                latency_ms=latency_ms,
                item_identifier=item_id,
                error_message=str(e),
            )
            logger.debug(f"Failed to fetch themes from Jikan for {mal_id}: {e}")
        return {"openings": [], "endings": []}

    async def search_anime(
        self,
        query: Optional[str] = None,
        page: int = 1,
        per_page: int = 20,
        format: Optional[str] = None,
        status: Optional[str] = None,
        min_score: Optional[float] = None,
        sort: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Tuple[List[Dict[str, Any]], bool]:
        """Search MyAnimeList via Jikan v4 and return normalized anime payloads."""
        if not self.is_enabled:
            return [], False
        params: Dict[str, Any] = {
            "page": max(1, page),
            "limit": min(max(per_page, 1), 25),
            "sfw": "true",
        }
        if query and query.strip():
            params["q"] = query.strip()
        if format:
            mapped_type = _JIKAN_FORMAT_TO_TYPE.get(format.upper())
            if mapped_type:
                params["type"] = mapped_type
        if status:
            mapped_status = _JIKAN_STATUS_TO_PARAM.get(status.upper())
            if mapped_status:
                params["status"] = mapped_status
        if min_score is not None:
            params["min_score"] = min_score

        if sort and not (query and query.strip() and sort == "popularity"):
            order_by, direction = _JIKAN_SORT_PARAMS.get(sort, ("members", "desc"))
            params["order_by"] = order_by
            params["sort"] = direction

        url = f"{self.base_url}/anime"
        item_id = f"search:{query or 'all'}"
        breaker = http_pool.breaker("jikan")
        if breaker.should_block(is_interactive=(priority == RequestPriority.INTERACTIVE)):
            SourceLogger.fire_and_forget(
                "jikan",
                "search_anime",
                "CIRCUIT_OPEN",
                item_identifier=item_id,
                error_message="Jikan circuit breaker open",
            )
            return [], False
        t0 = time.monotonic()
        try:
            res = await self._get(
                url,
                params=params,
                action="search_anime",
                item_identifier=item_id,
                priority=priority,
            )
            latency_ms = (time.monotonic() - t0) * 1000
            if res.status_code != 200:
                if res.status_code == 429:
                    breaker.record_failure(429)
                    SourceLogger.fire_and_forget(
                        "jikan",
                        "search_anime",
                        "RATE_LIMITED",
                        http_status=429,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message="Jikan search rate limit exceeded (HTTP 429)",
                    )
                else:
                    breaker.record_failure(res.status_code)
                    SourceLogger.fire_and_forget(
                        "jikan",
                        "search_anime",
                        "FAILED",
                        http_status=res.status_code,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message=f"Jikan search returned HTTP {res.status_code}",
                    )
                logger.warning(f"Jikan search responded with {res.status_code} for q={query}")
                return [], False
            breaker.record_success()
            body = res.json()
            raw_items = body.get("data", []) or []
            has_next = bool((body.get("pagination") or {}).get("has_next_page", False))
            SourceLogger.fire_and_forget(
                "jikan",
                "search_anime",
                "SUCCESS",
                http_status=200,
                latency_ms=latency_ms,
                item_identifier=item_id,
                request_meta={"count": len(raw_items), "has_next": has_next},
            )
            return [_normalize_jikan_anime(item) for item in raw_items], has_next
        except Exception as e:
            latency_ms = (time.monotonic() - t0) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "jikan",
                "search_anime",
                "FAILED",
                latency_ms=latency_ms,
                item_identifier=item_id,
                error_message=str(e),
            )
            logger.warning(f"Failed to search anime via Jikan (q={query}): {e}")
            return [], False


jikan_client = JikanClient()
