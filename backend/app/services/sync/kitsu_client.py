import asyncio
import logging
import time
from typing import Any, Dict, List, Optional, Tuple
import httpx
from app.core.cache import cache_service
from app.services.sync.http_pool import http_pool
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)

KITSU_BASE_URL = "https://kitsu.io/api/edge"

_KITSU_HEADERS = {
    "Accept": "application/vnd.api+json",
    "Content-Type": "application/vnd.api+json",
}

_KITSU_FORMAT_TO_SUBTYPE = {
    "TV": "TV",
    "TV_SHORT": "TV",
    "MOVIE": "movie",
    "OVA": "OVA",
    "ONA": "ONA",
    "SPECIAL": "special",
    "MUSIC": "music",
}

_KITSU_STATUS_TO_PARAM = {
    "RELEASING": "current",
    "FINISHED": "finished",
    "NOT_YET_RELEASED": "upcoming",
}

_KITSU_REV_STATUS = {
    "current": "RELEASING",
    "finished": "FINISHED",
    "upcoming": "NOT_YET_RELEASED",
    "tba": "NOT_YET_RELEASED",
}

_KITSU_REV_SUBTYPE = {
    "TV": "TV",
    "movie": "MOVIE",
    "OVA": "OVA",
    "ONA": "ONA",
    "special": "SPECIAL",
    "music": "MUSIC",
}


def _normalize_kitsu_anime(item: Dict[str, Any]) -> Dict[str, Any]:
    attrs = item.get("attributes") or {}
    titles = attrs.get("titles") or {}
    poster = attrs.get("posterImage") or {}
    cover = attrs.get("coverImage") or {}

    raw_rating = attrs.get("averageRating")
    avg_score: Optional[float] = None
    if raw_rating is not None:
        try:
            avg_score = round(float(raw_rating) / 10.0, 2)
        except (TypeError, ValueError):
            avg_score = None

    start_date = attrs.get("startDate")
    season_year: Optional[int] = None
    if isinstance(start_date, str) and len(start_date) >= 4 and start_date[:4].isdigit():
        season_year = int(start_date[:4])

    return {
        "mal_id": None,
        "title_romaji": titles.get("en_jp") or attrs.get("canonicalTitle") or titles.get("en") or "Unknown",
        "title_english": titles.get("en") or titles.get("en_us"),
        "title_native": titles.get("ja_jp"),
        "description": attrs.get("synopsis"),
        "cover_image_large": poster.get("large") or poster.get("original") or poster.get("medium"),
        "cover_image_medium": poster.get("medium") or poster.get("small") or poster.get("large"),
        "banner_image": cover.get("original") or cover.get("large"),
        "status": _KITSU_REV_STATUS.get((attrs.get("status") or "").lower()),
        "format": _KITSU_REV_SUBTYPE.get(attrs.get("subtype") or ""),
        "episodes": attrs.get("episodeCount"),
        "duration": attrs.get("episodeLength"),
        "season": None,
        "season_year": season_year,
        "avg_score": avg_score,
        "popularity": attrs.get("userCount"),
        "source": "kitsu",
        "genres": [],
        "tags": [],
    }


