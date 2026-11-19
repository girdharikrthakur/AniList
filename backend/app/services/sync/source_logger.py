import asyncio
from datetime import datetime
import json
import logging
from typing import Any, Dict, Optional
from app.db.database import async_session_factory
from app.models.source_log import ExternalSourceLog
from app.services.sync.http_pool import http_pool

logger = logging.getLogger("anitrack.source_logger")


class SourceLogger:
    """Non-blocking recorder for external upstream requests and diagnostics (AniList, IMDb, Jikan, Kitsu, etc.)."""

    @staticmethod
    async def record(
        source: str,
        action: str,
        status: str,
        *,
        error_message: Optional[str] = None,
        http_status: Optional[int] = None,
        latency_ms: Optional[float] = None,
        item_identifier: Optional[str] = None,
        request_meta: Optional[Dict[str, Any]] = None,
    ) -> None:
        """Persist an external source event log record without crashing or blocking calling flows."""
        try:
            meta_str = json.dumps(request_meta, default=str) if request_meta else None
            async with async_session_factory() as db:
                log_entry = ExternalSourceLog(
                    source=source.lower().strip(),
                    action=action.strip(),
                    status=status.upper().strip(),
                    http_status=http_status,
                    error_message=str(error_message)[:2000] if error_message else None,
                    latency_ms=round(latency_ms, 2) if latency_ms is not None else None,
                    item_identifier=str(item_identifier)[:100] if item_identifier else None,
                    request_meta=meta_str,
                    created_at=datetime.utcnow(),
                )
                db.add(log_entry)
                await db.commit()
        except Exception as exc:
            logger.warning("Failed to record external source log: %s", exc)

    @staticmethod
    def fire_and_forget(
        source: str,
        action: str,
        status: str,
        *,
        error_message: Optional[str] = None,
        http_status: Optional[int] = None,
        latency_ms: Optional[float] = None,
        item_identifier: Optional[str] = None,
        request_meta: Optional[Dict[str, Any]] = None,
    ) -> None:
        """Schedule the log write in the background loop."""
        try:
            loop = asyncio.get_event_loop()
            if loop.is_running():
                asyncio.create_task(
                    SourceLogger.record(
                        source=source,
                        action=action,
                        status=status,
                        error_message=error_message,
                        http_status=http_status,
                        latency_ms=latency_ms,
                        item_identifier=item_identifier,
                        request_meta=request_meta,
                    )
                )
            else:
                asyncio.run(
                    SourceLogger.record(
                        source=source,
                        action=action,
                        status=status,
                        error_message=error_message,
                        http_status=http_status,
                        latency_ms=latency_ms,
                        item_identifier=item_identifier,
                        request_meta=request_meta,
                    )
                )
        except Exception as exc:
            logger.warning("Failed to schedule source log task: %s", exc)

    @staticmethod
    def get_circuit_breaker_status(name: str) -> Dict[str, Any]:
        """Return real-time circuit breaker health for a third-party source."""
        breaker = http_pool.breaker(name)
        is_open = breaker.is_open
        return {
            "name": name,
            "status": "CIRCUIT_OPEN" if is_open else "HEALTHY",
            "is_open": is_open,
            "failures": breaker._failures,
            "failure_threshold": breaker.failure_threshold,
            "reset_timeout_seconds": breaker.reset_timeout_s,
        }

    @staticmethod
    def reset_circuit_breaker(name: str) -> bool:
        """Manually reset a tripped circuit breaker."""
        breaker = http_pool.breaker(name)
        breaker.record_success()
        logger.info("Admin manually reset circuit breaker for upstream '%s'", name)
        return True


source_logger = SourceLogger()
