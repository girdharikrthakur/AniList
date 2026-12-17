import asyncio
import hashlib
import logging
import time
from typing import Any, Dict, List, Optional, Tuple
import httpx
from app.config import settings
from app.services.sync.http_pool import http_pool
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)


class AniListAuthError(RuntimeError):
    """Raised when an AniList OAuth access token is invalid, expired, or revoked."""


class TokenBucketRateLimiter:
    """Async token bucket rate limiter to keep outgoing AniList requests safely within limits."""

    def __init__(self, rate: float = 1.0, capacity: float = 5.0) -> None:
        self.rate = rate  # 1 token/sec = 60 req/min (AniList hard ceiling is 90/min)
        self.capacity = capacity
        self.tokens = capacity
        self.last_check = time.monotonic()
        self._lock = asyncio.Lock()

    async def acquire(self) -> None:
        async with self._lock:
            now = time.monotonic()
            elapsed = now - self.last_check
            self.last_check = now
            self.tokens = min(self.capacity, self.tokens + elapsed * self.rate)
            if self.tokens < 1.0:
                wait_time = (1.0 - self.tokens) / self.rate
                await asyncio.sleep(wait_time)
                self.tokens = 0.0
                self.last_check = time.monotonic()
            else:
                self.tokens -= 1.0


_anilist_limiter = TokenBucketRateLimiter(rate=1.0, capacity=5.0)

MEDIA_DETAIL_QUERY = """
query ($id: Int) {
  Media(id: $id, type: ANIME) {
    id
    idMal
    title {
      romaji
      english
      native
      userPreferred
    }
    synonyms
    countryOfOrigin
    isAdult
    description(asHtml: false)
    coverImage {
      large
      medium
    }
    bannerImage
    status
    format
    episodes
    duration
    season
    seasonYear
    startDate {
      year
      month
      day
    }
    endDate {
      year
      month
      day
    }
    averageScore
    popularity
    trending
    genres
    tags {
      name
      rank
      isMediaSpoiler
    }
    characters(sort: ROLE, perPage: 35) {
      edges {
        role
        node {
          id
          name {
            full
            native
          }
          image {
            large
          }
          favourites
        }
        voiceActors {
          id
          name {
            full
          }
          image {
            large
          }
          languageV2
        }
      }
    }
    staff(perPage: 25) {
      edges {
        role
        node {
          id
          name {
            full
            native
          }
          image {
            large
          }
        }
      }
    }
    studios {
      edges {
        isMain
        node {
          id
          name
          isAnimationStudio
        }
      }
    }
    source
    trailer {
      id
      site
      thumbnail
    }
    externalLinks {
      site
      url
      color
      icon
      type
    }
    nextAiringEpisode {
      episode
      airingAt
      timeUntilAiring
    }
    relations {
      edges {
        relationType
        node {
          id
          idMal
          type
          format
          status
          episodes
          seasonYear
          averageScore
          title {
            romaji
            english
          }
          coverImage {
            medium
            large
          }
        }
      }
    }
  }
}
"""

MEDIA_RELATIONS_AIRING_QUERY = """
query ($id: Int) {
  Media(id: $id, type: ANIME) {
    source
    nextAiringEpisode {
      episode
      airingAt
      timeUntilAiring
    }
    relations {
      edges {
        relationType
        node {
          id
          idMal
          type
          format
          status
          episodes
          seasonYear
          averageScore
          title {
            romaji
            english
          }
          coverImage {
            medium
            large
          }
        }
      }
    }
  }
}
"""

TRENDING_QUERY = """
query ($page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    pageInfo {
      total
      perPage
      currentPage
      lastPage
      hasNextPage
    }
    media(type: ANIME, sort: TRENDING_DESC) {
      id
      idMal
      title {
        romaji
        english
        native
      }
      coverImage {
        large
        medium
      }
      bannerImage
      description
      status
      format
      episodes
      duration
      season
      seasonYear
      averageScore
      popularity
      genres
    }
  }
}
"""

