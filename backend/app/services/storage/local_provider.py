import os
from pathlib import Path
import time
from typing import Optional

from app.config import BACKEND_DIR
from app.services.storage.base import BaseStorageProvider, StorageTestResult


class LocalStorageProvider(BaseStorageProvider):
    """Local filesystem storage provider storing assets under backend/media/cached/"""

    def __init__(self, base_dir: Optional[Path] = None, public_base_url: Optional[str] = None):
        self.base_dir = base_dir or (BACKEND_DIR / "media" / "cached")
        self.base_dir.mkdir(parents=True, exist_ok=True)
        self.public_base_url = (public_base_url or "/media/cached").rstrip("/")

    def _resolve_path(self, key: str) -> Path:
        clean_key = key.lstrip("/\\").replace("\\", "/")
        base_resolved = self.base_dir.resolve()
        candidate = (base_resolved / clean_key).resolve()
        if candidate != base_resolved and not candidate.is_relative_to(base_resolved):
            raise ValueError(f"Path traversal blocked for storage key: {key!r}")
        return candidate

    def upload_bytes(
        self,
        key: str,
        data: bytes,
        content_type: str = "image/jpeg",
        cache_control: str = "public, max-age=31536000, immutable",
    ) -> str:
        dest_path = self._resolve_path(key)
        dest_path.parent.mkdir(parents=True, exist_ok=True)
        dest_path.write_bytes(data)
        return self.get_public_url(key)

    def download_bytes(self, key: str) -> Optional[bytes]:
        path = self._resolve_path(key)
        if not path.is_file():
            return None
        return path.read_bytes()

    def head_object(self, key: str) -> Optional[dict]:
        path = self._resolve_path(key)
        if not path.is_file():
            return None
        stat = path.stat()
        return {
            "content_length": stat.st_size,
            "last_modified": stat.st_mtime,
        }

    def delete_object(self, key: str) -> bool:
        path = self._resolve_path(key)
        if path.is_file():
            try:
                path.unlink()
                return True
            except OSError:
                return False
        return False

    def get_public_url(self, key: str) -> str:
        clean_key = key.lstrip("/").replace("\\", "/")
        return f"{self.public_base_url}/{clean_key}"

    def test_connection(self) -> StorageTestResult:
        start_time = time.perf_counter()
        probe_key = f".anitrack_local_probe_{int(time.time())}.tmp"
        probe_path = self._resolve_path(probe_key)
        checks = {
            "endpoint_reachable": True,
            "bucket_accessible": True,
            "write_permission": False,
            "read_permission": False,
            "delete_permission": False,
        }
        try:
            probe_path.write_text("ok", encoding="utf-8")
            checks["write_permission"] = True
            content = probe_path.read_text(encoding="utf-8")
            if content == "ok":
                checks["read_permission"] = True
            probe_path.unlink()
            checks["delete_permission"] = True

            latency_ms = int((time.perf_counter() - start_time) * 1000)
            return StorageTestResult(
                success=True,
                latency_ms=latency_ms,
                checks=checks,
                message=f"Local storage directory is fully writable and operational ({latency_ms}ms).",
            )
        except Exception as e:
            logger.error(f"Local storage probe failed: {e}", exc_info=True)
            latency_ms = int((time.perf_counter() - start_time) * 1000)
            return StorageTestResult(
                success=False,
                latency_ms=latency_ms,
                checks=checks,
                message="Local storage filesystem test failed.",
                error_detail="Unable to verify write/read permissions on storage directory.",
            )
        finally:
            if probe_path.exists():
                try:
                    probe_path.unlink()
                except Exception:
                    pass
