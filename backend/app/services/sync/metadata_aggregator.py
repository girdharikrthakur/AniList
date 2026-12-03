import asyncio
import logging
from typing import Any, Dict, List, Optional
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.anime import Anime
from app.services.sync.anilist_client import anilist_client
from app.services.sync.http_pool import http_pool
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client

logger = logging.getLogger("anitrack.metadata_aggregator")


class AnimeMetadataAggregator:
    """Orchestrates multi-source anime metadata ingestion with a waterfall fallback.

    Waterfall Hierarchy:
      Tier 1 (Primary): AniList GraphQL
      Tier 2 (Secondary Fallback): Kitsu API
      Tier 3 (Tertiary Fallback): Jikan / MyAnimeList API

    All incoming records are strictly deduplicated and merged in-place to guarantee zero duplicate creation.
    """

    @staticmethod
    async def fetch_anime_with_fallback(
        db: AsyncSession,
        *,
        anilist_id: Optional[int] = None,
        mal_id: Optional[int] = None,
        title: Optional[str] = None,
        season_year: Optional[int] = None,
        format: Optional[str] = None,
        commit: bool = True,
    ) -> Optional[Anime]:
        """Fetch anime details from primary source (AniList), with automatic fallback to Kitsu and Jikan."""
        from app.services.anime_service import AnimeService

        # 1. Tier 1: Try AniList if anilist_id is known or title is provided
        anilist_breaker = http_pool.breaker("anilist")
        if not anilist_breaker.is_open:
            try:
                if anilist_id:
                    al_data = await anilist_client.get_anime_by_id(anilist_id)
                    if al_data:
                        return await AnimeService.upsert_from_anilist(db, al_data, commit=commit)
                elif title and title.strip():
                    search_results = await anilist_client.search(title.strip(), page=1, per_page=3)
                    if search_results:
                        best_match = search_results[0]
                        al_media_id = best_match.get("id")
                        if al_media_id:
                            al_full = await anilist_client.get_anime_by_id(al_media_id)
                            if al_full:
                                return await AnimeService.upsert_from_anilist(db, al_full, commit=commit)
            except Exception as exc:
                logger.warning(
                    "Tier 1 (AniList) failed for anilist_id=%s, title='%s': %s. Falling back to Tier 2 (Kitsu).",
                    anilist_id,
                    title,
                    exc,
                )
        else:
            logger.info(
                "Tier 1 (AniList) circuit breaker is open. Directing query to Tier 2 (Kitsu) for title='%s'.",
                title,
            )

        # Search query string for secondary/tertiary fallbacks
        search_query = (title or "").strip()
        if not search_query and anilist_id:
            # Check if anime exists locally to extract title
            existing = await AnimeService.resolve_existing_anime(
                db, anilist_id=anilist_id, mal_id=mal_id
            )
            if existing:
                search_query = (existing.title_romaji or existing.title_english or "").strip()
                season_year = season_year or existing.season_year
                format = format or existing.format

        if not search_query:
            logger.warning("No title available to execute Kitsu or Jikan fallback search.")
            return None

        # 2. Tier 2: Try Kitsu API
        kitsu_breaker = http_pool.breaker("kitsu")
        if not kitsu_breaker.is_open:
            try:
                kitsu_items, _ = await kitsu_client.search_anime(
                    query=search_query,
                    page=1,
                    per_page=5,
                    format=format,
                    year=season_year,
                )
                if kitsu_items:
                    best_kitsu = kitsu_items[0]
                    # Attach anilist_id or mal_id if known from context
                    if anilist_id and not best_kitsu.get("anilist_id"):
                        best_kitsu["anilist_id"] = anilist_id
                    if mal_id and not best_kitsu.get("mal_id"):
                        best_kitsu["mal_id"] = mal_id

                    logger.info("Successfully fetched fallback anime details from Tier 2 (Kitsu) for '%s'", search_query)
                    return await AnimeService.upsert_from_provider(db, best_kitsu, commit=commit)
            except Exception as exc:
                logger.warning(
                    "Tier 2 (Kitsu) fallback failed for '%s': %s. Falling back to Tier 3 (Jikan/MAL).",
                    search_query,
                    exc,
                )

        # 3. Tier 3: Try Jikan / MyAnimeList API (if self-hosted / enabled)
        jikan_breaker = http_pool.breaker("jikan")
        if jikan_client.is_enabled and not jikan_breaker.is_open:
            try:
                jikan_items, _ = await jikan_client.search_anime(
                    query=search_query,
                    page=1,
                    per_page=5,
                    format=format,
                )
                if jikan_items:
                    best_jikan = jikan_items[0]
                    if anilist_id and not best_jikan.get("anilist_id"):
                        best_jikan["anilist_id"] = anilist_id
                    if mal_id and not best_jikan.get("mal_id"):
                        best_jikan["mal_id"] = mal_id

                    logger.info("Successfully fetched fallback anime details from Tier 3 (Jikan/MAL) for '%s'", search_query)
                    return await AnimeService.upsert_from_provider(db, best_jikan, commit=commit)
            except Exception as exc:
                logger.error("Tier 3 (Jikan/MAL) fallback failed for '%s': %s", search_query, exc)

        return None


metadata_aggregator = AnimeMetadataAggregator()
