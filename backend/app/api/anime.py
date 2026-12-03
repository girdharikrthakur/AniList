import asyncio
import datetime
import hashlib
import json
import logging
import re
from typing import Annotated, Any, List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status
from sqlalchemy import func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession
from app.config import settings
from app.core.cache import cache_service
from app.core.network import extract_client_ip
from app.core.rate_limit import rate_limit_dependency
from app.db.database import async_session_factory, get_db, get_read_db
from app.dependencies import get_current_user, get_current_user_optional, require_permission
from app.models.admin import SystemSetting
from app.models.anime import Anime, AnimeImage
from app.models.episode import EpisodeNote
from app.models.user import User
from app.models.watchlist import Watchlist
from app.services.audio_streaming_service import AudioStreamingService
from app.services.sync_version_service import SyncVersionService
from app.schemas.anime import (
    AiringScheduleItem,
    AnimeAudioTrackBulkUpsert,
    AnimeAudioTrackResponse,
    AnimeComparisonItem,
    AnimeComparisonResponse,
    AnimeDetailResponse,
    AnimeImageResponse,
    AnimeJourneyReceipt,
    AnimeListItem,
    AnimePagination,
    AnimeRelationItem,
    CanonBreakdownSummary,
    DiscoverBundleResponse,
    EpisodeNoteResponse,
    EpisodeNoteUpsert,
    EpisodeRatingUpsert,
    EpisodeResponse,
    GenreCountItem,
    HeroSlideItem,
    MangaContinuationUpsert,
    NextAiringEpisodeItem,
    SeiyuuCharacterRole,
    SeiyuuConstellationNode,
    SeiyuuConstellationResponse,
    StreamingLinkBulkUpsert,
    StreamingLinkResponse,
    TagCountItem,
    ThemeSongsItem,
    TopByYearGroup,
    UpcomingBundleResponse,
)
from app.schemas.rating import AniTrackRatingResponse, AniTrackRatingSubmit
from app.services.admin_service import AdminService
from app.services.anime_service import AnimeService
from app.services.sync.anilist_client import anilist_client
from app.services.sync.imdb_client import imdb_client
from app.services.sync.jikan_client import jikan_client
from app.services.sync.kitsu_client import kitsu_client
from app.services.sync.request_manager import upstream_request_manager

router = APIRouter(prefix="/anime", tags=["Anime"])

_PUBLIC_CATALOG_CACHE = "public, max-age=60, must-revalidate"
logger = logging.getLogger("anitrack.anime")


def _matches_if_none_match(header_val: Optional[str], current_etag: str) -> bool:
    if not header_val:
        return False
    raw = header_val.strip()
    if raw == "*":
        return True
    target_core = current_etag.strip()
    if target_core.startswith("W/"):
        target_core = target_core[2:].strip()
    for candidate in raw.split(","):
        token = candidate.strip()
        if token.startswith("W/"):
            token = token[2:].strip()
        if token == target_core:
            return True
    return False


def _serialize_etag_seed(payload_key: str, content: Any = None) -> bytes:
    if content is None:
        catalog_ver = SyncVersionService.get_cached_catalog_timestamp() or ""
        return f"{payload_key}:{catalog_ver}".encode("utf-8")
    if isinstance(content, (bytes, bytearray)):
        return bytes(content)
    if isinstance(content, str):
        return content.encode("utf-8")
    if hasattr(content, "model_dump_json"):
        return content.model_dump_json().encode("utf-8")
    if isinstance(content, list):
        normalized = [x.model_dump(mode="json") if hasattr(x, "model_dump") else x for x in content]
        return json.dumps(normalized, sort_keys=True, default=str, separators=(",", ":")).encode("utf-8")
    return json.dumps(content, sort_keys=True, default=str, separators=(",", ":")).encode("utf-8")


def check_etag_and_set_cache_headers(
    response: Response,
    payload_key: str,
    request: Optional[Request] = None,
    max_age: int = 60,
    stale_while_revalidate: Optional[int] = None,
    content: Any = None,
) -> Optional[Response]:
    """Set Cache-Control and content/version-derived ETag headers; return 304 if If-None-Match matches."""
    seed = _serialize_etag_seed(payload_key, content=content)
    etag = f'"{hashlib.sha256(seed).hexdigest()[:16]}"'
    cache_control = f"public, max-age={max_age}"
    if stale_while_revalidate:
        cache_control += f", stale-while-revalidate={stale_while_revalidate}"
    else:
        cache_control += ", must-revalidate"

    response.headers["Cache-Control"] = cache_control
    response.headers["ETag"] = etag

    if request is not None and _matches_if_none_match(request.headers.get("if-none-match"), etag):
        return Response(
            status_code=status.HTTP_304_NOT_MODIFIED,
            headers={"ETag": etag, "Cache-Control": cache_control},
        )
    return None


def _set_public_cache_headers(response: Response, payload_key: str, content: Any = None) -> None:
    check_etag_and_set_cache_headers(response, payload_key, content=content)


@router.get("/discover-bundle", response_model=DiscoverBundleResponse)
async def get_discover_bundle(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    season: str = Query("FALL", description="SPRING, SUMMER, FALL, WINTER"),
    year: int = Query(2024, ge=1960, le=2100),
    filter_18_plus: bool = Query(True, description="Filter out adult 18+ content"),
):
    """Single aggregated cold-start payload combining all Discover sections (Redis-cached)."""
    cache_key = f"catalog:discover_bundle:{season.upper()}:{year}:f18_{filter_18_plus}"

    async def _build_bundle() -> dict:
        def _normalize_franchise(title: Optional[str]) -> str:
            if not title:
                return ""
            t = title.strip().lower()
            t = re.sub(
                r'[:\-–—]\s*(season\s*\d+|part\s*\d+|the final.*|shippuuden|shippuden|sennen kessen.*|2nd season|3rd season|4th season|second season|.*arc|.*stage|the movie.*|edgerunners.*)',
                '',
                t,
                flags=re.IGNORECASE,
            )
            t = re.sub(
                r'\s+(season\s*\d+|\d+(st|nd|rd|th)\s+season|second\s+season|\bii\b|\biii\b|\biv\b|\bv\b|\b\d+\b)$',
                '',
                t,
                flags=re.IGNORECASE,
            )
            return t.strip()

        def _dedupe_anime(items, max_len: Optional[int] = 14):
            seen_franchises = set()
            out = []
            for item in items:
                title = item.title_english or item.title_romaji or ""
                f_key = _normalize_franchise(title)
                if f_key and f_key in seen_franchises:
                    continue
                if f_key:
                    seen_franchises.add(f_key)
                out.append(item)
                if max_len is not None and len(out) >= max_len:
                    break
            return out

        # Read dynamic Discover rails configuration BEFORE querying so disabled/unlimited rails are honored
        rails_config = None
        try:
            rails_row = (
                await db.execute(
                    select(SystemSetting.value_json).where(SystemSetting.key == "discover_rails_config")
                )
            ).scalar_one_or_none()
            if rails_row:
                rails_config = json.loads(rails_row)
        except Exception:
            rails_config = None

        rail_map = {r["id"]: r for r in rails_config} if isinstance(rails_config, list) else {}

        def _is_enabled(rail_id: str) -> bool:
            if rail_id in rail_map:
                return bool(rail_map[rail_id].get("enabled", True))
            return True

        def _is_unlimited(rail_id: str) -> bool:
            if rail_id in rail_map:
                spec = rail_map[rail_id]
                lim = spec.get("limit")
                return bool(spec.get("unlimited", False)) or (isinstance(lim, int) and lim <= 0)
            return False

        def _get_limit(rail_id: str, default: int) -> int:
            if rail_id in rail_map:
                lim = rail_map[rail_id].get("limit")
                if isinstance(lim, int) and lim > 0:
                    return lim
            return default

        featured = await AnimeService.get_featured(db=db, filter_18_plus=filter_18_plus)

        # Bound initial Discover rail payloads so cold boot stays fast (<250 KB) while
        # preserving rails_config unlimited flags for client-side horizontal pagination.
        _BUNDLE_RAIL_CAP = 25
        _BUNDLE_FETCH_WINDOW = 40
        _BUNDLE_ONLINE_TIMEOUT_S = 3.0

        def _should_stay_local() -> bool:
            if getattr(settings, "APP_ENV", "").lower() == "test":
                return False
            return upstream_request_manager.is_source_congested("anilist")

        if _is_enabled("trending"):
            t_unlim = _is_unlimited("trending")
            t_lim = _get_limit("trending", 15)
            t_cap = _BUNDLE_RAIL_CAP if t_unlim else min(t_lim, _BUNDLE_RAIL_CAP)
            trending = await AnimeService.get_trending(
                db=db,
                page=1,
                per_page=min(_BUNDLE_FETCH_WINDOW, t_cap * 2) if t_unlim else t_cap,
                filter_18_plus=filter_18_plus,
                local_only=_should_stay_local(),
                unlimited=False,
                online_timeout=_BUNDLE_ONLINE_TIMEOUT_S,
            )
            trending_out = _dedupe_anime(trending, max_len=t_cap)
        else:
            trending_out = []

        if _is_enabled("seasonal"):
            s_unlim = _is_unlimited("seasonal")
            s_lim = _get_limit("seasonal", 15)
            s_cap = _BUNDLE_RAIL_CAP if s_unlim else min(s_lim, _BUNDLE_RAIL_CAP)
            seasonal = await AnimeService.get_seasonal(
                db=db,
                season=season,
                year=year,
                page=1,
                per_page=min(_BUNDLE_FETCH_WINDOW, s_cap * 2) if s_unlim else s_cap,
                filter_18_plus=filter_18_plus,
                local_only=_should_stay_local(),
                unlimited=False,
                online_timeout=_BUNDLE_ONLINE_TIMEOUT_S,
            )
            seasonal_out = _dedupe_anime(seasonal, max_len=s_cap)
        else:
            seasonal_out = []

        async def _load_builtin_list_rail(rail_id: str, *, default_lim: int, genre: Optional[str] = None, sort: str = "popularity"):
            if not _is_enabled(rail_id):
                return []
            r_unlim = _is_unlimited(rail_id)
            r_lim = _get_limit(rail_id, default_lim)
            r_cap = _BUNDLE_RAIL_CAP if r_unlim else min(r_lim, _BUNDLE_RAIL_CAP)
            res_page = await AnimeService.list_anime(
                db=db,
                page=1,
                per_page=min(_BUNDLE_FETCH_WINDOW, r_cap * 2) if r_unlim else r_cap,
                genre=genre,
                sort=sort,
                filter_18_plus=filter_18_plus,
                local_only=_should_stay_local(),
                unlimited=False,
                online_timeout=_BUNDLE_ONLINE_TIMEOUT_S,
                skip_count=True,
            )
            return _dedupe_anime(res_page.items, max_len=r_cap)

        bundle_kwargs = {
            "featured": featured,
            "trending": trending_out,
            "seasonal": seasonal_out,
            "action": await _load_builtin_list_rail("action", default_lim=20, genre="Action"),
            "romance": await _load_builtin_list_rail("romance", default_lim=20, genre="Romance"),
            "slice_of_life": await _load_builtin_list_rail("slice_of_life", default_lim=20, genre="Slice of Life"),
            "psychological": await _load_builtin_list_rail("psychological", default_lim=20, genre="Psychological"),
            "sci_fi": await _load_builtin_list_rail("sci_fi", default_lim=20, genre="Sci-Fi"),
            "top_rated": await _load_builtin_list_rail("top_rated", default_lim=25, sort="score"),
        }

        # Query any custom genre rails defined in rails_config
        dynamic_rails = {}
        for r_id, r_spec in rail_map.items():
            if r_id not in bundle_kwargs and r_spec.get("enabled", True) and r_spec.get("type") == "genre" and (r_spec.get("genre") or r_spec.get("tags")):
                try:
                    limit_cnt = r_spec.get("limit", 20)
                    is_unlimited = bool(r_spec.get("unlimited", False)) or (isinstance(limit_cnt, int) and limit_cnt <= 0)
                    c_cap = _BUNDLE_RAIL_CAP if is_unlimited else min(limit_cnt, _BUNDLE_RAIL_CAP)
                    fetch_limit = min(_BUNDLE_FETCH_WINDOW, c_cap * 2) if is_unlimited else c_cap
                    custom_items = await AnimeService.list_anime(
                        db=db,
                        page=1,
                        per_page=fetch_limit,
                        genre=r_spec.get("genre"),
                        tags=r_spec.get("tags"),
                        sort=r_spec.get("sort", "popularity"),
                        filter_18_plus=filter_18_plus,
                        local_only=_should_stay_local(),
                        unlimited=False,
                        online_timeout=_BUNDLE_ONLINE_TIMEOUT_S,
                        skip_count=True,
                    )
                    deduped_custom = _dedupe_anime(custom_items.items, max_len=c_cap)
                    dynamic_rails[r_id] = deduped_custom
                except Exception:
                    pass

        bundle_kwargs["rails_config"] = rails_config or []
        bundle_kwargs["dynamic_rails"] = dynamic_rails

        try:
            podium_group = await AnimeService.get_top_by_year(db=db, year_or_era="2026")
            bundle_kwargs["podium_2026"] = podium_group.items
        except Exception:
            bundle_kwargs["podium_2026"] = []

        try:
            upcoming_page = await AnimeService.list_anime(
                db=db,
                page=1,
                per_page=8,
                status="NOT_YET_RELEASED",
                sort="popularity",
                filter_18_plus=filter_18_plus,
                local_only=True,
                unlimited=False,
                skip_count=True,
            )
            bundle_kwargs["upcoming_preview"] = _dedupe_anime(upcoming_page.items, max_len=3)
        except Exception:
            bundle_kwargs["upcoming_preview"] = []

        try:
            flags_resp = await AdminService.get_public_flags(db)
            bundle_kwargs["public_flags"] = flags_resp.flags
            bundle_kwargs["public_flags_updated_at"] = flags_resp.updated_at
        except Exception:
            bundle_kwargs["public_flags"] = None
            bundle_kwargs["public_flags_updated_at"] = None

        bundle = DiscoverBundleResponse(**bundle_kwargs)
        return bundle.model_dump(mode="json")

    data = await cache_service.get_or_set_singleflight(cache_key, ttl_seconds=300, factory=_build_bundle)
    _set_public_cache_headers(response, cache_key, content=data)
    return data