class KitsuClient:
    """Async client for querying the Kitsu Anime API for age ratings and episode thumbnails."""

    def __init__(self, base_url: str = KITSU_BASE_URL):
        self.base_url = base_url.rstrip("/")

    async def _get(
        self,
        url: str,
        params: Optional[Dict[str, Any]] = None,
        headers: Optional[Dict[str, str]] = None,
        action: str = "kitsu_get",
        item_identifier: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> httpx.Response:
        client = http_pool.get_client("kitsu", timeout=10.0)

        async def _dispatch() -> httpx.Response:
            r = await client.get(url, params=params, headers=headers)
            if r.status_code == 429:
                r.raise_for_status()
            return r

        return await upstream_request_manager.execute(
            "kitsu",
            _dispatch,
            priority=priority,
            dedupe_key=item_identifier,
            action_name=action,
        )

    async def get_anime_info(
        self,
        title: str,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Optional[Dict[str, Any]]:
        """Fetch supplemental anime metadata (ageRating, episodeLength, poster) by title."""
        if not title or len(title.strip()) < 2:
            return None

        clean_title = title.strip()
        cache_key = f"kitsu:info:{clean_title.lower()}"
        try:
            cached = await cache_service.get_json(cache_key)
            if isinstance(cached, dict):
                if cached.get("_miss"):
                    return None
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_anime_info",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=0.5,
                    item_identifier=clean_title,
                    request_meta={"cached": True},
                    is_cached=True,
                )
                return cached
        except Exception:
            pass

        url = f"{self.base_url}/anime"
        headers = {
            "Accept": "application/vnd.api+json",
            "Content-Type": "application/vnd.api+json",
        }
        params = {
            "filter[text]": clean_title,
            "page[limit]": 1,
        }

        breaker = http_pool.breaker("kitsu")
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "kitsu",
                "get_anime_info",
                "CIRCUIT_OPEN",
                item_identifier=clean_title,
                error_message="Kitsu circuit breaker is open",
            )
            return None

        async def _compute_info() -> Dict[str, Any]:
            t0 = time.monotonic()
            try:
                res = await self._get(
                    url,
                    params=params,
                    headers=headers,
                    action="get_anime_info",
                    item_identifier=clean_title,
                    priority=priority,
                )
                latency_ms = (time.monotonic() - t0) * 1000
                if res.status_code == 200:
                    breaker.record_success()
                    data = res.json().get("data", [])
                    if data:
                        attrs = data[0].get("attributes", {})
                        SourceLogger.fire_and_forget(
                            "kitsu",
                            "get_anime_info",
                            "SUCCESS",
                            http_status=200,
                            latency_ms=latency_ms,
                            item_identifier=clean_title,
                            request_meta={"kitsu_id": data[0].get("id"), "age_rating": attrs.get("ageRating")},
                        )
                        return {
                            "age_rating": attrs.get("ageRating"),
                            "age_rating_guide": attrs.get("ageRatingGuide"),
                            "episode_length": attrs.get("episodeLength"),
                            "cover_image": (attrs.get("coverImage") or {}).get("large"),
                            "poster_image": (attrs.get("posterImage") or {}).get("large"),
                            "youtube_video_id": attrs.get("youtubeVideoId"),
                        }
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_anime_info",
                        "NOT_FOUND",
                        http_status=200,
                        latency_ms=latency_ms,
                        item_identifier=clean_title,
                        error_message="No anime found in Kitsu for title",
                    )
                    return {"_miss": True}
                if res.status_code == 429:
                    breaker.record_failure(429)
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_anime_info",
                        "RATE_LIMITED",
                        http_status=429,
                        latency_ms=latency_ms,
                        item_identifier=clean_title,
                        error_message="Kitsu rate limit exceeded (HTTP 429)",
                    )
                else:
                    breaker.record_failure(res.status_code)
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_anime_info",
                        "FAILED",
                        http_status=res.status_code,
                        latency_ms=latency_ms,
                        item_identifier=clean_title,
                        error_message=f"Kitsu returned HTTP {res.status_code}",
                    )
                return {"_miss": True, "_transient": True}
            except Exception as e:
                latency_ms = (time.monotonic() - t0) * 1000
                breaker.record_failure()
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_anime_info",
                    "FAILED",
                    latency_ms=latency_ms,
                    item_identifier=clean_title,
                    error_message=str(e),
                )
                logger.debug(f"Kitsu lookup failed for '{title}': {e}")
                return {"_miss": True, "_transient": True}

        result = await cache_service.get_or_set_singleflight(
            cache_key,
            ttl_seconds=86400,
            factory=_compute_info,
        )
        if not isinstance(result, dict) or result.get("_miss"):
            if isinstance(result, dict) and result.get("_transient"):
                await cache_service.delete(cache_key)
            elif isinstance(result, dict) and result.get("_miss"):
                await cache_service.set_json(cache_key, {"_miss": True}, ttl_seconds=3600)
            return None
        return result

    async def get_screenshots(
        self,
        title: str,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[str]:
        """Fetch real high-resolution episode screenshots and stills from Kitsu."""
        if not title or len(title.strip()) < 2:
            return []

        clean_title = title.strip()
        cache_key = f"kitsu:shots:{clean_title.lower()}"
        try:
            cached = await cache_service.get_json(cache_key)
            if isinstance(cached, list):
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_screenshots",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=0.5,
                    item_identifier=clean_title,
                    request_meta={"screenshots_count": len(cached), "cached": True},
                    is_cached=True,
                )
                return cached
        except Exception:
            pass

        url = f"{self.base_url}/anime"
        headers = {
            "Accept": "application/vnd.api+json",
            "Content-Type": "application/vnd.api+json",
        }
        params = {
            "filter[text]": clean_title,
            "include": "episodes",
            "page[limit]": 1,
        }

        breaker = http_pool.breaker("kitsu")
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "kitsu",
                "get_screenshots",
                "CIRCUIT_OPEN",
                item_identifier=clean_title,
                error_message="Kitsu circuit breaker is open",
            )
            return []

        async def _compute_shots() -> Optional[List[str]]:
            screenshots: List[str] = []
            t0 = time.monotonic()
            try:
                res = await self._get(
                    url,
                    params=params,
                    headers=headers,
                    action="get_screenshots",
                    item_identifier=clean_title,
                    priority=priority,
                )
                latency_ms = (time.monotonic() - t0) * 1000
                if res.status_code == 200:
                    breaker.record_success()
                    body = res.json()
                    included = body.get("included", [])
                    for item in included:
                        if item.get("type") == "episodes":
                            thumb = item.get("attributes", {}).get("thumbnail")
                            if isinstance(thumb, dict):
                                img = thumb.get("original") or thumb.get("large") or thumb.get("medium")
                                if img and img not in screenshots:
                                    screenshots.append(img)

                    # Also check cover image as supplemental still
                    data = body.get("data", [])
                    if data:
                        cover = data[0].get("attributes", {}).get("coverImage")
                        if isinstance(cover, dict):
                            cover_orig = cover.get("original") or cover.get("large")
                            if cover_orig and cover_orig not in screenshots:
                                screenshots.append(cover_orig)

                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_screenshots",
                        "SUCCESS",
                        http_status=200,
                        latency_ms=latency_ms,
                        item_identifier=clean_title,
                        request_meta={"screenshots_count": len(screenshots)},
                    )
                    return screenshots
                elif res.status_code == 429:
                    breaker.record_failure(429)
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_screenshots",
                        "RATE_LIMITED",
                        http_status=429,
                        latency_ms=latency_ms,
                        item_identifier=clean_title,
                        error_message="Kitsu rate limit exceeded (HTTP 429)",
                    )
                else:
                    breaker.record_failure(res.status_code)
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_screenshots",
                        "FAILED",
                        http_status=res.status_code,
                        latency_ms=latency_ms,
                        item_identifier=clean_title,
                        error_message=f"Kitsu screenshots returned HTTP {res.status_code}",
                    )
                return None
            except Exception as e:
                latency_ms = (time.monotonic() - t0) * 1000
                breaker.record_failure()
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_screenshots",
                    "FAILED",
                    latency_ms=latency_ms,
                    item_identifier=clean_title,
                    error_message=str(e),
                )
                logger.debug(f"Kitsu screenshots fetch failed for '{title}': {e}")
                return None

        result = await cache_service.get_or_set_singleflight(
            cache_key,
            ttl_seconds=86400,
            factory=_compute_shots,
        )
        if isinstance(result, list) and not result:
            await cache_service.set_json(cache_key, [], ttl_seconds=3600)
        return list(result) if isinstance(result, list) else []

    @staticmethod
    def _pick_best_kitsu_match(
        candidates: List[Dict[str, Any]],
        search_titles: List[str],
        expected_episodes: Optional[int] = None,
    ) -> Optional[str]:
        """Select the best matching Kitsu anime ID across candidate results."""
        if not candidates:
            return None
        normalized_queries = {t.strip().lower() for t in search_titles if t and t.strip()}
        best_id = candidates[0].get("id")
        best_score = -1

        for item in candidates:
            attrs = item.get("attributes") or {}
            titles_map = attrs.get("titles") or {}
            cand_titles = [
                attrs.get("canonicalTitle") or "",
                titles_map.get("en") or "",
                titles_map.get("en_us") or "",
                titles_map.get("en_jp") or "",
                titles_map.get("ja_jp") or "",
            ]
            cand_lower = [c.strip().lower() for c in cand_titles if c and c.strip()]

            score = 0
            for q in normalized_queries:
                if q in cand_lower:
                    score += 10
                elif any(q in c or c in q for c in cand_lower):
                    score += 4

            ep_count = attrs.get("episodeCount")
            if expected_episodes and ep_count == expected_episodes:
                score += 6
            elif ep_count and ep_count > 1:
                score += 1

            if score > best_score:
                best_score = score
                best_id = item.get("id")

        return str(best_id) if best_id else None

    async def get_episodes_data(
        self,
        title: str,
        limit: int = 50,
        alt_titles: Optional[List[str]] = None,
        expected_episodes: Optional[int] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Fetch detailed episode records (number, title, air_date, synopsis, thumbnail_url) from Kitsu."""
        search_candidates = [t.strip() for t in [title, *(alt_titles or [])] if t and len(t.strip()) >= 2]
        if not search_candidates:
            return []

        cache_key = f"kitsu:episodes:{search_candidates[0].lower().strip()}"
        try:
            cached_eps = await cache_service.get_json(cache_key)
            if cached_eps is not None and isinstance(cached_eps, list):
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_episodes_data",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=0.5,
                    item_identifier=title,
                    request_meta={"kitsu_id": "cached", "episodes_count": len(cached_eps), "cached": True},
                    is_cached=True,
                )
                return cached_eps[:limit]
        except Exception:
            pass

        headers = {
            "Accept": "application/vnd.api+json",
            "Content-Type": "application/vnd.api+json",
        }
        breaker = http_pool.breaker("kitsu")
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "kitsu",
                "get_episodes_data",
                "CIRCUIT_OPEN",
                item_identifier=title,
                error_message="Kitsu circuit breaker open",
                is_cached=False,
            )
            return []

        async def _compute_episodes() -> Optional[List[Dict[str, Any]]]:
            episodes_out: List[Dict[str, Any]] = []
            t0 = time.monotonic()
            try:
                kitsu_id: Optional[str] = None
                for query_title in dict.fromkeys(search_candidates):
                    res = await self._get(
                        f"{self.base_url}/anime",
                        params={"filter[text]": query_title, "page[limit]": 5},
                        headers=headers,
                        action="resolve_kitsu_id",
                        item_identifier=query_title,
                        priority=priority,
                    )
                    if res.status_code != 200:
                        continue
                    data = res.json().get("data", [])
                    kitsu_id = self._pick_best_kitsu_match(
                        data,
                        search_candidates,
                        expected_episodes=expected_episodes,
                    )
                    if kitsu_id:
                        break

                if not kitsu_id:
                    latency_ms = (time.monotonic() - t0) * 1000
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_episodes_data",
                        "FAILED",
                        latency_ms=latency_ms,
                        item_identifier=title,
                        error_message="Could not resolve matching Kitsu anime ID",
                        is_cached=False,
                    )
                    return []

                # Fetch up to 5 pages of 20 episodes (100 episodes) concurrently
                fetch_target = max(limit, 60)
                page_size = 20
                max_pages = max(1, (fetch_target + page_size - 1) // page_size)
                max_pages = min(max_pages, 5)

                async def _fetch_page(offset: int):
                    return await self._get(
                        f"{self.base_url}/anime/{kitsu_id}/episodes",
                        params={"page[limit]": page_size, "page[offset]": offset, "sort": "number"},
                        headers=headers,
                        action="get_episodes_data",
                        item_identifier=f"kitsu:{kitsu_id}:p{offset}",
                        priority=priority,
                    )

                responses = await asyncio.gather(
                    *[_fetch_page(i * page_size) for i in range(max_pages)],
                    return_exceptions=True,
                )
                any_200 = False
                for r in responses:
                    if isinstance(r, Exception) or r.status_code != 200:
                        continue
                    any_200 = True
                    for ep in r.json().get("data", []):
                        attrs = ep.get("attributes", {})
                        ep_num = attrs.get("number")
                        if not ep_num:
                            continue
                        titles_map = attrs.get("titles") or {}
                        ep_title = (
                            attrs.get("canonicalTitle")
                            or titles_map.get("en_us")
                            or titles_map.get("en_jp")
                        )
                        thumb = attrs.get("thumbnail")
                        thumb_url = None
                        if isinstance(thumb, dict):
                            thumb_url = (
                                thumb.get("original")
                                or thumb.get("large")
                                or thumb.get("medium")
                                or thumb.get("small")
                            )
                        episodes_out.append({
                            "number": int(ep_num),
                            "title": ep_title,
                            "air_date": attrs.get("airdate"),
                            "synopsis": attrs.get("synopsis"),
                            "thumbnail_url": thumb_url,
                        })

                latency_ms = (time.monotonic() - t0) * 1000
                if not any_200:
                    breaker.record_failure()
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "get_episodes_data",
                        "FAILED",
                        latency_ms=latency_ms,
                        item_identifier=title,
                        error_message="Failed to fetch episode pages from Kitsu",
                        is_cached=False,
                    )
                    return None

                breaker.record_success()
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_episodes_data",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=latency_ms,
                    item_identifier=title,
                    request_meta={"kitsu_id": kitsu_id, "episodes_count": len(episodes_out)},
                    is_cached=False,
                )
                episodes_out.sort(key=lambda e: e["number"])
                return episodes_out
            except Exception as e:
                latency_ms = (time.monotonic() - t0) * 1000
                breaker.record_failure()
                SourceLogger.fire_and_forget(
                    "kitsu",
                    "get_episodes_data",
                    "FAILED",
                    latency_ms=latency_ms,
                    item_identifier=title,
                    error_message=str(e),
                    is_cached=False,
                )
                logger.debug(f"Kitsu episodes fetch failed for '{title}': {e}")
                return None

        result = await cache_service.get_or_set_singleflight(
            cache_key,
            ttl_seconds=86400,
            factory=_compute_episodes,
        )
        if not isinstance(result, list):
            return []
        if not result:
            try:
                await cache_service.set_json(cache_key, [], ttl_seconds=3600)
            except Exception:
                pass
        return result[:limit]

    async def search_anime(
        self,
        query: Optional[str] = None,
        page: int = 1,
        per_page: int = 20,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        year: Optional[int] = None,
        priority: int = RequestPriority.INTERACTIVE,
        raise_on_error: bool = False,
    ) -> Tuple[List[Dict[str, Any]], bool]:
        """Search Kitsu catalog and return normalized anime payloads."""
        limit = min(max(per_page, 1), 20)
        offset = (max(1, page) - 1) * limit
        params: Dict[str, Any] = {
            "page[limit]": limit,
            "page[offset]": offset,
        }
        if query and query.strip():
            params["filter[text]"] = query.strip()
        if format:
            subtype = _KITSU_FORMAT_TO_SUBTYPE.get(format.upper())
            if subtype:
                params["filter[subtype]"] = subtype
        if status:
            kitsu_status = _KITSU_STATUS_TO_PARAM.get(status.upper())
            if kitsu_status:
                params["filter[status]"] = kitsu_status
        if season and season.strip():
            params["filter[season]"] = season.strip().lower()
        if year is not None:
            params["filter[seasonYear]"] = year

        url = f"{self.base_url}/anime"
        item_id = f"search:{query or 'all'}"
        breaker = http_pool.breaker("kitsu")
        if breaker.should_block(is_interactive=(priority == RequestPriority.INTERACTIVE)):
            SourceLogger.fire_and_forget(
                "kitsu",
                "search_anime",
                "CIRCUIT_OPEN",
                item_identifier=item_id,
                error_message="Kitsu circuit breaker open",
            )
            return [], False
        t0 = time.monotonic()
        try:
            res = await self._get(
                url,
                params=params,
                headers=_KITSU_HEADERS,
                action="search_anime",
                item_identifier=item_id,
                priority=priority,
            )
            latency_ms = (time.monotonic() - t0) * 1000
            if res.status_code != 200:
                if res.status_code == 429:
                    breaker.record_failure(429)
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "search_anime",
                        "RATE_LIMITED",
                        http_status=429,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message="Kitsu rate limit exceeded (HTTP 429)",
                    )
                else:
                    breaker.record_failure(res.status_code)
                    SourceLogger.fire_and_forget(
                        "kitsu",
                        "search_anime",
                        "FAILED",
                        http_status=res.status_code,
                        latency_ms=latency_ms,
                        item_identifier=item_id,
                        error_message=f"Kitsu search returned HTTP {res.status_code}",
                    )
                logger.warning(f"Kitsu search responded with {res.status_code} for q={query}")
                if raise_on_error and res.status_code not in (400, 404):
                    raise RuntimeError(f"Kitsu HTTP {res.status_code}")
                return [], False
            breaker.record_success()
            body = res.json()
            raw_items = body.get("data", []) or []
            has_next = bool((body.get("links") or {}).get("next"))
            SourceLogger.fire_and_forget(
                "kitsu",
                "search_anime",
                "SUCCESS",
                http_status=200,
                latency_ms=latency_ms,
                item_identifier=item_id,
                request_meta={"count": len(raw_items), "has_next": has_next},
            )
            return [_normalize_kitsu_anime(item) for item in raw_items], has_next
        except Exception as e:
            latency_ms = (time.monotonic() - t0) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "kitsu",
                "search_anime",
                "FAILED",
                latency_ms=latency_ms,
                item_identifier=item_id,
                error_message=str(e),
            )
            logger.warning(f"Failed to search anime via Kitsu (q={query}): {e}")
            if raise_on_error:
                raise
            return [], False


kitsu_client = KitsuClient()
