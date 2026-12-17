"""Security-hardened Open Graph link unfurling service for Community posts."""

from __future__ import annotations

import asyncio
from html.parser import HTMLParser
import hashlib
import html
import ipaddress
import re
import socket
from typing import Any, Optional
from urllib.parse import quote_plus, urljoin, urlparse

import httpx
from fastapi import HTTPException, status

from app.core.cache import cache_service
from app.core.network import build_pinned_request_target, build_ssl_context, is_global_ip

_MAX_HTML_BYTES = 1536 * 1024  # 1.5 MB cap when scanning for </head>
_MAX_JSON_BYTES = 128 * 1024
_MAX_REDIRECTS = 3
_REQUEST_TIMEOUT = httpx.Timeout(5.0, connect=2.5)
_PRIMARY_PREVIEW_UA = "Mozilla/5.0 (compatible; Discordbot/2.0; +https://discordapp.com)"
_FALLBACK_PREVIEW_UA = "AniTrack-LinkPreview/1.0 (+https://anitrack.local)"
_YOUTUBE_HOSTS = frozenset(
    {"youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be"}
)
_YOUTUBE_GENERIC_TITLES = frozenset(
    {"", "youtube.com", "youtu.be", "youtube", "before you continue to youtube"}
)
_BLOCKED_EXACT_HOSTS = frozenset({"localhost", "metadata.google.internal", "0.0.0.0"})
_HTML_TAG_RE = re.compile(r"<[^>]+>")
_CTRL_SPACE_RE = re.compile(r"[\r\n\t\x00-\x1f]+")


def _clean_text(raw: Optional[str], max_len: int) -> Optional[str]:
    if not raw:
        return None
    unescaped = html.unescape(str(raw))
    no_tags = _HTML_TAG_RE.sub("", unescaped)
    normalized = _CTRL_SPACE_RE.sub(" ", no_tags).strip()
    if not normalized:
        return None
    if len(normalized) > max_len:
        return normalized[: max_len - 1].rstrip() + "…"
    return normalized


def _is_public_ip(ip_str: str) -> bool:
    return is_global_ip(ip_str)


def _validate_target_hostname(host: str) -> None:
    clean = host.strip().lower().strip("[]")
    if not clean or clean in _BLOCKED_EXACT_HOSTS or clean.endswith((".local", ".internal", ".localhost")):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Target host is not permitted for link previews.",
        )
    try:
        ipaddress.ip_address(clean)
    except ValueError:
        return
    if not _is_public_ip(clean):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Private or non-routable IP addresses cannot be previewed.",
        )


async def _ensure_dns_resolves_public(hostname: str, port: int) -> str:
    _validate_target_hostname(hostname)
    loop = asyncio.get_running_loop()
    try:
        infos = await loop.getaddrinfo(hostname, port, type=socket.SOCK_STREAM)
    except OSError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Could not resolve hostname '{hostname}'.",
        ) from exc
    if not infos:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Hostname '{hostname}' returned no reachable addresses.",
        )
    first_ip: Optional[str] = None
    for info in infos:
        sockaddr = info[4]
        if not sockaddr:
            continue
        ip_str = sockaddr[0]
        if not _is_public_ip(ip_str):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Resolved address is internal or non-routable and was blocked.",
            )
        if first_ip is None:
            first_ip = ip_str.split("%", 1)[0]
    if not first_ip:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Hostname '{hostname}' returned no reachable addresses.",
        )
    return first_ip


def _validate_public_url(raw_url: str) -> str:
    cleaned = raw_url.strip()
    if len(cleaned) > 1000:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="URL is too long.",
        )
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.netloc or not parsed.hostname:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Link URL must start with http:// or https://.",
        )
    if parsed.username or parsed.password:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="URLs containing embedded credentials are not supported.",
        )
    _validate_target_hostname(parsed.hostname)
    return cleaned


def _safe_resolved_asset_url(raw_val: Optional[str], base_url: str) -> Optional[str]:
    if not raw_val or not raw_val.strip():
        return None
    absolute = urljoin(base_url, raw_val.strip())
    parsed = urlparse(absolute)
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.hostname:
        return None
    clean_host = parsed.hostname.strip().lower().strip("[]")
    if clean_host in _BLOCKED_EXACT_HOSTS or clean_host.endswith((".local", ".internal", ".localhost")):
        return None
    try:
        ipaddress.ip_address(clean_host)
    except ValueError:
        pass
    else:
        if not _is_public_ip(clean_host):
            return None
    if parsed.path.lower().endswith((".svg", ".svgz")):
        return None
    return absolute[:1000]


