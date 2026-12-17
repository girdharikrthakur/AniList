"""Distributed Watch Party WebSocket hub with Redis Pub/Sub cross-worker fanout."""
from __future__ import annotations

import asyncio
import json
import logging
from typing import Any, Optional
import uuid
from fastapi import WebSocket

logger = logging.getLogger(__name__)

_WP_EVENTS_CHANNEL = "anitrack:watch_party:events"
_WP_PRESENCE_PREFIX = "anitrack:wp:presence:"


class WatchPartyConnectionManager:
    """OWASP-hardened room WebSocket hub with multi-worker Redis Pub/Sub broadcast & eviction."""

    def __init__(self, redis_getter: Optional[Any] = None) -> None:
        # room_id -> {user_id: (username, WebSocket)}
        self._rooms: dict[str, dict[int, tuple[str, WebSocket]]] = {}
        self._lock = asyncio.Lock()
        self._instance_id: str = uuid.uuid4().hex[:12]
        self._listener_task: Optional[asyncio.Task[Any]] = None
        self._pubsub: Any = None
        self._stopping: bool = False
        self._redis_getter = redis_getter

    async def _get_redis(self) -> Any:
        if self._redis_getter is not None:
            res = self._redis_getter()
            return await res if asyncio.iscoroutine(res) else res
        from app.core.cache import cache_service

        return await cache_service._get_redis()

    async def start_pubsub(self) -> None:
        """Start background Redis Pub/Sub listener for cross-worker Watch Party fanout."""
        self._stopping = False
        if self._listener_task is not None and not self._listener_task.done():
            return
        client = await self._get_redis()
        if client is None:
            return
        self._listener_task = asyncio.create_task(self._pubsub_loop())

    async def stop_pubsub(self) -> None:
        """Cleanly cancel background Redis Pub/Sub subscription."""
        self._stopping = True
        if self._listener_task is not None:
            self._listener_task.cancel()
            try:
                await self._listener_task
            except asyncio.CancelledError:
                pass
            except Exception:
                pass
            self._listener_task = None
        if self._pubsub is not None:
            try:
                await self._pubsub.unsubscribe(_WP_EVENTS_CHANNEL)
                await self._pubsub.aclose()
            except Exception:
                pass
            self._pubsub = None

    async def _pubsub_loop(self) -> None:
        while not self._stopping:
            client = await self._get_redis()
            if client is None:
                await asyncio.sleep(2.0)
                continue
            try:
                pubsub = client.pubsub()
                self._pubsub = pubsub
                await pubsub.subscribe(_WP_EVENTS_CHANNEL)
                async for raw_msg in pubsub.listen():
                    if self._stopping:
                        break
                    if not isinstance(raw_msg, dict) or raw_msg.get("type") != "message":
                        continue
                    data = raw_msg.get("data")
                    if isinstance(data, bytes):
                        data = data.decode("utf-8", errors="ignore")
                    if not isinstance(data, str):
                        continue
                    try:
                        event = json.loads(data)
                    except Exception:
                        continue
                    await self.handle_pubsub_event(event)
            except asyncio.CancelledError:
                break
            except Exception as exc:
                logger.debug("WatchParty Redis Pub/Sub reconnect after error: %s", exc)
                await asyncio.sleep(1.5)
            finally:
                if self._pubsub is not None:
                    try:
                        await self._pubsub.aclose()
                    except Exception:
                        pass
                    self._pubsub = None

    async def handle_pubsub_event(self, event: dict[str, Any]) -> None:
        """Apply a cross-worker Pub/Sub event originated by another worker instance."""
        if not isinstance(event, dict) or event.get("origin") == self._instance_id:
            return
        op = event.get("op")
        room_id = str(event.get("room_id") or "")
        if not room_id:
            return
        if op == "broadcast":
            payload = event.get("payload")
            if isinstance(payload, dict):
                await self._send_local_broadcast(room_id, payload)
        elif op == "evict_user":
            await self._evict_local_user(
                room_id,
                str(event.get("username") or ""),
                str(event.get("reason") or "Removed from room"),
                broadcast_remote=False,
            )
        elif op == "close_room":
            await self._close_local_room(
                room_id,
                str(event.get("reason") or "Room closed"),
            )

    async def _publish_event(self, event: dict[str, Any]) -> None:
        client = await self._get_redis()
        if client is None:
            return
        try:
            event["origin"] = self._instance_id
            await client.publish(_WP_EVENTS_CHANNEL, json.dumps(event, default=str))
        except Exception as exc:
            logger.debug("WatchParty Pub/Sub publish failed: %s", exc)

    async def _set_presence_member(self, room_id: str, user_id: int, username: str) -> None:
        client = await self._get_redis()
        if client is None:
            return
        try:
            key = f"{_WP_PRESENCE_PREFIX}{room_id}"
            await client.hset(
                key,
                str(user_id),
                json.dumps({"username": username, "instance_id": self._instance_id}),
            )
            await client.expire(key, 3600)
        except Exception:
            pass

    async def _remove_presence_member(self, room_id: str, user_id: int) -> None:
        client = await self._get_redis()
        if client is None:
            return
        try:
            key = f"{_WP_PRESENCE_PREFIX}{room_id}"
            raw = await client.hget(key, str(user_id))
            if raw:
                if isinstance(raw, bytes):
                    raw = raw.decode("utf-8", errors="ignore")
                try:
                    meta = json.loads(raw)
                    if meta.get("instance_id") not in (None, self._instance_id):
                        return
                except Exception:
                    pass
            await client.hdel(key, str(user_id))
        except Exception:
            pass

    async def _force_remove_presence_username(self, room_id: str, username: str) -> None:
        client = await self._get_redis()
        if client is None:
            return
        try:
            key = f"{_WP_PRESENCE_PREFIX}{room_id}"
            entries = await client.hgetall(key) or {}
            low = username.strip().lower()
            to_del = []
            for uid_key, raw in entries.items():
                if isinstance(raw, bytes):
                    raw = raw.decode("utf-8", errors="ignore")
                try:
                    meta = json.loads(raw)
                    if str(meta.get("username", "")).strip().lower() == low:
                        to_del.append(uid_key)
                except Exception:
                    continue
            if to_del:
                await client.hdel(key, *to_del)
        except Exception:
            pass

    async def register(self, room_id: str, user_id: int, username: str, ws: WebSocket) -> None:
        old_ws: Optional[WebSocket] = None
        async with self._lock:
            room_map = self._rooms.setdefault(room_id, {})
            existing = room_map.get(user_id)
            if existing is not None and existing[1] is not ws:
                old_ws = existing[1]
            room_map[user_id] = (username, ws)
        if old_ws is not None:
            try:
                await old_ws.close(code=4001, reason="Replaced by newer session")
            except Exception:
                pass
        await self._set_presence_member(room_id, user_id, username)
        await self.broadcast_presence(room_id)

    async def unregister(self, room_id: str, user_id: int, ws: WebSocket) -> None:
        removed = False
        async with self._lock:
            room_map = self._rooms.get(room_id)
            if room_map and user_id in room_map and room_map[user_id][1] is ws:
                del room_map[user_id]
                removed = True
                if not room_map:
                    self._rooms.pop(room_id, None)
        if removed:
            await self._remove_presence_member(room_id, user_id)
            await self.broadcast_presence(room_id)

    async def _evict_local_user(
        self,
        room_id: str,
        username: str,
        reason: str,
        broadcast_remote: bool = True,
    ) -> list[int]:
        targets: list[tuple[int, WebSocket]] = []
        low = username.strip().lower()
        async with self._lock:
            room_map = self._rooms.get(room_id) or {}
            for uid, (uname, ws) in list(room_map.items()):
                if uname.strip().lower() == low:
                    targets.append((uid, ws))
                    del room_map[uid]
            if not room_map:
                self._rooms.pop(room_id, None)
        for _, ws in targets:
            try:
                await ws.send_text(json.dumps({"type": "evicted", "reason": reason}))
                await ws.close(code=1008, reason=reason)
            except Exception:
                pass
        if targets and broadcast_remote:
            await self.broadcast_presence(room_id)
        return [uid for uid, _ in targets]

    async def evict_user(self, room_id: str, username: str, reason: str = "Removed from room") -> None:
        evicted_ids = await self._evict_local_user(room_id, username, reason, broadcast_remote=False)
        await self._force_remove_presence_username(room_id, username)
        await self._publish_event(
            {"op": "evict_user", "room_id": room_id, "username": username, "reason": reason}
        )
        if evicted_ids:
            await self.broadcast_presence(room_id)

    async def _close_local_room(self, room_id: str, reason: str) -> None:
        async with self._lock:
            room_map = self._rooms.pop(room_id, {})
            targets = [ws for _, (_, ws) in room_map.items()]
        for ws in targets:
            try:
                await ws.send_text(json.dumps({"type": "room_closed", "reason": reason}))
                await ws.close(code=1000, reason=reason)
            except Exception:
                pass

    async def close_room(self, room_id: str, reason: str = "Room closed") -> None:
        await self._close_local_room(room_id, reason)
        client = await self._get_redis()
        if client is not None:
            try:
                await client.delete(f"{_WP_PRESENCE_PREFIX}{room_id}")
            except Exception:
                pass
        await self._publish_event({"op": "close_room", "room_id": room_id, "reason": reason})

    async def _collect_members(self, room_id: str) -> list[str]:
        client = await self._get_redis()
        if client is not None:
            try:
                entries = await client.hgetall(f"{_WP_PRESENCE_PREFIX}{room_id}") or {}
                if entries:
                    handles: list[str] = []
                    for raw in entries.values():
                        if isinstance(raw, bytes):
                            raw = raw.decode("utf-8", errors="ignore")
                        try:
                            meta = json.loads(raw)
                            uname = str(meta.get("username") or "").strip()
                            if uname:
                                handles.append(uname)
                        except Exception:
                            continue
                    if handles:
                        return handles
            except Exception:
                pass
        async with self._lock:
            room_map = self._rooms.get(room_id, {})
            return [uname for _, (uname, _) in room_map.items()]

    async def active_count(self, room_id: str) -> int:
        members = await self._collect_members(room_id)
        return len(members)

    async def broadcast_presence(self, room_id: str) -> None:
        handles = await self._collect_members(room_id)
        await self.broadcast(
            room_id,
            {"type": "presence", "member_count": len(handles), "members": handles},
        )

    async def _send_local_broadcast(self, room_id: str, payload: dict[str, Any]) -> None:
        async with self._lock:
            conns = list((self._rooms.get(room_id) or {}).items())
        if not conns:
            return
        encoded = json.dumps(payload, default=str)
        dead: list[tuple[int, WebSocket]] = []
        for uid, (_, ws) in conns:
            try:
                await ws.send_text(encoded)
            except Exception:
                dead.append((uid, ws))
        for uid, ws in dead:
            await self.unregister(room_id, uid, ws)

    async def broadcast(self, room_id: str, payload: dict[str, Any]) -> None:
        await self._send_local_broadcast(room_id, payload)
        await self._publish_event(
            {"op": "broadcast", "room_id": room_id, "payload": payload}
        )


watch_party_ws_manager = WatchPartyConnectionManager()
