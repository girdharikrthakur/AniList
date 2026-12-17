"""Canonical aware-UTC datetime utilities for AniTrack backend."""

from datetime import datetime, timezone
from typing import Optional


def utc_now() -> datetime:
    """Return the current timezone-aware UTC datetime."""
    return datetime.now(timezone.utc)


def ensure_utc(dt: Optional[datetime]) -> Optional[datetime]:
    """Coerce a naive datetime to UTC or convert an offset-aware datetime to UTC."""
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def format_utc_iso(dt: Optional[datetime]) -> Optional[str]:
    """Serialize a datetime as a canonical UTC ISO-8601 string with trailing 'Z'."""
    aware = ensure_utc(dt)
    if aware is None:
        return None
    return aware.isoformat().replace("+00:00", "Z")
