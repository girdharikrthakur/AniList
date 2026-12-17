"""Shared SRP helpers for community UTC timestamps, Pro edit windows,
@mentions, and #hashtags extraction & indexing.
"""

from __future__ import annotations

import re
from datetime import datetime, timedelta, timezone
from typing import Any, Iterable, Optional

from fastapi import HTTPException, status

from app.models.user import User

FREE_EDIT_WINDOW_SECONDS = 60

_MENTION_RE = re.compile(r"(?<![\w.@])@([A-Za-z0-9_]{3,50})\b")
_HASHTAG_RE = re.compile(r"(?<![\w#&])#([A-Za-z][A-Za-z0-9_]{1,48})\b")
_MODERATOR_ROLES = frozenset({"moderator", "admin", "super_admin"})


def as_aware_utc(dt: Optional[datetime]) -> Optional[datetime]:
    """Ensure SQLite naive datetimes are explicitly marked UTC for ISO 'Z' serialization."""
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def is_user_pro(user: Optional[User]) -> bool:
    if user is None:
        return False
    return bool(getattr(user, "is_pro", False))


def is_pro_or_moderator(user: Optional[User]) -> bool:
    if user is None:
        return False
    if is_user_pro(user):
        return True
    if getattr(user, "role", "user") in _MODERATOR_ROLES:
        return True
    perms = getattr(user, "permissions", ()) or ()
    return "posts:moderate" in perms


def assert_edit_window(
    actor: User,
    created_at: Optional[datetime],
    *,
    entity_label: str = "content",
    allow_unlimited: bool = False,
) -> None:
    """Enforce 60-second edit window for Free accounts; unlimited for Pro and moderators."""
    if allow_unlimited or is_pro_or_moderator(actor):
        return
    created = as_aware_utc(created_at)
    if created is None:
        return
    elapsed = (datetime.now(timezone.utc) - created).total_seconds()
    if elapsed > FREE_EDIT_WINDOW_SECONDS:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=(
                f"Free accounts can edit {entity_label} within {FREE_EDIT_WINDOW_SECONDS} seconds "
                "of posting. Upgrade to Pro for unlimited editing."
            ),
        )


def collect_plain_text(
    title: Optional[str] = None,
    body: Optional[str] = None,
    blocks: Optional[Iterable[dict[str, Any]]] = None,
) -> str:
    parts: list[str] = []
    if title:
        parts.append(str(title))
    if body:
        parts.append(str(body))
    if blocks:
        for b in blocks:
            if not isinstance(b, dict):
                continue
            for key in ("text", "title", "content"):
                val = b.get(key)
                if isinstance(val, str) and val.strip():
                    parts.append(val)
    return "\n".join(parts)


def extract_mentions(text: str, *, max_count: int = 10) -> list[str]:
    if not text:
        return []
    out: list[str] = []
    seen: set[str] = set()
    for match in _MENTION_RE.finditer(text):
        handle = match.group(1).lower()
        if handle not in seen:
            seen.add(handle)
            out.append(handle)
            if len(out) >= max_count:
                break
    return out


def extract_hashtags(text: str, *, max_count: int = 15) -> list[str]:
    if not text:
        return []
    out: list[str] = []
    seen: set[str] = set()
    for match in _HASHTAG_RE.finditer(text):
        tag = match.group(1).lower()
        if tag not in seen:
            seen.add(tag)
            out.append(tag)
            if len(out) >= max_count:
                break
    return out


def remaining_free_edit_seconds(created_at: Optional[datetime]) -> int:
    created = as_aware_utc(created_at)
    if created is None:
        return 0
    left = FREE_EDIT_WINDOW_SECONDS - (datetime.now(timezone.utc) - created).total_seconds()
    return max(0, int(left))
