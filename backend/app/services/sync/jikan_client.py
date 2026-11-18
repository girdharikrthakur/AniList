import asyncio
import logging
import re
import time
from typing import Any, Dict, List, Optional, Tuple
import httpx
from app.config import settings
from app.services.sync.http_pool import http_pool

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

    async def _rate_limit(self):
        """Enforce polite serialized rate limiting for Jikan across concurrent tasks."""
        async with self._lock:
            now = time.monotonic()
            elapsed = now - self._last_request_time
            if elapsed < self._min_interval:
                await asyncio.sleep(self._min_interval - elapsed)
            self._last_request_time = time.monotonic()

    async def get_episodes(self, mal_id: int, page: int = 1) -> List[Dict[str, Any]]:
        """Fetch episode list for an anime by its MyAnimeList ID."""
        breaker = http_pool.breaker("jikan")
        if breaker.is_open:
            return []
        await self._rate_limit()
        url = f"{self.base_url}/anime/{mal_id}/episodes"
        try:
            client = http_pool.get_client("jikan", timeout=10.0)
            res = await client.get(url, params={"page": page})
            if res.status_code == 200:
                breaker.record_success()
                return res.json().get("data", [])
            elif res.status_code == 404:
                return []
            else:
                if res.status_code in (429, 500, 502, 503, 504):
                    breaker.record_failure(res.status_code)
                logger.warning(f"Jikan responded with {res.status_code} for anime {mal_id}")
                return []
        except Exception as e:
            breaker.record_failure()
            logger.warning(f"Failed to fetch episodes from Jikan for {mal_id}: {e}")
            return []

    async def get_pictures(self, mal_id: int) -> List[str]:
        """Fetch gallery pictures and screenshots for an anime by MyAnimeList ID."""
        breaker = http_pool.breaker("jikan")
        if breaker.is_open:
            return []
        await self._rate_limit()
        url = f"{self.base_url}/anime/{mal_id}/pictures"
        try:
            client = http_pool.get_client("jikan", timeout=10.0)
            res = await client.get(url)
            if res.status_code == 200:
                breaker.record_success()
                data = res.json().get("data", [])
                pictures = []
                for item in data:
                    jpg = item.get("jpg", {})
                    pic = jpg.get("large_image_url") or jpg.get("image_url")
                    if pic and pic not in pictures:
                        pictures.append(pic)
                return pictures
            if res.status_code >= 429:
                breaker.record_failure(res.status_code)
            return []
        except Exception as e:
            breaker.record_failure()
            logger.warning(f"Failed to fetch pictures from Jikan for {mal_id}: {e}")
            return []

    async def get_relations(self, mal_id: int) -> List[Dict[str, Any]]:
        """Fetch prequel, sequel, and franchise relations by MyAnimeList ID."""
        breaker = http_pool.breaker("jikan")
        if breaker.is_open:
            return []
        await self._rate_limit()
        url = f"{self.base_url}/anime/{mal_id}/relations"
        try:
            client = http_pool.get_client("jikan", timeout=10.0)
            res = await client.get(url)
            if res.status_code == 200:
                breaker.record_success()
                return res.json().get("data", [])
            if res.status_code >= 429:
                breaker.record_failure(res.status_code)
            return []
        except Exception as e:
            breaker.record_failure()
            logger.warning(f"Failed to fetch relations from Jikan for {mal_id}: {e}")
            return []

    async def get_themes(self, mal_id: int) -> Dict[str, List[str]]:
        """Fetch Opening (OP) and Ending (ED) theme songs by MyAnimeList ID."""
        breaker = http_pool.breaker("jikan")
        if breaker.is_open:
            return {"openings": [], "endings": []}
        await self._rate_limit()
        url = f"{self.base_url}/anime/{mal_id}/themes"
        try:
            client = http_pool.get_client("jikan", timeout=10.0)
            res = await client.get(url)
            if res.status_code == 200:
                breaker.record_success()
                data = res.json().get("data", {})
                return {
                    "openings": data.get("openings") or [],
                    "endings": data.get("endings") or [],
                }
            if res.status_code >= 429:
                breaker.record_failure(res.status_code)
        except Exception as e:
            breaker.record_failure()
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
    ) -> Tuple[List[Dict[str, Any]], bool]:
        """Search MyAnimeList via Jikan v4 and return normalized anime payloads."""
        await self._rate_limit()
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
        breaker = http_pool.breaker("jikan")
        if breaker.is_open:
            return [], False
        try:
            client = http_pool.get_client("jikan", timeout=10.0)
            res = await client.get(url, params=params)
            if res.status_code != 200:
                if res.status_code >= 429:
                    breaker.record_failure(res.status_code)
                logger.warning(f"Jikan search responded with {res.status_code} for q={query}")
                return [], False
            breaker.record_success()
            body = res.json()
            raw_items = body.get("data", []) or []
            has_next = bool((body.get("pagination") or {}).get("has_next_page", False))
            return [_normalize_jikan_anime(item) for item in raw_items], has_next
        except Exception as e:
            breaker.record_failure()
            logger.warning(f"Failed to search anime via Jikan (q={query}): {e}")
            return [], False


jikan_client = JikanClient()