class _OpenGraphHtmlParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=False)
        self.meta_og: dict[str, str] = {}
        self.meta_name: dict[str, str] = {}
        self.icon_href: Optional[str] = None
        self.title_chunks: list[str] = []
        self._in_title = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, Optional[str]]]) -> None:
        tag_l = tag.lower()
        attr_map = {k.lower(): (v or "").strip() for k, v in attrs if k}
        if tag_l == "title":
            self._in_title = True
        elif tag_l == "meta":
            content = attr_map.get("content", "")
            if not content:
                return
            prop = attr_map.get("property", "").lower()
            name = attr_map.get("name", "").lower()
            if prop and prop not in self.meta_og:
                self.meta_og[prop] = content
            if name and name not in self.meta_name:
                self.meta_name[name] = content
        elif tag_l == "link" and self.icon_href is None:
            rel = attr_map.get("rel", "").lower()
            href = attr_map.get("href", "")
            if href and any(tok in rel.split() for tok in ("icon", "shortcut", "apple-touch-icon")):
                self.icon_href = href

    def handle_endtag(self, tag: str) -> None:
        if tag.lower() == "title":
            self._in_title = False

    def handle_data(self, data: str) -> None:
        if self._in_title and data:
            self.title_chunks.append(data)


def parse_open_graph_html(html_text: str, final_url: str) -> dict[str, Optional[str]]:
    """Extract sanitized Open Graph, Twitter Card, and HTML fallback metadata."""
    parser = _OpenGraphHtmlParser()
    parser.feed(html_text)
    parser.close()

    parsed_final = urlparse(final_url)
    host = (parsed_final.hostname or "").lower()
    domain = host[4:] if host.startswith("www.") else host

    title = (
        _clean_text(parser.meta_og.get("og:title"), 240)
        or _clean_text(parser.meta_name.get("twitter:title"), 240)
        or _clean_text("".join(parser.title_chunks), 240)
        or domain
    )
    description = (
        _clean_text(parser.meta_og.get("og:description"), 420)
        or _clean_text(parser.meta_name.get("twitter:description"), 420)
        or _clean_text(parser.meta_name.get("description"), 420)
    )
    site_name = _clean_text(parser.meta_og.get("og:site_name"), 80) or domain
    raw_img = parser.meta_og.get("og:image") or parser.meta_name.get("twitter:image")
    image_url = _safe_resolved_asset_url(raw_img, final_url)
    favicon_url = _safe_resolved_asset_url(parser.icon_href, final_url)

    return {
        "url": final_url[:1000],
        "domain": domain[:160],
        "site_name": site_name,
        "title": title,
        "description": description,
        "image_url": image_url,
        "favicon_url": favicon_url,
    }


async def _fetch_youtube_oembed(
    client: httpx.AsyncClient,
    target_url: str,
) -> Optional[dict[str, Optional[str]]]:
    """Fetch lightweight YouTube oEmbed metadata via DNS-pinned HTTPS as a resilient fallback."""
    oembed_url = f"https://www.youtube.com/oembed?url={quote_plus(target_url)}&format=json"
    try:
        pinned_ip = await _ensure_dns_resolves_public("www.youtube.com", 443)
        pinned_url, pin_headers, pin_extensions = build_pinned_request_target(oembed_url, pinned_ip)
        async with client.stream(
            "GET",
            pinned_url,
            headers={**pin_headers, "Accept": "application/json"},
            extensions=pin_extensions,
        ) as resp:
            if resp.status_code != 200:
                return None
            chunks: list[bytes] = []
            total = 0
            async for chunk in resp.aiter_bytes():
                chunks.append(chunk)
                total += len(chunk)
                if total >= _MAX_JSON_BYTES:
                    break
            data = await _parse_json_bytes(b"".join(chunks)[:_MAX_JSON_BYTES])
            if not isinstance(data, dict):
                return None
            title = _clean_text(data.get("title"), 240)
            author = _clean_text(data.get("author_name"), 120)
            thumb = _safe_resolved_asset_url(data.get("thumbnail_url"), "https://www.youtube.com/")
            if not title and not thumb:
                return None
            return {
                "url": target_url[:1000],
                "domain": "youtube.com",
                "site_name": "YouTube",
                "title": title or "YouTube",
                "description": f"YouTube video by {author}" if author else None,
                "image_url": thumb,
                "favicon_url": "https://www.youtube.com/s/desktop/f89a5dbe/img/favicon.ico",
            }
    except Exception:
        return None


async def _parse_json_bytes(raw_bytes: bytes) -> Any:
    import json

    try:
        return json.loads(raw_bytes.decode("utf-8", errors="replace"))
    except Exception:
        return None


def _is_youtube_url(url: str) -> bool:
    host = (urlparse(url).hostname or "").lower().strip("[]")
    return host in _YOUTUBE_HOSTS


