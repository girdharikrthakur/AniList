import collections
from datetime import datetime, timezone
import json
import logging
from logging.handlers import RotatingFileHandler
import os
from pathlib import Path
import re
import sys
import threading
import time
from typing import Any, Dict, List, Optional
import uuid

from app.config import settings
from app.core.observability import (
    get_current_trace_id,
    redact_inline_secrets,
    request_id_ctx,
)

LOG_DIR = Path(settings.LOG_DIR)
APP_LOG_PATH = LOG_DIR / "app.log"
ERROR_LOG_PATH = LOG_DIR / "error.log"

MAX_BUFFER_RECORDS = 1000
_log_buffer: collections.deque = collections.deque(maxlen=MAX_BUFFER_RECORDS)
_buffer_lock = threading.Lock()
_initialized = False


class UTCJsonFormatter(logging.Formatter):
    """Structured single-line UTC JSON log formatter with request_id and secret redaction."""

    converter = time.gmtime

    def format(self, record: logging.LogRecord) -> str:
        dt = datetime.fromtimestamp(record.created, tz=timezone.utc)
        payload: Dict[str, Any] = {
            "timestamp": dt.strftime("%Y-%m-%dT%H:%M:%S.") + f"{int(dt.microsecond / 1000):03d}Z",
            "level": record.levelname,
            "logger": record.name,
            "request_id": request_id_ctx.get(),
            "pid": os.getpid(),
            "message": redact_inline_secrets(record.getMessage()),
        }
        trace_id = get_current_trace_id()
        if trace_id:
            payload["trace_id"] = trace_id
        if record.exc_info:
            payload["traceback"] = self.formatException(record.exc_info)
        return json.dumps(payload, default=str)


class UTCStdoutStreamHandler(logging.StreamHandler):
    """Distinct stdout handler class to avoid colliding with test harness capture streams."""


class RingBufferHandler(logging.Handler):
    """In-memory ring buffer handler to surface recent runtime logs to the Admin WebUI."""

    def emit(self, record: logging.LogRecord) -> None:
        try:
            tb = None
            if record.exc_info:
                import traceback

                tb = "".join(traceback.format_exception(*record.exc_info))

            dt = datetime.fromtimestamp(record.created, tz=timezone.utc)
            entry: Dict[str, Any] = {
                "id": uuid.uuid4().hex[:10],
                "timestamp": dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
                "level": record.levelname,
                "logger": record.name,
                "request_id": request_id_ctx.get(),
                "message": redact_inline_secrets(record.getMessage()),
                "traceback": tb,
            }
            with _buffer_lock:
                _log_buffer.append(entry)
        except Exception:
            self.handleError(record)


def setup_logging() -> None:
    """Initialize structured UTC JSON stdout logging, optional file logs, and Admin ring buffer."""
    global _initialized
    if _initialized:
        return

    log_level = getattr(logging, settings.LOG_LEVEL.upper(), logging.INFO)
    use_json = str(getattr(settings, "LOG_FORMAT", "json")).lower() != "text"

    if use_json:
        stdout_formatter: logging.Formatter = UTCJsonFormatter()
    else:
        stdout_formatter = logging.Formatter(
            fmt="%(asctime)s [%(levelname)s] [%(name)s] %(message)s",
            datefmt="%Y-%m-%dT%H:%M:%SZ",
        )
        stdout_formatter.converter = time.gmtime

    root_logger = logging.getLogger()
    root_logger.setLevel(log_level)

    existing_handler_types = {type(h) for h in root_logger.handlers}

    if UTCStdoutStreamHandler not in existing_handler_types:
        stdout_handler = UTCStdoutStreamHandler(stream=sys.stdout)
        stdout_handler.setLevel(log_level)
        stdout_handler.setFormatter(stdout_formatter)
        root_logger.addHandler(stdout_handler)

    if settings.LOG_TO_FILE and RotatingFileHandler not in existing_handler_types:
        LOG_DIR.mkdir(parents=True, exist_ok=True)
        app_handler = RotatingFileHandler(
            filename=str(APP_LOG_PATH),
            maxBytes=settings.LOG_MAX_BYTES,
            backupCount=settings.LOG_BACKUP_COUNT,
            encoding="utf-8",
            delay=True,
        )
        app_handler.setLevel(log_level)
        app_handler.setFormatter(stdout_formatter)

        error_handler = RotatingFileHandler(
            filename=str(ERROR_LOG_PATH),
            maxBytes=settings.LOG_MAX_BYTES,
            backupCount=settings.LOG_BACKUP_COUNT,
            encoding="utf-8",
            delay=True,
        )
        error_handler.setLevel(logging.ERROR)
        error_handler.setFormatter(stdout_formatter)

        root_logger.addHandler(app_handler)
        root_logger.addHandler(error_handler)

    if RingBufferHandler not in existing_handler_types:
        buffer_handler = RingBufferHandler()
        buffer_handler.setLevel(logging.INFO)
        buffer_handler.setFormatter(stdout_formatter)
        root_logger.addHandler(buffer_handler)

    for name in ["anitrack.backend", "anitrack.http", "anitrack.worker", "uvicorn.error"]:
        lg = logging.getLogger(name)
        lg.setLevel(log_level)

    _initialized = True
    logging.getLogger("anitrack.backend").info(
        "Server logging initialized: format=%s log_to_file=%s",
        "json" if use_json else "text",
        settings.LOG_TO_FILE,
    )


