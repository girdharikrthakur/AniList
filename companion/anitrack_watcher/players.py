from abc import ABC, abstractmethod
from dataclasses import dataclass
import base64
import json
import os
import socket
from typing import Optional
import urllib.request


@dataclass(frozen=True)
class PlayerSnapshot:
    provider: str
    media_name: str
    position_seconds: float
    duration_seconds: float
    paused: bool


class PlayerSource(ABC):
    """Abstract interface for local desktop media player state providers."""

    @abstractmethod
    def poll(self) -> Optional[PlayerSnapshot]:
        """Return current playback snapshot if player is active, else None."""


class MpvIpcPlayerSource(PlayerSource):
    """Reads playback state from local mpv JSON IPC socket or Windows named pipe."""

    def __init__(self, ipc_path: Optional[str] = None) -> None:
        self.ipc_path = ipc_path or (
            r"\\.\pipe\mpv-socket" if os.name == "nt" else "/tmp/mpv-socket"
        )

    def _query_property(self, prop: str) -> object:
        payload = (json.dumps({"command": ["get_property", prop]}) + "\n").encode("utf-8")
        if os.name == "nt":
            with open(self.ipc_path, "r+b", buffering=0) as pipe:
                pipe.write(payload)
                line = pipe.readline()
        else:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
                sock.settimeout(1.0)
                sock.connect(self.ipc_path)
                sock.sendall(payload)
                line = sock.recv(4096)
        data = json.loads(line.decode("utf-8"))
        if data.get("error") == "success":
            return data.get("data")
        return None

    def poll(self) -> Optional[PlayerSnapshot]:
        try:
            filename = self._query_property("media-title") or self._query_property("filename")
            pos = self._query_property("time-pos")
            dur = self._query_property("duration")
            paused = self._query_property("pause")
            if not filename or pos is None or dur is None or float(dur) <= 0:
                return None
            return PlayerSnapshot(
                provider="mpv",
                media_name=str(filename),
                position_seconds=float(pos),
                duration_seconds=float(dur),
                paused=bool(paused),
            )
        except Exception:
            return None


class VlcHttpPlayerSource(PlayerSource):
    """Reads playback state from VLC's localhost HTTP interface (127.0.0.1 only)."""

    def __init__(self, port: int = 8080, password: str = "") -> None:
        self.url = f"http://127.0.0.1:{int(port)}/requests/status.json"
        self.password = password

    def poll(self) -> Optional[PlayerSnapshot]:
        try:
            req = urllib.request.Request(self.url)
            token = base64.b64encode(f":{self.password}".encode("utf-8")).decode("ascii")
            req.add_header("Authorization", f"Basic {token}")
            with urllib.request.urlopen(req, timeout=1.5) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            state = str(data.get("state") or "").lower()
            if state not in {"playing", "paused"}:
                return None
            length = float(data.get("length") or 0)
            time_sec = float(data.get("time") or 0)
            if length <= 0:
                return None
            meta = (data.get("information") or {}).get("category", {}).get("meta", {})
            filename = meta.get("filename") or meta.get("title") or ""
            if not filename:
                return None
            return PlayerSnapshot(
                provider="vlc",
                media_name=str(filename),
                position_seconds=time_sec,
                duration_seconds=length,
                paused=(state == "paused"),
            )
        except Exception:
            return None
