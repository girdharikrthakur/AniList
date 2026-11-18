import json
import logging
from typing import Any, Dict, Optional, Tuple
import httpx
from sqlalchemy import select, or_, and_
from sqlalchemy.ext.asyncio import AsyncSession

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


async def cache_image_asset(
    source_url: str,
    object_key: str,
    provider: BaseStorageProvider,
    http_client: Optional[httpx.AsyncClient] = None,
) -> Optional[str]:
    """
    Safely cache an image to storage.
    If the asset is already in storage, SKIPS fetching from source entirely.
    """
    if not source_url or not source_url.startswith("http"):
        return None

    clean_key = object_key.lstrip("/")

    # 1. Zero-Hit Check: verify if already stored in R2 / S3
    try:
        existing = provider.head_object(clean_key)
        if existing and existing.get("content_length", 0) > 0:
            # Already in storage! Never hit external source
            return provider.get_public_url(clean_key)
    except Exception as e:
        logger.debug("Head object check for %s returned error (will attempt fetch): %s", clean_key, e)

    # 2. Fetch from source only when missing
    owns_client = False
    if http_client is None:
        http_client = httpx.AsyncClient(timeout=15.0, follow_redirects=True)
        owns_client = True

    try:
        resp = await http_client.get(source_url)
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

    return {
        "scanned": scanned,
        "cached": cached_count,
        "skipped": skipped_count,
        "failed": failed_count,
        "message": f"Scanned {scanned} anime: cached {cached_count} images to storage, skipped {skipped_count} already cached.",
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
    If caching any asset fails, the original URL is preserved safely as fallback.
    """
    import hashlib
    from sqlalchemy.orm import selectinload
    from app.db.database import async_session_factory
    from app.models.character import Character, VoiceActor
    from app.models.anime import AnimeImage

    try:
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

            changed = False
            async with httpx.AsyncClient(timeout=20.0, follow_redirects=True) as http_client:
                # 1. Large Cover
                if anime.cover_image_large and not is_already_cached(anime.cover_image_large, public_base):
                    key = f"covers/{anime.id}_large.jpg"
                    new_url = await cache_image_asset(anime.cover_image_large, key, provider, http_client)
                    if new_url and new_url != anime.cover_image_large:
                        anime.cover_image_large = new_url
                        changed = True

                # 2. Medium Cover
                if anime.cover_image_medium and not is_already_cached(anime.cover_image_medium, public_base):
                    if anime.cover_image_medium == anime.cover_image_large:
                        anime.cover_image_medium = anime.cover_image_large
                        changed = True
                    else:
                        med_key = f"covers/{anime.id}_medium.jpg"
                        new_url = await cache_image_asset(anime.cover_image_medium, med_key, provider, http_client)
                        if new_url and new_url != anime.cover_image_medium:
                            anime.cover_image_medium = new_url
                            changed = True

                # 3. Banner Image
                if anime.banner_image and not is_already_cached(anime.banner_image, public_base):
                    banner_key = f"banners/{anime.id}.jpg"
                    new_url = await cache_image_asset(anime.banner_image, banner_key, provider, http_client)
                    if new_url and new_url != anime.banner_image:
                        anime.banner_image = new_url
                        changed = True

                # 4. Characters & Voice Actors (up to 30 characters)
                for char in (anime.characters or [])[:30]:
                    if char.image_url and not is_already_cached(char.image_url, public_base):
                        c_key = f"characters/{char.id}.jpg"
                        new_url = await cache_image_asset(char.image_url, c_key, provider, http_client)
                        if new_url and new_url != char.image_url:
                            char.image_url = new_url
                            db.add(char)
                            changed = True
                    for va in (char.voice_actors or []):
                        if va.image_url and not is_already_cached(va.image_url, public_base):
                            va_key = f"voice_actors/{va.id}.jpg"
                            new_url = await cache_image_asset(va.image_url, va_key, provider, http_client)
                            if new_url and new_url != va.image_url:
                                va.image_url = new_url
                                db.add(va)
                                changed = True

                # 5. Stills / Screenshots in anime_images
                for img in (anime.images or []):
                    if img.image_url and not is_already_cached(img.image_url, public_base):
                        img_hash = hashlib.md5(img.image_url.encode("utf-8")).hexdigest()[:12]
                        s_key = f"stills/{anime.id}_{img_hash}.jpg"
                        new_url = await cache_image_asset(img.image_url, s_key, provider, http_client)
                        if new_url and new_url != img.image_url:
                            img.image_url = new_url
                            db.add(img)
                            changed = True

                # 6. Franchise Relations & Watch Order Cache
                if not anime.relations_json and anime.anilist_id and not anime.is_custom:
                    try:
                        import json
                        from app.services.sync.anilist_client import anilist_client
                        al_extra = await anilist_client.get_relations_and_airing(anime.anilist_id)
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

                                # Cache relation cover image if valid URL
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
                                anime.relations_json = json.dumps(rels_list)
                                changed = True
                    except Exception as e:
                        logger.debug("Auto-cache relations error for anime %d: %s", anime.id, e)

                if changed:
                    db.add(anime)
                    await db.commit()
                    logger.info("Catch-Everything successfully cached media assets for anime %d (%s)", anime.id, anime.title_romaji)
    except Exception as e:
        logger.error("Error in auto_cache_anime_everything for anime %d: %s", anime_id, e)


def trigger_auto_cache(anime_id: int) -> None:
    """Schedule asynchronous auto-caching of all anime assets in the background if event loop is running."""
    try:
        import asyncio
        loop = asyncio.get_running_loop()
        loop.create_task(auto_cache_anime_everything(anime_id))
    except RuntimeError:
        pass
