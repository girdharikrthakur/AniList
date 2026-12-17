import asyncio

from app.core.time_utils import utc_now
import logging
from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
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
    start_time = utc_now()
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
                    completed_at=utc_now(),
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
                    completed_at=utc_now(),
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
    start_time = utc_now()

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
                completed_at=utc_now(),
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
                    completed_at=utc_now(),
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
    start_time = utc_now()
    synced_count = 0
    try:
        import json
        from app.models.admin import SystemSetting
        from app.services.content_studio.opportunity_service import discover_opportunities
        async with async_session_factory() as db:
            custom_weights = None
            setting_row = await db.get(SystemSetting, "content_studio_settings")
            if setting_row and setting_row.value_json:
                try:
                    parsed = json.loads(setting_row.value_json)
                    if isinstance(parsed, dict) and isinstance(parsed.get("weights"), dict):
                        custom_weights = parsed["weights"]
                except Exception:
                    custom_weights = None
            opps = await discover_opportunities(
                db=db,
                limit=20,
                force_refresh=True,
                weights=custom_weights,
            )
            synced_count = len(opps)
            await db.commit()

        async with async_session_factory() as log_db:
            log_db.add(
                SyncLog(
                    job_name="scan_content_opportunities",
                    status="SUCCESS",
                    items_synced=synced_count,
                    started_at=start_time,
                    completed_at=utc_now(),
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
                    completed_at=utc_now(),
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


async def sync_upcoming_and_weekly_schedule_job():
    """Daily one-time job: refresh upcoming anime catalog and 7-day weekly airing schedule cache."""
    try:
        from app.services.upcoming_schedule_service import UpcomingScheduleService

        async with async_session_factory() as db:
            res = await UpcomingScheduleService.run_daily_sync(db, force=False)
            logger.info(
                "Daily upcoming & weekly schedule sync: status=%s skipped=%s upcoming=%d schedule=%d",
                res.status,
                res.skipped,
                res.upcoming_synced,
                res.schedule_synced,
            )
    except Exception as e:
        logger.error(f"sync_upcoming_and_weekly_schedule_job failed: {e}", exc_info=True)


async def run_periodic_integrity_audit_job():
    """Scheduled low-RPM sweep verifying local DB/storage integrity and repairing missing fields safely."""
    from app.config import settings
    from app.services.sync.catalog_integrity_service import catalog_integrity_service
    from app.services.sync.request_manager import upstream_request_manager

    if getattr(settings, "APP_ENV", "").lower() == "test":
        return
    if catalog_integrity_service.is_running:
        return

    mode = "verify_only" if upstream_request_manager.is_source_congested("anilist") else "heal_missing"
    try:
        await catalog_integrity_service.start(mode=mode, max_rpm=30, limit=50)
    except Exception as exc:
        logger.warning("run_periodic_integrity_audit_job failed to start: %s", exc)


async def run_daily_database_backup_job():
    """Scheduled daily database backup + restore-verification drill."""
    from app.config import settings
    from app.services.backup_service import BackupService

    if getattr(settings, "APP_ENV", "").lower() == "test":
        return
    try:
        res = await BackupService.create_managed_backup_async(
            upload_offsite=True,
            verify_restore=settings.BACKUP_VERIFY_RESTORE,
        )
        logger.info(
            "Daily backup complete: filename=%s engine=%s size_mb=%s verified=%s",
            res.get("filename"),
            res.get("engine"),
            res.get("size_mb"),
            res.get("restore_verified"),
        )
    except Exception as exc:
        logger.error("run_daily_database_backup_job failed: %s", exc, exc_info=True)


def reschedule_upcoming_weekly_sync_job(hour_utc: int) -> None:
    """Update the daily one-time upcoming/weekly schedule sync hour (UTC) at runtime."""
    safe_hour = max(0, min(23, int(hour_utc)))
    if scheduler.running:
        scheduler.add_job(
            sync_upcoming_and_weekly_schedule_job,
            trigger=CronTrigger(hour=safe_hour, minute=0, timezone="UTC"),
            id="sync_upcoming_and_weekly_schedule",
            replace_existing=True,
        )
        logger.info("Rescheduled daily upcoming/weekly schedule sync to %02d:00 UTC.", safe_hour)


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
        scheduler.add_job(
            sync_upcoming_and_weekly_schedule_job,
            trigger=CronTrigger(hour=3, minute=0, timezone="UTC"),
            id="sync_upcoming_and_weekly_schedule",
            replace_existing=True,
        )
        scheduler.add_job(
            run_periodic_integrity_audit_job,
            trigger=IntervalTrigger(hours=12),
            id="catalog_integrity_sweep",
            replace_existing=True,
        )
        scheduler.add_job(
            run_daily_database_backup_job,
            trigger=CronTrigger(hour=3, minute=15, timezone="UTC"),
            id="daily_database_backup",
            misfire_grace_time=3600,
            replace_existing=True,
        )
        scheduler.start()
        logger.info("APScheduler background jobs started.")


def stop_scheduler():
    """Gracefully stop background sync scheduler."""
    if scheduler.running:
        scheduler.shutdown(wait=False)
        logger.info("APScheduler stopped.")
