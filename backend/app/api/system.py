"""System and feature flags public endpoints."""
import asyncio
import ipaddress
import socket
from typing import Annotated
from urllib.parse import urlparse

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.anime import check_etag_and_set_cache_headers
from app.core.network import build_pinned_request_target, is_global_ip
from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db
from app.schemas.admin import PublicFeatureFlagsResponse
from app.services.admin_service import AdminService
from app.services.sync.http_pool import build_ssl_context

router = APIRouter(prefix="/system", tags=["System"])

_ALLOWED_AD_IMAGE_MIMES = {
    "image/png",
    "image/jpeg",
    "image/jpg",
    "image/webp",
    "image/gif",
    "image/avif",
}
_MAX_AD_IMAGE_BYTES = 5 * 1024 * 1024


def _is_public_ip(ip_str: str) -> bool:
    return is_global_ip(ip_str)


async def _validate_public_http_url(raw_url: str) -> tuple[str, str]:
    parsed = urlparse(raw_url.strip())
    if parsed.scheme.lower() not in {"http", "https"} or not parsed.hostname:
        raise HTTPException(status_code=400, detail="Invalid image URL")
    host = parsed.hostname
    port = parsed.port or (443 if parsed.scheme.lower() == "https" else 80)
    try:
        infos = await asyncio.get_running_loop().getaddrinfo(
            host, port, type=socket.SOCK_STREAM
        )
    except socket.gaierror as exc:
        raise HTTPException(status_code=400, detail="Unreachable image host") from exc
    if not infos:
        raise HTTPException(status_code=400, detail="Unreachable image host")
    first_ip: str | None = None
    for info in infos:
        ip_str = info[4][0]
        if not _is_public_ip(ip_str):
            raise HTTPException(status_code=403, detail="Disallowed image host")
        if first_ip is None:
            first_ip = ip_str.split("%", 1)[0]
    if not first_ip:
        raise HTTPException(status_code=400, detail="Unreachable image host")
    return raw_url.strip(), first_ip


@router.get("/flags", response_model=PublicFeatureFlagsResponse)
async def get_public_feature_flags(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Fetch public system settings and dynamic feature flags with HTTP caching."""
    flags = await AdminService.get_public_flags(db)
    flags_json = flags.model_dump_json() if hasattr(flags, "model_dump_json") else str(flags)
    cached_304 = check_etag_and_set_cache_headers(
        response,
        "system:flags",
        request=request,
        max_age=180,
        stale_while_revalidate=3600,
        content=flags_json,
    )
    if cached_304:
        return cached_304

    return flags


@router.get(
    "/ad-image",
    dependencies=[Depends(rate_limit_dependency("system_ad_image", limit=60, window_seconds=60))],
)
async def proxy_ad_image(
    url: Annotated[str, Query(min_length=8, max_length=2048)],
):
    """SSRF-safe streaming proxy for external ad images with strict 5 MB stream cap."""
    safe_url, pinned_ip = await _validate_public_http_url(url)
    pinned_url, pin_headers, pin_extensions = build_pinned_request_target(safe_url, pinned_ip)
    req_headers = {"Accept": "image/*,*/*;q=0.8", **pin_headers}
    async with httpx.AsyncClient(
        follow_redirects=False, timeout=10.0, verify=build_ssl_context()
    ) as client:
        try:
            async with client.stream(
                "GET",
                pinned_url,
                headers=req_headers,
                extensions=pin_extensions,
            ) as upstream:
                if upstream.status_code != 200:
                    raise HTTPException(status_code=502, detail="Upstream image unavailable")
                content_type = upstream.headers.get("content-type", "").split(";")[0].strip().lower()
                if content_type not in _ALLOWED_AD_IMAGE_MIMES:
                    raise HTTPException(status_code=415, detail="Unsupported ad image media type")
                chunks = bytearray()
                async for chunk in upstream.aiter_bytes(65536):
                    chunks.extend(chunk)
                    if len(chunks) > _MAX_AD_IMAGE_BYTES:
                        raise HTTPException(status_code=413, detail="Ad image exceeds 5 MB limit")
                data = bytes(chunks)
        except httpx.HTTPError as exc:
            raise HTTPException(status_code=502, detail="Failed to fetch ad image") from exc

    return Response(
        content=data,
        media_type=content_type,
        headers={
            "Cache-Control": "public, max-age=3600",
            "Cross-Origin-Resource-Policy": "cross-origin",
        },
    )
