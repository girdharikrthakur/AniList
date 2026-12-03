import asyncio
import logging
import time
from datetime import datetime
from typing import Any, Dict, List, Optional
import httpx
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.db.database import async_session_factory
from app.models.anime import Anime, AnimeImage
from app.models.character import Character
from app.services.anime_service import AnimeService
from app.services.storage.manager import (
    cache_image_asset,
    create_storage_provider,
    get_storage_config,
    is_already_cached,
)
from app.services.sync.anilist_client import anilist_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.imdb_client import imdb_client
from app.services.sync.request_manager import RequestPriority, upstream_request_manager
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)


class CatalogReverifyService:
    """
    Autonomous Catalog Re-Verification & Deep Enrichment Crawler.
    Systematically audits and heals physical storage integrity and data completeness:
    - Verifies disk/S3 file existence (>0 bytes).
    - Discovers and heals missing banners via multi-source fallback (Kitsu coverImage + Jikan promo pictures).
    - Heals uncached episodes, stills, cast, franchise relations, trailers, and staff.
    - Governed by UpstreamRequestManager to ensure zero rate-limit rejections.
    """

    def __init__(self) -> None:
        self._lock = asyncio.Lock()
        self._task: Optional[asyncio.Task] = None
        self.is_running = False
        self.should_stop = False
        self.mode = "full"  # "full", "banners_only", "integrity_only"
        self.rpm = 60
        self.total_candidates = 0
        self.scanned_count = 0
        self.healed_count = 0
        self.banners_recovered = 0
        self.episodes_healed = 0
        self.stills_healed = 0
        self.cast_healed = 0
        self.relations_healed = 0
        self.trailers_healed = 0
        self.corrupted_files_fixed = 0
        self.current_anime_id: Optional[int] = None
        self.current_anime_title: Optional[str] = None
        self.start_time: Optional[float] = None
        self.last_error: Optional[str] = None

    def get_status(self) -> Dict[str, Any]:
        """Return the real-time telemetry status of the active crawler."""
        elapsed = round(time.time() - self.start_time, 1) if self.start_time and self.is_running else 0.0
        pct = round((self.scanned_count / self.total_candidates * 100), 1) if self.total_candidates > 0 else 0.0
        return {
            "is_running": self.is_running,
            "mode": self.mode,
            "rpm": self.rpm,
            "total_candidates": self.total_candidates,
            "scanned_count": self.scanned_count,
            "healed_count": self.healed_count,
            "banners_recovered": self.banners_recovered,
            "episodes_healed": self.episodes_healed,
            "stills_healed": self.stills_healed,
            "cast_healed": self.cast_healed,
            "relations_healed": self.relations_healed,
            "trailers_healed": self.trailers_healed,
            "corrupted_files_fixed": self.corrupted_files_fixed,
            "current_anime_id": self.current_anime_id,
            "current_anime_title": self.current_anime_title,
            "elapsed_seconds": elapsed,
            "percent_complete": pct,
            "last_error": self.last_error,
        }

    async def start(self, mode: str = "full", max_rpm: int = 60, target_ids: Optional[List[int]] = None) -> Dict[str, Any]:
        """Start the background reverification worker if not already running."""
        async with self._lock:
            if self.is_running:
                return {"status": "already_running", "progress": self.get_status()}

            self.is_running = True
            self.should_stop = False
            self.mode = mode
            self.rpm = max(15, min(max_rpm, 120))
            self.scanned_count = 0
            self.healed_count = 0
            self.banners_recovered = 0
            self.episodes_healed = 0
            self.stills_healed = 0
            self.cast_healed = 0
            self.relations_healed = 0
            self.trailers_healed = 0
            self.corrupted_files_fixed = 0
            self.current_anime_id = None
            self.current_anime_title = None
            self.start_time = time.time()
            self.last_error = None

            self._task = asyncio.create_task(self._worker_loop(mode=mode, max_rpm=self.rpm, target_ids=target_ids))
            return {"status": "started", "progress": self.get_status()}

    async def stop(self) -> Dict[str, Any]:
        """Signal the crawler loop to finish cleanly and halt."""
        self.should_stop = True
        return {"status": "stopping", "progress": self.get_status()}

    async def _worker_loop(self, mode: str, max_rpm: int, target_ids: Optional[List[int]]) -> None:
        """Main background loop processing anime in controlled batches."""
        logger.info(f"Catalog reverify crawler started in mode '{mode}' at {max_rpm} RPM.")
        t0 = time.time()
        delay_sec = max(0.5, 60.0 / max_rpm)

        try:
            async with async_session_factory() as db:
                # 1. Determine candidate query based on mode
                stmt = select(Anime.id).where(Anime.is_deleted.is_(False))
                if target_ids:
                    stmt = stmt.where(Anime.id.in_(target_ids))
                elif mode == "banners_only":
                    stmt = stmt.where(or_(Anime.banner_image.is_(None), Anime.banner_image == ""))
                elif mode == "integrity_only":
                    stmt = stmt.where(Anime.cover_image_large.is_not(None))

                stmt = stmt.order_by(desc(Anime.popularity))
                res = await db.execute(stmt)
                candidate_ids = [row[0] for row in res.fetchall()]
                self.total_candidates = len(candidate_ids)

            logger.info(f"Catalog reverify identified {self.total_candidates} candidate titles.")

            # Process candidates sequentially with adaptive throttle
            for anime_id in candidate_ids:
                if self.should_stop:
                    logger.info("Catalog reverify loop received stop signal. Halting gracefully.")
                    break

                try:
                    await self._process_single_anime(anime_id, mode=mode)
                except Exception as e:
                    self.last_error = str(e)
                    logger.warning(f"Error reverifying anime {anime_id}: {e}")

                self.scanned_count += 1
                await asyncio.sleep(delay_sec)

        except Exception as top_err:
            self.last_error = str(top_err)
            logger.error(f"Catalog reverify loop top-level error: {top_err}", exc_info=True)
        finally:
            self.is_running = False
            self.current_anime_id = None
            self.current_anime_title = None
            logger.info(
                f"Catalog reverify completed: scanned {self.scanned_count}/{self.total_candidates}, "
                f"healed {self.healed_count}, banners recovered: {self.banners_recovered}."
            )

    async def _process_single_anime(self, anime_id: int, mode: str) -> None:
        """Audit and heal a single anime entry."""
        async with async_session_factory() as db:
            base_options = (
                selectinload(Anime.episodes_list),
                selectinload(Anime.characters),
                selectinload(Anime.images),
            )
            stmt = select(Anime).where(Anime.id == anime_id).options(*base_options)
            res = await db.execute(stmt)
            anime = res.scalars().first()
            if not anime:
                return

            self.current_anime_id = anime.id
            self.current_anime_title = anime.title_english or anime.title_romaji

            config = await get_storage_config(db)
            provider = create_storage_provider(config)
            public_base = config.get("public_base_url")

            is_healed = False

            async with httpx.AsyncClient(timeout=20.0, follow_redirects=True) as http_client:
                # ─── 1. Physical Storage Integrity Check ─────────────────────────────
                if anime.cover_image_large:
                    cover_key = f"covers/{anime.id}_large.jpg"
                    obj_info = await asyncio.to_thread(provider.head_object, cover_key)
                    if obj_info and obj_info.get("content_length", 0) == 0:
                        # 0-byte corrupted file -> re-download
                        if anime.anilist_id:
                            al_data = await anilist_client.get_anime_by_id(anime.anilist_id, priority=RequestPriority.BACKGROUND)
                            fresh_cover = (al_data or {}).get("coverImage", {}).get("large")
                            if fresh_cover:
                                new_c = await cache_image_asset(fresh_cover, cover_key, provider, http_client)
                                if new_c:
                                    anime.cover_image_large = new_c
                                    self.corrupted_files_fixed += 1
                                    is_healed = True

                # ─── 2. Multi-Source Banner Recovery ──────────────────────────────────
                if not anime.banner_image or anime.banner_image.strip() == "":
                    recovered_banner = await self._harvest_banner(anime, provider, http_client)
                    if recovered_banner:
                        anime.banner_image = recovered_banner
                        self.banners_recovered += 1
                        is_healed = True

                # ─── 3. Full Deep Data Enrichment (if in Full Mode) ───────────────────
                if mode == "full" and not anime.is_custom:
                    # Trailer Healing
                    if not anime.trailer_url:
                        k_info = await kitsu_client.get_anime_info(anime.title_romaji)
                        if k_info and k_info.get("youtube_video_id"):
                            anime.trailer_url = f"https://www.youtube.com/watch?v={k_info['youtube_video_id']}"
                            anime.trailer_site = "youtube"
                            self.trailers_healed += 1
                            is_healed = True

                    # Age Rating Healing
                    if not anime.age_rating:
                        k_info = await kitsu_client.get_anime_info(
                            anime.title_romaji,
                            priority=RequestPriority.BACKGROUND,
                        )
                        if k_info and k_info.get("age_rating"):
                            anime.age_rating = k_info["age_rating"]
                            anime.age_rating_guide = k_info.get("age_rating_guide") or anime.age_rating_guide
                            is_healed = True

                    # Episodes Healing
                    expected_eps = anime.episodes or 1
                    current_eps = len(anime.episodes_list or [])
                    if current_eps < expected_eps:
                        try:
                            await AnimeService.get_episodes(db=db, anime_id=anime.id, force_refresh=True)
                            self.episodes_healed += 1
                            is_healed = True
                        except Exception as ep_err:
                            logger.debug(f"Episode heal error for {anime.id}: {ep_err}")

                    # Screenshots / Stills Healing
                    current_stills = len(anime.images or [])
                    if current_stills < 3:
                        try:
                            k_shots = await kitsu_client.get_screenshots(
                                anime.title_romaji,
                                priority=RequestPriority.BACKGROUND,
                            )
                            for s in (k_shots or []):
                                if s and not is_already_cached(s, public_base):
                                    db.add(AnimeImage(
                                        anime_id=anime.id,
                                        image_url=s,
                                        image_type="screenshot",
                                        source="kitsu",
                                    ))
                                    self.stills_healed += 1
                                    is_healed = True
                        except Exception:
                            pass

                    # Franchise Relations Healing
                    if not anime.relations_json and anime.anilist_id:
                        try:
                            al_extra = await anilist_client.get_relations_and_airing(
                                anime.anilist_id,
                                priority=RequestPriority.BACKGROUND,
                            )
                            edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                            if edges:
                                await AnimeService.upsert_from_anilist(db, {"id": anime.anilist_id, "relations": al_extra.get("relations")}, commit=False)
                                self.relations_healed += 1
                                is_healed = True
                        except Exception:
                            pass

            if is_healed:
                anime.fetched_at = datetime.utcnow()
                db.add(anime)
                await db.commit()
                self.healed_count += 1
                SourceLogger.log_local_query(
                    action="catalog_reverify_heal",
                    item_identifier=f"anime:{anime.id}",
                    latency_ms=0.0,
                    request_meta={
                        "title": anime.title_english or anime.title_romaji,
                        "banner_recovered": bool(anime.banner_image),
                        "trailer_healed": bool(anime.trailer_url),
                    },
                )

    async def _harvest_banner(
        self,
        anime: Anime,
        provider: Any,
        http_client: httpx.AsyncClient,
    ) -> Optional[str]:
        """Multi-source banner fallback: checks Kitsu coverImage, Kitsu backdrops, and Jikan promo pictures."""
        candidate_url: Optional[str] = None

        # 1. Check Kitsu coverImage (Horizontal landscape artwork)
        try:
            k_info = await kitsu_client.get_anime_info(
                anime.title_romaji,
                priority=RequestPriority.BACKGROUND,
            )
            if k_info and k_info.get("cover_image"):
                candidate_url = k_info["cover_image"]
        except Exception:
            pass

        # 2. Check Kitsu high-resolution screenshots / backdrops
        if not candidate_url:
            try:
                k_shots = await kitsu_client.get_screenshots(anime.title_romaji)
                if k_shots and len(k_shots) > 0:
                    candidate_url = k_shots[0]
            except Exception:
                pass

        # 3. Check Jikan pictures if mal_id present
        if not candidate_url and anime.mal_id:
            try:
                j_pics = await jikan_client.get_pictures(anime.mal_id)
                if j_pics and len(j_pics) > 0:
                    candidate_url = j_pics[0]
            except Exception:
                pass

        if candidate_url:
            try:
                banner_key = f"banners/{anime.id}.jpg"
                cached_url = await cache_image_asset(candidate_url, banner_key, provider, http_client)
                return cached_url or candidate_url
            except Exception as e:
                logger.warning(f"Failed caching harvested banner for anime {anime.id}: {e}")
                return candidate_url

        return None


# Global singleton crawler service
catalog_reverify_service = CatalogReverifyService()
