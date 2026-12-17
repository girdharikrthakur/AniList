import asyncio
import logging
import re
import time
from typing import Any, Dict, List, Optional
import httpx
from app.services.sync.http_pool import http_pool
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)


class IMDbClient:
    """Async client for querying IMDb ratings, votes, and stills via public gateways."""

    def __init__(self):
        self.headers = {
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36",
            "Accept": "application/json, text/plain, */*",
            "Accept-Language": "en-US,en;q=0.9",
        }

    async def _get(
        self,
        url: str,
        params: Optional[Dict[str, Any]] = None,
        action: str = "imdb_get",
        item_identifier: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> httpx.Response:
        client = http_pool.get_client(
            "imdb", timeout=8.0, headers=self.headers, follow_redirects=True
        )

        async def _dispatch() -> httpx.Response:
            r = await client.get(url, params=params)
            if r.status_code == 429:
                r.raise_for_status()
            return r

        return await upstream_request_manager.execute(
            "imdb",
            _dispatch,
            priority=priority,
            dedupe_key=item_identifier,
            action_name=action,
        )

    async def get_imdb_details(
        self,
        title: str,
        year: Optional[int] = None,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Dict[str, Any]:
        """Fetch IMDb rating, vote count, ID, and photo stills for an anime title."""
        if not title or len(title.strip()) < 2:
            return {"imdb_id": None, "imdb_rating": None, "imdb_votes": None, "stills": []}

        # Clean title for querying
        clean_title = re.sub(r"[\(\[].*?[\)\]]", "", title).strip()
        result: Dict[str, Any] = {
            "imdb_id": None,
            "imdb_rating": None,
            "imdb_votes": None,
            "stills": [],
        }

        breaker = http_pool.breaker("imdb")
        if breaker.is_open:
            SourceLogger.fire_and_forget(
                "imdb",
                "get_imdb_details",
                "CIRCUIT_OPEN",
                item_identifier=clean_title,
                error_message="IMDb circuit breaker is open due to repeated upstream failures",
            )
            return result
        client = http_pool.get_client(
            "imdb", timeout=8.0, headers=self.headers, follow_redirects=True
        )
        # 1. Fetch ratings & metadata from OMDb gateway
        t_omdb = time.monotonic()
        try:
            params = {"t": clean_title, "apikey": "trilogy"}
            if year:
                params["y"] = str(year)
            omdb_res = await self._get(
                "https://www.omdbapi.com/",
                params=params,
                action="get_omdb_rating",
                item_identifier=clean_title,
                priority=priority,
            )
            latency_omdb = (time.monotonic() - t_omdb) * 1000
            if omdb_res.status_code == 200:
                breaker.record_success()
                data = omdb_res.json()
                if data.get("Response") == "True":
                    result["imdb_id"] = data.get("imdbID")
                    raw_rating = data.get("imdbRating")
                    if raw_rating and raw_rating != "N/A":
                        try:
                            result["imdb_rating"] = float(raw_rating)
                        except ValueError:
                            pass
                    raw_votes = data.get("imdbVotes")
                    if raw_votes and raw_votes != "N/A":
                        result["imdb_votes"] = raw_votes

                    poster = data.get("Poster")
                    if poster and poster != "N/A" and "media-amazon.com" in poster:
                        clean_poster = re.sub(r"\._V1_.*\.jpg", "._V1_.jpg", poster)
                        result["stills"].append(clean_poster)

                    SourceLogger.fire_and_forget(
                        "imdb",
                        "omdb_query",
                        "SUCCESS",
                        http_status=200,
                        latency_ms=latency_omdb,
                        item_identifier=clean_title,
                        request_meta={"imdb_id": data.get("imdbID"), "rating": result["imdb_rating"]},
                    )
                else:
                    err_msg = data.get("Error", "Movie not found in OMDb")
                    # A title not existing on OMDb is a normal catalog not-found result, not a gateway/server failure
                    SourceLogger.fire_and_forget(
                        "imdb",
                        "omdb_query",
                        "NOT_FOUND",
                        http_status=200,
                        latency_ms=latency_omdb,
                        item_identifier=clean_title,
                        error_message=err_msg,
                    )
            elif omdb_res.status_code == 429:
                breaker.record_failure(429)
                SourceLogger.fire_and_forget(
                    "imdb",
                    "omdb_query",
                    "RATE_LIMITED",
                    http_status=429,
                    latency_ms=latency_omdb,
                    item_identifier=clean_title,
                    error_message="OMDb API rate limit exceeded (HTTP 429)",
                )
            else:
                breaker.record_failure(omdb_res.status_code)
                SourceLogger.fire_and_forget(
                    "imdb",
                    "omdb_query",
                    "FAILED",
                    http_status=omdb_res.status_code,
                    latency_ms=latency_omdb,
                    item_identifier=clean_title,
                    error_message=f"OMDb returned status {omdb_res.status_code}",
                )
        except Exception as e:
            latency_omdb = (time.monotonic() - t_omdb) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "imdb",
                "omdb_query",
                "FAILED",
                latency_ms=latency_omdb,
                item_identifier=clean_title,
                error_message=str(e),
            )
            logger.debug(f"OMDb rating fetch failed for '{clean_title}': {e}")

        # 2. Fetch IMDb Suggestion stills and related media images
        t_sug = time.monotonic()
        try:
            slug = "".join(c for c in clean_title.lower() if c.isalnum() or c == " ").strip().replace(" ", "_")
            suggest_url = f"https://v3.sg.media-imdb.com/suggestion/x/{slug}.json"
            sug_res = await self._get(
                suggest_url,
                action="get_imdb_stills",
                item_identifier=slug,
                priority=priority,
            )
            latency_sug = (time.monotonic() - t_sug) * 1000
            if sug_res.status_code == 200:
                breaker.record_success()
                s_data = sug_res.json()
                items = s_data.get("d", [])
                if items and not result["imdb_id"]:
                    result["imdb_id"] = items[0].get("id")

                for it in items:
                    img_obj = it.get("i", {})
                    img_url = img_obj.get("imageUrl")
                    if img_url and "media-amazon.com" in img_url:
                        clean_img = re.sub(r"\._V1_.*\.jpg", "._V1_.jpg", img_url)
                        if clean_img not in result["stills"]:
                            result["stills"].append(clean_img)

                SourceLogger.fire_and_forget(
                    "imdb",
                    "autosuggest_query",
                    "SUCCESS",
                    http_status=200,
                    latency_ms=latency_sug,
                    item_identifier=clean_title,
                    request_meta={"items_count": len(items), "stills_extracted": len(result["stills"])},
                )
            elif sug_res.status_code == 429:
                breaker.record_failure(429)
                SourceLogger.fire_and_forget(
                    "imdb",
                    "autosuggest_query",
                    "RATE_LIMITED",
                    http_status=429,
                    latency_ms=latency_sug,
                    item_identifier=clean_title,
                    error_message="IMDb Autosuggest rate limit exceeded (HTTP 429)",
                )
            else:
                breaker.record_failure(sug_res.status_code)
                SourceLogger.fire_and_forget(
                    "imdb",
                    "autosuggest_query",
                    "FAILED",
                    http_status=sug_res.status_code,
                    latency_ms=latency_sug,
                    item_identifier=clean_title,
                    error_message=f"IMDb Autosuggest returned HTTP {sug_res.status_code}",
                )
        except Exception as e:
            latency_sug = (time.monotonic() - t_sug) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "imdb",
                "autosuggest_query",
                "FAILED",
                latency_ms=latency_sug,
                item_identifier=clean_title,
                error_message=str(e),
            )
            logger.debug(f"IMDb autosuggest fetch failed for '{clean_title}': {e}")

        return result


imdb_client = IMDbClient()
