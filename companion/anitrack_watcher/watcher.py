import hashlib
import json
import os
from pathlib import Path
import time
from typing import Callable, Dict, List, Optional
from urllib.parse import urlparse
import urllib.error
import urllib.request

from companion.anitrack_watcher.filename_parser import parse_anime_filename
from companion.anitrack_watcher.players import PlayerSnapshot, PlayerSource


def is_allowed_api_url(raw_url: str) -> bool:
    parsed = urlparse(raw_url.strip())
    if parsed.scheme == "https" and parsed.netloc:
        return True
    if parsed.scheme == "http" and parsed.hostname in {"127.0.0.1", "localhost"}:
        return True
    return False


class DesktopScrobbleClient:
    """Anti-seek accumulator and resilient scrobble sender for local media players."""

    def __init__(
        self,
        api_base_url: str,
        scrobble_token: str,
        threshold_percent: float = 80.0,
        queue_path: Optional[Path] = None,
        http_post: Optional[Callable[[str, Dict[str, object], Dict[str, str]], int]] = None,
    ) -> None:
        if not is_allowed_api_url(api_base_url):
            raise ValueError("api_base_url must use HTTPS (or http://127.0.0.1 / localhost)")
        self.api_base_url = api_base_url.rstrip("/")
        self.scrobble_token = scrobble_token.strip()
        self.threshold_percent = max(50.0, min(99.0, threshold_percent))
        self.queue_path = queue_path or (Path.home() / ".anitrack_watcher" / "queue.json")
        self._http_post = http_post or self._default_http_post
        self._watched_seconds: Dict[str, float] = {}
        self._last_tick: Dict[str, float] = {}
        self._fired_keys: set[str] = set()

    @staticmethod
    def _default_http_post(url: str, body: Dict[str, object], headers: Dict[str, str]) -> int:
        req = urllib.request.Request(
            url,
            data=json.dumps(body).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=8.0) as resp:
                return resp.status
        except urllib.error.HTTPError as err:
            return err.code

    def process_snapshot(self, snap: PlayerSnapshot, now_sec: Optional[float] = None) -> Optional[str]:
        now = time.time() if now_sec is None else now_sec
        parsed = parse_anime_filename(snap.media_name)
        if parsed is None or snap.duration_seconds <= 0:
            return None

        raw_title = " ".join((parsed.raw_title or "").strip().split())[:300]
        if not raw_title:
            return None

        ep_num = max(1, min(5000, int(parsed.episode_number)))
        valid_season = (
            int(parsed.season_number)
            if isinstance(parsed.season_number, int) and 1 <= parsed.season_number <= 100
            else None
        )
        duration_sec = min(86400, max(1, int(snap.duration_seconds)))
        session_key = f"{snap.provider}:{raw_title.lower()}:{valid_season or 1}:{ep_num}"
        last_t = self._last_tick.get(session_key)
        if last_t is not None and not snap.paused:
            dt = now - last_t
            if 0 < dt <= 5.0:
                self._watched_seconds[session_key] = self._watched_seconds.get(session_key, 0.0) + dt
        self._last_tick[session_key] = now

        if session_key in self._fired_keys:
            return "ALREADY_FIRED"

        pct = min(100.0, max(0.0, (snap.position_seconds / snap.duration_seconds) * 100.0))
        watched = min(86400, max(0, int(self._watched_seconds.get(session_key, 0.0))))
        min_required = min(600, int(duration_sec * 0.45)) if duration_sec >= 120 else 0

        if pct < self.threshold_percent or watched < min_required:
            return None

        self._fired_keys.add(session_key)
        idem = hashlib.sha256(f"{session_key}:{int(now // 60)}".encode("utf-8")).hexdigest()[:32]
        series_slug = raw_title.lower().replace(" ", "-")[:200]

        payload: Dict[str, object] = {
            "provider": snap.provider,
            "provider_series_id": f"{snap.provider}-{series_slug}",
            "raw_title": raw_title,
            "season_number": valid_season,
            "episode_number": ep_num,
            "progress_percent": round(pct, 2),
            "watched_seconds": watched,
            "duration_seconds": duration_sec,
            "idempotency_key": idem,
            "event_type": "ended" if pct >= 98.0 else "progress",
        }
        return self._send_or_queue(payload)

    def _send_or_queue(self, payload: Dict[str, object]) -> str:
        headers = {
            "Content-Type": "application/json",
            "X-Scrobble-Token": self.scrobble_token,
        }
        try:
            code = self._http_post(f"{self.api_base_url}/scrobble/events", payload, headers)
            if 200 <= code < 300:
                return "DELIVERED"
            if 400 <= code < 500 and code != 429:
                return f"REJECTED_{code}"
        except Exception:
            pass

        queue = self._load_queue()
        if not any(q.get("idempotency_key") == payload["idempotency_key"] for q in queue):
            queue.append(payload)
            self._save_queue(queue[-100:])
        return "QUEUED"

    def flush_queue(self) -> int:
        queue = self._load_queue()
        if not queue:
            return 0
        headers = {
            "Content-Type": "application/json",
            "X-Scrobble-Token": self.scrobble_token,
        }
        remaining: List[Dict[str, object]] = []
        sent = 0
        for item in queue:
            try:
                code = self._http_post(f"{self.api_base_url}/scrobble/events", item, headers)
                if 200 <= code < 300:
                    sent += 1
                    continue
                if 400 <= code < 500 and code != 429:
                    continue
            except Exception:
                pass
            remaining.append(item)
        self._save_queue(remaining)
        return sent

    def _load_queue(self) -> List[Dict[str, object]]:
        if not self.queue_path.exists():
            return []
        try:
            data = json.loads(self.queue_path.read_text(encoding="utf-8"))
            return data if isinstance(data, list) else []
        except Exception:
            return []

    def _save_queue(self, queue: List[Dict[str, object]]) -> None:
        self.queue_path.parent.mkdir(parents=True, exist_ok=True)
        self.queue_path.write_text(json.dumps(queue), encoding="utf-8")
        if os.name != "nt":
            os.chmod(self.queue_path, 0o600)


def run_once(sources: List[PlayerSource], client: DesktopScrobbleClient) -> None:
    client.flush_queue()
    for src in sources:
        snap = src.poll()
        if snap is not None:
            client.process_snapshot(snap)
