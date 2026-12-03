import asyncio
from datetime import datetime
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
from app.models.admin import SystemSetting
from app.models.anime import Anime
from app.services.storage.base import BaseStorageProvider
from app.services.storage.local_provider import LocalStorageProvider
from app.services.storage.s3_provider import S3StorageProvider

logger = logging.getLogger(__name__)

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
    and does not resolve to private subnets, loopbacks, link-local (cloud metadata),
    or reserved addresses (SSRF defense).
    """
    try:
        parsed = urlparse(url)
        if parsed.scheme not in ("http", "https"):
            return False
        hostname = parsed.hostname
        if not hostname or hostname in ("localhost", "0.0.0.0", "127.0.0.1", "::1"):
            return False

        # Attempt to resolve IP addresses and verify public routability
        addr_infos = socket.getaddrinfo(hostname, None)
        for _, _, _, _, sockaddr in addr_infos:
            ip_str = sockaddr[0]
            ip_obj = ipaddress.ip_address(ip_str)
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
    owns_client = False
    if http_client is None:
        http_client = httpx.AsyncClient(timeout=15.0, follow_redirects=False)
        owns_client = True

    try:
        if delay_ms > 0:
            jittered_delay = (delay_ms / 1000.0) * random.uniform(0.85, 1.15)
            await asyncio.sleep(jittered_delay)

        async def _safe_get(target_url: str) -> httpx.Response:
            current_url = target_url
            for _ in range(4):
                r = await http_client.get(current_url)
                if r.status_code in (301, 302, 303, 307, 308):
                    loc = r.headers.get("location")
                    if not loc:
                        return r
                    next_url = str(httpx.URL(current_url).join(loc))
                    if not is_safe_external_url(next_url):
                        raise ValueError(f"Blocked unsafe redirect target: {next_url}")
                    current_url = next_url
                    continue
                return r
            raise ValueError("Too many redirects while caching image")

        resp = await _safe_get(source_url)
        # Automatic backoff recovery on HTTP 429 Too Many Requests or HTTP 503
        if resp.status_code in (429, 503):
            retry_after = 3.0
            try:
                if "retry-after" in resp.headers:
                    retry_after = max(1.0, min(10.0, float(resp.headers["retry-after"])))
            except Exception:
                pass
            logger.warning("Upstream rate limit (HTTP %d) on %s. Backing off for %.1fs...", resp.status_code, source_url, retry_after)
            await asyncio.sleep(retry_after)
            resp = await _safe_get(source_url)

        if resp.status_code in (404, 410):
            _mark_dead_image_url(source_url)
            logger.info(
                "Skipping missing upstream image %s (status %d); suppressed for 6h",
                source_url,
                resp.status_code,
            )
            return None

        if resp.status_code != 200 or len(resp.content) < 100:
            logger.warning("Failed to download image from source %s (status %d)", source_url, resp.status_code)
            return None

        content_type = resp.headers.get("content-type", "image/jpeg").split(";")[0].strip()
        if not content_type.startswith("image/"):
            content_type = "image/jpeg"

        return provider.upload_bytes(
            clean_key,
            resp.content,
            content_type=content_type,
            cache_control="public, max-age=31536000, immutable",
        )
    except Exception as e:
        logger.error("Error downloading/uploading image %s -> %s: %s", source_url, clean_key, e)
        return None
    finally:
        if owns_client:
            await http_client.aclose()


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

    async with httpx.AsyncClient(timeout=15.0, follow_redirects=True) as http_client:
        for anime in rows:
            changed = False

            # Cache Large Cover
            if anime.cover_image_large:
                if not force_refresh and is_already_cached(anime.cover_image_large, public_base):
                    skipped_count += 1
                else:
                    cover_key = f"covers/{anime.id}_large.jpg"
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
                    cover_med_key = f"covers/{anime.id}_medium.jpg"
                    new_med_url = await cache_image_asset(anime.cover_image_medium, cover_med_key, provider, http_client)
                    if new_med_url and new_med_url != anime.cover_image_medium:
                        anime.cover_image_medium = new_med_url
                        changed = True

            # Cache Banner
            if anime.banner_image:
                if not force_refresh and is_already_cached(anime.banner_image, public_base):
                    skipped_count += 1
                else:
                    banner_key = f"banners/{anime.id}.jpg"
                    new_banner_url = await cache_image_asset(anime.banner_image, banner_key, provider, http_client)
                    if new_banner_url and new_banner_url != anime.banner_image:
                        anime.banner_image = new_banner_url
                        changed = True
                        cached_count += 1

            if changed:
                db.add(anime)
                cached_ids.append(anime.id)

    if cached_count > 0:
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

    async with httpx.AsyncClient(timeout=15.0, follow_redirects=True) as http_client:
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
    import hashlib
    from sqlalchemy.orm import selectinload
    from app.db.database import async_session_factory
    from app.models.character import Character, VoiceActor
    from app.models.anime import AnimeImage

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

        # Step 2: HTTP downloads & uploads with NO open database transaction
        anime_updates: Dict[str, Any] = {}
        char_updates: Dict[int, str] = {}
        va_updates: Dict[int, str] = {}
        still_updates: Dict[int, str] = {}

        async with httpx.AsyncClient(timeout=15.0, follow_redirects=True) as http_client:
            # 1. Large Cover
            if cover_large and not is_already_cached(cover_large, public_base):
                key = f"covers/{anime_id}_large.jpg"
                new_url = await cache_image_asset(cover_large, key, provider, http_client)
                if new_url and new_url != cover_large:
                    anime_updates["cover_image_large"] = new_url

            # 2. Medium Cover
            new_large = anime_updates.get("cover_image_large", cover_large)
            if cover_medium and not is_already_cached(cover_medium, public_base):
                if cover_medium == cover_large and new_large:
                    anime_updates["cover_image_medium"] = new_large
                else:
                    med_key = f"covers/{anime_id}_medium.jpg"
                    new_url = await cache_image_asset(cover_medium, med_key, provider, http_client)
                    if new_url and new_url != cover_medium:
                        anime_updates["cover_image_medium"] = new_url

            # 3. Banner Image
            if banner and not is_already_cached(banner, public_base):
                banner_key = f"banners/{anime_id}.jpg"
                new_url = await cache_image_asset(banner, banner_key, provider, http_client)
                if new_url and new_url != banner:
                    anime_updates["banner_image"] = new_url

            # 4. Characters & Voice Actors
            for c_id, c_url in chars_to_check:
                if not is_already_cached(c_url, public_base):
                    c_key = f"characters/{c_id}.jpg"
                    new_url = await cache_image_asset(c_url, c_key, provider, http_client)
                    if new_url and new_url != c_url:
                        char_updates[c_id] = new_url

            for va_id, va_url in vas_to_check:
                if not is_already_cached(va_url, public_base):
                    va_key = f"voice_actors/{va_id}.jpg"
                    new_url = await cache_image_asset(va_url, va_key, provider, http_client)
                    if new_url and new_url != va_url:
                        va_updates[va_id] = new_url

            # 5. Stills / Screenshots in anime_images
            for s_id, s_url in stills_to_check:
                if not is_already_cached(s_url, public_base):
                    img_hash = hashlib.md5(s_url.encode("utf-8")).hexdigest()[:12]
                    s_key = f"stills/{anime_id}_{img_hash}.jpg"
                    new_url = await cache_image_asset(s_url, s_key, provider, http_client)
                    if new_url and new_url != s_url:
                        still_updates[s_id] = new_url

            # 6. Franchise Relations
            if not has_relations and anilist_id and not is_custom:
                try:
                    import json
                    from app.services.sync.anilist_client import anilist_client
                    from app.services.sync.request_manager import RequestPriority
                    al_extra = await anilist_client.get_relations_and_airing(
                        anilist_id,
                        priority=RequestPriority.BACKGROUND,
                    )
                    al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
                    if al_edges:
                        rels_list = []
                        seen_k = set()
                        for edge in al_edges:
                            node = edge.get("node") or {}
                            if not node or node.get("type") not in (None, "ANIME"):
                                continue
                            t_obj = node.get("title") or {}
                            rel_title = t_obj.get("english") or t_obj.get("romaji") or "Unknown"
                            rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
                            al_id = node.get("id")
                            c_obj = node.get("coverImage") or {}
                            avg_sc = node.get("averageScore")
                            score_10 = round(avg_sc / 10.0, 1) if avg_sc else None
                            key = (rel_type.upper(), al_id or rel_title.lower())
                            if key in seen_k:
                                continue
                            seen_k.add(key)
                            upper_rel = rel_type.upper()
                            weight = -2 if "PREQUEL" in upper_rel else (-1 if "PARENT" in upper_rel else (2 if "SEQUEL" in upper_rel else (1 if "SIDE" in upper_rel or "SPIN" in upper_rel else (3 if "SUMMARY" in upper_rel or "COMPILATION" in upper_rel else 4))))
                            is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])

                            rel_cover = c_obj.get("large") or c_obj.get("medium")
                            if rel_cover and not is_already_cached(rel_cover, public_base):
                                rel_key = f"covers/rel_{al_id}.jpg"
                                cached_rel_cover = await cache_image_asset(rel_cover, rel_key, provider, http_client)
                                if cached_rel_cover:
                                    rel_cover = cached_rel_cover

                            rels_list.append({
                                "relation": rel_type,
                                "title": rel_title,
                                "anilist_id": al_id,
                                "mal_id": node.get("idMal"),
                                "type": node.get("format"),
                                "status": node.get("status"),
                                "season_year": node.get("seasonYear"),
                                "episodes": node.get("episodes"),
                                "avg_score": score_10,
                                "cover_image": rel_cover,
                                "url": f"https://anilist.co/anime/{al_id}" if al_id else None,
                                "story_order_weight": weight,
                                "is_canon": is_canon,
                            })
                        if rels_list:
                            anime_updates["relations_json"] = json.dumps(rels_list)
                except Exception as e:
                    logger.debug("Auto-cache relations error for anime %d: %s", anime_id, e)

        # Step 3: Fast isolated write transaction (<5ms)
        if anime_updates or char_updates or va_updates or still_updates:
            async with async_session_factory() as db:
                if anime_updates:
                    await db.execute(update(Anime).where(Anime.id == anime_id).values(**anime_updates))
                for c_id, new_u in char_updates.items():
                    await db.execute(update(Character).where(Character.id == c_id).values(image_url=new_u))
                for va_id, new_u in va_updates.items():
                    await db.execute(update(VoiceActor).where(VoiceActor.id == va_id).values(image_url=new_u))
                for s_id, new_u in still_updates.items():
                    await db.execute(update(AnimeImage).where(AnimeImage.id == s_id).values(image_url=new_u))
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
        self.started_at = datetime.utcnow()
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

                    async with httpx.AsyncClient(timeout=15.0, follow_redirects=True) as http_client:
                        for anime in rows:
                            if self._stop_requested or not self.is_running:
                                break
                            self.current_title = anime.title_english or anime.title_romaji
                            changed = False

                            if anime.cover_image_large and not is_already_cached(anime.cover_image_large, public_base):
                                cover_key = f"covers/{anime.id}_large.jpg"
                                new_url = await cache_image_asset(anime.cover_image_large, cover_key, provider, http_client, delay_ms=delay_per_req_ms)
                                if new_url and new_url != anime.cover_image_large:
                                    anime.cover_image_large = new_url
                                    changed = True
                                    self.cached_count += 1
                                elif not new_url:
                                    self.failed_count += 1

                            if anime.banner_image and not is_already_cached(anime.banner_image, public_base):
                                banner_key = f"banners/{anime.id}.jpg"
                                new_banner_url = await cache_image_asset(anime.banner_image, banner_key, provider, http_client, delay_ms=delay_per_req_ms)
                                if new_banner_url and new_banner_url != anime.banner_image:
                                    anime.banner_image = new_banner_url
                                    changed = True
                                    self.cached_count += 1

                            if changed:
                                db.add(anime)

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
