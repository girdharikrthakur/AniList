import asyncio
import hashlib
import ipaddress
import json
import logging
import random
import socket
import time
from typing import Any, Dict, Optional, Tuple, List
from urllib.parse import urlparse
import httpx
from sqlalchemy import select, or_, and_, update, func
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.crypto import decrypt_setting_secret
from app.core.time_utils import utc_now
from app.models.admin import SystemSetting
from app.models.anime import Anime
from app.services.storage.base import BaseStorageProvider
from app.services.storage.local_provider import LocalStorageProvider
from app.services.storage.s3_provider import S3StorageProvider
from app.services.sync.http_pool import build_ssl_context

logger = logging.getLogger(__name__)

MAX_IMAGE_DOWNLOAD_BYTES = 15 * 1024 * 1024  # 15 MB safety cap

_EXT_FROM_MIME: Dict[str, str] = {
    "image/jpeg": "jpg",
    "image/png": "png",
    "image/gif": "gif",
    "image/webp": "webp",
    "image/avif": "avif",
}


def build_versioned_object_key(
    prefix: str,
    identifier: Any,
    source_url: str,
    ext: str = "jpg",
) -> str:
    """Build a deterministic URL-hash object key so changed upstream artwork busts caches."""
    url_hash = hashlib.md5(source_url.encode("utf-8")).hexdigest()[:8]
    clean_ext = ext.lstrip(".") or "jpg"
    return f"{prefix.strip('/')}/{identifier}_{url_hash}.{clean_ext}"


def extract_cached_object_key(
    url: Optional[str],
    public_base_url: Optional[str] = None,
) -> Optional[str]:
    """Extract the storage object key from a cached local/CDN URL, or None for external URLs."""
    if not url or not is_already_cached(url, public_base_url=public_base_url):
        return None
    raw = url.strip()
    if public_base_url:
        base = public_base_url.strip().rstrip("/")
        if base and raw.lower().startswith(base.lower() + "/"):
            return raw[len(base) + 1:].lstrip("/")
    marker = "/media/cached/"
    lower = raw.lower()
    if marker in lower:
        idx = lower.index(marker)
        return raw[idx + len(marker):].lstrip("/")
    if lower.startswith("media/cached/"):
        return raw[len("media/cached/"):].lstrip("/")
    parsed = urlparse(raw)
    if parsed.netloc and (".r2.dev" in parsed.netloc.lower() or ".r2.cloudflarestorage.com" in parsed.netloc.lower()):
        path = parsed.path.lstrip("/")
        if ".r2.cloudflarestorage.com" in parsed.netloc.lower() and "/" in path:
            # Strip bucket prefix from path-style endpoint URLs
            path = path.split("/", 1)[1]
        return path or None
    return None


def delete_cached_asset(
    url: Optional[str],
    provider: Optional[BaseStorageProvider],
    public_base_url: Optional[str] = None,
) -> bool:
    """Remove a cached storage object for [url] if hosted in configured storage."""
    if not provider or not url:
        return False
    object_key = extract_cached_object_key(url, public_base_url=public_base_url)
    if not object_key:
        return False
    try:
        return bool(provider.delete_object(object_key))
    except Exception as exc:
        logger.warning("Failed deleting orphaned cached asset %s: %s", object_key, exc)
        return False


