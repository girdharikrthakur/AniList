"""Granular RBAC permission catalog, defaults, and user permission resolution."""
import json
from typing import Dict, List, Optional, Tuple


PERMISSION_CATALOG: Tuple[Dict[str, str], ...] = (
    {
        "key": "catalog:write",
        "label": "Catalog Management",
        "description": "Create, edit, import, and delete anime, episodes, and streaming links.",
    },
    {
        "key": "curations:write",
        "label": "Editorial Curations",
        "description": "Pin, edit, and remove hero, podium, and collection curations.",
    },
    {
        "key": "posts:publish",
        "label": "Publish Posts",
        "description": "Create, edit, and publish editorial community posts and rich blocks.",
    },
    {
        "key": "posts:moderate",
        "label": "Content Moderation",
        "description": "Moderate and bulk-delete community posts and user ratings.",
    },
    {
        "key": "users:manage",
        "label": "User & Permission Admin",
        "description": "Create user accounts, change roles, suspend accounts, and customize permissions.",
    },
    {
        "key": "analytics:read",
        "label": "Analytics & Audit Logs",
        "description": "Inspect overview KPIs, platform growth charts, and admin audit logs.",
    },
    {
        "key": "sync:trigger",
        "label": "AniList Sync & Repair",
        "description": "Trigger manual catalog sync jobs and repair missing artwork assets.",
    },
    {
        "key": "settings:read",
        "label": "Inspect System Settings",
        "description": "View storage, Redis, SMTP, and OAuth configuration status (masked secrets).",
    },
    {
        "key": "settings:write",
        "label": "System Settings",
        "description": "Modify runtime feature flags and system configuration.",
    },
    {
        "key": "backups:create",
        "label": "Database Backups",
        "description": "Download SQLite database backup snapshots.",
    },
    {
        "key": "reports:manage",
        "label": "Issue & Report Management",
        "description": "Inspect user issue reports, change resolution status, and manage diagnostics.",
    },
)

ALL_PERMISSION_KEYS: Tuple[str, ...] = tuple(item["key"] for item in PERMISSION_CATALOG)
VALID_PERMISSION_SET = frozenset(ALL_PERMISSION_KEYS)

# Privileged staff roles governed by admin_max_concurrent_sessions.
ADMIN_STAFF_ROLES = frozenset({"super_admin", "admin", "moderator", "catalog_editor", "analyst"})

ROLE_DEFAULT_PERMISSIONS: Dict[str, Tuple[str, ...]] = {
    "user": (),
    "analyst": ("analytics:read",),
    "moderator": ("analytics:read", "posts:moderate", "reports:manage"),
    "catalog_editor": (
        "analytics:read",
        "catalog:write",
        "curations:write",
        "posts:publish",
        "sync:trigger",
    ),
    "admin": (
        "analytics:read",
        "catalog:write",
        "curations:write",
        "posts:publish",
        "posts:moderate",
        "reports:manage",
        "settings:read",
        "sync:trigger",
    ),
    "super_admin": ALL_PERMISSION_KEYS,
}


def normalize_permissions(perms: Optional[List[str]]) -> Optional[List[str]]:
    """Validate and sort permission keys while preserving canonical order."""
    if perms is None:
        return None
    cleaned = {p.strip() for p in perms if isinstance(p, str) and p.strip() in VALID_PERMISSION_SET}
    return [key for key in ALL_PERMISSION_KEYS if key in cleaned]


def resolve_user_permissions(role: str, custom_permissions_json: Optional[str]) -> List[str]:
    """Return effective permissions for a user, honoring custom overrides if set."""
    if role == "super_admin":
        return list(ALL_PERMISSION_KEYS)
    if custom_permissions_json is not None:
        try:
            parsed = json.loads(custom_permissions_json)
            if isinstance(parsed, list):
                normalized = normalize_permissions(parsed)
                if normalized is not None:
                    return normalized
        except (TypeError, ValueError):
            pass
    return list(ROLE_DEFAULT_PERMISSIONS.get(role, ()))
