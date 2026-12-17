from typing import Optional
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.anime import Anime
from app.services.sync.online_fetch_service import anime_online_fetch_service
from app.services.sync.request_manager import RequestPriority


class AnimeMetadataAggregator:
    """Backward-compatible facade delegating multi-source fallback lookup to AnimeOnlineFetchService."""

    @staticmethod
    async def fetch_anime_with_fallback(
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
        """Fetch anime details via AniList -> Kitsu -> Jikan waterfall without duplicating records."""
        return await anime_online_fetch_service.fetch_anime_with_fallback(
            db,
            anilist_id=anilist_id,
            mal_id=mal_id,
            title=title,
            season_year=season_year,
            format=format,
            priority=priority,
            commit=commit,
        )


metadata_aggregator = AnimeMetadataAggregator()
