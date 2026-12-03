import asyncio
from datetime import datetime
import json
import logging
import re
from typing import Any, Dict, Optional
from app.db.database import async_session_factory
from app.models.source_log import ExternalSourceLog
from app.services.sync.http_pool import http_pool

logger = logging.getLogger("anitrack.source_logger")


def _sanitize_source_error(raw_err: Optional[str]) -> Optional[str]:
    """Sanitize upstream exception messages to prevent leaking stack traces or host paths."""
    if not raw_err:
        return None
    msg = str(raw_err).strip()
    if not msg:
        return None
    # Map common low-level python exceptions
    lower = msg.lower()
    if "timed out in queue" in lower:
        return "Upstream request queue timeout (rate-limit/congestion)"
    if "connecttimeout" in lower or "timed out" in lower:
        return "Connection timed out connecting to upstream service"
    if "connecterror" in lower or "connectionrefused" in lower or "connection refused" in lower:
        return "Unable to establish connection to upstream host"
    if "readtimeout" in lower:
        return "Upstream response timed out"
    if "remoteprotocolerror" in lower:
        return "Upstream connection protocol error"

    # Scrub filesystem paths
    msg = re.sub(r"[a-zA-Z]:\\[^:\s]+", "[redacted_path]", msg)
    msg = re.sub(r"/(?:home|usr|app|var)/[^\s]+", "[redacted_path]", msg)
    # Scrub credentials
    msg = re.sub(r"(?:bearer\s+|key=|token=)[a-zA-Z0-9_\-\.]{8,}", "[redacted]", msg, flags=re.IGNORECASE)
    return msg[:500]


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
        is_cached: bool = False,
    ) -> None:
        """Persist an external source event log record without crashing or blocking calling flows."""
        try:
            clean_error = _sanitize_source_error(error_message)
            meta_str = json.dumps(request_meta, default=str) if request_meta else None
            # If source is local_db or request_meta indicates cache hit, mark cached
            if source.lower().strip() in ("local_db", "cache") or (request_meta and request_meta.get("cached")):
                is_cached = True

            async with async_session_factory() as db:
                log_entry = ExternalSourceLog(
                    source=source.lower().strip(),
                    action=action.strip(),
                    status=status.upper().strip(),
                    is_cached=is_cached,
                    http_status=http_status,
                    error_message=clean_error,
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
        is_cached: bool = False,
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
                        is_cached=is_cached,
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
                        is_cached=is_cached,
                    )
                )
        except Exception as exc:
            logger.warning("Failed to schedule source log task: %s", exc)

    @staticmethod
    def log_local_query(
        action: str,
        item_identifier: Optional[str] = None,
        *,
        latency_ms: Optional[float] = None,
        status: str = "SUCCESS",
        http_status: Optional[int] = 200,
        request_meta: Optional[Dict[str, Any]] = None,
        error_message: Optional[str] = None,
        is_cached: bool = True,
    ) -> None:
        """Convenience recorder for local database and cache queries (SQLite / Redis / Catch queries)."""
        SourceLogger.fire_and_forget(
            source="local_db",
            action=action,
            status=status,
            http_status=http_status,
            latency_ms=latency_ms,
            item_identifier=item_identifier,
            request_meta=request_meta,
            error_message=error_message,
            is_cached=is_cached,
        )

    @staticmethod
    def get_circuit_breaker_status(name: str) -> Dict[str, Any]:
        """Return real-time circuit breaker health for a third-party source."""
        if name == "local_db":
            return {
                "name": "local_db",
                "status": "HEALTHY",
                "is_open": False,
                "failures": 0,
                "failure_threshold": 5,
                "reset_timeout_seconds": 60,
            }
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
