from functools import lru_cache
import ipaddress
import logging
import os
import re
import socket
import ssl
import sys
from typing import Any, Dict, List, Optional, Union
from urllib.parse import urlparse

import certifi
from fastapi import Request
from starlette.types import Scope

from app.config import settings

logger = logging.getLogger("anitrack.network")
_SERVER_AUTH_OID = "1.3.6.1.5.5.7.3.1"


@lru_cache(maxsize=1)
def build_ssl_context() -> ssl.SSLContext:
    """Build a strict TLS context trusting certifi plus OS trusted server-auth roots (e.g. Windows proxies)."""
    try:
        ctx = ssl.create_default_context(cafile=certifi.where())
    except Exception:
        ctx = ssl.create_default_context()
    if sys.platform == "win32" and hasattr(ssl, "enum_certificates"):
        pem_blocks: List[str] = []
        for store_name in ("ROOT", "CA"):
            try:
                for cert_bytes, encoding, trust in ssl.enum_certificates(store_name):
                    if encoding != "x509_asn" or not cert_bytes:
                        continue
                    if trust is True or (isinstance(trust, set) and _SERVER_AUTH_OID in trust):
                        pem_blocks.append(ssl.DER_cert_to_PEM_cert(cert_bytes))
            except Exception as exc:
                logger.debug("Could not enumerate Windows %s store: %s", store_name, exc)
        if pem_blocks:
            try:
                ctx.load_verify_locations(cadata="".join(pem_blocks))
            except Exception as exc:
                logger.warning("Failed to load Windows OS certificates into SSLContext: %s", exc)
    return ctx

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
        trust_cdn = bool(getattr(settings, "TRUST_CDN_HEADERS", False))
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


def is_global_ip(ip_str: str) -> bool:
    """Return True iff ip_str is a publicly routable unicast address (blocks RFC1918, loopback, link-local, CGNAT, multicast, reserved)."""
    clean = (ip_str or "").split("%", 1)[0].strip().strip("[]")
    try:
        ip_obj = ipaddress.ip_address(clean)
    except ValueError:
        return False
    if isinstance(ip_obj, ipaddress.IPv6Address) and ip_obj.ipv4_mapped is not None:
        ip_obj = ip_obj.ipv4_mapped
    return bool(
        ip_obj.is_global
        and not ip_obj.is_private
        and not ip_obj.is_loopback
        and not ip_obj.is_link_local
        and not ip_obj.is_reserved
        and not ip_obj.is_multicast
        and not ip_obj.is_unspecified
    )


def build_pinned_request_target(raw_url: str, pinned_ip: str) -> tuple[str, dict[str, str], dict[str, Any]]:
    """Build (pinned_url, extra_headers, httpx_extensions) to defeat DNS rebinding TOCTOU."""
    from urllib.parse import urlunparse

    parsed = urlparse(raw_url)
    host = parsed.hostname or ""
    ip_host = f"[{pinned_ip}]" if ":" in pinned_ip and not pinned_ip.startswith("[") else pinned_ip
    port = f":{parsed.port}" if parsed.port else ""
    pinned_url = urlunparse((parsed.scheme, f"{ip_host}{port}", parsed.path or "/", parsed.params, parsed.query, ""))
    host_header = f"[{host}]{port}" if ":" in host and not host.startswith("[") else f"{host}{port}"
    headers = {"Host": host_header} if host_header else {}
    extensions = {"sni_hostname": host} if host and parsed.scheme.lower() == "https" else {}
    return pinned_url, headers, extensions


def resolve_public_host_ips(hostname: str, port: Optional[int] = None) -> List[str]:
    """Synchronously resolve hostname and verify every returned IP is globally routable."""
    clean = (hostname or "").strip().lower().strip("[]")
    if not clean or clean in ("localhost", "0.0.0.0", "127.0.0.1", "::1") or clean.endswith((".local", ".internal", ".localhost")):
        return []
    addr_infos = socket.getaddrinfo(clean, port, type=socket.SOCK_STREAM)
    ips: List[str] = []
    for _, _, _, _, sockaddr in addr_infos:
        if not sockaddr:
            continue
        ip_str = sockaddr[0]
        if not is_global_ip(ip_str):
            return []
        if ip_str not in ips:
            ips.append(ip_str)
    return ips


def is_safe_external_url(url: str) -> bool:
    """Validate an external HTTP(S) URL resolves strictly to globally routable IPs (no CGNAT/private/loopback/link-local)."""
    try:
        parsed = urlparse((url or "").strip())
        if parsed.scheme.lower() not in ("http", "https"):
            return False
        hostname = parsed.hostname
        if not hostname:
            return False
        port = parsed.port or (443 if parsed.scheme.lower() == "https" else 80)
        return len(resolve_public_host_ips(hostname, port)) > 0
    except Exception:
        return False


# Shared non-production LAN / dev-tunnel origin matcher for CORS & CSRF middleware
DEV_LAN_ORIGIN_REGEX = (
    r"^https?://("
    r"localhost|"
    r"127\.0\.0\.1|"
    r"10\.\d{1,3}\.\d{1,3}\.\d{1,3}|"
    r"192\.168\.\d{1,3}\.\d{1,3}|"
    r"172\.(1[6-9]|2\d|3[0-1])\.\d{1,3}\.\d{1,3}|"
    r"([a-zA-Z0-9-]+\.)+(devtunnels\.ms|trycloudflare\.com|ngrok-free\.app|ngrok\.app)"
    r")(:\d+)?$"
)
_DEV_LAN_ORIGIN_PATTERN = re.compile(DEV_LAN_ORIGIN_REGEX, re.IGNORECASE)


def is_dev_lan_origin(origin: str) -> bool:
    """Return True if origin is a valid localhost, RFC1918 LAN IP, or known dev-tunnel URL."""
    clean = (origin or "").strip().rstrip("/")
    if not clean or not _DEV_LAN_ORIGIN_PATTERN.match(clean):
        return False
    parsed = urlparse(clean)
    host = (parsed.hostname or "").strip()
    if not host:
        return False
    if re.fullmatch(r"\d+(?:\.\d+){3}", host):
        return is_loopback_or_private_ip(host)
    return True