SEASONAL_QUERY = """
query ($season: MediaSeason, $seasonYear: Int, $page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    pageInfo {
      total
      perPage
      currentPage
      lastPage
      hasNextPage
    }
    media(type: ANIME, season: $season, seasonYear: $seasonYear, sort: POPULARITY_DESC) {
      id
      idMal
      title {
        romaji
        english
        native
      }
      coverImage {
        large
        medium
      }
      bannerImage
      description
      status
      format
      episodes
      duration
      season
      seasonYear
      averageScore
      popularity
      genres
    }
  }
}
"""

SEARCH_QUERY = """
query ($search: String, $page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    pageInfo {
      total
      perPage
      currentPage
      lastPage
      hasNextPage
    }
    media(type: ANIME, search: $search, sort: SEARCH_MATCH) {
      id
      idMal
      title {
        romaji
        english
        native
      }
      coverImage {
        large
        medium
      }
      bannerImage
      description
      status
      format
      episodes
      duration
      season
      seasonYear
      averageScore
      popularity
      genres
    }
  }
}
"""


CATALOG_QUERY = """
query (
  $page: Int,
  $perPage: Int,
  $genre: String,
  $genres: [String],
  $tag: String,
  $tag_in: [String],
  $tag_not_in: [String],
  $search: String,
  $format: MediaFormat,
  $status: MediaStatus,
  $season: MediaSeason,
  $seasonYear: Int,
  $averageScore_greater: Int,
  $sort: [MediaSort]
) {
  Page(page: $page, perPage: $perPage) {
    pageInfo {
      total
      perPage
      currentPage
      lastPage
      hasNextPage
    }
    media(
      type: ANIME,
      genre: $genre,
      genre_in: $genres,
      tag: $tag,
      tag_in: $tag_in,
      tag_not_in: $tag_not_in,
      search: $search,
      format: $format,
      status: $status,
      season: $season,
      seasonYear: $seasonYear,
      averageScore_greater: $averageScore_greater,
      sort: $sort
    ) {
      id
      idMal
      title {
        romaji
        english
        native
      }
      coverImage {
        large
        medium
      }
      bannerImage
      description
      status
      format
      episodes
      duration
      season
      seasonYear
      averageScore
      popularity
      trending
      genres
    }
  }
}
"""


