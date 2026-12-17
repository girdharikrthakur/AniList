import json
import logging
import threading
from datetime import datetime, timedelta, timezone
from typing import Any, Iterable, Optional

from sqlalchemy import event, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import Session

from app.core.cache import cache_service
from app.models.admin import SystemSetting

logger = logging.getLogger("anitrack.sync_version")

SYNC_KEY_PREFIX = "sync_meta:"
GLOBAL_KEY = f"{SYNC_KEY_PREFIX}global"
CATALOG_KEY = f"{SYNC_KEY_PREFIX}catalog"
COMMUNITY_KEY = f"{SYNC_KEY_PREFIX}community"

_MODEL_DOMAINS: dict[str, set[str]] = {
    # Catalog & curation
    "Anime": {"catalog"},
    "AnimeGenre": {"catalog"},
    "AnimeTag": {"catalog"},
    "TagDefinition": {"catalog"},
    "GenreDefinition": {"catalog"},
    "Studio": {"catalog"},
    "AnimeStudio": {"catalog"},
    "AnimeRelation": {"catalog"},
    "AiringScheduleEntry": {"catalog"},
    "Character": {"catalog"},
    "VoiceActor": {"catalog"},
    "Episode": {"catalog"},
    "StreamingLink": {"catalog"},
    "AnimeImage": {"catalog"},
    "AnimeAudioTrack": {"catalog"},
    "EditorialCuration": {"catalog"},
    "GoblinListTab": {"catalog"},
    "GoblinListSection": {"catalog"},
    "GoblinListEntry": {"catalog"},
    "GoblinConspiracyCase": {"catalog"},
    "GoblinConspiracyStory": {"catalog"},
    "GoblinConspiracyScore": {"catalog"},
    "GoblinStoryVote": {"catalog"},
    # Community & social
    "FeedPost": {"community"},
    "PostInteraction": {"community"},
    "PostComment": {"community"},
    "PostCommentLike": {"community"},
    "PostHashtag": {"community"},
    "CommunityTierList": {"community"},
    "CommunityTierListInteraction": {"community"},
    "CommunityTierListComment": {"community"},
    "CommunityPoll": {"community"},
    "CommunityPollOption": {"community"},
    "CommunityPollVote": {"community"},
    "CommunityTournament": {"community"},
    "CommunityTournamentVote": {"community"},
    "WatchPartyRoom": {"community"},
    "WatchPartyMessage": {"community"},
    "UserBlock": {"community"},
    "UserFollow": {"community"},
    # User-owned state (AnimeRating also refreshes catalog score aggregates)
    "Watchlist": {"user"},
    "WatchlistHistory": {"user"},
    "AnimeRating": {"catalog", "user"},
    "User": {"user"},
    "UserNotification": {"user"},
    "AnimeNotificationSubscription": {"user"},
}

_ts_lock = threading.Lock()
_last_dt: Optional[datetime] = None
_memory_cache: dict[str, str] = {}
_listeners_registered = False


def _next_utc_iso() -> str:
    """Return a strictly monotonic UTC ISO-8601 timestamp string."""
    global _last_dt
    with _ts_lock:
        now = datetime.now(timezone.utc)
        if _last_dt is not None and now <= _last_dt:
            now = _last_dt + timedelta(microseconds=1)
        _last_dt = now
        return now.strftime("%Y-%m-%dT%H:%M:%S.%fZ")


def user_sync_key(user_id: int) -> str:
    return f"{SYNC_KEY_PREFIX}user:{user_id}"


def _extract_ts(raw_json: Optional[str]) -> Optional[str]:
    if not raw_json:
        return None
    try:
        parsed = json.loads(raw_json)
        if isinstance(parsed, dict) and isinstance(parsed.get("timestamp"), str):
            return parsed["timestamp"]
    except Exception:
        pass
    return None


