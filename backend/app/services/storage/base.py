from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Dict, Optional


@dataclass
class StorageTestResult:
    success: bool
    latency_ms: Optional[int] = None
    checks: Dict[str, bool] = field(default_factory=dict)
    message: str = ""
    error_detail: Optional[str] = None


class BaseStorageProvider(ABC):
    @abstractmethod
    def upload_bytes(
        self,
        key: str,
        data: bytes,
        content_type: str = "image/jpeg",
        cache_control: str = "public, max-age=31536000, immutable",
    ) -> str:
        """Upload raw bytes to storage and return public or local URL."""
        pass

    @abstractmethod
    def download_bytes(self, key: str) -> Optional[bytes]:
        """Download raw bytes for a given object key."""
        pass

    @abstractmethod
    def head_object(self, key: str) -> Optional[dict]:
        """Check if object exists and return basic metadata, or None."""
        pass

    @abstractmethod
    def delete_object(self, key: str) -> bool:
        """Delete an object from storage."""
        pass

    @abstractmethod
    def get_public_url(self, key: str) -> str:
        """Compute the public CDN or proxy URL for an object key."""
        pass

    @abstractmethod
    def test_connection(self) -> StorageTestResult:
        """Run real-time diagnostics (handshake, write, read, delete probes)."""
        pass
