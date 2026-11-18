import logging
from typing import Any, Dict, List, Optional, Tuple
import httpx
from app.config import settings
from app.services.sync.http_pool import http_pool

logger = logging.getLogger(__name__)

MEDIA_DETAIL_QUERY = """
query ($id: Int) {
  Media(id: $id, type: ANIME) {
    id
    idMal
    title {
      romaji
      english
      native
    }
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
    characters(sort: ROLE, perPage: 15) {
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

    async def _post(self, query: str, variables: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        breaker = http_pool.breaker("anilist")
        if breaker.is_open:
            raise RuntimeError("AniList circuit breaker open due to upstream throttling")
        client = http_pool.get_client("anilist", timeout=15.0)
        try:
            response = await client.post(
                self.base_url,
                json={"query": query, "variables": variables or {}},
                headers={"Content-Type": "application/json", "Accept": "application/json"},
            )
            response.raise_for_status()
            data = response.json()
            if "errors" in data:
                logger.error(f"AniList GraphQL error: {data['errors']}")
                raise Exception(data["errors"][0]["message"])
            breaker.record_success()
            return data.get("data", {})
        except httpx.HTTPStatusError as exc:
            breaker.record_failure(exc.response.status_code if exc.response else None)
            raise
        except Exception:
            breaker.record_failure()
            raise

    async def get_anime_by_id(self, anilist_id: int) -> Optional[Dict[str, Any]]:
        """Fetch complete anime detail from AniList by ID."""
        try:
            data = await self._post(MEDIA_DETAIL_QUERY, {"id": anilist_id})
            return data.get("Media")
        except httpx.HTTPStatusError as exc:
            if exc.response is not None and exc.response.status_code == 404:
                return None
            logger.warning(f"Failed to fetch anime {anilist_id} from AniList: {exc}")
            return None
        except Exception as e:
            logger.warning(f"Failed to fetch anime {anilist_id} from AniList: {e}")
            return None

    async def get_relations_and_airing(self, anilist_id: int) -> Dict[str, Any]:
        """Lightweight query for nextAiringEpisode and full franchise relation nodes."""
        try:
            data = await self._post(MEDIA_RELATIONS_AIRING_QUERY, {"id": anilist_id})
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
        search: Optional[str] = None,
        format: Optional[str] = None,
        status: Optional[str] = None,
        season: Optional[str] = None,
        season_year: Optional[int] = None,
        min_score: Optional[float] = None,
        sort: Optional[List[str]] = None,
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
        if tag and tag.strip():
            variables["tag"] = tag.strip()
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
            data = await self._post(CATALOG_QUERY, variables)
            page_obj = data.get("Page", {}) or {}
            media = page_obj.get("media", []) or []
            page_info = page_obj.get("pageInfo", {}) or {}
            has_next = bool(page_info.get("hasNextPage", False))
            return media, has_next
        except Exception as e:
            logger.warning(f"Failed to fetch AniList catalog (page={page}, genre={genre}, sort={sort}): {e}")
            return [], False

    async def get_catalog(
        self,
        page: int = 1,
        per_page: int = 20,
        genre: Optional[str] = None,
        genres: Optional[List[str]] = None,
        tag: Optional[str] = None,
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
            search=search,
            format=format,
            status=status,
            season=season,
            season_year=season_year,
            min_score=min_score,
            sort=sort,
        )
        return media

    async def get_trending(self, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Fetch trending anime with error resilience."""
        try:
            data = await self._post(TRENDING_QUERY, {"page": page, "perPage": per_page})
            return data.get("Page", {}).get("media", [])
        except Exception as e:
            logger.warning(f"Failed to fetch trending anime from AniList (page={page}): {e}")
            return []

    async def get_seasonal(self, season: str, year: int, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Fetch anime for a specific season (e.g. FALL, 2024) with error resilience."""
        try:
            data = await self._post(SEASONAL_QUERY, {
                "season": season.upper(),
                "seasonYear": year,
                "page": page,
                "perPage": per_page,
            })
            return data.get("Page", {}).get("media", [])
        except Exception as e:
            logger.warning(f"Failed to fetch seasonal anime ({season} {year}) from AniList: {e}")
            return []

    async def search(self, query: str, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Search anime by title keyword with error resilience."""
        try:
            data = await self._post(SEARCH_QUERY, {
                "search": query,
                "page": page,
                "perPage": per_page,
            })
            return data.get("Page", {}).get("media", [])
        except Exception as e:
            logger.warning(f"Failed to query AniList search for '{query}': {e}")
            return []

    async def get_airing_schedule(self, start_timestamp: int, end_timestamp: int, page: int = 1, per_page: int = 50) -> List[Dict[str, Any]]:
        """Fetch weekly airing schedule from AniList."""
        try:
            data = await self._post(AIRING_SCHEDULE_QUERY, {
                "airingAt_greater": start_timestamp,
                "airingAt_lesser": end_timestamp,
                "page": page,
                "perPage": per_page,
            })
            return data.get("Page", {}).get("airingSchedules", [])
        except Exception as e:
            logger.warning(f"Failed to fetch airing schedule from AniList: {e}")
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

anilist_client = AniListClient()