@router.get("/upcoming", response_model=UpcomingBundleResponse)
async def get_upcoming_bundle(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    filter_18_plus: bool = Query(True, description="Filter explicit 18+ anime"),
    force_refresh: bool = Query(False, description="Bypass cache and trigger live sync of upcoming titles from AniList"),
):
    """Aggregated upcoming anime bundle with spotlight hero slides and discovery rails."""
    cache_key = f"catalog:upcoming_bundle:f18={filter_18_plus}"

    async def _build():
        b = await AnimeService.get_upcoming_bundle(
            db=db,
            force_refresh=force_refresh,
            filter_18_plus=filter_18_plus,
        )
        return b.model_dump(mode="json")

    if force_refresh:
        cooldown_key = f"rl:upcoming_force_refresh:{extract_client_ip(request)}"
        if await cache_service.get_raw(cooldown_key):
            force_refresh = False
            data = await cache_service.get_or_set_singleflight(cache_key, ttl_seconds=1800, factory=_build)
        else:
            await cache_service.set_raw(cooldown_key, "1", ttl_seconds=60)
            await cache_service.delete("catalog:upcoming_bundle:f18=True")
            await cache_service.delete("catalog:upcoming_bundle:f18=False")
            await cache_service.delete("catalog:upcoming_bundle")
            data = await _build()
    else:
        data = await cache_service.get_or_set_singleflight(cache_key, ttl_seconds=1800, factory=_build)

    _set_public_cache_headers(response, cache_key, content=data)
    return data


@router.get("", response_model=AnimePagination)
async def list_anime(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=0, le=500, description="Items per page (0 = unlimited local DB only)"),
    status: Optional[str] = Query(None, description="RELEASING, FINISHED, NOT_YET_RELEASED"),
    format: Optional[str] = Query(None, description="TV, MOVIE, OVA, ONA, SPECIAL"),
    season: Optional[str] = Query(None, description="SPRING, SUMMER, FALL, WINTER"),
    season_year: Optional[int] = Query(None, description="e.g. 2024"),
    genre: Optional[str] = Query(None, description="Action, Romance, etc."),
    tags: Optional[str] = Query(None, description="Comma-separated tags or keywords (e.g. Reincarnation, Magic)"),
    sort: str = Query("popularity", description="popularity, score, trending"),
    filter_18_plus: bool = Query(True, description="Filter out 18+ adult and mature content"),
    local_only: bool = Query(False, description="Fetch strictly from local DB without calling AniList"),
):
    """Browse catalog of anime from local database with filters."""
    is_unlimited = per_page == 0
    is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
    effective_local_only = bool(
        local_only or (not is_test_env and upstream_request_manager.is_source_congested("anilist"))
    )
    result = await AnimeService.list_anime(
        db=db,
        page=page,
        per_page=per_page,
        status=status,
        format=format,
        season=season,
        season_year=season_year,
        genre=genre,
        tags=tags,
        sort=sort,
        filter_18_plus=filter_18_plus,
        local_only=effective_local_only,
        unlimited=is_unlimited,
        online_timeout=3.0,
    )
    _set_public_cache_headers(
        response,
        f"list:{page}:{per_page}:{status}:{format}:{season}:{season_year}:{genre}:{tags}:{sort}:{filter_18_plus}:{local_only}",
        content=result,
    )
    return result


@router.get("/trending", response_model=List[AnimeListItem])
async def get_trending_anime(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
    filter_18_plus: bool = Query(True, description="Filter out 18+ adult content"),
):
    """Get trending anime. Automatically cached and enriched from AniList."""
    cache_key = f"catalog:trending:{page}:{per_page}:{filter_18_plus}"
    is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=120,
        factory=lambda: _dump_list(
            AnimeService.get_trending(
                db=db,
                page=page,
                per_page=per_page,
                filter_18_plus=filter_18_plus,
                local_only=not is_test_env and upstream_request_manager.is_source_congested("anilist"),
                online_timeout=3.0,
            )
        ),
    )
    _set_public_cache_headers(response, cache_key, content=data)
    return data


@router.get("/seasonal", response_model=List[AnimeListItem])
async def get_seasonal_anime(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    season: str = Query(..., description="SPRING, SUMMER, FALL, WINTER"),
    year: int = Query(..., description="e.g. 2024"),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
    filter_18_plus: bool = Query(True, description="Filter out 18+ adult content"),
):
    """Get anime for a specific season and year."""
    cache_key = f"catalog:seasonal:{season.upper()}:{year}:{page}:{per_page}:{filter_18_plus}"
    is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=180,
        factory=lambda: _dump_list(
            AnimeService.get_seasonal(
                db=db,
                season=season,
                year=year,
                page=page,
                per_page=per_page,
                filter_18_plus=filter_18_plus,
                local_only=not is_test_env and upstream_request_manager.is_source_congested("anilist"),
                online_timeout=3.0,
            )
        ),
    )
    _set_public_cache_headers(response, cache_key, content=data)
    return data


@router.get("/featured", response_model=List[HeroSlideItem])
async def get_featured_anime(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    filter_18_plus: bool = Query(True, description="Filter out adult 18+ content"),
):
    """Get curated hero slideshow anime (trending, highest rated, new episode, latest)."""
    cache_key = f"catalog:featured:f18_{filter_18_plus}"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=120,
        factory=lambda: _dump_list(AnimeService.get_featured(db=db, filter_18_plus=filter_18_plus)),
    )
    _set_public_cache_headers(response, cache_key, content=data)
    return data