async def _fetch_target_metadata(
    client: httpx.AsyncClient,
    target_url: str,
    user_agent: str,
) -> tuple[Optional[dict[str, Optional[str]]], Optional[int], str]:
    """Fetch HTML/non-HTML document via SSRF-pinned redirects, returning (non_html_meta, http_err_status, html, final_url)."""
    current_url = target_url
    final_html = ""
    final_url = current_url

    for _hop in range(_MAX_REDIRECTS + 1):
        parsed = urlparse(current_url)
        port = parsed.port or (443 if parsed.scheme.lower() == "https" else 80)
        pinned_ip = await _ensure_dns_resolves_public(parsed.hostname or "", port)
        pinned_url, pin_headers, pin_extensions = build_pinned_request_target(current_url, pinned_ip)
        req_headers = {**pin_headers, "User-Agent": user_agent}

        try:
            async with client.stream(
                "GET",
                pinned_url,
                headers=req_headers,
                extensions=pin_extensions,
            ) as resp:
                if resp.status_code in {301, 302, 303, 307, 308}:
                    location = resp.headers.get("location")
                    if not location:
                        break
                    current_url = _validate_public_url(urljoin(current_url, location))
                    final_url = current_url
                    continue

                if resp.status_code >= 400:
                    return None, resp.status_code, current_url

                content_type = (resp.headers.get("content-type") or "").lower()
                if content_type and not (
                    "text/html" in content_type or "application/xhtml+xml" in content_type
                ):
                    parsed_non_html = urlparse(current_url)
                    dom = (parsed_non_html.hostname or "").lower()
                    dom = dom[4:] if dom.startswith("www.") else dom
                    payload: dict[str, Optional[str]] = {
                        "url": current_url[:1000],
                        "domain": dom[:160],
                        "site_name": dom[:80] or None,
                        "title": parsed_non_html.path.rsplit("/", 1)[-1] or dom or current_url,
                        "description": None,
                        "image_url": None,
                        "favicon_url": None,
                    }
                    return payload, None, current_url

                chunks: list[bytes] = []
                total = 0
                tail = b""
                async for chunk in resp.aiter_bytes():
                    chunks.append(chunk)
                    total += len(chunk)
                    combined_tail = (tail + chunk).lower()
                    if b"</head>" in combined_tail or total >= _MAX_HTML_BYTES:
                        break
                    tail = chunk[-16:]
                raw_bytes = b"".join(chunks)[:_MAX_HTML_BYTES]
                encoding = resp.encoding or "utf-8"
                try:
                    final_html = raw_bytes.decode(encoding, errors="replace")
                except LookupError:
                    final_html = raw_bytes.decode("utf-8", errors="replace")
                # Never overwrite final_url with str(resp.url) because resp.url uses pinned_ip
                final_url = current_url
                break
        except HTTPException:
            raise
        except (httpx.TimeoutException, httpx.TransportError) as exc:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Unable to reach the target website within timeout.",
            ) from exc

    return parse_open_graph_html(final_html, final_url), None, final_url


async def unfurl_link(raw_url: str) -> dict[str, Optional[str]]:
    """Fetch a public webpage with SSRF protections and extract Open Graph metadata."""
    target_url = _validate_public_url(raw_url)
    cache_key = f"og_unfurl_v2:{hashlib.sha256(target_url.encode('utf-8')).hexdigest()[:24]}"
    cached = await cache_service.get_json(cache_key)
    if isinstance(cached, dict) and cached.get("url"):
        return cached

    headers = {
        "Accept": "text/html,application/xhtml+xml;q=0.9,*/*;q=0.1",
        "Accept-Language": "en-US,en;q=0.9",
    }

    async with httpx.AsyncClient(
        timeout=_REQUEST_TIMEOUT,
        follow_redirects=False,
        headers=headers,
        verify=build_ssl_context(),
    ) as client:
        parsed_meta: Optional[dict[str, Optional[str]]] = None
        err_status: Optional[int] = None
        resolved_url = target_url
        try:
            parsed_meta, err_status, resolved_url = await _fetch_target_metadata(
                client, target_url, _PRIMARY_PREVIEW_UA
            )
            if err_status in {403, 406}:
                parsed_meta, err_status, resolved_url = await _fetch_target_metadata(
                    client, target_url, _FALLBACK_PREVIEW_UA
                )
        except HTTPException as exc:
            if exc.status_code != status.HTTP_502_BAD_GATEWAY or not _is_youtube_url(target_url):
                raise
            err_status = status.HTTP_502_BAD_GATEWAY

        if _is_youtube_url(resolved_url) or _is_youtube_url(target_url):
            needs_oembed = (
                parsed_meta is None
                or not parsed_meta.get("image_url")
                or (parsed_meta.get("title") or "").strip().lower() in _YOUTUBE_GENERIC_TITLES
            )
            if needs_oembed:
                oembed = await _fetch_youtube_oembed(client, target_url)
                if oembed is not None:
                    if parsed_meta is None:
                        parsed_meta = oembed
                    else:
                        parsed_meta = {
                            "url": parsed_meta.get("url") or oembed["url"],
                            "domain": "youtube.com",
                            "site_name": parsed_meta.get("site_name") or "YouTube",
                            "title": (
                                parsed_meta["title"]
                                if (parsed_meta.get("title") or "").strip().lower()
                                not in _YOUTUBE_GENERIC_TITLES
                                else oembed["title"]
                            ),
                            "description": parsed_meta.get("description") or oembed.get("description"),
                            "image_url": parsed_meta.get("image_url") or oembed.get("image_url"),
                            "favicon_url": parsed_meta.get("favicon_url") or oembed.get("favicon_url"),
                        }
                    err_status = None

        if err_status is not None or parsed_meta is None:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=f"Remote site returned HTTP {err_status or 502}.",
            )

    await cache_service.set_json(cache_key, parsed_meta, ttl_seconds=900)
    return parsed_meta
