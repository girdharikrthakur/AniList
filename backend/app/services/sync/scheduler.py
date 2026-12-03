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
from app.services.sync.request_manager import RequestPriority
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
            api_data = await anilist_client.get_anime_by_id(al_id, priority=RequestPriority.BACKGROUND)
            if api_data:
                async with async_session_factory() as item_db:
                    try:
                        await AnimeService.upsert_from_anilist(item_db, api_data)
                        synced_count += 1
                    except Exception as item_exc:
                        await item_db.rollback()
                        logger.warning(f"Failed syncing airing anime {al_id}: {item_exc}")
            await asyncio.sleep(2.5)  # Rate limiting outside any open DB transaction (~24 req/min ceiling)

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
        try:
            from app.services.notification_service import NotificationService

            async with async_session_factory() as notif_db:
                await NotificationService.dispatch_watchlist_and_schedule_reminders(notif_db)
        except Exception as notif_exc:
            logger.debug(f"Post-airing notification dispatch skipped: {notif_exc}")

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
                priority=RequestPriority.BACKGROUND,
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


async def scan_content_opportunities():
    """Background task: periodically run Content Studio opportunity scan."""
    logger.info("Starting scheduled job: scan_content_opportunities")
    start_time = datetime.utcnow()
    synced_count = 0
    try:
        from app.services.content_studio.opportunity_service import discover_opportunities
        async with async_session_factory() as db:
            opps = await discover_opportunities(db=db, limit=20, force_refresh=True)
            synced_count = len(opps)
            await db.commit()

        async with async_session_factory() as log_db:
            log_db.add(
                SyncLog(
                    job_name="scan_content_opportunities",
                    status="SUCCESS",
                    items_synced=synced_count,
                    started_at=start_time,
                    completed_at=datetime.utcnow(),
                )
            )
            await log_db.commit()

        SourceLogger.fire_and_forget(
            "background_sync",
            "scan_content_opportunities",
            "SUCCESS",
            item_identifier=f"opportunities:{synced_count}",
            request_meta={"items_synced": synced_count},
        )
        logger.info(f"scan_content_opportunities completed. Discovered {synced_count} opportunities.")
    except Exception as e:
        logger.error(f"scan_content_opportunities failed: {e}", exc_info=True)
        async with async_session_factory() as log_db:
            log_db.add(
                SyncLog(
                    job_name="scan_content_opportunities",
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
            "scan_content_opportunities",
            "FAILED",
            item_identifier=f"opportunities:{synced_count}",
            error_message=str(e),
            request_meta={"items_synced": synced_count},
        )


async def dispatch_notifications_job():
    """Periodic job dispatching watchlist airing reminders, interest picks, and retention cleanup."""
    try:
        from app.services.notification_service import NotificationService

        async with async_session_factory() as db:
            result = await NotificationService.run_periodic_dispatch(db)
            if result.watchlist_created or result.interest_created or result.cleaned_expired:
                logger.info(
                    "Notification dispatch: watchlist=%d, interest=%d, cleaned=%d",
                    result.watchlist_created,
                    result.interest_created,
                    result.cleaned_expired,
                )
    except Exception as e:
        logger.error(f"dispatch_notifications_job failed: {e}", exc_info=True)


def reschedule_airing_sync_job(hours: int) -> None:
    """Update the running airing sync job interval without restarting the server."""
    safe_hours = max(1, min(168, int(hours)))
    if scheduler.running:
        scheduler.add_job(
            sync_airing_anime,
            trigger=IntervalTrigger(hours=safe_hours),
            id="sync_airing_anime",
            replace_existing=True,
        )
        logger.info("Rescheduled sync_airing_anime interval to every %d hour(s).", safe_hours)


def start_scheduler():
    """Start background sync scheduler jobs."""
    from app.config import settings

    if not scheduler.running:
        scheduler.add_job(
            sync_airing_anime,
            trigger=IntervalTrigger(hours=max(1, int(settings.AIRING_SYNC_HOURS))),
            id="sync_airing_anime",
            replace_existing=True,
        )
        scheduler.add_job(
            sync_trending_anime,
            trigger=IntervalTrigger(hours=1),
            id="sync_trending_anime",
            replace_existing=True,
        )
        scheduler.add_job(
            scan_content_opportunities,
            trigger=IntervalTrigger(hours=6),
            id="scan_content_opportunities",
            replace_existing=True,
        )
        scheduler.add_job(
            dispatch_notifications_job,
            trigger=IntervalTrigger(minutes=15),
            id="dispatch_notifications_job",
            replace_existing=True,
        )
        scheduler.start()
        logger.info("APScheduler background jobs started.")


def stop_scheduler():
    """Gracefully stop background sync scheduler."""
    if scheduler.running:
        scheduler.shutdown(wait=False)
        logger.info("APScheduler stopped.")
