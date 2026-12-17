"""Standalone background scheduler & sync worker entrypoint.

Run separately from multi-worker Uvicorn API containers (`ENABLE_IN_PROCESS_SCHEDULER=false`)
so background AniList/Jikan sync & DB backup jobs execute on a single coordinator process.
"""
import asyncio
import logging
import signal
from app.core.cache import cache_service
from app.core.logging_config import setup_logging
from app.core.observability import init_sentry
from app.services.security_monitor_service import SecurityMonitorService
from app.services.sync.http_pool import http_pool
from app.services.sync.scheduler import start_scheduler, stop_scheduler
from app.services.sync_version_service import register_sqlalchemy_listeners

setup_logging()
init_sentry()
register_sqlalchemy_listeners()
logger = logging.getLogger("anitrack.worker")


async def run_worker() -> None:
    stop_event = asyncio.Event()
    loop = asyncio.get_running_loop()
    for sig in (signal.SIGINT, signal.SIGTERM):
        try:
            loop.add_signal_handler(sig, stop_event.set)
        except NotImplementedError:
            pass

    await SecurityMonitorService.warm_distributed_state()
    start_scheduler()
    logger.info("AniTrack standalone worker running...")
    await stop_event.wait()
    logger.info("Shutting down standalone worker...")
    stop_scheduler()
    await http_pool.close_all()
    await cache_service.close()


if __name__ == "__main__":
    asyncio.run(run_worker())
