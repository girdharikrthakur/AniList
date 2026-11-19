import asyncio
from datetime import datetime
import logging
from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.interval import IntervalTrigger
from sqlalchemy import select
from app.db.database import async_session_factory
from app.models.anime import Anime
from app.models.sync_log import SyncLog
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import TRENDING_QUERY, anilist_client
from app.services.sync.source_logger import SourceLogger

logger = logging.getLogger(__name__)

scheduler = AsyncIOScheduler()


async def sync_airing_anime():
    """Background task: sync currently airing anime with short-lived per-item sessions."""
    logger.info("Starting scheduled job: sync_airing_anime")
    start_time = datetime.utcnow()
    synced_count = 0

    try:
        async with async_session_factory() as read_db:
            stmt = select(Anime.anilist_id).where(
                Anime.status == "RELEASING", Anime.anilist_id.is_not(None)
            )
            res = await read_db.execute(stmt)
            anilist_ids = [row[0] for row in res.all() if row[0]]

        for al_id in anilist_ids:
            api_data = await anilist_client.get_anime_by_id(al_id)
            if api_data:
                async with async_session_factory() as item_db:
                    try:
                        await AnimeService.upsert_from_anilist(item_db, api_data)
                        synced_count += 1
                    except Exception as item_exc:
                        await item_db.rollback()
                        logger.warning(f"Failed syncing airing anime {al_id}: {item_exc}")
            await asyncio.sleep(0.7)  # Rate limiting outside any open DB transaction

        async with async_session_factory() as log_db:
            log_db.add(
                SyncLog(
                    job_name="sync_airing_anime",
                    status="SUCCESS",
                    items_synced=synced_count,
                    started_at=start_time,
                    completed_at=datetime.utcnow(),
                )
            )
            await log_db.commit()
        SourceLogger.fire_and_forget(
            "background_sync",
            "sync_airing_anime",
            "SUCCESS",
            item_identifier=f"items:{synced_count}",
            request_meta={"items_synced": synced_count},
        )
        logger.info(f"sync_airing_anime completed. Synced {synced_count} items.")

    except Exception as e:
        logger.error(f"sync_airing_anime failed: {e}")
        async with async_session_factory() as log_db:
            log_db.add(
                SyncLog(
                    job_name="sync_airing_anime",
                    status="FAILED",
                    items_synced=synced_count,
                    error_msg=str(e),
                    started_at=start_time,
                    completed_at=datetime.utcnow(),
                )
            )
            await log_db.commit()
        SourceLogger.fire_and_forget(
            "background_sync",
            "sync_airing_anime",
            "FAILED",
            item_identifier=f"items:{synced_count}",
            error_message=str(e),
            request_meta={"items_synced": synced_count},
        )


async def sync_trending_anime():
    """Background task: refresh top trending anime every hour."""
    logger.info("Starting scheduled job: sync_trending_anime")
    start_time = datetime.utcnow()

    async with async_session_factory() as db:
        synced_count = 0
        try:
            data = await anilist_client._post(
                TRENDING_QUERY,
                {"page": 1, "perPage": 30},
            )
            trending = data.get("Page", {}).get("media", [])
            for item in trending:
                try:
                    await AnimeService.upsert_from_anilist(db, item)
                    synced_count += 1
                except Exception as item_exc:
                    await db.rollback()
                    logger.warning(f"Failed syncing trending anime item: {item_exc}")

            log_entry = SyncLog(
                job_name="sync_trending_anime",
                status="SUCCESS",
                items_synced=synced_count,
                started_at=start_time,
                completed_at=datetime.utcnow(),
            )
            db.add(log_entry)
            await db.commit()
            SourceLogger.fire_and_forget(
                "background_sync",
                "sync_trending_anime",
                "SUCCESS",
                item_identifier=f"items:{synced_count}",
                request_meta={"items_synced": synced_count},
            )
            logger.info(f"sync_trending_anime completed. Synced {synced_count} items.")
        except Exception as e:
            await db.rollback()
            logger.error(f"sync_trending_anime failed: {e}")
            db.add(
                SyncLog(
                    job_name="sync_trending_anime",
                    status="FAILED",
                    items_synced=synced_count,
                    error_msg=str(e),
                    started_at=start_time,
                    completed_at=datetime.utcnow(),
                )
            )
            await db.commit()
            SourceLogger.fire_and_forget(
                "background_sync",
                "sync_trending_anime",
                "FAILED",
                item_identifier=f"items:{synced_count}",
                error_message=str(e),
                request_meta={"items_synced": synced_count},
            )


def start_scheduler():
    """Start background sync scheduler jobs."""
    if not scheduler.running:
        scheduler.add_job(
            sync_airing_anime,
            trigger=IntervalTrigger(hours=6),
            id="sync_airing_anime",
            replace_existing=True,
        )
        scheduler.add_job(
            sync_trending_anime,
            trigger=IntervalTrigger(hours=1),
            id="sync_trending_anime",
            replace_existing=True,
        )
        scheduler.start()
        logger.info("APScheduler background jobs started.")


def stop_scheduler():
    """Gracefully stop background sync scheduler."""
    if scheduler.running:
        scheduler.shutdown(wait=False)
        logger.info("APScheduler stopped.")