@router.get("/schedule", response_model=List[AiringScheduleItem])
async def get_airing_schedule(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    day_offset: int = Query(0, ge=-7, le=7, description="Offset in days from today (0=today, 1=tomorrow)"),
    tz_offset_min: int = Query(0, ge=-720, le=840, description="Client timezone offset from UTC in minutes"),
    watching_only: bool = Query(False, description="Only return anime on the authenticated user's Watching list"),
    dubbed_only: bool = Query(False, description="Only return anime with non-Japanese regional dub audio"),
    audio_language: Optional[str] = Query(None, max_length=40, description="Filter by specific audio language e.g. Hindi"),
):
    """Get timezone-aware airing schedule with optional Watching-only and Dubbed-only filters."""
    if watching_only:
        response.headers["Cache-Control"] = "private, no-store"
        return await _dump_list(
            AnimeService.get_airing_schedule(
                db=db,
                day_offset=day_offset,
                tz_offset_min=tz_offset_min,
                watching_only=True,
                dubbed_only=dubbed_only,
                audio_language=audio_language,
                user_id=current_user.id if current_user else None,
            )
        )

    lang_key = (audio_language or "all").strip().lower()
    cache_key = f"catalog:schedule:{day_offset}:tz{tz_offset_min}:dub{dubbed_only}:{lang_key}"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=180,
        factory=lambda: _dump_list(
            AnimeService.get_airing_schedule(
                db=db,
                day_offset=day_offset,
                tz_offset_min=tz_offset_min,
                watching_only=False,
                dubbed_only=dubbed_only,
                audio_language=audio_language,
            )
        ),
    )
    _set_public_cache_headers(response, cache_key, content=data)
    return data