class AniListClient:
    """Async client for querying the AniList GraphQL API."""

    def __init__(self, base_url: Optional[str] = None):
        self.base_url = base_url or settings.ANILIST_GRAPHQL_URL

    async def _post(
        self,
        query: str,
        variables: Optional[Dict[str, Any]] = None,
        action: str = "graphql_post",
        item_identifier: Optional[str] = None,
        priority: int = RequestPriority.INTERACTIVE,
        access_token: Optional[str] = None,
        bypass_dedupe: bool = False,
    ) -> Dict[str, Any]:
        vars_dict = variables or {}
        if not item_identifier:
            if "id" in vars_dict:
                item_identifier = f"anilist:{vars_dict['id']}"
            elif "search" in vars_dict:
                item_identifier = f"search:{vars_dict['search']}"
            elif "season" in vars_dict:
                item_identifier = f"season:{vars_dict.get('season')}_{vars_dict.get('seasonYear')}"
            elif "page" in vars_dict:
                item_identifier = f"page:{vars_dict['page']}"

        effective_dedupe_key: Optional[str] = None if bypass_dedupe else item_identifier
        if effective_dedupe_key and access_token:
            token_hash = hashlib.sha256(access_token.encode("utf-8")).hexdigest()[:10]
            effective_dedupe_key = f"{effective_dedupe_key}:u_{token_hash}"

        t0 = time.monotonic()
        breaker = http_pool.breaker("anilist")
        if breaker.should_block(is_interactive=(priority == RequestPriority.INTERACTIVE)):
            SourceLogger.fire_and_forget(
                "anilist",
                action,
                "CIRCUIT_OPEN",
                item_identifier=item_identifier,
                error_message="AniList circuit breaker open due to upstream throttling",
                request_meta={"variables": vars_dict},
            )
            raise RuntimeError("AniList circuit breaker open due to upstream throttling")
        client = http_pool.get_client("anilist", timeout=15.0)

        headers = {"Content-Type": "application/json", "Accept": "application/json"}
        if access_token:
            headers["Authorization"] = f"Bearer {access_token}"

        async def _dispatch_http() -> httpx.Response:
            res = await client.post(
                self.base_url,
                json={"query": query, "variables": vars_dict},
                headers=headers,
            )
            if res.status_code == 429:
                res.raise_for_status()
            return res

        try:
            response = await upstream_request_manager.execute(
                "anilist",
                _dispatch_http,
                priority=priority,
                dedupe_key=effective_dedupe_key,
                action_name=action,
            )
            latency_ms = (time.monotonic() - t0) * 1000
            if response.status_code == 401:
                raise AniListAuthError("AniList access token is invalid or expired")
            if response.status_code == 429:
                retry_after_str = response.headers.get("Retry-After")
                cooldown_s = 60.0
                if retry_after_str:
                    try:
                        cooldown_s = max(float(retry_after_str), 15.0)
                    except ValueError:
                        pass
                breaker.record_failure(429, cooldown_s=cooldown_s)
                SourceLogger.fire_and_forget(
                    "anilist",
                    action,
                    "RATE_LIMITED",
                    http_status=429,
                    latency_ms=latency_ms,
                    item_identifier=item_identifier,
                    error_message=f"AniList HTTP 429 Too Many Requests (cooldown {cooldown_s:.0f}s)",
                    request_meta={"variables": vars_dict},
                )
                response.raise_for_status()

            response.raise_for_status()
            data = response.json()
            if "errors" in data and data["errors"]:
                err_msg = data["errors"][0].get("message", "Unknown AniList GraphQL error")
                logger.error(f"AniList GraphQL error: {data['errors']}")
                SourceLogger.fire_and_forget(
                    "anilist",
                    action,
                    "FAILED",
                    http_status=response.status_code,
                    latency_ms=latency_ms,
                    item_identifier=item_identifier,
                    error_message=err_msg,
                    request_meta={"errors": data["errors"], "variables": vars_dict},
                )
                raise Exception(err_msg)

            breaker.record_success()
            SourceLogger.fire_and_forget(
                "anilist",
                action,
                "SUCCESS",
                http_status=response.status_code,
                latency_ms=latency_ms,
                item_identifier=item_identifier,
            )
            return data.get("data", {})
        except httpx.HTTPStatusError as exc:
            latency_ms = (time.monotonic() - t0) * 1000
            code = exc.response.status_code if exc.response else None
            status_str = "RATE_LIMITED" if code == 429 else "FAILED"
            cooldown_s: Optional[float] = None
            err_msg = str(exc)
            if code == 429 and exc.response is not None:
                cooldown_s = 60.0
                retry_after_str = exc.response.headers.get("Retry-After")
                if retry_after_str:
                    try:
                        cooldown_s = max(float(retry_after_str), 15.0)
                    except ValueError:
                        pass
                err_msg = f"AniList HTTP 429 Too Many Requests (cooldown {cooldown_s:.0f}s)"
            if code == 401:
                raise AniListAuthError("AniList access token is invalid or expired") from exc
            breaker.record_failure(code, cooldown_s=cooldown_s)
            SourceLogger.fire_and_forget(
                "anilist",
                action,
                status_str,
                http_status=code,
                latency_ms=latency_ms,
                item_identifier=item_identifier,
                error_message=err_msg,
                request_meta={"variables": vars_dict},
            )
            raise
        except httpx.TimeoutException as exc:
            latency_ms = (time.monotonic() - t0) * 1000
            breaker.record_failure()
            SourceLogger.fire_and_forget(
                "anilist",
                action,
                "TIMEOUT",
                latency_ms=latency_ms,
                item_identifier=item_identifier,
                error_message=f"AniList request timed out: {exc}",
                request_meta={"variables": vars_dict},
            )
            raise
        except Exception as exc:
            latency_ms = (time.monotonic() - t0) * 1000
            # Local queue-wait timeouts / background rate-limit skips should not trip
            # the circuit breaker multiple times for an already-paused upstream.
            if not isinstance(exc, (TimeoutError, RuntimeError)):
                breaker.record_failure()
            SourceLogger.fire_and_forget(
                "anilist",
                action,
                "FAILED",
                latency_ms=latency_ms,
                item_identifier=item_identifier,
                error_message=str(exc),
                request_meta={"variables": vars_dict},
            )
            raise

    async def get_anime_by_id(
        self,
        anilist_id: int,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Optional[Dict[str, Any]]:
        """Fetch complete anime detail from AniList by ID."""
        try:
            data = await self._post(
                MEDIA_DETAIL_QUERY,
                {"id": anilist_id},
                action="get_anime_by_id",
                item_identifier=f"anilist:{anilist_id}",
                priority=priority,
            )
            return data.get("Media")
        except httpx.HTTPStatusError as exc:
            if exc.response is not None and exc.response.status_code == 404:
                return None
            logger.warning(f"Failed to fetch anime {anilist_id} from AniList: {exc}")
            return None
        except Exception as e:
            logger.warning(f"Failed to fetch anime {anilist_id} from AniList: {e}")
            return None

    async def get_relations_and_airing(
        self,
        anilist_id: int,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> Dict[str, Any]:
        """Lightweight query for nextAiringEpisode and full franchise relation nodes."""
        try:
            data = await self._post(
                MEDIA_RELATIONS_AIRING_QUERY,
                {"id": anilist_id},
                action="get_relations_and_airing",
                item_identifier=f"anilist:{anilist_id}",
                priority=priority,
            )
            return data.get("Media") or {}
        except Exception as e:
            logger.debug(f"Failed to fetch relations/airing for {anilist_id}: {e}")
            return {}

    async def get_catalog_page(
        self,
        page: int = 1,
        per_page: int = 20,
        genre: Optional[str] = None,
        genres: Optional[List[str]] = None,
        tag: Optional[str] = None,
        tag_in: Optional[List[str]] = None,
        tag_not_in: Optional[List[str]] = None,
        search: Optional[str] = None,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        min_score: Optional[float] = None,
        sort: Optional[List[str]] = None,
        priority: int = RequestPriority.INTERACTIVE,
        raise_on_error: bool = False,
    ) -> Tuple[List[Dict[str, Any]], bool]:
        """Fetch catalog page alongside AniList's Page.pageInfo.hasNextPage flag."""
        variables: Dict[str, Any] = {
            "page": page,
            "perPage": per_page,
        }
        cleaned_genres = [g.strip() for g in genres if g and g.strip()] if genres else []
        if cleaned_genres:
            variables["genres"] = cleaned_genres
        elif genre and genre.strip():
            variables["genre"] = genre.strip()
        cleaned_tag_in = [t.strip() for t in tag_in if t and t.strip()] if tag_in else []
        cleaned_tag_not_in = [t.strip() for t in tag_not_in if t and t.strip()] if tag_not_in else []
        if cleaned_tag_in:
            variables["tag_in"] = cleaned_tag_in
        elif tag and tag.strip():
            variables["tag"] = tag.strip()
        if cleaned_tag_not_in:
            variables["tag_not_in"] = cleaned_tag_not_in
        if search:
            variables["search"] = search
        if format:
            variables["format"] = format.upper()
        if status:
            variables["status"] = status.upper()
        if season:
            variables["season"] = season.upper()
        if season_year:
            variables["seasonYear"] = season_year
        if min_score is not None:
            # AniList averageScore_greater uses 0-100 scale and strict '>' comparison.
            variables["averageScore_greater"] = max(0, int(round(min_score * 10)) - 1)
        if sort:
            variables["sort"] = sort
        elif search:
            variables["sort"] = ["SEARCH_MATCH"]
        else:
            variables["sort"] = ["POPULARITY_DESC"]

        try:
            data = await self._post(
                CATALOG_QUERY,
                variables,
                action="get_catalog_page",
                item_identifier=f"catalog:p{page}_search_{search or 'none'}",
                priority=priority,
            )
            page_obj = data.get("Page", {}) or {}
            media = page_obj.get("media", []) or []
            page_info = page_obj.get("pageInfo", {}) or {}
            has_next = bool(page_info.get("hasNextPage", False))
            return media, has_next
        except Exception as e:
            logger.warning(f"Failed to fetch AniList catalog (page={page}, genre={genre}, sort={sort}): {e}")
            if raise_on_error:
                raise
            return [], False

    async def get_catalog(
        self,
        page: int = 1,
        per_page: int = 20,
        genre: Optional[str] = None,
        genres: Optional[List[str]] = None,
        tag: Optional[str] = None,
        tag_in: Optional[List[str]] = None,
        tag_not_in: Optional[List[str]] = None,
        search: Optional[str] = None,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        min_score: Optional[float] = None,
        sort: Optional[List[str]] = None,
    ) -> List[Dict[str, Any]]:
        """Fetch general catalog of anime with arbitrary filters and multi-page pagination."""
        media, _ = await self.get_catalog_page(
            page=page,
            per_page=per_page,
            genre=genre,
            genres=genres,
            tag=tag,
            tag_in=tag_in,
            tag_not_in=tag_not_in,
            search=search,
            format=format,
            status=status,
            season=season,
            season_year=season_year,
            min_score=min_score,
            sort=sort,
        )
        return media

    async def get_trending(
        self,
        page: int = 1,
        per_page: int = 20,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Fetch trending anime with error resilience."""
        try:
            data = await self._post(
                TRENDING_QUERY,
                {"page": page, "perPage": per_page},
                action="get_trending",
                item_identifier=f"trending:page_{page}",
                priority=priority,
            )
            return data.get("Page", {}).get("media", [])
        except Exception as e:
            logger.warning(f"Failed to fetch trending anime from AniList (page={page}): {e}")
            return []

    async def get_seasonal(
        self,
        season: str,
        year: int,
        page: int = 1,
        per_page: int = 20,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Fetch anime for a specific season (e.g. FALL, 2024) with error resilience."""
        try:
            data = await self._post(
                SEASONAL_QUERY,
                {
                    "season": season.upper(),
                    "seasonYear": year,
                    "page": page,
                    "perPage": per_page,
                },
                action="get_seasonal",
                item_identifier=f"seasonal:{season}_{year}",
                priority=priority,
            )
            return data.get("Page", {}).get("media", [])
        except Exception as e:
            logger.warning(f"Failed to fetch seasonal anime ({season} {year}) from AniList: {e}")
            return []

    async def search(
        self,
        query: str,
        page: int = 1,
        per_page: int = 20,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Search anime by title keyword with error resilience."""
        try:
            data = await self._post(
                SEARCH_QUERY,
                {
                    "search": query,
                    "page": page,
                    "perPage": per_page,
                },
                action="search",
                item_identifier=f"search:{query}",
                priority=priority,
            )
            return data.get("Page", {}).get("media", [])
        except Exception as e:
            logger.warning(f"Failed to query AniList search for '{query}': {e}")
            return []

    async def get_airing_schedule(
        self,
        start_timestamp: int,
        end_timestamp: int,
        page: int = 1,
        per_page: int = 50,
        priority: int = RequestPriority.INTERACTIVE,
    ) -> List[Dict[str, Any]]:
        """Fetch weekly airing schedule from AniList."""
        try:
            data = await self._post(
                AIRING_SCHEDULE_QUERY,
                {
                    "airingAt_greater": start_timestamp,
                    "airingAt_lesser": end_timestamp,
                    "page": page,
                    "perPage": per_page,
                },
                action="get_airing_schedule",
                item_identifier=f"airing_schedule:{start_timestamp}_{end_timestamp}",
                priority=priority,
            )
            return data.get("Page", {}).get("airingSchedules", [])
        except Exception as e:
            logger.warning(f"Failed to fetch airing schedule from AniList: {e}")
            return []

    async def get_viewer(self, access_token: str) -> Dict[str, Any]:
        """Fetch authenticated AniList user profile using Viewer query."""
        data = await self._post(
            VIEWER_QUERY,
            {},
            action="get_viewer",
            item_identifier="viewer",
            priority=RequestPriority.INTERACTIVE,
            access_token=access_token,
            bypass_dedupe=True,
        )
        viewer = data.get("Viewer")
        if not viewer:
            raise AniListAuthError("AniList Viewer profile could not be retrieved")
        return viewer

    async def get_media_list_collection(
        self,
        access_token: str,
        user_id: int,
        status: Optional[str] = None,
        chunk: int = 1,
        per_chunk: int = 500,
    ) -> Dict[str, Any]:
        """Fetch paginated user anime MediaListCollection chunk from AniList."""
        variables: Dict[str, Any] = {
            "userId": user_id,
            "type": "ANIME",
            "chunk": chunk,
            "perChunk": per_chunk,
        }
        if status:
            variables["status"] = status.upper()
        data = await self._post(
            MEDIA_LIST_COLLECTION_QUERY,
            variables,
            action="get_media_list_collection",
            item_identifier=f"medialist:{user_id}:c{chunk}",
            priority=RequestPriority.INTERACTIVE,
            access_token=access_token,
            bypass_dedupe=True,
        )
        return data.get("MediaListCollection") or {}

    async def get_all_media_list_entries(
        self,
        access_token: str,
        user_id: int,
        status: Optional[str] = None,
        max_chunks: int = 20,
    ) -> List[Dict[str, Any]]:
        """Fetch all anime watchlist entries across all MediaListCollection chunks, deduplicated by entry id."""
        seen_entry_ids: set[int] = set()
        entries: List[Dict[str, Any]] = []
        chunk = 1
        while chunk <= max_chunks:
            coll = await self.get_media_list_collection(
                access_token=access_token,
                user_id=user_id,
                status=status,
                chunk=chunk,
                per_chunk=500,
            )
            for list_group in coll.get("lists") or []:
                for entry in list_group.get("entries") or []:
                    entry_id = entry.get("id")
                    if entry_id is not None:
                        if entry_id in seen_entry_ids:
                            continue
                        seen_entry_ids.add(entry_id)
                    entries.append(entry)
            if not coll.get("hasNextChunk"):
                break
            chunk += 1
        return entries

    async def get_media_list_entry(
        self,
        access_token: str,
        user_id: int,
        media_id: int,
    ) -> Optional[Dict[str, Any]]:
        """Fetch a single MediaList entry for a user and anime ID (returns None if absent)."""
        try:
            data = await self._post(
                MEDIA_LIST_ENTRY_QUERY,
                {"userId": user_id, "mediaId": media_id},
                action="get_media_list_entry",
                item_identifier=f"medialist_entry:{user_id}:{media_id}",
                priority=RequestPriority.INTERACTIVE,
                access_token=access_token,
                bypass_dedupe=True,
            )
            return data.get("MediaList")
        except Exception as exc:
            if "Not Found" in str(exc):
                return None
            raise

    async def save_media_list_entry(
        self,
        access_token: str,
        *,
        media_id: int,
        entry_id: Optional[int] = None,
        status: Optional[str] = None,
        progress: Optional[int] = None,
        score: Optional[float] = None,
        repeat: Optional[int] = None,
        notes: Optional[str] = None,
        private: Optional[bool] = None,
        started_at: Optional[Dict[str, Optional[int]]] = None,
        completed_at: Optional[Dict[str, Optional[int]]] = None,
    ) -> Dict[str, Any]:
        """Create or update an anime list entry via AniList SaveMediaListEntry mutation."""
        variables: Dict[str, Any] = {"mediaId": media_id}
        if entry_id is not None:
            variables["id"] = entry_id
        if status is not None:
            variables["status"] = status.upper()
        if progress is not None:
            variables["progress"] = progress
        if score is not None:
            variables["score"] = score
        if repeat is not None:
            variables["repeat"] = repeat
        if notes is not None:
            variables["notes"] = notes
        if private is not None:
            variables["private"] = private
        if started_at is not None:
            variables["startedAt"] = started_at
        if completed_at is not None:
            variables["completedAt"] = completed_at

        data = await self._post(
            SAVE_MEDIA_LIST_ENTRY_MUTATION,
            variables,
            action="save_media_list_entry",
            item_identifier=f"save_entry:{media_id}",
            priority=RequestPriority.INTERACTIVE,
            access_token=access_token,
            bypass_dedupe=True,
        )
        saved = data.get("SaveMediaListEntry")
        if not saved:
            raise RuntimeError("AniList SaveMediaListEntry returned empty payload")
        return saved

    async def delete_media_list_entry(self, access_token: str, entry_id: int) -> bool:
        """Delete an anime list entry via AniList DeleteMediaListEntry mutation."""
        data = await self._post(
            DELETE_MEDIA_LIST_ENTRY_MUTATION,
            {"id": entry_id},
            action="delete_media_list_entry",
            item_identifier=f"delete_entry:{entry_id}",
            priority=RequestPriority.INTERACTIVE,
            access_token=access_token,
            bypass_dedupe=True,
        )
        res = data.get("DeleteMediaListEntry") or {}
        return bool(res.get("deleted", False))

    async def get_media_tag_collection(self) -> List[Dict[str, Any]]:
        """Fetch full AniList MediaTagCollection with categories, descriptions, and adult flags."""
        try:
            data = await self._post(
                MEDIA_TAG_COLLECTION_QUERY,
                {},
                action="get_media_tag_collection",
                item_identifier="media_tag_collection",
                priority=RequestPriority.BACKGROUND,
            )
            return data.get("MediaTagCollection") or []
        except Exception as e:
            logger.warning(f"Failed to fetch MediaTagCollection from AniList: {e}")
            return []


AIRING_SCHEDULE_QUERY = """
query ($airingAt_greater: Int, $airingAt_lesser: Int, $page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    airingSchedules(airingAt_greater: $airingAt_greater, airingAt_lesser: $airingAt_lesser, sort: TIME) {
      id
      airingAt
      timeUntilAiring
      episode
      media {
        id
        idMal
        title {
          romaji
          english
          native
        }
        coverImage {
          large
          medium
        }
        bannerImage
        format
        episodes
        averageScore
        genres
      }
    }
  }
}
"""

VIEWER_QUERY = """
query {
  Viewer {
    id
    name
    siteUrl
    avatar {
      large
      medium
    }
    options {
      titleLanguage
      displayAdultContent
    }
    mediaListOptions {
      scoreFormat
    }
    statistics {
      anime {
        count
        meanScore
        episodesWatched
      }
    }
  }
}
"""

MEDIA_LIST_COLLECTION_QUERY = """
query ($userId: Int, $type: MediaType, $status: MediaListStatus, $chunk: Int, $perChunk: Int) {
  MediaListCollection(userId: $userId, type: $type, status: $status, chunk: $chunk, perChunk: $perChunk) {
    hasNextChunk
    lists {
      name
      isCustomList
      status
      entries {
        id
        mediaId
        status
        score(format: POINT_10_DECIMAL)
        progress
        repeat
        notes
        private
        updatedAt
        startedAt {
          year
          month
          day
        }
        completedAt {
          year
          month
          day
        }
        media {
          id
          idMal
          title {
            romaji
            english
            native
          }
          format
          status
          episodes
          duration
          season
          seasonYear
          averageScore
          popularity
          bannerImage
          coverImage {
            large
            medium
          }
          genres
        }
      }
    }
  }
}
"""

MEDIA_LIST_ENTRY_QUERY = """
query ($userId: Int, $mediaId: Int) {
  MediaList(userId: $userId, mediaId: $mediaId) {
    id
    mediaId
    status
    score(format: POINT_10_DECIMAL)
    progress
    repeat
    notes
    private
    updatedAt
    startedAt {
      year
      month
      day
    }
    completedAt {
      year
      month
      day
    }
  }
}
"""

SAVE_MEDIA_LIST_ENTRY_MUTATION = """
mutation (
  $id: Int,
  $mediaId: Int,
  $status: MediaListStatus,
  $score: Float,
  $progress: Int,
  $repeat: Int,
  $notes: String,
  $private: Boolean,
  $startedAt: FuzzyDateInput,
  $completedAt: FuzzyDateInput
) {
  SaveMediaListEntry(
    id: $id,
    mediaId: $mediaId,
    status: $status,
    score: $score,
    progress: $progress,
    repeat: $repeat,
    notes: $notes,
    private: $private,
    startedAt: $startedAt,
    completedAt: $completedAt
  ) {
    id
    mediaId
    status
    score(format: POINT_10_DECIMAL)
    progress
    repeat
    notes
    private
    updatedAt
    startedAt {
      year
      month
      day
    }
    completedAt {
      year
      month
      day
    }
  }
}
"""

DELETE_MEDIA_LIST_ENTRY_MUTATION = """
mutation ($id: Int) {
  DeleteMediaListEntry(id: $id) {
    deleted
  }
}
"""

MEDIA_TAG_COLLECTION_QUERY = """
query {
  MediaTagCollection {
    name
    description
    category
    isAdult
  }
}
"""

anilist_client = AniListClient()
