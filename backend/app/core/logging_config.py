import collections
import logging
from logging.handlers import RotatingFileHandler
import os
from pathlib import Path
import re
import threading
import time
from typing import Any, Dict, List, Optional
import uuid

from app.config import settings

LOG_DIR = Path(settings.LOG_DIR)
APP_LOG_PATH = LOG_DIR / "app.log"
ERROR_LOG_PATH = LOG_DIR / "error.log"

# Circular in-memory buffer for ultra-fast dashboard queries
MAX_BUFFER_RECORDS = 1000
_log_buffer: collections.deque = collections.deque(maxlen=MAX_BUFFER_RECORDS)
_buffer_lock = threading.Lock()
_initialized = False


class RingBufferHandler(logging.Handler):
    """In-memory ring buffer handler to surface recent runtime logs to the Admin WebUI."""

    def emit(self, record: logging.LogRecord) -> None:
        try:
            tb = None
            if record.exc_info:
                import traceback
                tb = "".join(traceback.format_exception(*record.exc_info))

            entry: Dict[str, Any] = {
                "id": uuid.uuid4().hex[:10],
                "timestamp": self.formatter.formatTime(record, "%Y-%m-%d %H:%M:%S")
                if self.formatter
                else time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(record.created)),
                "level": record.levelname,
                "logger": record.name,
                "message": record.getMessage(),
                "traceback": tb,
            }
            with _buffer_lock:
                _log_buffer.append(entry)
        except Exception:
            self.handleError(record)


def setup_logging() -> None:
    """Initialize persistent rotating file handlers and ring buffer for AniTrack."""
    global _initialized
    if _initialized:
        return

    # Ensure log directory exists
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    log_format = "%(asctime)s [%(levelname)s] [%(name)s] %(message)s"
    date_format = "%Y-%m-%d %H:%M:%S"
    formatter = logging.Formatter(fmt=log_format, datefmt=date_format)

    # 1. Main rotating app log (INFO and higher)
    app_handler = RotatingFileHandler(
        filename=str(APP_LOG_PATH),
        maxBytes=settings.LOG_MAX_BYTES,
        backupCount=settings.LOG_BACKUP_COUNT,
        encoding="utf-8",
    )
    app_handler.setLevel(getattr(logging, settings.LOG_LEVEL.upper(), logging.INFO))
    app_handler.setFormatter(formatter)

    # 2. Dedicated error & crash log (ERROR and CRITICAL only)
    error_handler = RotatingFileHandler(
        filename=str(ERROR_LOG_PATH),
        maxBytes=settings.LOG_MAX_BYTES,
        backupCount=settings.LOG_BACKUP_COUNT,
        encoding="utf-8",
    )
    error_handler.setLevel(logging.ERROR)
    error_handler.setFormatter(formatter)

    # 3. In-memory buffer handler for admin dashboard
    buffer_handler = RingBufferHandler()
    buffer_handler.setLevel(logging.INFO)
    buffer_handler.setFormatter(formatter)

    # Attach handlers to root logger
    root_logger = logging.getLogger()
    root_logger.setLevel(logging.INFO)

    # Prevent duplicate handlers on re-entry
    existing_handler_types = {type(h) for h in root_logger.handlers}
    if RotatingFileHandler not in existing_handler_types:
        root_logger.addHandler(app_handler)
        root_logger.addHandler(error_handler)
    if RingBufferHandler not in existing_handler_types:
        root_logger.addHandler(buffer_handler)

    # Ensure AniTrack child loggers inherit or log appropriately
    for name in ["anitrack.backend", "anitrack.http", "anitrack.worker", "uvicorn.error"]:
        lg = logging.getLogger(name)
        lg.setLevel(logging.INFO)

    _initialized = True
    logging.getLogger("anitrack.backend").info(
        f"Server logging initialized: app_log={APP_LOG_PATH.name}, error_log={ERROR_LOG_PATH.name}"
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

    # If error logs requested, we can read directly from error.log or filter memory buffer
    if log_type == "error" and ERROR_LOG_PATH.exists():
        return _read_logs_from_file(ERROR_LOG_PATH, target_level, search_term, limit)

    # Default: read from high-performance in-memory ring buffer
    with _buffer_lock:
        records = list(_log_buffer)

    # If buffer is empty or user requested more records than buffer holds, read from file
    if len(records) < 5 and APP_LOG_PATH.exists():
        return _read_logs_from_file(APP_LOG_PATH, target_level, search_term, limit)

    filtered = []
    # Reverse so newest logs appear first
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
    """Tail-read logs from disk file with multi-line traceback awareness."""
    if not file_path.exists():
        return []

    lines: List[str] = []
    try:
        with open(file_path, "r", encoding="utf-8", errors="replace") as f:
            # Read last ~2000 lines for efficiency
            f.seek(0, os.SEEK_END)
            size = f.tell()
            read_size = min(size, 250_000)  # max ~250KB tail
            f.seek(size - read_size, os.SEEK_SET)
            content = f.read()
            lines = content.splitlines()
    except Exception as exc:
        return [{
            "id": "err",
            "timestamp": time.strftime("%Y-%m-%d %H:%M:%S"),
            "level": "ERROR",
            "logger": "anitrack.logging",
            "message": f"Failed to read log file {file_path.name}: {exc}",
            "traceback": None,
        }]

    # Regex for standard log header: 2026-11-14 21:40:00 [LEVEL] [logger] Message
    log_line_regex = re.compile(
        r"^(\d{4}-\d{2}-\d{2}\s\d{2}:\d{2}:\d{2})\s+\[([A-Z]+)\]\s+\[(.*?)\]\s+(.*)$"
    )

    entries: List[Dict[str, Any]] = []
    current_entry: Optional[Dict[str, Any]] = None
    tb_buffer: List[str] = []

    for line in lines:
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

    # Filter and reverse (newest first)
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
    """Return disk sizes, line counts, and metadata for server log files."""
    def _file_info(p: Path) -> Dict[str, Any]:
        if not p.exists():
            return {"exists": False, "size_bytes": 0, "size_human": "0 KB", "last_modified": None}
        st = p.stat()
        size_kb = st.st_size / 1024
        size_str = f"{size_kb:.1f} KB" if size_kb < 1024 else f"{(size_kb / 1024):.2f} MB"
        return {
            "exists": True,
            "size_bytes": st.st_size,
            "size_human": size_str,
            "last_modified": time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(st.st_mtime)),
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
