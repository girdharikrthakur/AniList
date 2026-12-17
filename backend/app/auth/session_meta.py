"""Helpers for extracting, sanitizing, and scrubbing per-device session metadata."""

from __future__ import annotations

import ipaddress
import re
from dataclasses import dataclass
from typing import Any, Dict, Optional

from fastapi import Request

from app.core.network import extract_client_ip

_CTRL_RE = re.compile(r"[\x00-\x1f\x7f]+")
_HTML_CHARS_RE = re.compile(r"[<>\"']+")
_SENSITIVE_META_KEYS = (
    "token",
    "secret",
    "password",
    "hash",
    "authorization",
    "cookie",
    "api_key",
    "otp",
    "recovery_code",
)


@dataclass(frozen=True)
class SessionClientInfo:
    """Normalized, sanitized client context captured on authentication and refresh."""

    device_name: str = "Unknown Device"
    device_type: str = "unknown"
    user_agent: str = ""
    ip_address: Optional[str] = None


def sanitize_text(value: Optional[str], max_len: int) -> str:
    """Strip control characters and angle/quote characters and clamp length."""
    if not value:
        return ""
    cleaned = _CTRL_RE.sub(" ", str(value))
    cleaned = _HTML_CHARS_RE.sub("", cleaned)
    cleaned = " ".join(cleaned.split())
    return cleaned[:max_len]


def _classify_device_from_ua(ua: str) -> tuple[str, str]:
    """Return (device_type, human_device_name) from a sanitized User-Agent string."""
    if not ua:
        return "unknown", "Unknown Device"
    low = ua.lower()

    # Check platform/device class
    if "android" in low:
        device_type = "android"
        platform_label = "Android"
    elif "iphone" in low or "ipad" in low or "ipod" in low:
        device_type = "ios"
        platform_label = "iPad" if "ipad" in low else "iPhone"
    elif "windows" in low:
        device_type = "windows"
        platform_label = "Windows"
    elif "macintosh" in low or "mac os x" in low:
        device_type = "macos"
        platform_label = "macOS"
    elif "linux" in low:
        device_type = "linux"
        platform_label = "Linux"
    elif "dart/" in low or "flutter" in low:
        device_type = "unknown"
        platform_label = "AniTrack App"
    else:
        device_type = "web" if "mozilla/" in low else "unknown"
        platform_label = "Web Client" if device_type == "web" else "Client"

    # Identify browser / native client label
    if "edg/" in low:
        client = "Edge"
    elif "opr/" in low or "opera" in low:
        client = "Opera"
    elif "chrome/" in low and "chromium" not in low:
        client = "Chrome"
    elif "firefox/" in low:
        client = "Firefox"
    elif "safari/" in low and "chrome/" not in low:
        client = "Safari"
    elif "dart/" in low or "flutter" in low:
        client = "AniTrack App"
    elif "httpx" in low or "python" in low or "curl/" in low:
        client = "API Client"
    else:
        client = "Browser" if device_type in {"web", "windows", "macos", "linux"} else "App"

    if client == platform_label:
        return device_type, client
    return device_type, sanitize_text(f"{client} on {platform_label}", 120)


def extract_session_metadata(request: Optional[Request]) -> SessionClientInfo:
    """Safely extract device name, platform type, user-agent, and IP from a FastAPI Request."""
    if request is None:
        return SessionClientInfo()

    raw_ua = request.headers.get("user-agent", "")
    ua = sanitize_text(raw_ua, 300)
    device_type, inferred_name = _classify_device_from_ua(ua)

    explicit_platform = sanitize_text(request.headers.get("x-device-platform", ""), 24).lower()
    if explicit_platform in {"web", "android", "ios", "windows", "macos", "linux"}:
        device_type = explicit_platform

    explicit_name = sanitize_text(request.headers.get("x-device-name", ""), 120)
    device_name = explicit_name or inferred_name or "Unknown Device"

    ip_raw = extract_client_ip(request)
    ip_addr = sanitize_text(ip_raw, 45) if ip_raw else None
    return SessionClientInfo(
        device_name=device_name,
        device_type=device_type,
        user_agent=ua,
        ip_address=ip_addr or None,
    )


def ip_subnet(ip: Optional[str]) -> Optional[str]:
    """Return coarse network prefix (/24 IPv4, /48 IPv6) to detect suspicious IP shifts."""
    if not ip:
        return None
    try:
        addr = ipaddress.ip_address(ip.strip())
    except ValueError:
        return None
    if isinstance(addr, ipaddress.IPv4Address):
        return str(ipaddress.ip_network(f"{addr}/24", strict=False))
    return str(ipaddress.ip_network(f"{addr}/48", strict=False))


def scrub_security_metadata(meta: Optional[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
    """Strip sensitive keys and bound value sizes before persisting security event metadata."""
    if not meta:
        return None
    cleaned: Dict[str, Any] = {}
    for k, v in meta.items():
        key = sanitize_text(str(k), 64)
        low = key.lower()
        if not key or any(bad in low for bad in _SENSITIVE_META_KEYS):
            continue
        if isinstance(v, (bool, int, float)) or v is None:
            cleaned[key] = v
        elif isinstance(v, str):
            cleaned[key] = sanitize_text(v, 200)
        else:
            cleaned[key] = sanitize_text(str(v), 200)
    return cleaned or None
