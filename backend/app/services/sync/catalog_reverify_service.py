import logging
from typing import Any, Dict, List, Optional
import httpx

from app.models.anime import Anime
from app.services.storage.manager import cache_image_asset
from app.services.sync.catalog_integrity_service import CatalogIntegrityService
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.request_manager import RequestPriority

logger = logging.getLogger(__name__)


class CatalogReverifyService(CatalogIntegrityService):
    """Backward-compatible facade unifying legacy /catalog/reverify/* endpoints with CatalogIntegrityService."""

    async def start(
        self,
        mode: str = "full",
        max_rpm: int = 60,
        target_ids: Optional[List[int]] = None,
        limit: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Start the background reverification and integrity audit worker if idle."""
        return await super().start(
            mode=mode,
            max_rpm=max_rpm,
            target_ids=target_ids,
            limit=limit,
        )

    async def _harvest_banner(
        self,
        anime: Anime,
        provider: Any,
        http_client: httpx.AsyncClient,
    ) -> Optional[str]:
        """Multi-source banner fallback checking Kitsu coverImage, Kitsu screenshots, and Jikan pictures."""
        candidate_url: Optional[str] = None

        try:
            k_info = await kitsu_client.get_anime_info(
                anime.title_romaji,
                priority=RequestPriority.BACKGROUND,
            )
            if k_info and k_info.get("cover_image"):
                candidate_url = k_info["cover_image"]
        except Exception:
            pass

        if not candidate_url:
            try:
                k_shots = await kitsu_client.get_screenshots(
                    anime.title_romaji,
                    priority=RequestPriority.BACKGROUND,
                )
                if k_shots:
                    candidate_url = k_shots[0]
            except Exception:
                pass

        if not candidate_url and anime.mal_id:
            try:
                j_pics = await jikan_client.get_pictures(
                    anime.mal_id,
                    priority=RequestPriority.BACKGROUND,
                )
                if j_pics:
                    candidate_url = j_pics[0]
            except Exception:
                pass

        if candidate_url:
            try:
                banner_key = f"banners/{anime.id}.jpg"
                cached_url = await cache_image_asset(
                    candidate_url,
                    banner_key,
                    provider,
                    http_client,
                    priority=RequestPriority.BACKGROUND,
                )
                return cached_url or candidate_url
            except Exception as exc:
                logger.warning("Failed caching harvested banner for anime %s: %s", anime.id, exc)
                return candidate_url

        return None


# Global singleton shared between /catalog/reverify/* and /catalog/integrity/* endpoints.
catalog_reverify_service = CatalogReverifyService()
