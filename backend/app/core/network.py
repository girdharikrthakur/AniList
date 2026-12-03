import ipaddress
import logging
import os
import socket
from typing import Any, Dict, List, Optional, Union
from urllib.parse import urlparse

from fastapi import Request
from starlette.types import Scope

from app.config import settings

logger = logging.getLogger("anitrack.network")

# Default trusted reverse proxy subnets / addresses
DEFAULT_TRUSTED_PROXIES = {
    "127.0.0.1",
    "::1",
    "localhost",
}


def _is_valid_ip(candidate: str) -> bool:
    try:
        ipaddress.ip_address(candidate.strip())
        return True
    except ValueError:
        return False


def normalize_ip(candidate: str) -> str:
    """Normalize loopback and IPv4-mapped IPv6 addresses to standard clean format."""
    clean = (candidate or "").strip()
    if clean in ("::1", "localhost", "127.0.0.1", "::ffff:127.0.0.1") or clean.startswith("127."):
        return "127.0.0.1"
    if clean.startswith("::ffff:"):
        ipv4_candidate = clean[7:]
        if _is_valid_ip(ipv4_candidate):
            return ipv4_candidate
    return clean


def is_loopback_or_private_ip(ip: str) -> bool:
    """Check if an IP address belongs to loopback, link-local, or private RFC1918 subnets."""
    try:
        clean = normalize_ip(ip)
        obj = ipaddress.ip_address(clean)
        return obj.is_loopback or obj.is_private or obj.is_link_local
    except ValueError:
        return False


_PRIVATE_PROXY_NETWORKS = (
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
    ipaddress.ip_network("100.64.0.0/10"),
    ipaddress.ip_network("127.0.0.0/8"),
    ipaddress.ip_network("::1/128"),
    ipaddress.ip_network("fc00::/7"),
    ipaddress.ip_network("fe80::/10"),
)


def _is_trusted_proxy_ip(direct_ip: str, clean_direct_ip: str) -> bool:
    trusted_proxies = set(getattr(settings, "TRUSTED_PROXIES", [])) | DEFAULT_TRUSTED_PROXIES
    if clean_direct_ip in trusted_proxies or direct_ip in trusted_proxies:
        return True

    try:
        ip_obj = ipaddress.ip_address(clean_direct_ip)
    except ValueError:
        return False

    for entry in trusted_proxies:
        if "/" in entry:
            try:
                if ip_obj in ipaddress.ip_network(entry, strict=False):
                    return True
            except ValueError:
                continue

    trust_private = bool(getattr(settings, "TRUST_PRIVATE_PROXIES", False)) or bool(
        os.getenv("RAILWAY_ENVIRONMENT") or getattr(settings, "RAILWAY_PUBLIC_DOMAIN", None)
    )
    if trust_private and any(ip_obj in net for net in _PRIVATE_PROXY_NETWORKS):
        return True

    return False


def extract_client_ip(source: Union[Request, Scope, Dict[str, Any]]) -> str:
    """Extract authenticated and proxy-resilient client IP address.

    Supports:
    1. Cloudflare Edge: CF-Connecting-IP
    2. Enterprise Reverse Proxies: True-Client-IP, X-Real-IP
    3. Multi-Tier Proxies: X-Forwarded-For (with trusted-proxy verification)
    4. ASGI Direct Socket: request.client.host / scope['client'][0]
    """
    direct_ip = "127.0.0.1"
    headers: Dict[str, str] = {}

    if isinstance(source, dict):
        # ASGI Scope
        client = source.get("client")
        if client and len(client) > 0 and client[0]:
            direct_ip = client[0]
        raw_headers = source.get("headers", [])
        for item in raw_headers:
            if isinstance(item, (tuple, list)) and len(item) == 2:
                name, val = item
                h_name = name.decode("latin1").lower() if isinstance(name, bytes) else str(name).lower()
                h_val = val.decode("latin1") if isinstance(val, bytes) else str(val)
                headers[h_name] = h_val
    elif hasattr(source, "headers") or hasattr(source, "client"):
        client = getattr(source, "client", None)
        if client and getattr(client, "host", None):
            direct_ip = client.host
        src_headers = getattr(source, "headers", None)
        if src_headers:
            for k, v in src_headers.items():
                headers[str(k).lower()] = str(v)

    clean_direct_ip = normalize_ip(direct_ip)
    is_direct_trusted = _is_trusted_proxy_ip(direct_ip, clean_direct_ip)
    enforce_trusted = getattr(settings, "ENFORCE_TRUSTED_PROXIES", True)

    can_trust_headers = is_direct_trusted or not enforce_trusted

    if can_trust_headers:
        trust_cdn = bool(getattr(settings, "TRUST_CDN_HEADERS", True))
        if trust_cdn:
            # 1. Cloudflare Edge connecting IP
            cf_connecting_ip = headers.get("cf-connecting-ip")
            if cf_connecting_ip and _is_valid_ip(cf_connecting_ip):
                return normalize_ip(cf_connecting_ip)

            # 2. Akamai / Enterprise True-Client-IP
            true_client_ip = headers.get("true-client-ip")
            if true_client_ip and _is_valid_ip(true_client_ip):
                return normalize_ip(true_client_ip)

        # 3. Nginx / Traefik / Caddy X-Real-IP
        x_real_ip = headers.get("x-real-ip")
        if x_real_ip and _is_valid_ip(x_real_ip):
            return normalize_ip(x_real_ip)

        # 4. Standard X-Forwarded-For (walk right-to-left skipping trusted proxy hops)
        forwarded_for = headers.get("x-forwarded-for")
        if forwarded_for:
            parts = [p.strip() for p in forwarded_for.split(",") if p.strip()]
            first_valid: Optional[str] = None
            for candidate in reversed(parts):
                if not _is_valid_ip(candidate):
                    continue
                norm_candidate = normalize_ip(candidate)
                if first_valid is None:
                    first_valid = norm_candidate
                if not _is_trusted_proxy_ip(candidate, norm_candidate):
                    return norm_candidate
            if first_valid is not None:
                return first_valid

    if _is_valid_ip(clean_direct_ip):
        return clean_direct_ip

    return "127.0.0.1"


def is_safe_external_url(url: str) -> bool:
    """Validate an external HTTP(S) URL does not resolve to private, loopback, or link-local IPs."""
    try:
        parsed = urlparse((url or "").strip())
        if parsed.scheme not in ("http", "https"):
            return False
        hostname = parsed.hostname
        if not hostname or hostname.lower() in ("localhost", "0.0.0.0", "127.0.0.1", "::1"):
            return False
        addr_infos = socket.getaddrinfo(hostname, None)
        for _, _, _, _, sockaddr in addr_infos:
            ip_obj = ipaddress.ip_address(sockaddr[0])
            if (
                ip_obj.is_private
                or ip_obj.is_loopback
                or ip_obj.is_link_local
                or ip_obj.is_reserved
                or ip_obj.is_multicast
            ):
                return False
        return True
    except Exception:
        return False