def _detect_raster_image_content_type(payload: bytes, header_ct: str = "") -> Optional[str]:
    """Validate raster image magic bytes so HTML error pages or SVG scripts are never stored."""
    if len(payload) < 100 or len(payload) > MAX_IMAGE_DOWNLOAD_BYTES:
        return None
    if payload[:3] == b"\xff\xd8\xff":
        return "image/jpeg"
    if payload[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png"
    if payload[:6] in (b"GIF87a", b"GIF89a"):
        return "image/gif"
    if len(payload) >= 12 and payload[:4] == b"RIFF" and payload[8:12] == b"WEBP":
        return "image/webp"
    if len(payload) >= 12 and payload[4:8] == b"ftyp" and payload[8:12] in (
        b"avif",
        b"avis",
        b"heic",
        b"heix",
        b"mif1",
    ):
        return "image/avif"
    return None

DEFAULT_STORAGE_CONFIG: Dict[str, Any] = {
    "provider": "r2",
    "enabled": False,
    "account_id": "",
    "endpoint_url": "",
    "access_key_id": "",
    "secret_access_key": "",
    "bucket_name": "",
    "public_base_url": "",
    "region": "auto",
    "auto_cache_on_sync": True,
    "last_tested_at": None,
    "last_test_status": "untested",
    "last_test_message": None,
    "last_test_latency_ms": None,
}


async def get_storage_config(db: AsyncSession) -> Dict[str, Any]:
    """Retrieve the storage configuration dict from system settings."""
    try:
        row = (
            await db.execute(select(SystemSetting.value_json).where(SystemSetting.key == "storage_config"))
        ).scalar_one_or_none()
        if row:
            loaded = json.loads(row)
            if isinstance(loaded, dict):
                merged = dict(DEFAULT_STORAGE_CONFIG)
                merged.update(loaded)
                if merged.get("secret_access_key"):
                    merged["secret_access_key"] = decrypt_setting_secret(str(merged["secret_access_key"]))
                return merged
    except Exception as e:
        logger.warning("Failed to parse storage_config from database, using defaults: %s", e)
    return dict(DEFAULT_STORAGE_CONFIG)


def create_storage_provider(config: Dict[str, Any]) -> BaseStorageProvider:
    """Instantiate a storage provider from configuration."""
    provider_name = str(config.get("provider", "local")).lower()

    if provider_name in ("r2", "s3"):
        return S3StorageProvider(
            bucket_name=config.get("bucket_name", ""),
            account_id=config.get("account_id"),
            endpoint_url=config.get("endpoint_url"),
            access_key_id=config.get("access_key_id"),
            secret_access_key=config.get("secret_access_key"),
            public_base_url=config.get("public_base_url"),
            region=config.get("region", "auto"),
            provider_name=provider_name,
        )

    return LocalStorageProvider(public_base_url=config.get("public_base_url"))


def is_already_cached(url: Optional[str], public_base_url: Optional[str] = None) -> bool:
    """Check if an image URL is already served from our CDN/R2 rather than an external source."""
    if not url:
        return False
    clean_url = url.strip().lower()

    if public_base_url:
        clean_base = public_base_url.strip().lower().rstrip("/")
        if clean_url.startswith(clean_base):
            return True

    # Cloudflare R2 standard dev domains or local cached paths
    if (
        ".r2.dev" in clean_url
        or ".r2.cloudflarestorage.com" in clean_url
        or clean_url.startswith("/media/cached/")
        or clean_url.startswith("media/cached/")
        or "/media/cached/" in clean_url
    ):
        return True

    return False


def is_safe_external_url(url: str) -> bool:
    """
    Validate that an external URL uses http/https, has a valid public host,
    and resolves strictly to globally routable IPs (SSRF defense incl. CGNAT).
    """
    from app.core.network import is_safe_external_url as _canonical_is_safe_external_url

    return _canonical_is_safe_external_url(url)


_DEAD_IMAGE_URL_TTL_SECONDS = 21600.0
_DEAD_IMAGE_URL_MAX_ENTRIES = 2048
_dead_image_url_cache: Dict[str, float] = {}


def _is_dead_image_url(url: str) -> bool:
    """Return True when source_url recently returned 404/410 within negative-cache TTL."""
    expires_at = _dead_image_url_cache.get(url)
    if expires_at is None:
        return False
    if time.monotonic() >= expires_at:
        _dead_image_url_cache.pop(url, None)
        return False
    return True


def _mark_dead_image_url(url: str) -> None:
    """Remember a permanently missing upstream image URL to prevent repeated 404 storms."""
    now = time.monotonic()
    if len(_dead_image_url_cache) >= _DEAD_IMAGE_URL_MAX_ENTRIES:
        expired = [k for k, exp in _dead_image_url_cache.items() if exp <= now]
        for k in expired:
            _dead_image_url_cache.pop(k, None)
        if len(_dead_image_url_cache) >= _DEAD_IMAGE_URL_MAX_ENTRIES:
            for k in list(_dead_image_url_cache.keys())[: _DEAD_IMAGE_URL_MAX_ENTRIES // 2]:
                _dead_image_url_cache.pop(k, None)
    _dead_image_url_cache[url] = now + _DEAD_IMAGE_URL_TTL_SECONDS


def clear_dead_image_url_cache() -> None:
    """Clear the negative cache of missing upstream image URLs (primarily for tests)."""
    _dead_image_url_cache.clear()


async def cache_image_asset(
    source_url: str,
    object_key: str,
    provider: BaseStorageProvider,
    http_client: Optional[httpx.AsyncClient] = None,
    delay_ms: int = 0,
    priority: Optional[int] = None,
) -> Optional[str]:
    """
    Safely cache an image to storage.
    If the asset is already in storage, SKIPS fetching from source entirely.
    Negative-caches 404/410 URLs and respects rate limits with jittered delay and 429 exponential backoff.
    """
    if not source_url or not source_url.startswith("http"):
        return None

    if _is_dead_image_url(source_url):
        return None

    # Defensive SSRF gate: disallow internal network / cloud metadata scanning
    if not is_safe_external_url(source_url):
        logger.warning("SSRF defense blocked fetching unsafe external image URL: %s", source_url)
        return None

    clean_key = object_key.lstrip("/")

    # 1. Zero-Hit Check: verify if already stored in R2 / S3
    try:
        existing = await asyncio.to_thread(provider.head_object, clean_key)
        if existing and existing.get("content_length", 0) > 0:
            # Already in storage! Never hit external source
            return provider.get_public_url(clean_key)
    except Exception as e:
        logger.debug("Head object check for %s returned error (will attempt fetch): %s", clean_key, e)

    # 2. Fetch from source only when missing (follow redirects manually with SSRF validation per hop)
    if http_client is None:
        from app.services.sync.http_pool import http_pool

        http_client = http_pool.get_client("media_cdn", timeout=15.0, follow_redirects=False)

    try:
        if delay_ms > 0:
            jittered_delay = (delay_ms / 1000.0) * random.uniform(0.85, 1.15)
            await asyncio.sleep(jittered_delay)

        async def _fetch_hop(current_url: str) -> Tuple[int, httpx.Headers, bytes]:
            # When using a real httpx.AsyncClient, stream with an early byte cutoff to avoid OOM
            if type(http_client) is httpx.AsyncClient:
                async with http_client.stream("GET", current_url, follow_redirects=False) as stream_resp:
                    cl_header = stream_resp.headers.get("content-length")
                    if cl_header:
                        try:
                            if int(cl_header) > MAX_IMAGE_DOWNLOAD_BYTES:
                                raise ValueError(f"Image exceeds max size cap ({cl_header} bytes)")
                        except ValueError as ve:
                            if "exceeds max size cap" in str(ve):
                                raise
                    chunks: List[bytes] = []
                    total = 0
                    async for chunk in stream_resp.aiter_bytes():
                        total += len(chunk)
                        if total > MAX_IMAGE_DOWNLOAD_BYTES:
                            raise ValueError(f"Image stream exceeded {MAX_IMAGE_DOWNLOAD_BYTES} bytes cap")
                        chunks.append(chunk)
                    return stream_resp.status_code, stream_resp.headers, b"".join(chunks)

            r = await http_client.get(current_url, follow_redirects=False)
            cl_header = r.headers.get("content-length") if getattr(r, "headers", None) else None
            if cl_header:
                try:
                    if int(cl_header) > MAX_IMAGE_DOWNLOAD_BYTES:
                        raise ValueError(f"Image exceeds max size cap ({cl_header} bytes)")
                except ValueError as ve:
                    if "exceeds max size cap" in str(ve):
                        raise
            body = r.content or b""
            if len(body) > MAX_IMAGE_DOWNLOAD_BYTES:
                raise ValueError(f"Image response exceeded {MAX_IMAGE_DOWNLOAD_BYTES} bytes cap")
            return r.status_code, r.headers, body

        async def _safe_get(target_url: str) -> Tuple[int, Any, bytes]:
            current_url = target_url
            for _ in range(4):
                status_code, headers, body = await _fetch_hop(current_url)
                if status_code in (301, 302, 303, 307, 308):
                    loc = headers.get("location")
                    if not loc:
                        return status_code, headers, body
                    next_url = str(httpx.URL(current_url).join(loc))
                    if not is_safe_external_url(next_url):
                        raise ValueError(f"Blocked unsafe redirect target: {next_url}")
                    current_url = next_url
                    continue
                return status_code, headers, body
            raise ValueError("Too many redirects while caching image")

        async def _dispatch_get() -> Tuple[int, Any, bytes]:
            if priority is not None:
                from app.services.sync.request_manager import upstream_request_manager

                return await upstream_request_manager.execute(
                    "media_cdn",
                    _safe_get,
                    source_url,
                    priority=int(priority),
                    action_name="cache_image_asset",
                )
            return await _safe_get(source_url)

        status_code, headers, body = await _dispatch_get()
        # Automatic backoff recovery on HTTP 429 Too Many Requests or HTTP 503
        if status_code in (429, 503):
            retry_after = 3.0
            try:
                if "retry-after" in headers:
                    retry_after = max(1.0, min(10.0, float(headers["retry-after"])))
            except Exception:
                pass
            logger.warning("Upstream rate limit (HTTP %d) on %s. Backing off for %.1fs...", status_code, source_url, retry_after)
            await asyncio.sleep(retry_after)
            status_code, headers, body = await _dispatch_get()

        if status_code in (404, 410):
            _mark_dead_image_url(source_url)
            logger.info(
                "Skipping missing upstream image %s (status %d); suppressed for 6h",
                source_url,
                status_code,
            )
            return None

        if status_code != 200 or len(body) < 100:
            logger.warning("Failed to download image from source %s (status %d)", source_url, status_code)
            return None

        raw_ct = (headers.get("content-type", "") if headers else "").split(";")[0].strip()
        detected_ct = _detect_raster_image_content_type(body, raw_ct)
        if not detected_ct:
            logger.warning("Rejected invalid/non-image payload from %s (declared content-type=%s, bytes=%d)", source_url, raw_ct, len(body))
            return None

        return provider.upload_bytes(
            clean_key,
            body,
            content_type=detected_ct,
            cache_control="public, max-age=86400",
        )
    except Exception as e:
        logger.error("Error downloading/uploading image %s -> %s: %s", source_url, clean_key, e)
        return None


async def batch_cache_anime_images(
    db: AsyncSession,
    limit: int = 50,
    force_refresh: bool = False,
) -> Dict[str, Any]:
    """
    Batch process anime records with external URLs and cache them to configured storage.
    Ensures already-cached images are skipped so external sources are not spammed.
    """
    config = await get_storage_config(db)
    if not config.get("enabled", False):
        return {
            "scanned": 0,
            "cached": 0,
            "skipped": 0,
            "failed": 0,
            "message": "Storage image caching is currently disabled in system settings.",
        }

    provider = create_storage_provider(config)
    public_base = config.get("public_base_url")

    # Fetch anime candidates (filter for uncached anime when not force_refresh)
    if not force_refresh:
        uncached_filter = [
            and_(
                Anime.cover_image_large.is_not(None),
                ~Anime.cover_image_large.like("%media/cached/%"),
                ~Anime.cover_image_large.like("%.r2.dev%"),
                ~Anime.cover_image_large.like("%r2.cloudflarestorage.com%"),
            ),
            and_(
                Anime.banner_image.is_not(None),
                ~Anime.banner_image.like("%media/cached/%"),
                ~Anime.banner_image.like("%.r2.dev%"),
                ~Anime.banner_image.like("%r2.cloudflarestorage.com%"),
            ),
        ]
        if public_base and public_base.strip():
            uncached_filter[0] = and_(uncached_filter[0], ~Anime.cover_image_large.like(f"{public_base.strip()}%"))
            uncached_filter[1] = and_(uncached_filter[1], ~Anime.banner_image.like(f"{public_base.strip()}%"))

        stmt = select(Anime).where(or_(*uncached_filter)).order_by(Anime.popularity.desc()).limit(limit)
    else:
        stmt = select(Anime).order_by(Anime.popularity.desc()).limit(limit)

    rows = (await db.execute(stmt)).scalars().all()

    scanned = len(rows)
    cached_count = 0
    skipped_count = 0
    failed_count = 0
    cached_ids = []

    async with httpx.AsyncClient(
        timeout=15.0, follow_redirects=False, verify=build_ssl_context()
    ) as http_client:
        for anime in rows:
            changed = False

            # Cache Large Cover
            if anime.cover_image_large:
                if not force_refresh and is_already_cached(anime.cover_image_large, public_base):
                    skipped_count += 1
                else:
                    cover_key = build_versioned_object_key("covers", f"{anime.id}_large", anime.cover_image_large)
                    new_url = await cache_image_asset(anime.cover_image_large, cover_key, provider, http_client)
                    if new_url and new_url != anime.cover_image_large:
                        anime.cover_image_large = new_url
                        changed = True
                        cached_count += 1
                    elif not new_url:
                        failed_count += 1

            # Cache Medium Cover (if distinct and not cached)
            if anime.cover_image_medium and anime.cover_image_medium != anime.cover_image_large:
                if not force_refresh and is_already_cached(anime.cover_image_medium, public_base):
                    skipped_count += 1
                else:
                    cover_med_key = build_versioned_object_key("covers", f"{anime.id}_medium", anime.cover_image_medium)
                    new_med_url = await cache_image_asset(anime.cover_image_medium, cover_med_key, provider, http_client)
                    if new_med_url and new_med_url != anime.cover_image_medium:
                        anime.cover_image_medium = new_med_url
                        changed = True

            # Cache Banner
            if anime.banner_image:
                if not force_refresh and is_already_cached(anime.banner_image, public_base):
                    skipped_count += 1
                else:
                    banner_key = build_versioned_object_key("banners", anime.id, anime.banner_image)
                    new_banner_url = await cache_image_asset(anime.banner_image, banner_key, provider, http_client)
                    if new_banner_url and new_banner_url != anime.banner_image:
                        anime.banner_image = new_banner_url
                        changed = True
                        cached_count += 1

            if changed:
                db.add(anime)
                cached_ids.append(anime.id)

    if cached_count > 0:
        db.info["_skip_sync_domains"] = {"catalog"}
        await db.commit()
        for a_id in cached_ids:
            try:
                trigger_auto_cache(a_id)
            except Exception:
                pass

    # Also batch-cache uncached stills in anime_images
    stills_res = await batch_cache_anime_stills(db, limit=limit)
    total_cached = cached_count + stills_res.get("cached", 0)
    total_skipped = skipped_count + stills_res.get("skipped", 0)
    total_failed = failed_count + stills_res.get("failed", 0)
    total_scanned = scanned + stills_res.get("scanned", 0)

    return {
        "scanned": total_scanned,
        "cached": total_cached,
        "skipped": total_skipped,
        "failed": total_failed,
        "message": f"Scanned {total_scanned} media assets: cached {total_cached} images/stills to storage, skipped {total_skipped} already cached.",
    }


async def batch_cache_anime_stills(
    db: AsyncSession,
    limit: int = 100,
) -> Dict[str, Any]:
    """
    Batch cache uncached AnimeImage stills to local or R2 storage.
    Ensures zero external image requests when browsing anime stills and galleries.
    """
    import hashlib
    from app.models.anime import AnimeImage

    config = await get_storage_config(db)
    provider = create_storage_provider(config)
    public_base = config.get("public_base_url")

    # Fetch uncached stills
    stmt = (
        select(AnimeImage.id, AnimeImage.anime_id, AnimeImage.image_url)
        .where(
            AnimeImage.image_url.like("http%"),
            ~AnimeImage.image_url.like("%/media/cached/%"),
        )
        .limit(limit)
    )
    res = await db.execute(stmt)
    uncached = list(res.all())

    if not uncached:
        return {"scanned": 0, "cached": 0, "skipped": 0, "failed": 0, "message": "All stills are already cached."}

    cached_count = 0
    skipped_count = 0
    failed_count = 0
    updates: List[Tuple[int, str]] = []

    async with httpx.AsyncClient(
        timeout=15.0, follow_redirects=False, verify=build_ssl_context()
    ) as http_client:
        for s_id, a_id, url in uncached:
            if is_already_cached(url, public_base):
                skipped_count += 1
                continue
            img_hash = hashlib.md5(url.encode("utf-8")).hexdigest()[:12]
            key = f"stills/{a_id}_{img_hash}.jpg"
            new_url = await cache_image_asset(url, key, provider, http_client)
            if new_url and new_url != url:
                updates.append((s_id, new_url))
                cached_count += 1
            else:
                failed_count += 1

    if updates:
        for s_id, new_u in updates:
            row = await db.get(AnimeImage, s_id)
            if row:
                row.image_url = new_u
        db.info["_skip_sync_domains"] = {"catalog"}
        await db.commit()

    return {
        "scanned": len(uncached),
        "cached": cached_count,
        "skipped": skipped_count,
        "failed": failed_count,
        "message": f"Cached {cached_count} stills, skipped {skipped_count}, failed {failed_count}.",
    }


async def auto_cache_anime_everything(anime_id: int) -> None:
    """
    Catch Everything Pipeline:
    When storage caching is enabled, downloads and backs up all media assets for an anime:
    - Large cover
    - Medium cover
    - Banner image
    - Stills / Screenshots in anime_images
    - Characters
    - Voice actors
    Updates database records with the new cached URLs (or R2 CDN URLs) so external sources
    are NEVER hit again.
    Uses short, isolated read and write transactions to prevent database lock contention.
    """
    from sqlalchemy.orm import selectinload
    from app.db.database import async_session_factory
    from app.models.character import Character, VoiceActor
    from app.models.anime import AnimeImage
    from app.models.episode import Episode

    try:
        # Step 1: Fast isolated read transaction
        async with async_session_factory() as db:
            config = await get_storage_config(db)
            if not config.get("enabled", False) or not config.get("auto_cache_on_sync", True):
                return

            provider = create_storage_provider(config)
            public_base = config.get("public_base_url")

            stmt = (
                select(Anime)
                .where(Anime.id == anime_id)
                .options(
                    selectinload(Anime.characters).selectinload(Character.voice_actors),
                    selectinload(Anime.images),
                    selectinload(Anime.episodes_list),
                )
            )
            res = await db.execute(stmt)
            anime = res.scalar_one_or_none()
            if not anime:
                return

            cover_large = anime.cover_image_large
            cover_medium = anime.cover_image_medium
            banner = anime.banner_image
            has_relations = bool(anime.relations_json)
            anilist_id = anime.anilist_id
            is_custom = anime.is_custom

            chars_to_check = [(c.id, c.image_url) for c in (anime.characters or [])[:30] if c.image_url]
            vas_to_check = []
            for c in (anime.characters or [])[:30]:
                for va in (c.voice_actors or []):
                    if va.image_url:
                        vas_to_check.append((va.id, va.image_url))

            stills_to_check = [(img.id, img.image_url) for img in (anime.images or []) if img.image_url]
            episodes_to_check = [(ep.id, ep.thumbnail_url) for ep in (anime.episodes_list or []) if ep.thumbnail_url]

        # Step 2: HTTP downloads & uploads with NO open database transaction
        anime_updates: Dict[str, Any] = {}
        char_updates: Dict[int, str] = {}
        va_updates: Dict[int, str] = {}
        still_updates: Dict[int, str] = {}
        episode_updates: Dict[int, str] = {}

        from app.services.sync.http_pool import http_pool
        from app.services.sync.request_manager import RequestPriority

        http_client = http_pool.get_client("media_cdn", timeout=15.0, follow_redirects=False)
        if True:
            # 1. Large Cover
            if cover_large and not is_already_cached(cover_large, public_base):
                key = build_versioned_object_key("covers", f"{anime_id}_large", cover_large)
                new_url = await cache_image_asset(cover_large, key, provider, http_client, priority=RequestPriority.BACKGROUND)
                if new_url and new_url != cover_large:
                    anime_updates["cover_image_large"] = new_url

            # 2. Medium Cover
            new_large = anime_updates.get("cover_image_large", cover_large)
            if cover_medium and not is_already_cached(cover_medium, public_base):
                if cover_medium == cover_large and new_large:
                    anime_updates["cover_image_medium"] = new_large
                else:
                    med_key = build_versioned_object_key("covers", f"{anime_id}_medium", cover_medium)
                    new_url = await cache_image_asset(cover_medium, med_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                    if new_url and new_url != cover_medium:
                        anime_updates["cover_image_medium"] = new_url

            # 3. Banner Image
            if banner and not is_already_cached(banner, public_base):
                banner_key = build_versioned_object_key("banners", anime_id, banner)
                new_url = await cache_image_asset(banner, banner_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                if new_url and new_url != banner:
                    anime_updates["banner_image"] = new_url

            # 4. Characters & Voice Actors
            for c_id, c_url in chars_to_check:
                if not is_already_cached(c_url, public_base):
                    c_key = build_versioned_object_key("characters", c_id, c_url)
                    new_url = await cache_image_asset(c_url, c_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                    if new_url and new_url != c_url:
                        char_updates[c_id] = new_url

            for va_id, va_url in vas_to_check:
                if not is_already_cached(va_url, public_base):
                    va_key = build_versioned_object_key("voice_actors", va_id, va_url)
                    new_url = await cache_image_asset(va_url, va_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                    if new_url and new_url != va_url:
                        va_updates[va_id] = new_url

            # 5. Stills / Screenshots in anime_images
            for s_id, s_url in stills_to_check:
                if not is_already_cached(s_url, public_base):
                    img_hash = hashlib.md5(s_url.encode("utf-8")).hexdigest()[:12]
                    s_key = f"stills/{anime_id}_{img_hash}.jpg"
                    new_url = await cache_image_asset(s_url, s_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                    if new_url and new_url != s_url:
                        still_updates[s_id] = new_url

            # 5b. Episode Thumbnails
            for ep_id, ep_thumb in episodes_to_check:
                if not is_already_cached(ep_thumb, public_base):
                    ep_key = build_versioned_object_key("episodes", ep_id, ep_thumb)
                    new_url = await cache_image_asset(ep_thumb, ep_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                    if new_url and new_url != ep_thumb:
                        episode_updates[ep_id] = new_url

            # 6. Franchise Relations
            if not has_relations and anilist_id and not is_custom:
                try:
                    import json
                    from app.services.anime_service import AnimeService
                    from app.services.sync.anilist_client import anilist_client
                    from app.services.sync.request_manager import RequestPriority
                    al_extra = await anilist_client.get_relations_and_airing(
                        anilist_id,
                        priority=RequestPriority.BACKGROUND,
                    )
                    al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                    if al_edges:
                        rels_list = AnimeService._serialize_anilist_relation_edges(al_edges)
                        for rel in rels_list:
                            rel_cover = rel.get("cover_image")
                            rel_al_id = rel.get("anilist_id")
                            if rel_cover and not is_already_cached(rel_cover, public_base):
                                rel_key = build_versioned_object_key("covers", f"rel_{rel_al_id or 'x'}", rel_cover)
                                cached_rel_cover = await cache_image_asset(rel_cover, rel_key, provider, http_client, priority=RequestPriority.BACKGROUND)
                                if cached_rel_cover:
                                    rel["cover_image"] = cached_rel_cover
                        if rels_list:
                            anime_updates["relations_json"] = json.dumps(rels_list)
                except Exception as e:
                    logger.debug("Auto-cache relations error for anime %d: %s", anime_id, e)

        # Step 3: Fast isolated write transaction (<5ms)
        if anime_updates or char_updates or va_updates or still_updates or episode_updates:
            async with async_session_factory() as db:
                if anime_updates:
                    await db.execute(update(Anime).where(Anime.id == anime_id).values(**anime_updates))
                for c_id, new_u in char_updates.items():
                    await db.execute(update(Character).where(Character.id == c_id).values(image_url=new_u))
                for va_id, new_u in va_updates.items():
                    await db.execute(update(VoiceActor).where(VoiceActor.id == va_id).values(image_url=new_u))
                for s_id, new_u in still_updates.items():
                    await db.execute(update(AnimeImage).where(AnimeImage.id == s_id).values(image_url=new_u))
                for ep_id, new_u in episode_updates.items():
                    await db.execute(update(Episode).where(Episode.id == ep_id).values(thumbnail_url=new_u))
                db.info["_skip_sync_domains"] = {"catalog"}
                await db.commit()
                logger.info("Catch-Everything successfully cached media assets for anime %d", anime_id)
    except Exception as e:
        logger.error("Error in auto_cache_anime_everything for anime %d: %s", anime_id, e)


_auto_cache_semaphore: Optional[asyncio.Semaphore] = None
_inflight_auto_cache: set[int] = set()
_auto_cache_recent: Dict[int, float] = {}


def _get_auto_cache_semaphore() -> asyncio.Semaphore:
    global _auto_cache_semaphore
    if _auto_cache_semaphore is None:
        _auto_cache_semaphore = asyncio.Semaphore(3)
    return _auto_cache_semaphore


def trigger_auto_cache(anime_id: int) -> None:
    """Schedule deduplicated, concurrency-bounded background auto-caching if event loop is running."""
    try:
        from app.config import settings
        if getattr(settings, "APP_ENV", "").lower() == "test":
            return
        import time
        now = time.monotonic()
        if anime_id in _inflight_auto_cache:
            return
        last = _auto_cache_recent.get(anime_id)
        if last is not None and (now - last) < 120.0:
            return
        if len(_auto_cache_recent) > 1024:
            cutoff = now - 120.0
            for k in [k for k, ts in _auto_cache_recent.items() if ts < cutoff][:512]:
                _auto_cache_recent.pop(k, None)

        loop = asyncio.get_running_loop()
        _inflight_auto_cache.add(anime_id)
        _auto_cache_recent[anime_id] = now

        async def _bounded() -> None:
            try:
                async with _get_auto_cache_semaphore():
                    await auto_cache_anime_everything(anime_id)
            finally:
                _inflight_auto_cache.discard(anime_id)

        loop.create_task(_bounded())
    except RuntimeError:
        pass


class StorageBackfillWorker:
    """
    Continuous background backfill worker that streams uncached anime images into configured
    R2/S3/local storage without hitting upstream RPM rate limits. Runs until 100% of catalog is shielded.
    """
    _instance: Optional["StorageBackfillWorker"] = None

    def __init__(self):
        self.is_running: bool = False
        self.status: str = "IDLE"  # IDLE, RUNNING, STOPPED, COMPLETED, ERROR
        self.total_initial: int = 0
        self.uncached_remaining: int = 0
        self.cached_count: int = 0
        self.failed_count: int = 0
        self.current_title: Optional[str] = None
        self.rpm_limit: int = 120
        self.started_at: Optional[datetime] = None
        self.last_error: Optional[str] = None
        self._stop_requested: bool = False
        self._task: Optional[asyncio.Task] = None

    @classmethod
    def get_instance(cls) -> "StorageBackfillWorker":
        if cls._instance is None:
            cls._instance = cls()
        return cls._instance

    def get_status(self) -> Dict[str, Any]:
        percent = 0.0
        if self.total_initial > 0:
            percent = round(min(100.0, max(0.0, (self.cached_count / self.total_initial) * 100.0)), 1)
        elif self.uncached_remaining == 0 and self.cached_count > 0:
            percent = 100.0

        return {
            "is_running": self.is_running,
            "status": self.status,
            "total_initial": self.total_initial,
            "uncached_remaining": self.uncached_remaining,
            "cached_count": self.cached_count,
            "failed_count": self.failed_count,
            "current_title": self.current_title,
            "percent_complete": percent,
            "rpm_limit": self.rpm_limit,
            "started_at": self.started_at,
            "last_error": self.last_error,
            "message": (
                f"Auto-backfill in progress ({self.cached_count} cached, {self.uncached_remaining} remaining)"
                if self.is_running
                else (f"Backfill {self.status.lower()}." if self.status != "IDLE" else "No active backfill job.")
            ),
        }

    def stop(self) -> None:
        self._stop_requested = True
        self.is_running = False
        self.status = "STOPPED"
        if self._task and not self._task.done():
            self._task.cancel()

    async def start(self, rpm_limit: int = 120, chunk_size: int = 20) -> Dict[str, Any]:
        if self.is_running:
            return self.get_status()

        self._stop_requested = False
        self.is_running = True
        self.status = "RUNNING"
        self.rpm_limit = max(30, min(600, rpm_limit))
        self.started_at = utc_now()
        self.cached_count = 0
        self.failed_count = 0
        self.last_error = None
        self.current_title = "Initializing continuous backfill..."

        loop = asyncio.get_running_loop()
        self._task = loop.create_task(self._run_loop(chunk_size=chunk_size))
        return self.get_status()

    async def _run_loop(self, chunk_size: int = 20) -> None:
        from app.db.database import async_session_factory
        try:
            delay_per_req_ms = int((60.0 / self.rpm_limit) * 1000)

            async with async_session_factory() as db:
                config = await get_storage_config(db)
                if not config.get("enabled", False):
                    self.status = "ERROR"
                    self.last_error = "Storage is not enabled in settings."
                    self.is_running = False
                    return

                provider = create_storage_provider(config)
                public_base = config.get("public_base_url")

                uncached_filter = [
                    and_(
                        Anime.cover_image_large.is_not(None),
                        ~Anime.cover_image_large.like("%media/cached/%"),
                        ~Anime.cover_image_large.like("%.r2.dev%"),
                        ~Anime.cover_image_large.like("%r2.cloudflarestorage.com%"),
                    ),
                    and_(
                        Anime.banner_image.is_not(None),
                        ~Anime.banner_image.like("%media/cached/%"),
                        ~Anime.banner_image.like("%.r2.dev%"),
                        ~Anime.banner_image.like("%r2.cloudflarestorage.com%"),
                    ),
                ]
                if public_base and public_base.strip():
                    uncached_filter[0] = and_(uncached_filter[0], ~Anime.cover_image_large.like(f"{public_base.strip()}%"))
                    uncached_filter[1] = and_(uncached_filter[1], ~Anime.banner_image.like(f"{public_base.strip()}%"))

                total_uncached_stmt = select(func.count(Anime.id)).where(or_(*uncached_filter))
                init_count = (await db.execute(total_uncached_stmt)).scalar() or 0
                self.total_initial = init_count
                self.uncached_remaining = init_count

            # Continuous loop until 100% of images are cached or stopped
            while self.is_running and not self._stop_requested:
                async with async_session_factory() as db:
                    config = await get_storage_config(db)
                    provider = create_storage_provider(config)
                    public_base = config.get("public_base_url")

                    uncached_filter = [
                        and_(
                            Anime.cover_image_large.is_not(None),
                            ~Anime.cover_image_large.like("%media/cached/%"),
                            ~Anime.cover_image_large.like("%.r2.dev%"),
                            ~Anime.cover_image_large.like("%r2.cloudflarestorage.com%"),
                        ),
                        and_(
                            Anime.banner_image.is_not(None),
                            ~Anime.banner_image.like("%media/cached/%"),
                            ~Anime.banner_image.like("%.r2.dev%"),
                            ~Anime.banner_image.like("%r2.cloudflarestorage.com%"),
                        ),
                    ]
                    if public_base and public_base.strip():
                        uncached_filter[0] = and_(uncached_filter[0], ~Anime.cover_image_large.like(f"{public_base.strip()}%"))
                        uncached_filter[1] = and_(uncached_filter[1], ~Anime.banner_image.like(f"{public_base.strip()}%"))

                    stmt = select(Anime).where(or_(*uncached_filter)).order_by(Anime.popularity.desc()).limit(chunk_size)
                    rows = (await db.execute(stmt)).scalars().all()

                    if not rows:
                        stills_res = await batch_cache_anime_stills(db, limit=50)
                        if stills_res.get("cached", 0) == 0:
                            self.uncached_remaining = 0
                            self.status = "COMPLETED"
                            self.is_running = False
                            self.current_title = "All catalog media assets 100% cached."
                            break

                    from app.services.sync.http_pool import http_pool
                    from app.services.sync.request_manager import RequestPriority

                    http_client = http_pool.get_client("media_cdn", timeout=15.0, follow_redirects=False)
                    if True:
                        for anime in rows:
                            if self._stop_requested or not self.is_running:
                                break
                            self.current_title = anime.title_english or anime.title_romaji
                            changed = False

                            if anime.cover_image_large and not is_already_cached(anime.cover_image_large, public_base):
                                cover_key = build_versioned_object_key("covers", f"{anime.id}_large", anime.cover_image_large)
                                new_url = await cache_image_asset(anime.cover_image_large, cover_key, provider, http_client, delay_ms=delay_per_req_ms, priority=RequestPriority.BACKGROUND)
                                if new_url and new_url != anime.cover_image_large:
                                    anime.cover_image_large = new_url
                                    changed = True
                                    self.cached_count += 1
                                elif not new_url:
                                    self.failed_count += 1

                            if anime.banner_image and not is_already_cached(anime.banner_image, public_base):
                                banner_key = build_versioned_object_key("banners", anime.id, anime.banner_image)
                                new_banner_url = await cache_image_asset(anime.banner_image, banner_key, provider, http_client, delay_ms=delay_per_req_ms, priority=RequestPriority.BACKGROUND)
                                if new_banner_url and new_banner_url != anime.banner_image:
                                    anime.banner_image = new_banner_url
                                    changed = True
                                    self.cached_count += 1

                            if changed:
                                db.add(anime)

                        db.info["_skip_sync_domains"] = {"catalog"}
                        await db.commit()

                    remaining_count = (await db.execute(total_uncached_stmt)).scalar() or 0
                    self.uncached_remaining = remaining_count
                    if remaining_count == 0:
                        self.status = "COMPLETED"
                        self.is_running = False
                        self.current_title = "All catalog media assets 100% cached."
                        break

        except asyncio.CancelledError:
            self.status = "STOPPED"
            self.is_running = False
        except Exception as e:
            logger.error("Continuous storage backfill error: %s", e)
            self.status = "ERROR"
            self.last_error = str(e)
            self.is_running = False