def _collect_changed_domains(session: Session) -> tuple[set[str], set[int], set[int]]:
    domains: set[str] = set()
    user_ids: set[int] = set()
    mutated_auth_users: set[int] = set()

    candidates: list[Any] = list(session.new) + list(session.deleted)
    for obj in session.dirty:
        if session.is_modified(obj, include_collections=False):
            candidates.append(obj)

    for obj in candidates:
        cls_name = obj.__class__.__name__
        if cls_name == "SystemSetting":
            key = getattr(obj, "key", "")
            if not str(key).startswith(SYNC_KEY_PREFIX):
                domains.add("catalog")
            continue

        mapped = _MODEL_DOMAINS.get(cls_name)
        if not mapped:
            continue

        domains.update(mapped)
        if "user" in mapped:
            uid = getattr(obj, "id", None) if cls_name == "User" else getattr(obj, "user_id", None)
            if isinstance(uid, int) and uid > 0:
                user_ids.add(uid)
            if cls_name == "User" and isinstance(getattr(obj, "id", None), int):
                mutated_auth_users.add(int(obj.id))

    skip_domains = set(session.info.get("_skip_sync_domains") or ())
    return (domains - skip_domains), user_ids, mutated_auth_users


def _on_after_flush(session: Session, flush_context: Any) -> None:
    """Record affected sync domains and user IDs in memory without issuing DB writes inside flush."""
    domains, user_ids, mutated_auth_users = _collect_changed_domains(session)
    if domains:
        pending_domains: set[str] = session.info.setdefault("_pending_sync_domains", set())
        pending_domains.update(domains)
    if user_ids:
        pending_users: set[int] = session.info.setdefault("_pending_sync_users", set())
        pending_users.update(user_ids)
    if mutated_auth_users:
        pending_auth: set[int] = session.info.setdefault("_pending_auth_evictions", set())
        pending_auth.update(mutated_auth_users)


def _on_after_commit(session: Session) -> None:
    session.info.pop("_skip_sync_domains", None)
    domains: Optional[set[str]] = session.info.pop("_pending_sync_domains", None)
    user_ids: Optional[set[int]] = session.info.pop("_pending_sync_users", None)
    auth_evictions: Optional[set[int]] = session.info.pop("_pending_auth_evictions", None)

    if auth_evictions:
        cache_service.delete_sync(*(f"user_auth:{uid}" for uid in auth_evictions))

    if not domains:
        return

    ts = _next_utc_iso()
    updates: dict[str, str] = {}
    if "catalog" in domains:
        updates[CATALOG_KEY] = ts
        updates[GLOBAL_KEY] = ts
    if "community" in domains:
        updates[COMMUNITY_KEY] = ts
        updates[GLOBAL_KEY] = ts
    if "user" in domains and user_ids:
        for uid in user_ids:
            updates[user_sync_key(uid)] = ts

    for key, value in updates.items():
        _memory_cache[key] = value
        cache_service.set_raw_sync(key, value, ttl_seconds=86400)
    if "catalog" in domains:
        cache_service.delete_prefix_sync("catalog:")
    if "community" in domains and cache_service.has_seen_prefix("community:"):
        cache_service.delete_prefix_sync("community:")


def _on_after_rollback(session: Session) -> None:
    session.info.pop("_skip_sync_domains", None)
    session.info.pop("_pending_sync_domains", None)
    session.info.pop("_pending_sync_users", None)
    session.info.pop("_pending_auth_evictions", None)


def register_sqlalchemy_listeners() -> None:
    """Attach idempotent SQLAlchemy session hooks to track DB write timestamps."""
    global _listeners_registered
    if _listeners_registered:
        return
    event.listen(Session, "after_flush", _on_after_flush)
    event.listen(Session, "after_commit", _on_after_commit)
    event.listen(Session, "after_rollback", _on_after_rollback)
    _listeners_registered = True