@router.get("/genres", response_model=List[GenreCountItem])
async def get_catalog_genres(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Get all catalog genres with anime counts."""
    cache_key = "catalog:genres"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=300,
        factory=lambda: _dump_list(AnimeService.get_genres(db=db)),
    )
    cached_304 = check_etag_and_set_cache_headers(
        response, cache_key, request=request, max_age=300, stale_while_revalidate=86400, content=data
    )
    if cached_304:
        return cached_304
    return data


@router.get("/tags", response_model=List[TagCountItem])
async def get_catalog_tags(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    limit: int = Query(50, ge=5, le=200),
    category: Optional[str] = Query(None, max_length=100),
):
    """Get anime trope/narrative tags enriched with AniList MediaTagCollection categories & descriptions."""
    cache_key = f"catalog:tags:{limit}:{category or 'all'}"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=300,
        factory=lambda: _dump_list(AnimeService.get_tags(db=db, limit=limit, category=category)),
    )
    cached_304 = check_etag_and_set_cache_headers(
        response, cache_key, request=request, max_age=300, stale_while_revalidate=86400, content=data
    )
    if cached_304:
        return cached_304
    return data


@router.post("/tags/sync")
async def sync_catalog_tag_taxonomy(
    _actor: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Sync canonical micro-trope categories and descriptions from AniList MediaTagCollection."""
    updated = await AnimeService.sync_tag_definitions(db)
    await cache_service.delete_prefix("catalog:tags:")
    return {"synced_count": updated}


@router.get("/top-by-year", response_model=TopByYearGroup)
async def get_top_by_year(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    year: str = Query("2026", description="Year e.g. '2026', '2025', '2024', or era '2010s', 'Classics'"),
):
    """Get top 3 podium anime for a specific year or era."""
    cache_key = f"catalog:top_by_year:{year}"
    data = await cache_service.get_or_set_singleflight(
        cache_key,
        ttl_seconds=300,
        factory=lambda: _dump_item(AnimeService.get_top_by_year(db=db, year_or_era=year)),
    )
    _set_public_cache_headers(response, cache_key, content=data)
    return data


async def _dump_list(coro) -> list:
    items = await coro
    return [
        item.model_dump(mode="json") if hasattr(item, "model_dump") else item
        for item in items
    ]


async def _dump_item(coro) -> Any:
    item = await coro
    return item.model_dump(mode="json") if hasattr(item, "model_dump") else item


@router.get("/{id}/anitrack-rating", response_model=AniTrackRatingResponse)
async def get_anitrack_rating(
    id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Get AniTrack community 10-star rating and the optional current user's rating."""
    user_id = current_user.id if current_user else None
    return await AnimeService.get_anitrack_rating(db=db, anime_id=id, user_id=user_id)


@router.post("/{id}/anitrack-rating", response_model=AniTrackRatingResponse)
async def set_anitrack_rating(
    id: int,
    payload: AniTrackRatingSubmit,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Rate an anime from 1 to 10 stars on AniTrack. Requires signed-in account."""
    return await AnimeService.set_anitrack_rating(
        db=db, anime_id=id, user_id=current_user.id, rating=payload.rating
    )


@router.delete("/{id}/anitrack-rating", response_model=AniTrackRatingResponse)
async def delete_anitrack_rating(
    id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[User, Depends(get_current_user)],
):
    """Remove current user's rating for an anime. Requires signed-in account."""
    return await AnimeService.delete_anitrack_rating(
        db=db, anime_id=id, user_id=current_user.id
    )


@router.get("/{id}/images", response_model=List[AnimeImageResponse])
async def get_anime_images(
    id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Get all stored & custom images for an anime."""
    stmt = (
        select(AnimeImage)
        .where(AnimeImage.anime_id == id)
        .order_by(AnimeImage.is_custom.desc(), AnimeImage.created_at.desc())
    )
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def _persist_discovered_metadata_bg(
    anime_id: int,
    updates: dict[str, Any],
) -> None:
    """Persist newly discovered IMDb/banner metadata outside the read request transaction."""
    if not updates:
        return
    try:
        async with async_session_factory() as session:
            await session.execute(
                update(Anime)
                .where(Anime.id == anime_id)
                .values(**updates)
            )
            await session.commit()
            await SyncVersionService.bump_domains(session, ["catalog"])
    except Exception:
        pass


async def _persist_discovered_images_bg(
    anime_id: int,
    images: List[dict],
) -> None:
    """Persist newly discovered external screenshots into anime_images table after caching locally."""
    if not images:
        return
    try:
        from app.services.storage.manager import (
            get_storage_config,
            create_storage_provider,
            cache_image_asset,
            is_already_cached,
        )
        import hashlib
        import httpx

        async with async_session_factory() as session:
            config = await get_storage_config(session)
            provider = create_storage_provider(config)
            public_base = config.get("public_base_url")

            existing_res = await session.execute(
                select(AnimeImage.image_url).where(AnimeImage.anime_id == anime_id)
            )
            existing_urls = set(existing_res.scalars().all())

        to_add = []
        async with httpx.AsyncClient(timeout=15.0, follow_redirects=True) as http_client:
            for img in images:
                raw_url = (img.get("image_url") or "").strip()
                if not raw_url or raw_url in existing_urls:
                    continue

                final_url = raw_url
                if not is_already_cached(raw_url, public_base):
                    img_hash = hashlib.md5(raw_url.encode("utf-8")).hexdigest()[:12]
                    s_key = f"stills/{anime_id}_{img_hash}.jpg"
                    cached_url = await cache_image_asset(raw_url, s_key, provider, http_client)
                    if cached_url:
                        final_url = cached_url

                if final_url not in existing_urls:
                    existing_urls.add(final_url)
                    to_add.append(
                        AnimeImage(
                            anime_id=anime_id,
                            image_url=final_url,
                            image_type=img.get("image_type", "screenshot"),
                            source=img.get("source", "external"),
                            caption=img.get("caption"),
                            is_custom=False,
                        )
                    )

        if to_add:
            async with async_session_factory() as session:
                session.add_all(to_add)
                await session.commit()
    except Exception as e:
        logger.warning(f"Failed background images persistence for anime {anime_id}: {e}")


async def _persist_themes_bg(
    anime_id: int,
    themes: dict,
) -> None:
    """Persist newly discovered OP/ED themes into anime.themes_json so Jikan is never hit again."""
    if not themes:
        return
    try:
        import json
        async with async_session_factory() as session:
            stmt = select(Anime).where(Anime.id == anime_id)
            res = await session.execute(stmt)
            target_anime = res.scalar_one_or_none()
            if target_anime and target_anime.themes_json is None:
                target_anime.themes_json = json.dumps(themes)
                await session.commit()
    except Exception as e:
        logger.warning(f"Failed background themes persistence for anime {anime_id}: {e}")


async def _persist_relations_bg(
    anime_id: int,
    relations: List[dict],
) -> None:
    """Persist newly discovered franchise relations into anime.relations_json so external hits are never repeated."""
    if not relations:
        return
    try:
        import json
        async with async_session_factory() as session:
            stmt = select(Anime).where(Anime.id == anime_id)
            res = await session.execute(stmt)
            target_anime = res.scalar_one_or_none()
            if target_anime and not target_anime.relations_json:
                target_anime.relations_json = json.dumps(relations)
                await session.commit()
                from app.services.storage.manager import trigger_auto_cache
                trigger_auto_cache(anime_id)
    except Exception as e:
        logger.warning(f"Failed background relations persistence for anime {anime_id}: {e}")


async def _format_anime_detail_response(
    anime: Any, db: AsyncSession, bypass_ext_cache: bool = False
) -> AnimeDetailResponse:
    # Ensure official Hindi dub data is enriched if available (skip if already checked in get_anime_by_id)
    if not getattr(anime, "_hindi_checked", False):
        try:
            from app.services.hindi_dub_service import HindiDubService
            await HindiDubService.enrich_anime(db, anime)
        except Exception:
            pass

    # Audio availability derived strictly from verified DB audio_tracks, VA records, and link metadata
    available_languages = AudioStreamingService.resolve_available_languages(anime)
    audio_tracks = [
        AnimeAudioTrackResponse.model_validate(tr)
        for tr in (getattr(anime, "audio_tracks", []) or [])
    ]

    # Zero-External-Hit Pre-Check: Inspect SQLite state
    persisted_images = getattr(anime, "images", []) or []
    persisted_urls = {img.image_url for img in persisted_images if img.image_url}

    is_test_env = getattr(settings, "APP_ENV", "").lower() == "test"
    has_stored_screenshots = len([img for img in persisted_images if getattr(img, 'image_type', None) in ('screenshot', 'still') or not getattr(img, 'image_type', None)]) >= 3
    has_stored_relations = anime.relations_json is not None
    has_stored_themes = anime.themes_json is not None or (not is_test_env and not jikan_client.is_enabled)
    has_stored_imdb = anime.imdb_rating is not None or bool(anime.imdb_id)
    has_stored_banner = bool(anime.banner_image) and "1535-4r8eWht4jL1j" not in anime.banner_image

    # Strict 7-day weekly database cache policy:
    # If the anime was fetched within the last 7 days, skip ALL external API calls and serve 100% from DB
    is_weekly_fresh = (
        anime.fetched_at is not None
        and (datetime.datetime.utcnow() - anime.fetched_at) < datetime.timedelta(days=7)
    )

    skip_all_external = (
        not bypass_ext_cache
        and (
            anime.is_custom
            or is_weekly_fresh
            or (
                not is_test_env
                and bool(anime.cover_image_large)
                and "lawMgsuXDxIC" not in anime.cover_image_large
            )
            or (
                has_stored_screenshots
                and has_stored_relations
                and has_stored_themes
                and has_stored_imdb
                and has_stored_banner
            )
        )
    )

    ext_cache_key = f"anime_ext:{anime.id}"
    if bypass_ext_cache:
        await cache_service.delete(ext_cache_key)

    if skip_all_external:
        ext = {}
    else:
        async def _fetch_external_enrichment() -> dict:
            async def _safe_fetch_pics():
                if not anime.mal_id or has_stored_screenshots:
                    return []
                try:
                    return await asyncio.wait_for(jikan_client.get_pictures(anime.mal_id), timeout=2.5)
                except Exception:
                    return []

            async def _safe_fetch_rels():
                if not anime.mal_id or has_stored_relations:
                    return []
                try:
                    return await asyncio.wait_for(jikan_client.get_relations(anime.mal_id), timeout=2.5)
                except Exception:
                    return []

            async def _safe_fetch_kitsu_info():
                if has_stored_banner and anime.cover_image_large and getattr(anime, "age_rating", None):
                    return None
                try:
                    return await asyncio.wait_for(kitsu_client.get_anime_info(anime.title_romaji), timeout=2.5)
                except Exception:
                    return None

            async def _safe_fetch_kitsu_shots():
                if has_stored_screenshots:
                    return []
                try:
                    return await asyncio.wait_for(kitsu_client.get_screenshots(anime.title_romaji), timeout=3.0)
                except Exception:
                    return []

            async def _safe_fetch_imdb():
                if has_stored_imdb and has_stored_screenshots:
                    return {"imdb_id": anime.imdb_id, "imdb_rating": anime.imdb_rating, "imdb_votes": anime.imdb_votes, "stills": []}
                try:
                    search_title = anime.title_english or anime.title_romaji
                    return await asyncio.wait_for(imdb_client.get_imdb_details(search_title, anime.season_year), timeout=3.0)
                except Exception:
                    return {"imdb_id": None, "imdb_rating": None, "imdb_votes": None, "stills": []}

            async def _safe_fetch_al_relations_airing():
                if not anime.anilist_id or (has_stored_relations and anime.status != "RELEASING"):
                    return {}
                try:
                    return await asyncio.wait_for(anilist_client.get_relations_and_airing(anime.anilist_id), timeout=2.5)
                except Exception:
                    return {}

            async def _safe_fetch_themes():
                if not anime.mal_id or has_stored_themes:
                    return {"openings": [], "endings": []}
                try:
                    return await asyncio.wait_for(jikan_client.get_themes(anime.mal_id), timeout=2.5)
                except Exception:
                    return {"openings": [], "endings": []}

            j_pics, raw_relations, k_info, k_shots, imdb_info, al_extra, j_themes = await asyncio.gather(
                _safe_fetch_pics(),
                _safe_fetch_rels(),
                _safe_fetch_kitsu_info(),
                _safe_fetch_kitsu_shots(),
                _safe_fetch_imdb(),
                _safe_fetch_al_relations_airing(),
                _safe_fetch_themes(),
            )
            return {
                "j_pics": j_pics,
                "raw_relations": raw_relations,
                "k_info": k_info,
                "k_shots": k_shots,
                "imdb_info": imdb_info,
                "al_extra": al_extra,
                "j_themes": j_themes,
            }

        ext = await cache_service.get_or_set_singleflight(
            ext_cache_key, ttl_seconds=3600, factory=_fetch_external_enrichment
        )
    j_pics = ext.get("j_pics") or []
    raw_relations = ext.get("raw_relations") or []
    k_info = ext.get("k_info")
    k_shots = ext.get("k_shots") or []
    imdb_info = ext.get("imdb_info") or {}
    al_extra = ext.get("al_extra") or {}
    j_themes = ext.get("j_themes") or {"openings": [], "endings": []}

    # Do not poison the 1-hour external cache if every upstream source returned empty (transient outage)
    has_ext_data = any([
        j_pics,
        raw_relations,
        k_info,
        k_shots,
        imdb_info.get("imdb_id"),
        imdb_info.get("imdb_rating") is not None,
        imdb_info.get("stills"),
        al_extra,
        j_themes.get("openings"),
        j_themes.get("endings"),
    ])
    if not skip_all_external and not has_ext_data:
        await cache_service.delete(ext_cache_key)

    # Persist newly discovered IMDb & fallback visual metadata outside this request
    discovered_updates: dict[str, Any] = {}
    imdb_id = anime.imdb_id or imdb_info.get("imdb_id")
    imdb_rating = anime.imdb_rating if anime.imdb_rating is not None else imdb_info.get("imdb_rating")
    imdb_votes = anime.imdb_votes or imdb_info.get("imdb_votes")
    if imdb_id != anime.imdb_id:
        discovered_updates["imdb_id"] = imdb_id
    if imdb_rating != anime.imdb_rating:
        discovered_updates["imdb_rating"] = imdb_rating
    if imdb_votes != anime.imdb_votes:
        discovered_updates["imdb_votes"] = imdb_votes

    if not anime.is_custom:
        if not anime.banner_image:
            discovered_banner = (
                (k_info or {}).get("cover_image")
                or (k_shots[0] if k_shots else None)
                or ((imdb_info.get("stills") or [None])[0])
            )
            if discovered_banner:
                discovered_updates["banner_image"] = discovered_banner
                anime.banner_image = discovered_banner
        if (not anime.cover_image_large or "lawMgsuXDxIC" in anime.cover_image_large) and (k_info or {}).get("poster_image"):
            discovered_cover = k_info["poster_image"]
            discovered_updates["cover_image_large"] = discovered_cover
            anime.cover_image_large = discovered_cover

    if not skip_all_external:
        now_utc = datetime.datetime.utcnow()
        discovered_updates["fetched_at"] = now_utc
        anime.fetched_at = now_utc
        asyncio.create_task(_persist_discovered_metadata_bg(anime.id, discovered_updates))
    elif discovered_updates:
        asyncio.create_task(_persist_discovered_metadata_bg(anime.id, discovered_updates))

    # Persisted & custom images from DB
    persisted_images = getattr(anime, "images", []) or []
    persisted_urls = {img.image_url for img in persisted_images if img.image_url}

    screenshots: List[str] = []

    # 1. Prioritize custom admin images first
    for img in persisted_images:
        if getattr(img, "is_custom", False) and img.image_url and img.image_url not in screenshots:
            screenshots.append(img.image_url)

    # 2. Banner image if valid
    if anime.banner_image and "1535-4r8eWht4jL1j" not in anime.banner_image and anime.banner_image not in screenshots:
        screenshots.append(anime.banner_image)

    # 3. Non-custom stored images from DB
    for img in persisted_images:
        if not getattr(img, "is_custom", False) and img.image_url and img.image_url not in screenshots:
            screenshots.append(img.image_url)

    # 4. Multi-source external screenshots & background persistence (only if stored screenshots < 3)
    new_discovered_images: List[dict] = []
    if len(screenshots) < 3 and not anime.is_custom:
        # High-res Kitsu episode screenshots (best quality for anime stills)
        for ks in k_shots:
            if ks and ks not in persisted_urls:
                persisted_urls.add(ks)
                new_discovered_images.append({"image_url": ks, "source": "kitsu", "image_type": "screenshot"})

        # IMDb promotional stills & posters
        for ims in imdb_info.get("stills", []):
            if ims and ims not in persisted_urls:
                persisted_urls.add(ims)
                new_discovered_images.append({"image_url": ims, "source": "imdb", "image_type": "still"})

        # Jikan pictures
        for p in j_pics[:12]:
            if p and p not in persisted_urls:
                persisted_urls.add(p)
                new_discovered_images.append({"image_url": p, "source": "jikan", "image_type": "screenshot"})

    # Episode thumbnails from DB
    for ep in getattr(anime, "episodes_list", []):
        thumb = getattr(ep, "thumbnail_url", None)
        if thumb and thumb not in screenshots:
            screenshots.append(thumb)

    if new_discovered_images and not anime.is_custom:
        asyncio.create_task(_persist_discovered_images_bg(anime.id, new_discovered_images))

    gallery_images: List[AnimeImageResponse] = [
        AnimeImageResponse.model_validate(img) for img in persisted_images
    ]

    # Multi-source relations: Check Database cache first (Zero External Hits Guarantee)
    relations_list: List[AnimeRelationItem] = []
    if getattr(anime, "relations_json", None):
        try:
            cached_rels = json.loads(anime.relations_json)
            if isinstance(cached_rels, list) and cached_rels:
                relations_list = [AnimeRelationItem.model_validate(r) for r in cached_rels]
        except Exception as e:
            logger.debug(f"Error parsing cached relations_json for anime {anime.id}: {e}")

    # Fallback to external enrichment only if not yet cached in DB
    if not relations_list and not anime.is_custom:
        seen_rel_keys = set()
        al_edges = ((al_extra or {}).get("relations") or {}).get("edges") or []
        for edge in al_edges:
            node = edge.get("node") or {}
            media_type = (node.get("type") or "ANIME").upper()
            if not node or media_type not in ("ANIME", "MANGA"):
                continue
            title_obj = node.get("title") or {}
            rel_title = title_obj.get("english") or title_obj.get("romaji") or "Unknown"
            rel_type = (edge.get("relationType") or "RELATED").replace("_", " ").title()
            al_id = node.get("id")
            mal_rel_id = node.get("idMal")
            cover_obj = node.get("coverImage") or {}
            avg_sc = node.get("averageScore")
            score_10 = round(avg_sc / 10.0, 1) if avg_sc else None
            key = (media_type, rel_type.upper(), al_id or rel_title.lower())
            if key in seen_rel_keys:
                continue
            seen_rel_keys.add(key)
            upper_rel = rel_type.upper()
            weight = -2 if "PREQUEL" in upper_rel else (-1 if "PARENT" in upper_rel else (2 if "SEQUEL" in upper_rel else (1 if "SIDE" in upper_rel or "SPIN" in upper_rel else (3 if "SUMMARY" in upper_rel or "COMPILATION" in upper_rel else 4))))
            is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])
            al_path = "manga" if media_type == "MANGA" else "anime"

            relations_list.append(
                AnimeRelationItem(
                    relation=rel_type,
                    title=rel_title,
                    anilist_id=al_id,
                    mal_id=mal_rel_id,
                    media_type=media_type,
                    type=node.get("format"),
                    status=node.get("status"),
                    season_year=node.get("seasonYear"),
                    episodes=node.get("episodes"),
                    avg_score=score_10,
                    cover_image=cover_obj.get("large") or cover_obj.get("medium"),
                    url=f"https://anilist.co/{al_path}/{al_id}" if al_id else None,
                    story_order_weight=weight,
                    is_canon=is_canon,
                )
            )

        for r in raw_relations:
            rel_type = r.get("relation", "Related")
            for entry in r.get("entry", []):
                mal_rel_id = entry.get("mal_id")
                if any(rel.mal_id == mal_rel_id for rel in relations_list if mal_rel_id):
                    continue
                upper_rel = rel_type.upper()
                weight = -2 if "PREQUEL" in upper_rel else (-1 if "PARENT" in upper_rel else (2 if "SEQUEL" in upper_rel else (1 if "SIDE" in upper_rel or "SPIN" in upper_rel else (3 if "SUMMARY" in upper_rel or "COMPILATION" in upper_rel else 4))))
                is_canon = any(k in upper_rel for k in ["PREQUEL", "SEQUEL", "PARENT", "MAIN"])
                relations_list.append(
                    AnimeRelationItem(
                        relation=rel_type,
                        title=entry.get("name", "Unknown"),
                        mal_id=mal_rel_id,
                        type=entry.get("type"),
                        url=entry.get("url"),
                        story_order_weight=weight,
                        is_canon=is_canon,
                    )
                )

        # Immediately persist discovered relations in DB so subsequent hits are 100% cached
        if relations_list:
            asyncio.create_task(_persist_relations_bg(anime.id, [r.model_dump() for r in relations_list]))
        elif not getattr(anime, "relations_json", None) and not anime.is_custom:
            asyncio.create_task(_persist_relations_bg(anime.id, []))

    # Batch resolve internal database anime_id for all relations
    if relations_list:
        try:
            rel_al_ids = [r.anilist_id for r in relations_list if r.anilist_id and not r.anime_id and r.media_type == "ANIME"]
            rel_mal_ids = [r.mal_id for r in relations_list if r.mal_id and not r.anime_id and r.media_type == "ANIME"]
            id_map: dict[int, int] = {}
            mal_map: dict[int, int] = {}

            if rel_al_ids:
                stmt_map = select(Anime.id, Anime.anilist_id).where(
                    Anime.anilist_id.in_(rel_al_ids),
                    Anime.is_deleted.is_(False),
                )
                res_map = await db.execute(stmt_map)
                for r_id, r_alid in res_map.fetchall():
                    if r_alid:
                        id_map[r_alid] = r_id

            if rel_mal_ids:
                stmt_mal = select(Anime.id, Anime.mal_id).where(
                    Anime.mal_id.in_(rel_mal_ids),
                    Anime.is_deleted.is_(False),
                )
                res_mal = await db.execute(stmt_mal)
                for r_id, r_malid in res_mal.fetchall():
                    if r_malid:
                        mal_map[r_malid] = r_id

            for r in relations_list:
                if not r.anime_id and r.media_type == "ANIME":
                    if r.anilist_id and r.anilist_id in id_map:
                        r.anime_id = id_map[r.anilist_id]
                    elif r.mal_id and r.mal_id in mal_map:
                        r.anime_id = mal_map[r.mal_id]

            # Title fallback for relations missing upstream ID matches in local catalog
            unresolved_titles = {
                r.title.strip().lower()
                for r in relations_list
                if not r.anime_id and r.media_type == "ANIME" and r.title and r.title.strip().lower() != "unknown"
            }
            if unresolved_titles:
                title_map: dict[str, int] = {}
                stmt_title = select(Anime.id, Anime.title_romaji, Anime.title_english).where(
                    Anime.is_deleted.is_(False),
                    or_(
                        func.lower(Anime.title_romaji).in_(unresolved_titles),
                        func.lower(Anime.title_english).in_(unresolved_titles),
                    ),
                )
                for r_id, r_romaji, r_english in (await db.execute(stmt_title)).fetchall():
                    if r_romaji:
                        title_map.setdefault(r_romaji.strip().lower(), r_id)
                    if r_english:
                        title_map.setdefault(r_english.strip().lower(), r_id)
                for r in relations_list:
                    if not r.anime_id and r.media_type == "ANIME" and r.title:
                        matched_id = title_map.get(r.title.strip().lower())
                        if matched_id:
                            r.anime_id = matched_id
        except Exception as rel_map_err:
            logger.warning(f"Failed resolving relation DB IDs for anime {anime.id}: {rel_map_err}")

    # Next airing episode countdown
    next_airing_item = None
    raw_next = (al_extra or {}).get("nextAiringEpisode")
    if isinstance(raw_next, dict) and raw_next.get("episode") and raw_next.get("airingAt"):
        next_airing_item = NextAiringEpisodeItem(
            episode=int(raw_next["episode"]),
            airing_at=int(raw_next["airingAt"]),
            time_until_airing=int(raw_next.get("timeUntilAiring") or 0),
        )

    # OP / ED Themes: Check Database cache first (Zero External Hits Guarantee)
    themes_item = None
    if getattr(anime, "themes_json", None):
        try:
            cached_themes = json.loads(anime.themes_json)
            if isinstance(cached_themes, dict) and (cached_themes.get("openings") or cached_themes.get("endings")):
                themes_item = ThemeSongsItem(
                    openings=cached_themes.get("openings") or [],
                    endings=cached_themes.get("endings") or [],
                )
        except Exception as e:
            logger.debug(f"Error parsing cached themes_json for anime {anime.id}: {e}")

    # Fallback to fetched themes if not in DB
    if not themes_item and j_themes and (j_themes.get("openings") or j_themes.get("endings")):
        themes_item = ThemeSongsItem(
            openings=j_themes.get("openings") or [],
            endings=j_themes.get("endings") or [],
        )
        if not anime.is_custom:
            asyncio.create_task(_persist_themes_bg(anime.id, j_themes))
    elif not getattr(anime, "themes_json", None) and not anime.is_custom and j_themes is not None:
        asyncio.create_task(_persist_themes_bg(anime.id, {"openings": [], "endings": []}))

    clean_short_desc = None
    if anime.description:
        import re
        clean = re.sub(r"<[^>]+>", "", anime.description).strip()
        clean = " ".join(clean.split())
        clean_short_desc = clean[:160].rsplit(" ", 1)[0] + "..." if len(clean) > 160 else clean

    # Trailer lookup (DB first, then streaming links, then Kitsu)
    trailer_url = getattr(anime, "trailer_url", None)
    if not trailer_url:
        for link in getattr(anime, "streaming_links", []):
            if "youtube.com" in link.url.lower() or "youtu.be" in link.url.lower():
                trailer_url = link.url
                break

    # Age rating & guide (DB first, then Kitsu)
    age_rating = getattr(anime, "age_rating", None)
    age_rating_guide = getattr(anime, "age_rating_guide", None)
    if k_info:
        if not age_rating:
            age_rating = k_info.get("age_rating")
        if not age_rating_guide:
            age_rating_guide = k_info.get("age_rating_guide")
        if not trailer_url and k_info.get("youtube_video_id"):
            trailer_url = f"https://www.youtube.com/watch?v={k_info['youtube_video_id']}"

    synonyms: List[str] = []
    if getattr(anime, "synonyms_json", None):
        try:
            synonyms = json.loads(anime.synonyms_json)
            if not isinstance(synonyms, list):
                synonyms = []
        except Exception:
            synonyms = []

    staff_list: List[Dict[str, Any]] = []
    if getattr(anime, "staff_json", None):
        try:
            staff_list = json.loads(anime.staff_json)
            if not isinstance(staff_list, list):
                staff_list = []
        except Exception:
            staff_list = []

    tags = [t.name for t in anime.tags] if hasattr(anime, "tags") else []
    genres = [g.genre for g in anime.genres] if hasattr(anime, "genres") else []
    watch_streaming_links = [
        StreamingLinkResponse.from_orm_link(link)
        for link in getattr(anime, "streaming_links", [])
        if AnimeService.is_watch_streaming_link(link.site, link.url, getattr(link, "type", None))
    ]

    manga_src = getattr(anime, "manga_source_type", None)
    manga_ch = getattr(anime, "manga_start_chapter", None)
    manga_vol = getattr(anime, "manga_start_volume", None)
    manga_adapted_range = getattr(anime, "manga_adapted_range", None)
    manga_notes = getattr(anime, "manga_adaptation_notes", None)
    manga_skipped = getattr(anime, "manga_skipped_notes", None)
    manga_url = getattr(anime, "manga_read_url", None)
    manga_source_al_id = getattr(anime, "manga_source_anilist_id", None)
    manga_verification = getattr(anime, "manga_verification_source", None)

    # Derive real source material link from verified AniList MANGA/NOVEL relations without fabricating chapters
    if not manga_url or not manga_source_al_id or not manga_src:
        source_rel = next(
            (
                r
                for r in relations_list
                if r.media_type == "MANGA"
                and r.relation.upper() in {"SOURCE", "ADAPTATION"}
            ),
            None,
        )
        if source_rel is not None:
            if not manga_src:
                fmt = (source_rel.type or "").upper()
                manga_src = "Light Novel" if fmt == "NOVEL" else ("One-shot" if fmt == "ONE_SHOT" else "Manga")
            if not manga_source_al_id and source_rel.anilist_id:
                manga_source_al_id = source_rel.anilist_id
            if not manga_url and source_rel.url:
                manga_url = source_rel.url
            if not manga_verification:
                manga_verification = "anilist_relation"

    orig_src_upper = (getattr(anime, "original_source", None) or "").strip().upper()
    if manga_ch or manga_vol:
        continuation_status = "VERIFIED"
    elif orig_src_upper == "ORIGINAL":
        continuation_status = "ORIGINAL"
    elif manga_url or manga_source_al_id:
        continuation_status = "SOURCE_LINKED"
    else:
        continuation_status = "UNAVAILABLE"

    eps_list = getattr(anime, "episodes_list", []) or []
    canon_breakdown: Optional[CanonBreakdownSummary] = None
    if eps_list:
        ep_total = len(eps_list)
        ep_recap = 0
        ep_filler = 0
        ep_mixed = 0
        ep_anime_canon = 0
        for e in eps_list:
            ct = (getattr(e, "canon_type", None) or "").strip().lower()
            is_recap = bool(getattr(e, "is_recap", False)) or ct == "recap"
            is_filler = bool(getattr(e, "is_filler", False)) or ct == "filler"
            if is_recap:
                ep_recap += 1
            elif is_filler:
                ep_filler += 1
            elif ct == "mixed_canon":
                ep_mixed += 1
            elif ct == "anime_canon":
                ep_anime_canon += 1
        ep_canon = max(0, ep_total - ep_filler - ep_recap - ep_mixed - ep_anime_canon)
        filler_pct = round(((ep_filler + ep_recap) / ep_total) * 100.0, 1) if ep_total > 0 else 0.0
        canon_breakdown = CanonBreakdownSummary(
            total_episodes=ep_total,
            canon_count=ep_canon,
            mixed_canon_count=ep_mixed,
            anime_canon_count=ep_anime_canon,
            filler_count=ep_filler,
            recap_count=ep_recap,
            filler_percentage=filler_pct,
        )

    start_dt = getattr(anime, "start_date", None)
    end_dt = getattr(anime, "end_date", None)

    if not start_dt and getattr(anime, "episodes_list", None):
        valid_dates = [ep.air_date for ep in anime.episodes_list if ep.air_date is not None]
        if valid_dates:
            valid_dates.sort()
            start_dt = valid_dates[0]
            if len(valid_dates) > 1 and anime.status == "FINISHED" and not end_dt:
                end_dt = valid_dates[-1]

    aired_str = None
    if start_dt and end_dt:
        start_fmt = start_dt.strftime("%b %Y")
        end_fmt = end_dt.strftime("%b %Y")
        aired_str = start_fmt if (start_fmt == end_fmt and anime.format == "MOVIE") else f"{start_fmt} – {end_fmt}"
    elif start_dt:
        start_fmt = start_dt.strftime("%b %Y")
        if anime.status == "RELEASING":
            aired_str = f"{start_fmt} – Present"
        elif anime.format == "MOVIE":
            aired_str = start_fmt
        else:
            aired_str = f"Since {start_fmt}"
    elif anime.season and anime.season_year:
        aired_str = f"{anime.season.capitalize()} {anime.season_year}"

    fetched_src = getattr(anime, "_fetched_source", None)
    if bypass_ext_cache:
        data_source = "upstream_multisource"
        is_cache_hit = False
    elif fetched_src:
        data_source = f"upstream_{fetched_src}"
        is_cache_hit = False
    else:
        data_source = "local_db"
        is_cache_hit = True

    return AnimeDetailResponse(
        id=anime.id,
        anilist_id=anime.anilist_id,
        mal_id=anime.mal_id,
        title_romaji=anime.title_romaji,
        title_english=anime.title_english,
        title_native=anime.title_native,
        description=anime.description,
        short_description=clean_short_desc,
        cover_image_large=anime.cover_image_large,
        cover_image_medium=anime.cover_image_medium,
        banner_image=anime.banner_image,
        status=anime.status,
        format=anime.format,
        episodes=anime.episodes,
        available_episodes=AnimeService._compute_available_episodes(
            anime,
            next_airing_override=(
                {
                    "episode": next_airing_item.episode,
                    "airingAt": next_airing_item.airing_at,
                }
                if next_airing_item is not None
                else None
            ),
        ),
        duration=anime.duration,
        season=anime.season,
        season_year=anime.season_year,
        start_date=start_dt,
        end_date=end_dt,
        aired_string=aired_str,
        avg_score=anime.avg_score,
        popularity=anime.popularity,
        trending=anime.trending,
        source=anime.source,
        is_custom=anime.is_custom,
        fetched_at=anime.fetched_at,
        trailer_url=trailer_url,
        imdb_id=imdb_id,
        imdb_rating=imdb_rating,
        imdb_votes=imdb_votes,
        age_rating=age_rating,
        age_rating_guide=age_rating_guide,
        country_of_origin=getattr(anime, "country_of_origin", None),
        original_source=getattr(anime, "original_source", None),
        synonyms=synonyms,
        staff=staff_list,
        broadcast_day=getattr(anime, "broadcast_day", None),
        broadcast_time=getattr(anime, "broadcast_time", None),
        tags=tags,
        genres=genres,
        characters=anime.characters,
        episodes_list=anime.episodes_list,
        streaming_links=watch_streaming_links,
        studios=anime.studios,
        screenshots=screenshots,
        gallery_images=gallery_images,
        available_languages=available_languages,
        audio_tracks=audio_tracks,
        relations=relations_list,
        next_airing_episode=next_airing_item,
        themes=themes_item,
        manga_source_type=manga_src,
        manga_start_chapter=manga_ch,
        manga_start_volume=manga_vol,
        manga_adapted_range=manga_adapted_range,
        manga_adaptation_notes=manga_notes,
        manga_skipped_notes=manga_skipped,
        manga_read_url=manga_url,
        manga_source_anilist_id=manga_source_al_id,
        manga_verification_source=manga_verification,
        continuation_status=continuation_status,
        canon_breakdown=canon_breakdown,
        data_source=data_source,
        is_cache_hit=is_cache_hit,
    )


@router.get("/compare", response_model=AnimeComparisonResponse)
async def compare_anime(
    id1: int = Query(..., description="First anime ID to compare"),
    id2: int = Query(..., description="Second anime ID to compare"),
    db: Annotated[AsyncSession, Depends(get_db)] = None,
):
    """Generate a side-by-side comparison matrix between two anime titles."""
    if id1 == id2:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot compare an anime with itself; please provide two distinct anime IDs.",
        )

    resolved1 = await AnimeService.resolve_anime_ref(db=db, anime_id=id1)
    resolved2 = await AnimeService.resolve_anime_ref(db=db, anime_id=id2)

    if not resolved1 or not resolved2:
        missing = id1 if not resolved1 else id2
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with ID {missing} not found",
        )
    if resolved1.id == resolved2.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot compare an anime with itself; please provide two distinct anime IDs.",
        )

    anime1 = await AnimeService.get_anime_by_id(db=db, anime_id=resolved1.id)
    anime2 = await AnimeService.get_anime_by_id(db=db, anime_id=resolved2.id)
    if not anime1 or not anime2:
        missing = resolved1.id if not anime1 else resolved2.id
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with ID {missing} not found",
        )

    def _to_comp_item(a: Anime) -> AnimeComparisonItem:
        eps = a.episodes or 0
        dur = a.duration or 24
        hours = round((eps * dur) / 60.0, 1) if eps > 0 else 0.0
        studios = [s.studio.name for s in a.studios if getattr(s, "studio", None)] if hasattr(a, "studios") else []
        genres = [g.genre for g in a.genres] if hasattr(a, "genres") else []
        return AnimeComparisonItem(
            id=a.id,
            title=a.title_english or a.title_romaji,
            title_english=a.title_english,
            cover_image=a.cover_image_large or a.cover_image_medium,
            banner_image=a.banner_image,
            score=a.avg_score,
            popularity=a.popularity,
            episodes=a.episodes,
            duration=a.duration,
            total_hours=hours,
            status=a.status,
            format=a.format,
            season_year=a.season_year,
            studios=studios,
            genres=genres,
        )

    item1 = _to_comp_item(anime1)
    item2 = _to_comp_item(anime2)

    score_win = None
    if item1.score is not None and item2.score is not None:
        if item1.score > item2.score:
            score_win = item1.id
        elif item2.score > item1.score:
            score_win = item2.id

    pop_win = None
    if item1.popularity is not None and item2.popularity is not None:
        if item1.popularity > item2.popularity:
            pop_win = item1.id
        elif item2.popularity > item1.popularity:
            pop_win = item2.id

    eps_win = None
    if item1.episodes is not None and item2.episodes is not None:
        if item1.episodes > item2.episodes:
            eps_win = item1.id
        elif item2.episodes > item1.episodes:
            eps_win = item2.id

    def _fmt_verdict_score(raw_score: float) -> str:
        norm = round(raw_score / 10.0, 1) if raw_score > 10 else round(raw_score, 1)
        return f"{norm:.1f}/10"

    if score_win == item1.id and item1.score is not None:
        verdict = f"{item1.title} edges ahead with a higher community rating ({_fmt_verdict_score(item1.score)})."
    elif score_win == item2.id and item2.score is not None:
        verdict = f"{item2.title} edges ahead with a higher community rating ({_fmt_verdict_score(item2.score)})."
    else:
        verdict = "Both titles share remarkably close ratings and critical acclaim!"

    return AnimeComparisonResponse(
        anime1=item1,
        anime2=item2,
        score_winner_id=score_win,
        popularity_winner_id=pop_win,
        episodes_winner_id=eps_win,
        verdict=verdict,
    )


@router.get("/resolve")
async def resolve_anime_target(
    db: Annotated[AsyncSession, Depends(get_db)],
    anilist_id: Optional[int] = Query(None, ge=1),
    mal_id: Optional[int] = Query(None, ge=1),
    title: Optional[str] = Query(None, min_length=1, max_length=300),
):
    """Resolve an anime relation (AniList ID, MAL ID, and/or title) to a local catalog ID, importing on demand if needed."""
    if not anilist_id and not mal_id and not (title and title.strip()):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Provide at least one of anilist_id, mal_id, or title.",
        )

    cleaned_title = title.strip() if title and title.strip() else None
    anime = await AnimeService.resolve_existing_anime(
        db,
        anilist_id=anilist_id,
        mal_id=mal_id,
        title_romaji=cleaned_title,
        title_english=cleaned_title,
        load_options=(),
    )

    if not anime or getattr(anime, "is_deleted", False):
        try:
            from app.services.sync.metadata_aggregator import metadata_aggregator

            anime = await metadata_aggregator.fetch_anime_with_fallback(
                db,
                anilist_id=anilist_id,
                mal_id=mal_id,
                title=cleaned_title,
                commit=True,
            )
        except Exception as exc:
            logger.warning(f"On-demand resolve failed (al={anilist_id}, mal={mal_id}, title={cleaned_title!r}): {exc}")
            anime = None

    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Anime could not be resolved in local catalog or upstream sources.",
        )

    return {
        "id": anime.id,
        "anilist_id": anime.anilist_id,
        "mal_id": anime.mal_id,
        "title": anime.title_english or anime.title_romaji,
    }


@router.get("/by-anilist/{anilist_id}", response_model=AnimeDetailResponse)
async def get_anime_by_anilist(
    anilist_id: int,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    force_refresh: bool = Query(False, description="Bypass cache and trigger live re-sync from AniList, IMDb, and Kitsu"),
):
    """Get full details of an anime strictly resolved by its upstream AniList external ID."""
    anime = await AnimeService.get_anime_by_anilist_id(db=db, anilist_id=anilist_id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with AniList ID {anilist_id} not found",
        )

    try:
        from app.services.storage.manager import trigger_auto_cache
        trigger_auto_cache(anime.id)
    except Exception:
        pass

    detail_payload = await _format_anime_detail_response(anime, db, bypass_ext_cache=force_refresh)
    _set_public_cache_headers(response, f"detail:al:{anilist_id}", content=detail_payload)
    return detail_payload


@router.get("/{id}", response_model=AnimeDetailResponse)
async def get_anime_detail(
    id: int,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    force_refresh: bool = Query(False, description="Bypass cache and trigger live re-sync from AniList, IMDb, and Kitsu"),
):
    """Get full details of an anime consolidated from AniList, IMDb, Jikan, and Kitsu."""
    if force_refresh:
        anime = await AnimeService.force_refresh_anime(db=db, anime_id=id, respect_cooldown=True)
    else:
        anime = await AnimeService.get_anime_by_id(db=db, anime_id=id)

    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with ID {id} not found",
        )

    # Automatically trigger background catch-everything caching (covers, banners, stills, cast, franchise)
    try:
        from app.services.storage.manager import trigger_auto_cache
        trigger_auto_cache(anime.id)
    except Exception:
        pass

    fetched_src = getattr(anime, "_fetched_source", None)
    is_stale = anime.fetched_at is None or (datetime.datetime.utcnow() - anime.fetched_at) >= datetime.timedelta(days=7)
    if force_refresh:
        response.headers["X-Cache"] = "MISS"
        response.headers["X-Data-Source"] = "upstream_multisource"
        response.headers["X-Upstream-Calls"] = "1"
    elif is_stale:
        response.headers["X-Cache"] = "REVALIDATED"
        response.headers["X-Data-Source"] = "upstream_weekly_refresh"
        response.headers["X-Upstream-Calls"] = "1"
    elif fetched_src:
        response.headers["X-Cache"] = "MISS"
        response.headers["X-Data-Source"] = f"upstream_{fetched_src}"
        response.headers["X-Upstream-Calls"] = "1"
    else:
        response.headers["X-Cache"] = "HIT"
        response.headers["X-Data-Source"] = "local_db"
        response.headers["X-Upstream-Calls"] = "0"

    if getattr(anime, "_bg_sync_scheduled", False):
        response.headers["X-Bg-Sync"] = "1"
    detail_payload = await _format_anime_detail_response(anime, db, bypass_ext_cache=force_refresh)
    _set_public_cache_headers(response, f"detail:{id}", content=detail_payload)
    return detail_payload


@router.get("/{id}/episodes", response_model=List[EpisodeResponse])
async def get_anime_episodes(
    id: int,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    page: int = Query(1, ge=1),
    per_page: int = Query(50, ge=1, le=100),
    force_refresh: bool = Query(False, description="Force re-fetch of episode metadata from Kitsu and Jikan"),
):
    """Get episode list for an anime (includes title, air date, and filler flag)."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime and id > 0:
        anime = await AnimeService.get_anime_by_id(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with ID {id} not found",
        )

    episodes = await AnimeService.get_episodes(
        db=db,
        anime_id=anime.id,
        page=page,
        per_page=per_page,
        force_refresh=force_refresh,
    )
    ep_payload = [EpisodeResponse.model_validate(ep) for ep in episodes]
    _set_public_cache_headers(response, f"episodes:{anime.id}:{page}:{per_page}", content=ep_payload)
    return ep_payload


@router.post(
    "/{id}/refresh",
    response_model=AnimeDetailResponse,
    dependencies=[Depends(rate_limit_dependency("anime_refresh", limit=15, window_seconds=60))],
)
async def refresh_anime_data(
    id: int,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Re-fetch and repair anime metadata from AniList, IMDb, and Kitsu (per-anime cooldown enforced)."""
    anime = await AnimeService.force_refresh_anime(db=db, anime_id=id, respect_cooldown=True)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with ID {id} not found",
        )
    return await _format_anime_detail_response(anime, db, bypass_ext_cache=True)


@router.get("/{id}/episodes/notes", response_model=List[EpisodeNoteResponse])
async def get_user_episode_notes(
    id: int,
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve all personal notes written by the current user for an anime's episodes."""
    if not current_user:
        return []
    notes = (
        await db.execute(
            select(EpisodeNote)
            .where(EpisodeNote.anime_id == id, EpisodeNote.user_id == current_user.id)
            .order_by(EpisodeNote.episode_number.asc())
        )
    ).scalars().all()
    return [EpisodeNoteResponse.model_validate(n) for n in notes]


async def _require_active_anime_id(db: AsyncSession, anime_id: int) -> int:
    anime_row_id = (
        await db.execute(
            select(Anime.id).where(Anime.id == anime_id, Anime.is_deleted.is_(False))
        )
    ).scalar_one_or_none()
    if anime_row_id is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime with ID {anime_id} not found",
        )
    return int(anime_row_id)


@router.put("/{id}/episodes/{episode_number}/note", response_model=EpisodeNoteResponse)
async def upsert_episode_note(
    id: int,
    episode_number: int,
    data: EpisodeNoteUpsert,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Save or update a personal episode note and rating."""
    if episode_number < 1 or episode_number > 5000:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Episode number must be between 1 and 5000.",
        )
    await _require_active_anime_id(db, id)
    note = (
        await db.execute(
            select(EpisodeNote).where(
                EpisodeNote.anime_id == id,
                EpisodeNote.user_id == current_user.id,
                EpisodeNote.episode_number == episode_number,
            )
        )
    ).scalar_one_or_none()

    if note:
        note.note_text = data.note_text or ""
        note.rating = data.rating
        note.is_spoiler = data.is_spoiler
        note.updated_at = datetime.datetime.utcnow()
    else:
        note = EpisodeNote(
            anime_id=id,
            user_id=current_user.id,
            episode_number=episode_number,
            note_text=data.note_text or "",
            rating=data.rating,
            is_spoiler=data.is_spoiler,
        )
        db.add(note)

    await db.commit()
    await db.refresh(note)
    return EpisodeNoteResponse.model_validate(note)


@router.put("/{id}/episodes/{episode_number}/rating", response_model=EpisodeNoteResponse)
async def upsert_episode_rating(
    id: int,
    episode_number: int,
    data: EpisodeRatingUpsert,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Quick 1-tap rating for an episode without requiring text notes."""
    if episode_number < 1 or episode_number > 5000:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Episode number must be between 1 and 5000.",
        )
    await _require_active_anime_id(db, id)
    note = (
        await db.execute(
            select(EpisodeNote).where(
                EpisodeNote.anime_id == id,
                EpisodeNote.user_id == current_user.id,
                EpisodeNote.episode_number == episode_number,
            )
        )
    ).scalar_one_or_none()

    if note:
        note.rating = data.rating
        note.updated_at = datetime.datetime.utcnow()
    else:
        note = EpisodeNote(
            anime_id=id,
            user_id=current_user.id,
            episode_number=episode_number,
            note_text="",
            rating=data.rating,
            is_spoiler=False,
        )
        db.add(note)

    await db.commit()
    await db.refresh(note)
    return EpisodeNoteResponse.model_validate(note)


@router.delete("/{id}/episodes/{episode_number}/note")
async def delete_episode_note(
    id: int,
    episode_number: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a personal episode note."""
    if episode_number < 1 or episode_number > 5000:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Episode number must be between 1 and 5000.",
        )
    note = (
        await db.execute(
            select(EpisodeNote).where(
                EpisodeNote.anime_id == id,
                EpisodeNote.user_id == current_user.id,
                EpisodeNote.episode_number == episode_number,
            )
        )
    ).scalar_one_or_none()
    if note:
        await db.delete(note)
        await db.commit()
    return {"status": "deleted", "anime_id": id, "episode_number": episode_number}


@router.get("/{id}/journey-receipt", response_model=AnimeJourneyReceipt)
async def get_anime_journey_receipt(
    id: int,
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Generate a retro-styled summary watch receipt for an anime."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime:
        raise HTTPException(status_code=404, detail="Anime not found")

    user_id = current_user.id if current_user else 0
    username = current_user.username if current_user else "Guest Explorer"
    resolved_id = anime.id

    entry = None
    if current_user:
        entry = (
            await db.execute(
                select(Watchlist).where(Watchlist.anime_id == resolved_id, Watchlist.user_id == current_user.id)
            )
        ).scalar_one_or_none()

    entry_status = getattr(entry, "status", None) if entry else None
    entry_progress = (entry.progress or 0) if entry else 0
    if entry and entry_status == "COMPLETED" and entry_progress == 0 and anime.episodes:
        watched = anime.episodes
    else:
        watched = entry_progress
    duration = anime.duration or 24
    total_hours = round((watched * duration) / 60.0, 1)

    notes = []
    if current_user:
        notes = (
            await db.execute(
                select(EpisodeNote)
                .where(EpisodeNote.anime_id == resolved_id, EpisodeNote.user_id == current_user.id)
                .order_by(EpisodeNote.rating.desc().nullslast(), EpisodeNote.updated_at.desc())
            )
        ).scalars().all()

    ratings = [n.rating for n in notes if n.rating is not None]
    avg_rating = round(sum(ratings) / len(ratings), 1) if ratings else None
    favorite_note = EpisodeNoteResponse.model_validate(notes[0]) if notes else None

    receipt_code = f"ANITRACK-RC-{hashlib.sha256(f'{user_id}-{resolved_id}-{watched}'.encode()).hexdigest()[:8].upper()}"

    completed_str = (
        entry.updated_at.strftime("%b %d, %Y")
        if entry and getattr(entry, "updated_at", None) and (watched > 0 or entry_status == "COMPLETED")
        else None
    )

    return AnimeJourneyReceipt(
        anime_id=resolved_id,
        anime_title=anime.title_english or anime.title_romaji,
        cover_image=anime.cover_image_large or anime.cover_image_medium,
        user_handle=username,
        episodes_watched=watched,
        total_episodes=anime.episodes,
        total_hours_spent=total_hours,
        average_note_rating=avg_rating,
        notes_count=len(notes),
        favorite_episode_note=favorite_note,
        completed_date=completed_str,
        receipt_code=receipt_code,
    )


@router.get("/{id}/schedule/calendar.ics")
async def get_anime_calendar_ics(
    id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Generate an RFC 5545 iCalendar (.ics) stream for an airing anime."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")

    def _clean_ics_text(val: Optional[str]) -> str:
        s = re.sub(r"[\r\n\x00]+", " ", (val or "")).strip()
        return s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,")

    raw_title = anime.title_english or anime.title_romaji or f"Anime #{anime.id}"
    safe_summary_title = _clean_ics_text(raw_title)
    safe_status = _clean_ics_text(anime.status or "RELEASING")
    now = datetime.datetime.utcnow()
    start_time: Optional[datetime.datetime] = None
    next_ep_num: Optional[int] = None

    next_ep_json = getattr(anime, "next_airing_episode_json", None)
    if next_ep_json:
        try:
            ep_data = json.loads(next_ep_json)
            ts = ep_data.get("airingAt") or ep_data.get("airing_at")
            if isinstance(ts, (int, float)) and ts > 0:
                start_time = datetime.datetime.utcfromtimestamp(ts)
            if isinstance(ep_data.get("episode"), int):
                next_ep_num = ep_data["episode"]
        except Exception:
            pass

    if start_time is None:
        next_airing = getattr(anime, "next_airing_at", None)
        if isinstance(next_airing, datetime.datetime):
            start_time = next_airing.replace(tzinfo=None)
        elif isinstance(next_airing, (int, float)) and next_airing > 0:
            start_time = datetime.datetime.utcfromtimestamp(next_airing)

    if start_time is None:
        raise HTTPException(
            status_code=404,
            detail="No verified upcoming airing schedule available for this anime",
        )

    end_time = start_time + datetime.timedelta(minutes=anime.duration or 25)
    ep_label = f" - Episode {next_ep_num}" if next_ep_num else " - New Episode Airing"
    rrule_line = (
        "RRULE:FREQ=WEEKLY;COUNT=12\r\n"
        if (anime.status or "").upper() == "RELEASING" and (anime.format or "").upper() != "MOVIE"
        else ""
    )

    def _fmt(dt: datetime.datetime) -> str:
        return dt.strftime("%Y%m%dT%H%M%SZ")

    ics_content = (
        "BEGIN:VCALENDAR\r\n"
        "VERSION:2.0\r\n"
        "PRODID:-//AniTrack//Anime Airing Sync//EN\r\n"
        "CALSCALE:GREGORIAN\r\n"
        "METHOD:PUBLISH\r\n"
        "BEGIN:VEVENT\r\n"
        f"UID:anitrack-anime-{anime.id}-{_fmt(start_time)}@anitrack.com\r\n"
        f"DTSTAMP:{_fmt(now)}\r\n"
        f"DTSTART:{_fmt(start_time)}\r\n"
        f"DTEND:{_fmt(end_time)}\r\n"
        f"SUMMARY:{safe_summary_title}{ep_label}\r\n"
        f"DESCRIPTION:Simulcast release tracked on AniTrack. Status: {safe_status}.\r\n"
        f"{rrule_line}"
        "STATUS:CONFIRMED\r\n"
        "END:VEVENT\r\n"
        "END:VCALENDAR\r\n"
    )

    safe_title = re.sub(r"[^\w\-]", "_", raw_title.lower().replace(" ", "_"))
    safe_title = safe_title.encode("ascii", "ignore").decode("ascii") or f"anime_{anime.id}"
    filename = f"{safe_title[:24]}_schedule.ics"
    return Response(
        content=ics_content,
        media_type="text/calendar",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


# ─── Voice Actor (Seiyuu) Universe Constellation Web ───────────────────────────

@router.get("/{id}/seiyuu-constellation", response_model=SeiyuuConstellationResponse)
async def get_seiyuu_constellation(
    id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Retrieve Voice Actor (Seiyuu) constellation web linking characters across anime."""
    from sqlalchemy import select
    from sqlalchemy.orm import selectinload
    from app.models.character import Character, VoiceActor

    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")

    anime_title = anime.title_english or anime.title_romaji or "Featured Anime"

    # Query characters for this resolved anime
    stmt = (
        select(Character)
        .where(Character.anime_id == anime.id)
        .options(selectinload(Character.voice_actors))
        .limit(10)
    )
    chars = (await db.execute(stmt)).scalars().all()

    nodes: List[SeiyuuConstellationNode] = []
    seen_vas = set()

    for c in chars:
        for va in c.voice_actors:
            va_name_clean = va.name_full.strip().lower()
            if not va_name_clean or va_name_clean in seen_vas:
                continue
            seen_vas.add(va_name_clean)

            # Query other characters voiced by this VA in DB
            other_stmt = (
                select(Character)
                .join(VoiceActor)
                .where(
                    VoiceActor.name_full.ilike(va.name_full),
                    Character.anime_id != anime.id,
                )
                .options(selectinload(Character.anime))
                .limit(5)
            )
            other_chars = (await db.execute(other_stmt)).scalars().all()

            roles: List[SeiyuuCharacterRole] = []
            for oc in other_chars:
                if oc.anime:
                    roles.append(
                        SeiyuuCharacterRole(
                            character_name=oc.name_full,
                            character_image=oc.image_url,
                            anime_id=oc.anime_id,
                            anime_title=oc.anime.title_romaji or oc.anime.title_english or "Anime",
                            anime_cover=oc.anime.cover_image_medium or oc.anime.cover_image_large,
                            role_type=oc.role or "SUPPORTING",
                        )
                    )

            nodes.append(
                SeiyuuConstellationNode(
                    voice_actor_name=va.name_full,
                    voice_actor_native=getattr(va, "nationality", None),
                    voice_actor_image=va.image_url,
                    language=va.language or "Japanese",
                    current_character_name=c.name_full,
                    iconic_roles=roles,
                )
            )

    return SeiyuuConstellationResponse(
        anime_id=anime.id,
        anime_title=anime_title,
        constellation=nodes,
    )


@router.get("/{id}/audio-tracks", response_model=List[AnimeAudioTrackResponse])
async def get_anime_audio_tracks(
    id: int,
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Return verified regional and original audio tracks (Hindi, Tamil, Telugu, English, Japanese)."""
    from app.models.audio_track import AnimeAudioTrack

    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")
    rows = (
        await db.execute(
            select(AnimeAudioTrack)
            .where(AnimeAudioTrack.anime_id == anime.id)
            .order_by(AnimeAudioTrack.language.asc())
        )
    ).scalars().all()
    return [AnimeAudioTrackResponse.model_validate(r) for r in rows]


@router.put("/{id}/audio-tracks", response_model=List[AnimeAudioTrackResponse])
async def upsert_anime_audio_tracks(
    id: int,
    payload: AnimeAudioTrackBulkUpsert,
    _actor: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Curator/admin endpoint to manage verified regional dub audio tracks."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")
    rows = await AudioStreamingService.replace_curated_audio_tracks(
        db,
        anime.id,
        [item.model_dump() for item in payload.tracks],
    )
    await cache_service.delete_prefix(f"anime:detail:{anime.id}")
    return [AnimeAudioTrackResponse.model_validate(r) for r in rows]


@router.put("/{id}/streaming-links", response_model=List[StreamingLinkResponse])
async def upsert_anime_streaming_links(
    id: int,
    payload: StreamingLinkBulkUpsert,
    _actor: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Curator/admin endpoint to manage verified regional legal streaming links (Crunchyroll, Muse Asia, Ani-One, Netflix)."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")
    rows = await AudioStreamingService.upsert_curated_streaming_links(
        db,
        anime.id,
        [item.model_dump() for item in payload.links],
    )
    await cache_service.delete_prefix(f"anime:detail:{anime.id}")
    return [StreamingLinkResponse.from_orm_link(r) for r in rows]


@router.put("/{id}/continuation", response_model=AnimeDetailResponse)
async def update_anime_continuation(
    id: int,
    payload: MangaContinuationUpsert,
    _actor: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Curator/admin endpoint to persist verified manga/LN continuation chapter & skipped material."""
    anime = await AnimeService.resolve_anime_ref(db=db, anime_id=id)
    if not anime or getattr(anime, "is_deleted", False):
        raise HTTPException(status_code=404, detail="Anime not found")

    if payload.manga_source_type is not None:
        anime.manga_source_type = payload.manga_source_type
    if payload.manga_start_chapter is not None:
        anime.manga_start_chapter = payload.manga_start_chapter
    if payload.manga_start_volume is not None:
        anime.manga_start_volume = payload.manga_start_volume
    if payload.manga_adapted_range is not None:
        anime.manga_adapted_range = payload.manga_adapted_range
    if payload.manga_adaptation_notes is not None:
        anime.manga_adaptation_notes = payload.manga_adaptation_notes
    if payload.manga_skipped_notes is not None:
        anime.manga_skipped_notes = payload.manga_skipped_notes
    if payload.manga_read_url is not None:
        anime.manga_read_url = payload.manga_read_url
    if payload.manga_source_anilist_id is not None:
        anime.manga_source_anilist_id = payload.manga_source_anilist_id
    anime.manga_verification_source = payload.manga_verification_source
    await db.commit()
    await cache_service.delete_prefix(f"anime:detail:{anime.id}")
    loaded = await AnimeService.get_anime_by_id(db=db, anime_id=anime.id)
    return await _format_anime_detail_response(loaded or anime, db)