def get_recent_logs(
    level: Optional[str] = None,
    search: Optional[str] = None,
    limit: int = 100,
    log_type: str = "app",
) -> List[Dict[str, Any]]:
    """Retrieve recent logs filtered by level, search term, and log source."""
    limit = max(1, min(limit, 500))
    target_level = level.upper() if level and level.upper() != "ALL" else None
    search_term = search.lower().strip() if search else None

    if log_type == "error" and ERROR_LOG_PATH.exists():
        return _read_logs_from_file(ERROR_LOG_PATH, target_level, search_term, limit)

    with _buffer_lock:
        records = list(_log_buffer)

    if len(records) < 5 and APP_LOG_PATH.exists():
        return _read_logs_from_file(APP_LOG_PATH, target_level, search_term, limit)

    filtered = []
    for rec in reversed(records):
        if target_level and rec["level"] != target_level:
            continue
        if search_term:
            msg = rec["message"].lower()
            logger_name = rec["logger"].lower()
            tb = (rec.get("traceback") or "").lower()
            if search_term not in msg and search_term not in logger_name and search_term not in tb:
                continue
        filtered.append(rec)
        if len(filtered) >= limit:
            break

    return filtered


def _read_logs_from_file(
    file_path: Path,
    target_level: Optional[str],
    search_term: Optional[str],
    limit: int,
) -> List[Dict[str, Any]]:
    """Tail-read structured JSON or legacy plain-text logs from disk safely."""
    if not file_path.exists():
        return []

    lines: List[str] = []
    try:
        with open(file_path, "r", encoding="utf-8", errors="replace") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            read_size = min(size, 250_000)
            f.seek(size - read_size, os.SEEK_SET)
            content = f.read()
            lines = content.splitlines()
    except Exception as exc:
        return [
            {
                "id": "err",
                "timestamp": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "level": "ERROR",
                "logger": "anitrack.logging",
                "message": f"Failed to read log file {file_path.name}: {exc}",
                "traceback": None,
            }
        ]

    log_line_regex = re.compile(
        r"^(\d{4}-\d{2}-\d{2}[T\s]\d{2}:\d{2}:\d{2}Z?)\s+\[([A-Z]+)\]\s+\[(.*?)\]\s+(.*)$"
    )

    entries: List[Dict[str, Any]] = []
    current_entry: Optional[Dict[str, Any]] = None
    tb_buffer: List[str] = []

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("{"):
            try:
                parsed = json.loads(stripped)
                if isinstance(parsed, dict) and "message" in parsed:
                    if current_entry:
                        if tb_buffer:
                            current_entry["traceback"] = "\n".join(tb_buffer)
                        entries.append(current_entry)
                        tb_buffer = []
                        current_entry = None
                    entries.append(
                        {
                            "id": uuid.uuid4().hex[:10],
                            "timestamp": str(parsed.get("timestamp", "")),
                            "level": str(parsed.get("level", "INFO")).upper(),
                            "logger": str(parsed.get("logger", "anitrack")),
                            "request_id": parsed.get("request_id"),
                            "message": str(parsed.get("message", "")),
                            "traceback": parsed.get("traceback"),
                        }
                    )
                    continue
            except Exception:
                pass

        match = log_line_regex.match(line)
        if match:
            if current_entry:
                if tb_buffer:
                    current_entry["traceback"] = "\n".join(tb_buffer)
                entries.append(current_entry)
                tb_buffer = []
            ts, lvl, lgr, msg = match.groups()
            current_entry = {
                "id": uuid.uuid4().hex[:10],
                "timestamp": ts,
                "level": lvl,
                "logger": lgr,
                "message": msg,
                "traceback": None,
            }
        else:
            if current_entry is not None:
                tb_buffer.append(line)

    if current_entry:
        if tb_buffer:
            current_entry["traceback"] = "\n".join(tb_buffer)
        entries.append(current_entry)

    filtered = []
    for entry in reversed(entries):
        if target_level and entry["level"] != target_level:
            continue
        if search_term:
            msg = entry["message"].lower()
            lgr = entry["logger"].lower()
            tb = (entry.get("traceback") or "").lower()
            if search_term not in msg and search_term not in lgr and search_term not in tb:
                continue
        filtered.append(entry)
        if len(filtered) >= limit:
            break

    return filtered


def get_log_stats() -> Dict[str, Any]:
    """Return disk sizes and metadata for server log files."""

    def _file_info(p: Path) -> Dict[str, Any]:
        if not p.exists():
            return {"exists": False, "size_bytes": 0, "size_human": "0 KB", "last_modified": None}
        st = p.stat()
        size_kb = st.st_size / 1024
        size_str = f"{size_kb:.1f} KB" if size_kb < 1024 else f"{(size_kb / 1024):.2f} MB"
        dt = datetime.fromtimestamp(st.st_mtime, tz=timezone.utc)
        return {
            "exists": True,
            "size_bytes": st.st_size,
            "size_human": size_str,
            "last_modified": dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
        }

    return {
        "app_log": _file_info(APP_LOG_PATH),
        "error_log": _file_info(ERROR_LOG_PATH),
        "in_memory_buffer_count": len(_log_buffer),
        "log_dir": str(LOG_DIR),
    }


def get_log_file_path(log_type: str = "app") -> Optional[Path]:
    """Get absolute path to a specific log file for download."""
    if log_type == "error":
        return ERROR_LOG_PATH if ERROR_LOG_PATH.exists() else None
    return APP_LOG_PATH if APP_LOG_PATH.exists() else None