class SyncVersionService:
    """Manages distributed Redis/cache + DB fallback update timestamps without write-row locks."""

    @staticmethod
    def get_cached_global_timestamp() -> Optional[str]:
        return _memory_cache.get(GLOBAL_KEY)

    @staticmethod
    def get_cached_catalog_timestamp() -> Optional[str]:
        return _memory_cache.get(CATALOG_KEY) or _memory_cache.get(GLOBAL_KEY)

    @staticmethod
    async def bump_domains(
        db: AsyncSession,
        domains: Iterable[str],
        user_id: Optional[int] = None,
        commit: bool = False,
    ) -> str:
        """Explicitly bump domain timestamps in Redis & process cache, and persist to DB."""
        domain_set = set(domains)
        ts = _next_utc_iso()
        keys: list[str] = []
        if "catalog" in domain_set:
            keys.extend([CATALOG_KEY, GLOBAL_KEY])
        if "community" in domain_set:
            keys.extend([COMMUNITY_KEY, GLOBAL_KEY])
        if "user" in domain_set and user_id is not None:
            keys.append(user_sync_key(user_id))

        unique_keys = list(dict.fromkeys(keys))
        for key in unique_keys:
            _memory_cache[key] = ts
            await cache_service.set_raw(key, ts, ttl_seconds=86400)

        if "catalog" in domain_set:
            await cache_service.delete_prefix("catalog:")
        if "community" in domain_set:
            await cache_service.delete_prefix("community:")

        if db is not None and unique_keys:
            try:
                stmt = select(SystemSetting).where(SystemSetting.key.in_(unique_keys))
                res = await db.execute(stmt)
                existing = {row.key: row for row in res.scalars().all()}
                for k in unique_keys:
                    payload = json.dumps({"timestamp": ts})
                    if k in existing:
                        existing[k].value_json = payload
                    else:
                        db.add(
                            SystemSetting(
                                key=k,
                                value_json=payload,
                                description=f"Sync timestamp for {k}",
                            )
                        )
                if commit:
                    await db.commit()
                else:
                    await db.flush()
            except Exception as e:
                logger.warning("Failed to persist sync timestamps to DB: %s", e)

        return ts

    @staticmethod
    async def get_timestamps(
        db: AsyncSession,
        user_id: Optional[int] = None,
    ) -> dict[str, Any]:
        """Fetch current domain timestamps from distributed cache, falling back to DB once on cold boot."""
        u_key = user_sync_key(user_id) if user_id is not None else None

        global_ts = await cache_service.get_raw(GLOBAL_KEY) or _memory_cache.get(GLOBAL_KEY)
        catalog_ts = await cache_service.get_raw(CATALOG_KEY) or _memory_cache.get(CATALOG_KEY)
        community_ts = await cache_service.get_raw(COMMUNITY_KEY) or _memory_cache.get(COMMUNITY_KEY)
        user_ts = (
            (await cache_service.get_raw(u_key) or _memory_cache.get(u_key))
            if u_key
            else None
        )

        # Cold cache bootstrap from DB SystemSetting if any core key is missing
        if not (global_ts and catalog_ts and community_ts):
            keys = [GLOBAL_KEY, CATALOG_KEY, COMMUNITY_KEY]
            if u_key:
                keys.append(u_key)
            stmt = select(SystemSetting).where(SystemSetting.key.in_(keys))
            res = await db.execute(stmt)
            rows = {row.key: row for row in res.scalars().all()}

            boot_ts = _next_utc_iso()
            global_ts = global_ts or (_extract_ts(rows[GLOBAL_KEY].value_json) if GLOBAL_KEY in rows else None) or boot_ts
            catalog_ts = catalog_ts or (_extract_ts(rows[CATALOG_KEY].value_json) if CATALOG_KEY in rows else None) or global_ts
            community_ts = community_ts or (_extract_ts(rows[COMMUNITY_KEY].value_json) if COMMUNITY_KEY in rows else None) or global_ts
            if u_key and not user_ts and u_key in rows:
                user_ts = _extract_ts(rows[u_key].value_json)

            _memory_cache[GLOBAL_KEY] = global_ts
            _memory_cache[CATALOG_KEY] = catalog_ts
            _memory_cache[COMMUNITY_KEY] = community_ts
            await cache_service.set_raw(GLOBAL_KEY, global_ts, ttl_seconds=86400)
            await cache_service.set_raw(CATALOG_KEY, catalog_ts, ttl_seconds=86400)
            await cache_service.set_raw(COMMUNITY_KEY, community_ts, ttl_seconds=86400)
            if u_key and user_ts:
                _memory_cache[u_key] = user_ts
                await cache_service.set_raw(u_key, user_ts, ttl_seconds=86400)

        candidates = [t for t in (global_ts, catalog_ts, community_ts, user_ts) if t]
        effective_db_ts = max(candidates) if candidates else _next_utc_iso()

        return {
            "db_timestamp": effective_db_ts,
            "domains": {
                "catalog": catalog_ts,
                "community": community_ts,
                "user": user_ts,
            },
        }
