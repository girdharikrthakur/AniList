import asyncio
from datetime import datetime
import json
import logging
import os
from pathlib import Path
import sqlite3
import tempfile
from typing import Annotated, Any, Dict, List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status
from fastapi.responses import FileResponse
from starlette.background import BackgroundTask
from sqlalchemy import desc, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.permissions import PERMISSION_CATALOG, ROLE_DEFAULT_PERMISSIONS
from app.config import BACKEND_DIR, settings
from app.core.network import extract_client_ip
from app.core.logging_config import get_recent_logs, get_log_stats, get_log_file_path
from app.core.time_utils import format_utc_iso, utc_now
from app.db.database import get_db, get_read_db
from app.db.query_utils import escape_like
from app.dependencies import require_admin, require_permission, require_roles
from app.models.admin import AdminAuditLog
from app.models.anime import Anime
from app.models.community import (
    CommunityTierList,
    WatchPartyMessage,
    WatchPartyRoom,
)
from app.models.report import UserReport
from app.models.user import User
from app.schemas.anime import GenreCountItem
from app.schemas.report import (
    ReportAdminUpdateRequest,
    ReportListResponse,
    ReportResponse,
)
from app.services import report_service
logger = logging.getLogger("anitrack.admin")
from app.services.notification_service import NotificationService
from app.schemas.notifications import (
    AdminNotificationBroadcastRequest,
    AdminNotificationDispatchResponse,
    AdminNotificationStatsResponse,
)
from app.schemas.community import (
    AdminTournamentItem,
    AdminTournamentUpsertRequest,
    CommunityModerationPolicyResponse,
    CommunityModerationPolicyUpdate,
)
from app.schemas.admin import (
    AdminAnalyticsOverview,
    AdminAnimePagination,
    AdminAnimeRow,
    AdminAuditLogPagination,
    AdminBulkActionResponse,
    AdminBulkUserActionRequest,
    AdminDashboardStats,
    AdminEpisodeUpsert,
    AdminHallOfFameResponse,
    AdminHallOfFameSlotUpdate,
    AdminPermissionMeta,
    AdminPermissionsCatalogResponse,
    AdminRatingPagination,
    AdminStreamingLinkCreate,
    AdminSyncTriggerRequest,
    AdminUserCreateRequest,
    AdminUserItem,
    AdminUserPagination,
    AdminUserPermissionsUpdate,
    AdminUserProUpdateRequest,
    AdminUserRoleUpdate,
    AdminUserStatusUpdate,
    AnimeImportRequest,
    BulkDeleteResponse,
    BulkIdsRequest,
    BulkImportRequest,
    BulkImportResponse,
    CustomAnimeCreate,
    CustomAnimeUpdate,
    AnimeRelationUpsert,
    EditorialCurationCreate,
    EditorialCurationItem,
    EditorialCurationUpdate,
    ServerLogItem,
    ServerLogsResponse,
    SyncLogResponse,
    BulkSystemSettingUpdate,
    CatalogIntegritySummaryResponse,
    CatalogReverifyStartRequest,
    CatalogReverifyStatusResponse,
    OnlineFetchAnimeRequest,
    OnlineFetchResultResponse,
    SystemSettingItem,
    SystemSettingUpdate,
    StorageBatchCacheRequest,
    StorageBatchCacheResponse,
    StorageBackfillStartRequest,
    StorageBackfillStatusResponse,
    StorageConfigPayload,
    StorageStatsResponse,
    StorageTestRequest,
    StorageTestResponse,
    AuthSecurityConfigPayload,
    AuthSecurityStatsResponse,
    AuthSecurityTestEmailRequest,
    AuthSecurityTestEmailResponse,
    AuthSecurityTestOAuthRequest,
    AuthSecurityTestSmsRequest,
    ServiceDeliveryLogPagination,
    ServiceHealthCheckAllResponse,
    ServiceVerificationOverviewResponse,
    ServiceVerificationProbeResponse,
    RedisConfigPayload,
    RedisConfigResponse,
    RedisStatsResponse,
    RedisTestRequest,
    RedisTestResponse,
    SourceHealthItem,
    SourceHealthResponse,
    SourceLogItem,
    SourceLogPagination,
    AnimeCacheAuditStatus,
    WebhookBroadcastRequest,
    WebhookBroadcastResponse,
    ApiEndpointCatalogResponse,
    ApiQueryLogPagination,
    SecurityIncidentItem,
    SecurityIncidentPagination,
    QuarantineIpRequest,
    QuarantineIpResponse,
    ThreatActorItem,
    ThreatActorPagination,
    ThreatIntelOverview,
    AutoQuarantineRulesPayload,
    AdminUpcomingListResponse,
    AdminWeeklyScheduleResponse,
    AdminScheduleSlotUpsert,
    WeeklyScheduleSlotItem,
    UpcomingSyncTriggerRequest,
    UpcomingSyncTriggerResponse,
    UpcomingSyncStatusResponse,
)
from app.schemas.anime import (
    AnimeAudioTrackResponse,
    AnimeDetailResponse,
    AnimeImageCreate,
    AnimeImageResponse,
    AnimeRelationItem,
    CanonBreakdownSummary,
    EpisodeResponse,
    NextAiringEpisodeItem,
    StreamingLinkResponse,
    ThemeSongsItem,
)
from app.schemas.analytics import (
    DeviceEnvironmentStatsResponse,
    RawBehaviorEventsResponse,
    UserBehaviorInsightsResponse,
    UserTimelineResponse,
)
from app.schemas.community import (
    AdminCommentModItem,
    AdminTierListModUpdate,
    CommunityTierListResponse,
    PostDetailResponse,
    PostReviewRequest,
    WatchPartyKickRequest,
    WatchPartyRoomResponse,
)
from app.services import community_service, community_v2_service
from app.services.watch_party_ws_manager import watch_party_ws_manager
from app.services.admin_service import AdminService
from app.services.analytics_service import AnalyticsService
from app.services.anime_service import AnimeService
from app.services.security_monitor_service import SecurityMonitorService
from app.services.sync.catalog_integrity_service import catalog_integrity_service
from app.services.sync.online_fetch_service import FetchScope, anime_online_fetch_service
from app.services.sync.request_manager import RequestPriority
from app.services.upcoming_schedule_service import UpcomingScheduleService

router = APIRouter(prefix="/admin", tags=["Admin"])


def _client_ip(request: Request) -> Optional[str]:
    return extract_client_ip(request)


def _to_anime_detail_response(anime: Anime) -> AnimeDetailResponse:
    import json
    import re
    genres = [g.genre for g in anime.genres] if hasattr(anime, "genres") and anime.genres else []
    tags = [t.name for t in anime.tags] if hasattr(anime, "tags") and anime.tags else []

    # Parse relations if stored
    relations_list: List[AnimeRelationItem] = []
    if getattr(anime, "relations_json", None):
        try:
            raw_rels = json.loads(anime.relations_json)
            if isinstance(raw_rels, list):
                relations_list = [AnimeRelationItem.model_validate(r) for r in raw_rels]
        except Exception:
            relations_list = []

    # Parse themes if stored
    themes_item: Optional[ThemeSongsItem] = None
    if getattr(anime, "themes_json", None):
        try:
            raw_themes = json.loads(anime.themes_json)
            if isinstance(raw_themes, dict):
                themes_item = ThemeSongsItem(
                    openings=raw_themes.get("openings") or [],
                    endings=raw_themes.get("endings") or [],
                )
        except Exception:
            themes_item = None

    # Stills / screenshots
    screenshots: List[str] = []
    gallery_images: List[AnimeImageResponse] = []
    if hasattr(anime, "images") and anime.images:
        for img in anime.images:
            gallery_images.append(AnimeImageResponse.model_validate(img))
            if getattr(img, "image_type", None) in ("screenshot", "still") and img.image_url:
                if img.image_url not in screenshots:
                    screenshots.append(img.image_url)
    if hasattr(anime, "episodes_list") and anime.episodes_list:
        for ep in anime.episodes_list:
            thumb = getattr(ep, "thumbnail_url", None)
            if thumb and thumb not in screenshots:
                screenshots.append(thumb)

    clean_short_desc = None
    if anime.description:
        clean = re.sub(r"<[^>]+>", "", anime.description).strip()
        clean = " ".join(clean.split())
        clean_short_desc = clean[:160].rsplit(" ", 1)[0] + "..." if len(clean) > 160 else clean

    trailer_url = getattr(anime, "trailer_url", None)
    if not trailer_url:
        for link in getattr(anime, "streaming_links", []):
            if "youtube.com" in link.url.lower() or "youtu.be" in link.url.lower():
                trailer_url = link.url
                break

    synonyms: List[str] = []
    if getattr(anime, "synonyms_json", None):
        try:
            parsed_syns = json.loads(anime.synonyms_json)
            if isinstance(parsed_syns, list):
                synonyms = parsed_syns
        except Exception:
            synonyms = []

    staff_list: List[Dict[str, Any]] = []
    if getattr(anime, "staff_json", None):
        try:
            parsed_staff = json.loads(anime.staff_json)
            if isinstance(parsed_staff, list):
                staff_list = parsed_staff
        except Exception:
            staff_list = []

    next_airing_item: Optional[NextAiringEpisodeItem] = None
    if getattr(anime, "next_airing_episode_json", None):
        try:
            raw_next = json.loads(anime.next_airing_episode_json)
            if isinstance(raw_next, dict) and raw_next.get("episode") and raw_next.get("airingAt"):
                airing_at_ts = int(raw_next["airingAt"])
                now_ts = int(utc_now().timestamp())
                next_airing_item = NextAiringEpisodeItem(
                    episode=int(raw_next["episode"]),
                    airing_at=airing_at_ts,
                    time_until_airing=max(0, airing_at_ts - now_ts),
                )
        except Exception:
            next_airing_item = None

    aired_str = AnimeService.format_aired_string(
        anime.start_date,
        anime.end_date,
        anime.status,
        anime.format,
        anime.season,
        anime.season_year,
    )

    from app.services.audio_streaming_service import AudioStreamingService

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

    manga_ch = getattr(anime, "manga_start_chapter", None)
    manga_vol = getattr(anime, "manga_start_volume", None)
    manga_url = getattr(anime, "manga_read_url", None)
    manga_src_al_id = getattr(anime, "manga_source_anilist_id", None)
    orig_src_upper = (getattr(anime, "original_source", None) or "").strip().upper()
    if manga_ch or manga_vol:
        continuation_status = "VERIFIED"
    elif orig_src_upper == "ORIGINAL":
        continuation_status = "ORIGINAL"
    elif manga_url or manga_src_al_id:
        continuation_status = "SOURCE_LINKED"
    else:
        continuation_status = "UNAVAILABLE"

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
        start_date=anime.start_date,
        end_date=anime.end_date,
        aired_string=aired_str,
        avg_score=anime.avg_score,
        popularity=anime.popularity,
        trending=anime.trending,
        source=anime.source,
        is_custom=anime.is_custom,
        fetched_at=anime.fetched_at,
        trailer_url=trailer_url,
        trailer_site=getattr(anime, "trailer_site", None),
        trailer_thumbnail=getattr(anime, "trailer_thumbnail", None),
        imdb_id=anime.imdb_id,
        imdb_rating=anime.imdb_rating,
        imdb_votes=anime.imdb_votes,
        age_rating=getattr(anime, "age_rating", None),
        age_rating_guide=getattr(anime, "age_rating_guide", None),
        country_of_origin=getattr(anime, "country_of_origin", None),
        original_source=getattr(anime, "original_source", None),
        synonyms=synonyms,
        staff=staff_list,
        broadcast_day=getattr(anime, "broadcast_day", None),
        broadcast_time=getattr(anime, "broadcast_time", None),
        next_airing_episode=next_airing_item,
        manga_source_type=anime.manga_source_type,
        manga_start_chapter=manga_ch,
        manga_start_volume=manga_vol,
        manga_adapted_range=getattr(anime, "manga_adapted_range", None),
        manga_adaptation_notes=anime.manga_adaptation_notes,
        manga_skipped_notes=getattr(anime, "manga_skipped_notes", None),
        manga_read_url=manga_url,
        manga_source_anilist_id=manga_src_al_id,
        manga_verification_source=getattr(anime, "manga_verification_source", None),
        continuation_status=continuation_status,
        canon_breakdown=canon_breakdown,
        genres=genres,
        tags=tags,
        available_languages=AudioStreamingService.resolve_available_languages(anime),
        watch_platforms=AudioStreamingService.resolve_watch_platforms(anime),
        audio_tracks=[AnimeAudioTrackResponse.model_validate(t) for t in getattr(anime, "audio_tracks", [])],
        characters=anime.characters or [],
        episodes_list=eps_list,
        streaming_links=[StreamingLinkResponse.from_orm_link(l) for l in getattr(anime, "streaming_links", [])],
        studios=anime.studios or [],
        screenshots=screenshots,
        gallery_images=gallery_images,
        relations=relations_list,
        themes=themes_item,
        data_source=getattr(anime, "_fetched_source", None) or "local_db",
        is_cache_hit=not bool(getattr(anime, "_fetched_source", None)),
    )


# ─── Overview & BI Analytics ─────────────────────────────────────────────────

@router.get("/dashboard", response_model=AdminDashboardStats)
async def get_dashboard_overview(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get operational database statistics and API health for administrative dashboard."""
    return await AdminService.get_dashboard_stats(db)


@router.get("/analytics/overview", response_model=AdminAnalyticsOverview)
async def get_analytics_overview(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get extended enterprise KPIs, 14-day growth time-series, and search gap telemetry."""
    return await AdminService.get_analytics_overview(db)


# ─── Catalog CRUD, Bulk Import & Asset Repair ─────────────────────────────────

@router.get("/anime", response_model=AdminAnimePagination)
async def list_catalog_anime(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    q: Optional[str] = Query(None),
    filter_by: str = Query("all"),
    genre: Optional[str] = Query(None),
    sort_by: str = Query("updated_desc"),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
):
    """Paginated searchable catalog view for admin data grids."""
    return await AdminService.list_anime(
        db,
        q=q,
        filter_by=filter_by,
        genre=genre,
        sort_by=sort_by,
        page=page,
        per_page=per_page,
    )


@router.get("/anime/genres", response_model=List[GenreCountItem])
async def list_catalog_genres(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Return local database genres with active anime counts."""
    return await AdminService.list_genres(db)


@router.get("/anime/{anime_id}", response_model=AnimeDetailResponse)
async def get_admin_anime_detail(
    anime_id: int,
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Fetch complete anime record including episodes, streaming links, studios & tags for editing."""
    anime = await AdminService._reload_anime(db, anime_id)
    return _to_anime_detail_response(anime)


@router.get("/anime/{anime_id}/cache-status", response_model=AnimeCacheAuditStatus)
async def get_anime_cache_status(
    anime_id: int,
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve detailed cache status and dynamic metrics breakdown for an anime title."""
    return await AnimeService.get_cache_status(db, anime_id)


@router.post("/anime/{anime_id}/catch-everything", response_model=AnimeCacheAuditStatus)
async def trigger_catch_everything(
    anime_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Catch everything for this anime: covers, banners, stills, episodes, cast, and relations."""
    return await AnimeService.catch_everything(db, anime_id)


@router.post("/anime/{anime_id}/refresh-metrics", response_model=AnimeCacheAuditStatus)
async def trigger_refresh_dynamic_metrics(
    anime_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Refresh dynamic, volatile metrics (ratings, scores, popularity, rank, schedule) without re-downloading media."""
    return await AnimeService.refresh_dynamic_metrics(db, anime_id)


@router.post("/anime", response_model=AnimeDetailResponse, status_code=status.HTTP_201_CREATED)
async def create_custom_anime(
    request: Request,
    data: CustomAnimeCreate,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Manually register a custom anime entry."""
    anime = await AdminService.create_custom_anime(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )
    return _to_anime_detail_response(anime)


@router.patch("/anime/{anime_id}", response_model=AnimeDetailResponse)
async def update_anime_entry(
    anime_id: int,
    request: Request,
    data: CustomAnimeUpdate,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Edit an existing anime entry's metadata, artwork, genres, tags, or studios."""
    anime = await AdminService.update_anime(
        db, anime_id, data, actor=current_user, ip_address=_client_ip(request)
    )
    return _to_anime_detail_response(anime)


@router.post("/anime/import", response_model=AnimeDetailResponse, status_code=status.HTTP_201_CREATED)
async def import_anime_from_anilist(
    request: Request,
    data: AnimeImportRequest,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Import anime into database directly using an AniList ID."""
    anime = await AdminService.import_from_anilist(
        db, data.anilist_id, actor=current_user, ip_address=_client_ip(request)
    )
    return _to_anime_detail_response(anime)


@router.post("/anime/bulk-import", response_model=BulkImportResponse)
async def bulk_import_from_anilist(
    request: Request,
    data: BulkImportRequest,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Batch-import up to 50 AniList IDs in a single operation."""
    return await AdminService.bulk_import_from_anilist(
        db, data.anilist_ids, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/anime/bulk-delete", response_model=BulkDeleteResponse)
async def bulk_delete_anime_entries(
    request: Request,
    data: BulkIdsRequest,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete up to 100 anime catalog records in one transaction."""
    return await AdminService.bulk_delete_anime(
        db, data.ids, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/anime/repair-assets")
async def repair_missing_assets(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: int = Query(10, ge=1, le=25),
):
    """Scan entries missing cover/banner artwork and refresh them from AniList."""
    return await AdminService.repair_missing_assets(
        db, limit=limit, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/anime/backfill-relations")
async def backfill_catalog_relations(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: int = Query(25, ge=1, le=100),
):
    """Scan and backfill franchise relations graph (Story order, Release order, Canon only) for catalog titles."""
    return await AnimeService.backfill_relations(db, limit=limit)


@router.post("/catalog/reverify/start", response_model=Dict[str, Any])
async def start_catalog_reverify(
    request: Request,
    data: CatalogReverifyStartRequest,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
):
    """Start autonomous background catalog re-verification, storage integrity check and healing."""
    return await catalog_integrity_service.start(
        mode=data.mode,
        max_rpm=data.max_rpm,
        target_ids=data.target_ids,
        limit=data.limit,
    )


@router.get("/catalog/reverify/status", response_model=CatalogReverifyStatusResponse)
async def get_catalog_reverify_status(
    _: Annotated[User, Depends(require_admin)],
):
    """Retrieve real-time telemetry and progress of the catalog re-verification crawler."""
    return CatalogReverifyStatusResponse.model_validate(catalog_integrity_service.get_status())


@router.post("/catalog/reverify/stop", response_model=Dict[str, Any])
async def stop_catalog_reverify(
    _: Annotated[User, Depends(require_permission("sync:trigger"))],
):
    """Signal the active catalog re-verification crawler to halt safely."""
    return await catalog_integrity_service.stop()


@router.get("/catalog/integrity/summary", response_model=CatalogIntegritySummaryResponse)
async def get_catalog_integrity_summary(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Return catalog-wide DB and storage verification summary plus live upstream rate-limit telemetry."""
    return await catalog_integrity_service.get_catalog_summary(db)


@router.get("/catalog/integrity/anime/{anime_id}", response_model=AnimeCacheAuditStatus)
async def audit_single_anime_integrity(
    anime_id: int,
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Run live 2-layer DB completeness and physical storage verification for one anime."""
    return await catalog_integrity_service.audit_anime(db, anime_id, verify_storage=True, persist=True)


@router.post("/catalog/integrity/start", response_model=Dict[str, Any])
async def start_catalog_integrity_sweep(
    request: Request,
    data: CatalogReverifyStartRequest,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
):
    """Start a rate-limited, checkpoint-resumable catalog verification/repair sweep."""
    return await catalog_integrity_service.start(
        mode=data.mode,
        max_rpm=data.max_rpm,
        target_ids=data.target_ids,
        limit=data.limit,
    )


@router.get("/catalog/integrity/status", response_model=CatalogReverifyStatusResponse)
async def get_catalog_integrity_status(
    _: Annotated[User, Depends(require_admin)],
):
    """Return live progress telemetry for the catalog integrity service."""
    return CatalogReverifyStatusResponse.model_validate(catalog_integrity_service.get_status())


@router.post("/catalog/integrity/stop", response_model=Dict[str, Any])
async def stop_catalog_integrity_sweep(
    _: Annotated[User, Depends(require_permission("sync:trigger"))],
):
    """Gracefully stop the running catalog integrity verification/repair sweep."""
    return await catalog_integrity_service.stop()


@router.post("/catalog/fetch/{anime_id}", response_model=OnlineFetchResultResponse)
async def fetch_anime_from_online_sources(
    anime_id: int,
    data: OnlineFetchAnimeRequest,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Invoke the unified online ingestion service for one anime at ADMIN priority."""
    if data.scopes:
        requested = {s.strip().lower() for s in data.scopes if s and s.strip()}
        invalid = requested - FetchScope.ALL
        if invalid:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Unsupported fetch scopes: {', '.join(sorted(invalid))}",
            )
        scopes = frozenset(requested)
    else:
        scopes = FetchScope.ALL

    res = await anime_online_fetch_service.fetch_and_ingest_anime(
        db,
        anime_id=anime_id,
        scopes=scopes,
        cache_media=data.cache_media,
        force_refresh=data.force_refresh,
        priority=RequestPriority.ADMIN,
        commit=True,
    )
    if res.status == "NOT_FOUND":
        raise HTTPException(status_code=404, detail=f"Anime {anime_id} not found")
    await catalog_integrity_service.audit_anime(db, anime_id, verify_storage=True, persist=True)
    return res


@router.get("/anime/{anime_id}/relations", response_model=List[AnimeRelationItem])
async def list_anime_relations(
    anime_id: int,
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve full franchise watch order & relation graph for an anime."""
    raw = await AdminService.list_anime_relations(db, anime_id)
    return [AnimeRelationItem.model_validate(r) for r in raw]


@router.post("/anime/{anime_id}/relations", response_model=List[AnimeRelationItem], status_code=status.HTTP_201_CREATED)
async def add_anime_relation(
    anime_id: int,
    data: AnimeRelationUpsert,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Add a new franchise relation (with story watch order weight and canon status)."""
    raw = await AdminService.add_anime_relation(
        db, anime_id, data, actor=current_user, ip_address=_client_ip(request)
    )
    return [AnimeRelationItem.model_validate(r) for r in raw]


@router.put("/anime/{anime_id}/relations/{relation_index}", response_model=List[AnimeRelationItem])
async def update_anime_relation(
    anime_id: int,
    relation_index: int,
    data: AnimeRelationUpsert,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update an existing franchise relation's order, canon flag, or metadata."""
    raw = await AdminService.update_anime_relation(
        db, anime_id, relation_index, data, actor=current_user, ip_address=_client_ip(request)
    )
    return [AnimeRelationItem.model_validate(r) for r in raw]


@router.delete("/anime/{anime_id}/relations/{relation_index}", response_model=List[AnimeRelationItem])
async def delete_anime_relation(
    anime_id: int,
    relation_index: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Remove a franchise relation from an anime (Admin or Super Admin only)."""
    raw = await AdminService.delete_anime_relation(
        db, anime_id, relation_index, actor=current_user, ip_address=_client_ip(request)
    )
    return [AnimeRelationItem.model_validate(r) for r in raw]


@router.delete("/anime/{id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_anime_entry(
    id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete an anime record (Admin or Super Admin only)."""
    await AdminService.delete_anime(
        db, id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/anime/{id}/restore", response_model=AdminAnimeRow)
async def restore_anime_entry(
    id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Restore a soft-deleted anime record from trash (Admin or Super Admin only)."""
    return await AdminService.restore_anime(
        db, id, actor=current_user, ip_address=_client_ip(request)
    )


# ─── Episodes & Streaming Links ───────────────────────────────────────────────

@router.post("/anime/{anime_id}/episodes", response_model=EpisodeResponse)
async def upsert_anime_episode(
    anime_id: int,
    request: Request,
    data: AdminEpisodeUpsert,
    current_user: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create or update an episode guide entry (including canon/filler/recap flags)."""
    ep = await AdminService.upsert_episode(
        db, anime_id, data, actor=current_user, ip_address=_client_ip(request)
    )
    return EpisodeResponse.model_validate(ep)


@router.delete("/anime/{anime_id}/episodes/{episode_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_anime_episode(
    anime_id: int,
    episode_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete an episode guide entry (Admin or Super Admin only)."""
    await AdminService.delete_episode(
        db, anime_id, episode_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/anime/{anime_id}/streaming-links", response_model=StreamingLinkResponse, status_code=status.HTTP_201_CREATED)
async def add_streaming_link(
    anime_id: int,
    request: Request,
    data: AdminStreamingLinkCreate,
    current_user: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    link = await AdminService.add_streaming_link(
        db, anime_id, data, actor=current_user, ip_address=_client_ip(request)
    )
    return StreamingLinkResponse.from_orm_link(link)


@router.delete("/anime/{anime_id}/streaming-links/{link_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_streaming_link(
    anime_id: int,
    link_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a streaming link (Admin or Super Admin only)."""
    await AdminService.delete_streaming_link(
        db, anime_id, link_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/anime/{anime_id}/images", response_model=List[AnimeImageResponse])
async def list_anime_images(
    anime_id: int,
    _: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.list_anime_images(db, anime_id)


@router.post("/anime/{anime_id}/images", response_model=AnimeImageResponse, status_code=status.HTTP_201_CREATED)
async def add_anime_image(
    anime_id: int,
    request: Request,
    data: AnimeImageCreate,
    current_user: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.add_anime_image(
        db, anime_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.delete("/anime/{anime_id}/images/{image_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_anime_image(
    anime_id: int,
    image_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete an anime image asset (Admin or Super Admin only)."""
    await AdminService.delete_anime_image(
        db, anime_id, image_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ─── Upcoming Anime & Weekly Airing Schedule ──────────────────────────────────

@router.get("/upcoming", response_model=AdminUpcomingListResponse)
async def list_upcoming_anime_admin(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    q: Optional[str] = Query(None),
    readiness: str = Query("all", pattern="^(all|confirmed_date|season_locked|tba|custom)$"),
    format: Optional[str] = Query(None),
    season: Optional[str] = Query(None),
    season_year: Optional[int] = Query(None, ge=1950, le=2035),
    sort_by: str = Query("soonest", pattern="^(soonest|popularity_desc|updated_desc|title_asc)$"),
    page: int = Query(1, ge=1),
    per_page: int = Query(24, ge=1, le=100),
):
    """Paginated searchable upcoming anime catalog with readiness filters and KPIs."""
    return await UpcomingScheduleService.list_upcoming_anime(
        db,
        q=q,
        readiness=readiness,
        format=format,
        season=season,
        season_year=season_year,
        sort_by=sort_by,
        page=page,
        per_page=per_page,
    )


@router.get("/upcoming/weekly-schedule", response_model=AdminWeeklyScheduleResponse)
async def get_admin_weekly_schedule(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    tz_offset_min: int = Query(0, ge=-720, le=840),
    q: Optional[str] = Query(None),
    format: Optional[str] = Query(None),
    dubbed_only: bool = Query(False),
    source_filter: str = Query("all", pattern="^(all|anilist|custom)$"),
):
    """Return cached 7-day weekly airing schedule grouped by local weekday."""
    return await UpcomingScheduleService.get_weekly_schedule(
        db,
        tz_offset_min=tz_offset_min,
        q=q,
        format=format,
        dubbed_only=dubbed_only,
        source_filter=source_filter,
    )


@router.put("/upcoming/weekly-schedule/{anime_id}", response_model=WeeklyScheduleSlotItem)
async def upsert_admin_schedule_slot(
    anime_id: int,
    request: Request,
    data: AdminScheduleSlotUpsert,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create or override a weekly airing schedule slot for an anime and refresh caches."""
    return await UpcomingScheduleService.upsert_schedule_slot(
        db,
        anime_id=anime_id,
        data=data,
        actor=current_user,
        ip_address=_client_ip(request),
    )


@router.delete("/upcoming/weekly-schedule/slots/{slot_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_admin_schedule_slot(
    slot_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a weekly airing schedule slot entry and invalidate caches."""
    await UpcomingScheduleService.delete_schedule_slot(
        db,
        slot_id=slot_id,
        actor=current_user,
        ip_address=_client_ip(request),
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/upcoming/sync", response_model=UpcomingSyncTriggerResponse)
async def trigger_upcoming_weekly_sync(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    body: Optional[UpcomingSyncTriggerRequest] = None,
):
    """Trigger the daily one-time upcoming + weekly schedule sync (use force=true to bypass daily guard)."""
    force = bool(body.force) if body else False
    return await UpcomingScheduleService.run_daily_sync(
        db,
        force=force,
        actor=current_user,
        ip_address=_client_ip(request),
    )


@router.get("/upcoming/sync-status", response_model=UpcomingSyncStatusResponse)
async def get_upcoming_weekly_sync_status(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: int = Query(10, ge=1, le=50),
):
    """Return daily sync lock state, cache TTL metadata, and recent sync run history."""
    return await UpcomingScheduleService.get_sync_status(db, limit=limit)


# ─── Editorial Curations ──────────────────────────────────────────────────────

@router.get("/curations", response_model=List[EditorialCurationItem])
async def list_curations(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    surface: Optional[str] = Query(None),
    include_deleted: bool = Query(False),
):
    return await AdminService.list_curations(db, surface=surface, include_deleted=include_deleted)


@router.post("/curations", response_model=EditorialCurationItem, status_code=status.HTTP_201_CREATED)
async def create_curation(
    request: Request,
    data: EditorialCurationCreate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.create_curation(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.patch("/curations/{curation_id}", response_model=EditorialCurationItem)
async def update_curation(
    curation_id: int,
    request: Request,
    data: EditorialCurationUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.update_curation(
        db, curation_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/curations/bulk-delete", response_model=BulkDeleteResponse)
async def bulk_delete_curations(
    request: Request,
    data: BulkIdsRequest,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Bulk delete curation records (Admin or Super Admin only)."""
    return await AdminService.bulk_delete_curations(
        db, data.ids, actor=current_user, ip_address=_client_ip(request)
    )


@router.delete("/curations/{curation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_curation(
    curation_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a curation record (Admin or Super Admin only)."""
    await AdminService.delete_curation(
        db, curation_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/curations/{curation_id}/restore", response_model=EditorialCurationItem)
async def restore_curation(
    curation_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Restore a soft-deleted curation record from trash (Admin or Super Admin only)."""
    return await AdminService.restore_curation(
        db, curation_id, actor=current_user, ip_address=_client_ip(request)
    )


# ─── Hall of Fame / Podium Management ─────────────────────────────────────────

@router.get("/hall-of-fame", response_model=AdminHallOfFameResponse)
async def get_admin_hall_of_fame(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    era: str = Query("2026", description="Era or year e.g. '2026', '2025', '2024', '2010s', 'Classics'"),
):
    """Retrieve Hall of Fame podium slots for an era with pinned vs algorithmic status."""
    return await AdminService.get_hall_of_fame_slots(db, era=era)


@router.post("/hall-of-fame/slot", response_model=AdminHallOfFameResponse)
async def set_admin_hall_of_fame_slot(
    request: Request,
    data: AdminHallOfFameSlotUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Set or override an anime in a Hall of Fame podium slot (#1, #2, or #3)."""
    return await AdminService.set_hall_of_fame_slot(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.delete("/hall-of-fame/slot/{curation_id}", response_model=AdminHallOfFameResponse)
async def clear_admin_hall_of_fame_slot(
    curation_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Remove a podium pin and revert the slot to algorithmic score ranking (Admin or Super Admin only)."""
    return await AdminService.clear_hall_of_fame_slot(
        db, curation_id, actor=current_user, ip_address=_client_ip(request)
    )


# ─── Users, RBAC & Community Moderation ───────────────────────────────────────

@router.get("/permissions", response_model=AdminPermissionsCatalogResponse)
async def get_permissions_catalog(
    _: Annotated[User, Depends(require_admin)],
):
    """Return available granular permissions and default permission presets per role."""
    return AdminPermissionsCatalogResponse(
        permissions=[AdminPermissionMeta(**item) for item in PERMISSION_CATALOG],
        role_defaults={role: list(perms) for role, perms in ROLE_DEFAULT_PERMISSIONS.items()},
    )


@router.get("/users", response_model=AdminUserPagination)
async def list_users(
    _: Annotated[User, Depends(require_roles("moderator"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    q: Optional[str] = Query(None),
    role: Optional[str] = Query(None),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
):
    return await AdminService.list_users(db, q=q, role=role, page=page, per_page=per_page)


@router.post("/users", response_model=AdminUserItem, status_code=status.HTTP_201_CREATED)
async def create_user_account(
    request: Request,
    data: AdminUserCreateRequest,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create a new user or staff account with role and optional custom permissions."""
    return await AdminService.create_user(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/users/bulk-action", response_model=AdminBulkActionResponse)
async def bulk_user_action(
    request: Request,
    data: AdminBulkUserActionRequest,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Bulk activate, suspend, or delete selected user accounts safely."""
    return await AdminService.bulk_user_action(
        db, data.ids, data.action, actor=current_user, ip_address=_client_ip(request)
    )


@router.patch("/users/{user_id}/role", response_model=AdminUserItem)
async def update_user_role(
    user_id: int,
    request: Request,
    data: AdminUserRoleUpdate,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    user = await AdminService.update_user_role(
        db, user_id, data.role, actor=current_user, ip_address=_client_ip(request)
    )
    return AdminService.serialize_user_item(user)


@router.patch("/users/{user_id}/permissions", response_model=AdminUserItem)
async def update_user_permissions(
    user_id: int,
    request: Request,
    data: AdminUserPermissionsUpdate,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Assign custom permission overrides or reset back to role defaults (permissions=null)."""
    return await AdminService.update_user_permissions(
        db, user_id, data.permissions, actor=current_user, ip_address=_client_ip(request)
    )


@router.patch("/users/{user_id}/status", response_model=AdminUserItem)
async def update_user_status(
    user_id: int,
    request: Request,
    data: AdminUserStatusUpdate,
    current_user: Annotated[User, Depends(require_roles("moderator"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    user = await AdminService.update_user_status(
        db, user_id, data.is_active, actor=current_user, ip_address=_client_ip(request)
    )
    return AdminService.serialize_user_item(user)


@router.patch("/users/{user_id}/pro", response_model=AdminUserItem)
async def update_user_pro_status(
    user_id: int,
    request: Request,
    payload: AdminUserProUpdateRequest,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Toggle Pro membership flag on a user account (unlimited edits, golden slime, PRO badge)."""
    from app.dependencies import invalidate_user_auth_cache
    target = await db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    is_pro = payload.is_pro
    target.is_pro = is_pro
    await db.commit()
    await db.refresh(target)
    await invalidate_user_auth_cache(user_id)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="user.pro_toggle",
        target_type="user",
        target_id=str(user_id),
        summary=f"Set Pro status for '{target.username}' to {is_pro}",
        changes={"is_pro": is_pro},
        ip_address=_client_ip(request),
    )
    return AdminService.serialize_user_item(target)


@router.post("/users/{user_id}/reset-2fa")
async def admin_reset_user_two_factor(
    user_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Admin override to reset 2FA for a user account with audit trail logging."""
    from app.services.auth_service import AuthService
    return await AuthService.admin_reset_two_factor(
        db, target_user_id=user_id, admin_user=current_user, ip_address=_client_ip(request)
    )


@router.get("/users/{user_id}/sessions")
async def admin_list_user_sessions(
    user_id: int,
    _: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Inspect active device sessions and recent auth security events for a user."""
    from app.services.auth_service import AuthService
    target = await db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    active = await AuthService.list_active_sessions(db, target, current_sid=None)
    events = await AuthService.list_security_events(db, user_id=user_id, limit=30, offset=0)
    return {
        "user_id": user_id,
        "role": target.role,
        "sessions": active.model_dump(mode="json")["sessions"],
        "total": active.total,
        "is_staff_capped": active.is_staff_capped,
        "max_concurrent_sessions": active.max_concurrent_sessions,
        "security_events": events.model_dump(mode="json")["events"],
    }


@router.delete("/users/{user_id}/sessions/{session_id}")
async def admin_revoke_user_session(
    user_id: int,
    session_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Force sign-out a specific device session for a user account."""
    from app.auth.session_meta import extract_session_metadata
    from app.services.admin_service import ROLE_RANK
    from app.services.auth_service import AuthService
    target = await db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    if (
        current_user.id != target.id
        and current_user.role != "super_admin"
        and ROLE_RANK.get(target.role, 0) >= ROLE_RANK.get(current_user.role, 0)
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Insufficient role hierarchy to revoke sessions for this account.",
        )
    revoked = await AuthService.revoke_session_by_id(
        db,
        user_id=user_id,
        session_id=session_id,
        reason="admin_revoked",
        actor_info=extract_session_metadata(request),
    )
    if not revoked:
        raise HTTPException(status_code=404, detail="Active session not found")
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="user.session_revoke",
        target_type="user",
        target_id=str(user_id),
        summary=f"Revoked active session {session_id} for '{target.username}'",
        changes={"session_id": session_id},
        ip_address=_client_ip(request),
    )
    return {"revoked_count": 1, "message": "Session revoked."}


@router.delete("/users/{user_id}/sessions")
async def admin_revoke_all_user_sessions(
    user_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("users:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Force sign-out all active device sessions for a user account."""
    from app.auth.session_meta import extract_session_metadata
    from app.services.admin_service import ROLE_RANK
    from app.services.auth_service import AuthService
    target = await db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    if (
        current_user.id != target.id
        and current_user.role != "super_admin"
        and ROLE_RANK.get(target.role, 0) >= ROLE_RANK.get(current_user.role, 0)
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Insufficient role hierarchy to revoke sessions for this account.",
        )
    count = await AuthService.revoke_other_sessions(
        db,
        user_id=user_id,
        keep_sid=None,
        reason="admin_revoked",
        actor_info=extract_session_metadata(request),
    )
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="user.sessions_revoke_all",
        target_type="user",
        target_id=str(user_id),
        summary=f"Revoked {count} active session(s) for '{target.username}'",
        changes={"revoked_count": count},
        ip_address=_client_ip(request),
    )
    return {"revoked_count": count, "message": f"Revoked {count} active session(s)."}



@router.get("/users/{user_id}/insights", response_model=UserBehaviorInsightsResponse)
async def get_user_analytics_insights(
    user_id: int,
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve full behavioral profile, taste radar, and dwell stats for a specific user."""
    user = await db.get(User, user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    return await AnalyticsService.get_user_behavior_insights(db, user=user)


@router.get("/users/{user_id}/timeline", response_model=UserTimelineResponse)
async def get_user_activity_timeline(
    user_id: int,
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: int = Query(50, ge=1, le=100),
):
    """Retrieve chronological event audit log for a specific user."""
    user = await db.get(User, user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    return await AnalyticsService.get_user_activity_timeline(db, user_id=user_id, limit=limit)


@router.get("/analytics/raw-events", response_model=RawBehaviorEventsResponse)
async def list_raw_behavior_events(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    q: Optional[str] = Query(None),
    category: Optional[str] = Query(None),
    event_name: Optional[str] = Query(None),
    device_class: Optional[str] = Query(None),
    platform: Optional[str] = Query(None),
    user_id: Optional[int] = Query(None),
    page: int = Query(1, ge=1),
    per_page: int = Query(25, ge=1, le=100),
):
    """Query paginated raw telemetry event logs with multi-attribute filtering."""
    return await AnalyticsService.get_raw_behavior_events(
        db,
        q=q,
        category=category,
        event_name=event_name,
        device_class=device_class,
        platform=platform,
        user_id=user_id,
        page=page,
        per_page=per_page,
    )


@router.get("/analytics/device-stats", response_model=DeviceEnvironmentStatsResponse)
async def get_device_and_environment_statistics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    window_days: int = Query(30, ge=1, le=365),
    user_id: Optional[int] = Query(None, description="Optional user ID filter for user-scoped device stats"),
):
    """Aggregate hardware, platform, hourly distribution and viewport statistics."""
    return await AnalyticsService.get_device_and_environment_stats(db, window_days=window_days, user_id=user_id)


@router.get("/ratings", response_model=AdminRatingPagination)
async def list_community_ratings(
    _: Annotated[User, Depends(require_roles("moderator"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    q: Optional[str] = Query(None),
    user_id: Optional[int] = Query(None),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
):
    return await AdminService.list_ratings(db, q=q, user_id=user_id, page=page, per_page=per_page)


@router.post("/ratings/bulk-delete", response_model=BulkDeleteResponse)
async def bulk_delete_community_ratings(
    request: Request,
    data: BulkIdsRequest,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.bulk_delete_ratings(
        db, data.ids, actor=current_user, ip_address=_client_ip(request)
    )


@router.delete("/ratings/{rating_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_community_rating(
    rating_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await AdminService.delete_rating(
        db, rating_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/community/moderation-policy", response_model=CommunityModerationPolicyResponse)
async def get_community_moderation_policy(
    _: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve post review requirement toggle and blocked text terms."""
    return await community_service.get_community_moderation_policy(db)


@router.put("/community/moderation-policy", response_model=CommunityModerationPolicyResponse)
async def update_community_moderation_policy(
    payload: CommunityModerationPolicyUpdate,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update post review toggle and blocked text filter rules."""
    return await community_service.update_community_moderation_policy(
        db=db,
        payload=payload,
        actor=current_user,
        ip_address=_client_ip(request),
    )


@router.post("/community/posts/bulk-delete", response_model=BulkDeleteResponse)
async def bulk_delete_community_posts(
    request: Request,
    data: BulkIdsRequest,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.bulk_delete_posts(
        db, data.ids, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/community/posts/{post_id}/review", response_model=PostDetailResponse)
async def review_community_post(
    post_id: int,
    payload: PostReviewRequest,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("moderator", "admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Review and verify a post by a moderator or admin (approve & publish or reject)."""
    return await community_service.review_post(
        db=db,
        post_id=post_id,
        reviewer=current_user,
        payload=payload,
        ip_address=_client_ip(request),
    )


@router.get("/community/watch-party/rooms", response_model=List[WatchPartyRoomResponse])
async def admin_list_watch_party_rooms(
    _: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    include_closed: bool = Query(default=False),
    limit: int = Query(default=100, ge=1, le=200),
):
    """List live (and optionally closed) watch party rooms for admin monitoring."""
    from app.api.community import _live_room_response, _load_recent_watch_party_messages_by_room

    stmt = select(WatchPartyRoom)
    if not include_closed:
        stmt = stmt.where(WatchPartyRoom.is_closed.is_(False))
    rooms = list(
        (await db.execute(stmt.order_by(WatchPartyRoom.created_at.desc()).limit(limit)))
        .scalars()
        .all()
    )
    if not rooms:
        return []
    room_ids = [r.id for r in rooms]
    msgs_by_room, genres_map = await _load_recent_watch_party_messages_by_room(db, room_ids, per_room_limit=200)
    return [_live_room_response(r, msgs_by_room.get(r.id, []), anime_genres_map=genres_map) for r in rooms]


@router.post("/community/watch-party/rooms/{room_id}/kick", status_code=status.HTTP_204_NO_CONTENT)
async def admin_kick_watch_party_user(
    room_id: str,
    payload: WatchPartyKickRequest,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Kick and optionally ban a user from an active watch party room."""
    from app.api.community import _parse_handle_list

    room = (await db.execute(select(WatchPartyRoom).where(WatchPartyRoom.id == room_id))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=404, detail="Watch party room not found")
    target = payload.username.strip()
    if payload.ban:
        banned = _parse_handle_list(getattr(room, "banned_handles_json", None))
        if target.lower() not in {b.lower() for b in banned}:
            banned.append(target)
        room.banned_handles_json = json.dumps(banned)
    cohosts = [
        h for h in _parse_handle_list(getattr(room, "co_host_handles_json", None)) if h.lower() != target.lower()
    ]
    room.co_host_handles_json = json.dumps(cohosts)
    db.add(
        AdminAuditLog(
            actor_id=current_user.id,
            actor_username=current_user.username,
            action="community.watch_party.kick",
            target_type="watch_party_room",
            target_id=room_id,
            summary=f"Kicked '{target}' from watch party '{room.room_title[:100]}'",
            changes_json=json.dumps({"username": target, "ban": payload.ban}),
            ip_address=_client_ip(request),
        )
    )
    await db.commit()
    await watch_party_ws_manager.evict_user(room_id, target, reason="Removed by administrator")


@router.delete("/community/watch-party/rooms/{room_id}", status_code=status.HTTP_204_NO_CONTENT)
async def admin_close_watch_party(
    room_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Force-close a watch party room and disconnect WebSocket participants."""
    await community_v2_service.admin_close_watch_party_room(
        db=db,
        room_id=room_id,
        actor=current_user,
        ip_address=_client_ip(request),
    )


@router.get("/community/tier-lists", response_model=List[CommunityTierListResponse])
async def admin_list_community_tier_lists(
    _: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    q: Optional[str] = Query(default=None, max_length=120),
    include_hidden: bool = Query(default=True),
    limit: int = Query(default=50, ge=1, le=200),
):
    """List community tier lists for admin moderation, featuring, and hiding."""
    from app.api.community import _hydrate_tier_lists

    stmt = select(CommunityTierList)
    if not include_hidden:
        stmt = stmt.where(CommunityTierList.is_hidden.is_(False))
    if q and q.strip():
        like = f"%{escape_like(q.strip())}%"
        stmt = stmt.where(
            or_(
                CommunityTierList.title.ilike(like, escape="\\"),
                CommunityTierList.user_handle.ilike(like, escape="\\"),
            )
        )
    rows = list(
        (
            await db.execute(
                stmt.order_by(desc(CommunityTierList.is_featured), CommunityTierList.created_at.desc()).limit(limit)
            )
        )
        .scalars()
        .all()
    )
    return await _hydrate_tier_lists(db, rows)


@router.patch("/community/tier-lists/{tier_list_id}", response_model=CommunityTierListResponse)
async def admin_moderate_tier_list(
    tier_list_id: str,
    payload: AdminTierListModUpdate,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Toggle featured or hidden flags on a community tier list."""
    from app.api.community import _hydrate_tier_lists

    await community_v2_service.admin_update_tier_list(
        db=db,
        tier_list_id=tier_list_id,
        payload=payload,
        actor=current_user,
        ip_address=_client_ip(request),
    )
    tl = (await db.execute(select(CommunityTierList).where(CommunityTierList.id == tier_list_id))).scalar_one_or_none()
    if tl is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    hydrated = await _hydrate_tier_lists(db, [tl])
    if not hydrated:
        raise HTTPException(status_code=500, detail="Failed to hydrate tier list")
    return hydrated[0]


@router.delete("/community/tier-lists/{tier_list_id}", status_code=status.HTTP_204_NO_CONTENT)
async def admin_delete_tier_list(
    tier_list_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Permanently remove a community tier list with audit trail."""
    tl = (await db.execute(select(CommunityTierList).where(CommunityTierList.id == tier_list_id))).scalar_one_or_none()
    if tl is None:
        raise HTTPException(status_code=404, detail="Tier list not found")
    title = tl.title
    owner = tl.user_handle
    await db.delete(tl)
    db.add(
        AdminAuditLog(
            actor_id=current_user.id,
            actor_username=current_user.username,
            action="community.tier_list.delete",
            target_type="community_tier_list",
            target_id=tier_list_id,
            summary=f"Deleted tier list '{title[:100]}' by {owner}",
            changes_json=json.dumps({"deleted": True, "title": title, "owner": owner}),
            ip_address=_client_ip(request),
        )
    )
    await db.commit()


@router.get("/community/comments", response_model=List[AdminCommentModItem])
async def admin_list_community_comments(
    _: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    q: Optional[str] = Query(default=None, max_length=120),
    limit: int = Query(default=50, ge=1, le=200),
):
    """Search and audit recent community comments across all posts."""
    return await community_v2_service.list_admin_comments(db, q=q, limit=limit)


@router.delete("/community/comments/{comment_id}", status_code=status.HTTP_204_NO_CONTENT)
async def admin_delete_community_comment(
    comment_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("posts:moderate"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Soft-delete a community comment and record an audit log entry."""
    await community_service.delete_comment(db, comment_id, current_user)
    db.add(
        AdminAuditLog(
            actor_id=current_user.id,
            actor_username=current_user.username,
            action="community.comment.delete",
            target_type="post_comment",
            target_id=str(comment_id),
            summary=f"Moderated (soft-deleted) comment #{comment_id}",
            changes_json=json.dumps({"is_deleted": True}),
            ip_address=_client_ip(request),
        )
    )
    await db.commit()


# ─── Sync, Audit Logs, Feature Flags & Backups ────────────────────────────────

@router.post("/sync/trigger", status_code=status.HTTP_202_ACCEPTED)
async def trigger_sync_now(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    body: Optional[AdminSyncTriggerRequest] = None,
):
    """Trigger manual execution of sync jobs in background."""
    job = body.job if body else "all"
    return await AdminService.trigger_sync(
        db, job=job, actor=current_user, ip_address=_client_ip(request)
    )


@router.get("/sync/logs", response_model=List[SyncLogResponse])
async def get_recent_sync_logs(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    limit: int = Query(20, ge=1, le=100),
):
    """Retrieve history of background sync runs."""
    return await AdminService.get_sync_logs(db, limit)


@router.get("/source-logs", response_model=SourceLogPagination)
async def get_source_logs(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    source: Optional[str] = Query(None, description="Source provider: anilist, imdb, jikan, kitsu, background_sync"),
    status: Optional[str] = Query(None, description="Status filter: ALL, SUCCESS, ERRORS, RATE_LIMITED, etc."),
    search: Optional[str] = Query(None, description="Search term for item identifier, action, or error message"),
    cached: Optional[bool] = Query(None, description="Filter by cached status: true for cached, false for live upstream"),
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=200),
):
    """Retrieve fine-grained diagnostics and request logs for external upstreams."""
    return await AdminService.get_source_logs(
        db, source=source, status=status, search=search, cached=cached, page=page, page_size=page_size
    )


@router.get("/sources/health", response_model=SourceHealthResponse)
async def get_sources_health(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve real-time health, breaker status, and recent error telemetry for all upstream sources."""
    return await AdminService.get_sources_health(db)


@router.post("/sources/{source}/reset-breaker")
async def reset_source_breaker(
    source: str,
    current_user: Annotated[User, Depends(require_permission("sync:trigger"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    request: Request,
):
    """Manually reset a tripped circuit breaker for an external upstream."""
    reset_ok = await AdminService.reset_source_breaker(
        source, db=db, actor=current_user, ip_address=_client_ip(request)
    )
    return {"success": reset_ok, "message": f"Circuit breaker for source '{source}' has been reset."}


@router.get("/sources/queue-status")
async def get_sources_queue_status(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
):
    """Retrieve real-time rate limiter tokens, queue depth, and 429 prevention stats."""
    from app.services.sync.request_manager import upstream_request_manager
    return upstream_request_manager.get_metrics()


# ---------------------------------------------------------------------------
# API Observability & Telemetry Endpoints
# ---------------------------------------------------------------------------

@router.get("/api-telemetry/endpoints", response_model=ApiEndpointCatalogResponse)
async def get_api_endpoint_catalog(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
):
    """Retrieve all API endpoints with rolling health status, avg/p95 latency, and call volume."""
    return SecurityMonitorService.get_endpoint_metrics()


@router.get("/api-telemetry/queries", response_model=ApiQueryLogPagination)
async def get_api_query_logs(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    endpoint: Optional[str] = Query(None, description="Filter by canonical endpoint pattern or path prefix"),
    status: Optional[str] = Query(None, description="Filter by status: ALL, 2XX, 4XX, 5XX, THREATS"),
    search: Optional[str] = Query(None, description="Search by Request ID, IP address, or URL path"),
    min_latency_ms: Optional[float] = Query(None, description="Filter queries with latency greater than or equal to this threshold"),
    sort_by: str = Query("timestamp", description="Sort field: timestamp, latency_ms, status_code, method, path, actor, client_ip, client_platform, threat_score"),
    sort_dir: str = Query("desc", description="Sort direction: asc or desc"),
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=200),
):
    """Query live API request telemetry stream with fine-grained performance and threat filters."""
    return SecurityMonitorService.get_query_logs(
        endpoint=endpoint,
        status_filter=status,
        search=search,
        min_latency_ms=min_latency_ms,
        sort_by=sort_by,
        sort_dir=sort_dir,
        page=page,
        page_size=page_size,
    )


# ---------------------------------------------------------------------------
# Security Incidents & Visual Attack Flow Endpoints
# ---------------------------------------------------------------------------

@router.get("/security/incidents", response_model=SecurityIncidentPagination)
async def list_security_incidents(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    severity: Optional[str] = Query(None, description="Filter by severity: CRITICAL, HIGH, MEDIUM, LOW"),
    status: Optional[str] = Query(None, description="Filter by status: CONTAINED, BLOCKED, INVESTIGATING, QUARANTINED"),
):
    """Retrieve security incident dossiers with multi-stage attack kill-chain reconstructions."""
    return SecurityMonitorService.get_incidents(severity=severity, status=status)


@router.get("/security/incidents/{incident_id}", response_model=SecurityIncidentItem)
async def get_security_incident_detail(
    incident_id: str,
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
):
    """Retrieve deep forensic detail and full 5-stage attack kill-chain for a single incident."""
    incident = SecurityMonitorService.get_incident_by_id(incident_id)
    if not incident:
        raise HTTPException(status_code=404, detail="Security incident not found")
    return incident


@router.post("/security/incidents/{incident_id}/quarantine", response_model=QuarantineIpResponse)
async def quarantine_incident_source(
    incident_id: str,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Immediately quarantine the threat origin IP address identified in a security incident."""
    incident = SecurityMonitorService.get_incident_by_id(incident_id)
    if not incident:
        raise HTTPException(status_code=404, detail="Security incident not found")
    res = await SecurityMonitorService.quarantine_ip_async(
        ip=incident.source_ip,
        reason=f"Quarantined by admin {current_user.username} via incident {incident_id}",
        quarantined_by=current_user.username,
    )
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="security.quarantine_incident",
        target_type="ip",
        target_id=incident.source_ip,
        summary=f"Quarantined incident {incident_id} IP {incident.source_ip}",
        changes={"incident_id": incident_id, "ip": incident.source_ip},
        ip_address=_client_ip(request),
    )
    return res


@router.post("/security/quarantine", response_model=QuarantineIpResponse)
async def quarantine_ip_address(
    payload: QuarantineIpRequest,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Add an IP address to the active defensive quarantine jail."""
    res = await SecurityMonitorService.quarantine_ip_async(
        ip=payload.ip,
        reason=payload.reason or "Admin manual quarantine",
        quarantined_by=current_user.username,
    )
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="security.quarantine_ip",
        target_type="ip",
        target_id=payload.ip,
        summary=f"Manually quarantined IP {payload.ip}",
        changes={"reason": payload.reason},
        ip_address=_client_ip(request),
    )
    return res


@router.delete("/security/quarantine/{ip}", response_model=QuarantineIpResponse)
async def unquarantine_ip_address(
    ip: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Remove an IP address from the active quarantine jail."""
    res = await SecurityMonitorService.unquarantine_ip_async(ip, actor_name=current_user.username)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="security.unquarantine_ip",
        target_type="ip",
        target_id=ip,
        summary=f"Removed IP {ip} from quarantine jail",
        changes={},
        ip_address=_client_ip(request),
    )
    return res


# ---------------------------------------------------------------------------
# Threat Intelligence & Adversary Profiling Endpoints
# ---------------------------------------------------------------------------

@router.get("/security/threat-intel/overview", response_model=ThreatIntelOverview)
async def get_threat_intelligence_overview(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
):
    """Retrieve global threat intelligence metrics, infrastructure breakdown, and auto-quarantine rules."""
    return SecurityMonitorService.get_threat_intel_overview()


@router.get("/security/threat-intel/actors", response_model=ThreatActorPagination)
async def list_threat_actors(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    risk_level: Optional[str] = Query(None, description="Filter by risk level: CRITICAL, HIGH, MEDIUM, LOW"),
    infra_type: Optional[str] = Query(None, description="Filter by infrastructure: DATACENTER_VPS, TOR_VPN_PROXY, RESIDENTIAL_ISP"),
    search: Optional[str] = Query(None, description="Search by IP address, organization, or ASN"),
    quarantined_only: bool = Query(False, description="Only return actively quarantined hosts"),
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
):
    """Retrieve tracked adversary dossiers with ASN infrastructure, risk scores, and attack vectors."""
    return SecurityMonitorService.get_threat_actors(
        risk_level=risk_level,
        infra_type=infra_type,
        search=search,
        quarantined_only=quarantined_only,
        page=page,
        page_size=page_size,
    )


@router.get("/security/threat-intel/actors/{ip}", response_model=ThreatActorItem)
async def get_threat_actor_detail(
    ip: str,
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
):
    """Retrieve deep forensic profile and attack vectors for a single threat actor IP."""
    actor = SecurityMonitorService.get_threat_actor_by_ip(ip)
    if not actor:
        raise HTTPException(status_code=404, detail=f"Threat actor profile for IP '{ip}' not found")
    return actor


@router.post("/security/threat-intel/auto-quarantine-rules")
async def update_auto_quarantine_rules(
    payload: AutoQuarantineRulesPayload,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Configure automated quarantine rules based on behavioral threat risk thresholds."""
    res = SecurityMonitorService.set_auto_quarantine_rules(
        enabled=payload.enabled,
        threshold=payload.threshold,
    )
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="security.auto_quarantine_rules",
        target_type="security_policy",
        target_id="auto_quarantine",
        summary=f"Updated auto-quarantine rules (enabled={payload.enabled}, threshold={payload.threshold})",
        changes={"enabled": payload.enabled, "threshold": payload.threshold},
        ip_address=_client_ip(request),
    )
    return res


@router.get("/audit-logs", response_model=AdminAuditLogPagination)
async def get_audit_logs(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    action: Optional[str] = Query(None),
    target_type: Optional[str] = Query(None),
    page: int = Query(1, ge=1),
    per_page: int = Query(25, ge=1, le=100),
):
    return await AdminService.list_audit_logs(
        db, action=action, target_type=target_type, page=page, per_page=per_page
    )


@router.get("/server-logs", response_model=ServerLogsResponse)
async def get_server_runtime_logs(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    level: Optional[str] = Query(None, description="Filter by level: INFO, WARNING, ERROR, CRITICAL"),
    search: Optional[str] = Query(None, description="Search message, logger, or traceback"),
    limit: int = Query(100, ge=1, le=500),
    log_type: str = Query("app", pattern="^(app|error)$"),
):
    """Retrieve live application runtime logs and crash diagnostics."""
    logs = get_recent_logs(level=level, search=search, limit=limit, log_type=log_type)
    stats = get_log_stats()
    return ServerLogsResponse(
        items=logs,
        total_returned=len(logs),
        log_type=log_type,
        stats=stats,
    )


@router.get("/server-logs/download")
async def download_server_log_file(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    log_type: str = Query("app", pattern="^(app|error)$"),
):
    """Download the raw log file directly for offline analysis."""
    path = get_log_file_path(log_type)
    if not path or not path.exists():
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Log file '{log_type}.log' does not exist yet or is empty.",
        )
    return FileResponse(
        path=str(path),
        filename=f"anitrack_{log_type}_{utc_now().strftime('%Y%m%d_%H%M%S')}.log",
        media_type="text/plain",
    )


@router.get("/settings", response_model=List[SystemSettingItem])
async def get_system_settings(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.list_settings(db)


@router.patch("/settings/{key}", response_model=SystemSettingItem)
async def update_system_setting(
    key: str,
    request: Request,
    data: SystemSettingUpdate,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.update_setting(
        db, key, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/settings/bulk", response_model=List[SystemSettingItem])
async def bulk_update_system_settings(
    request: Request,
    data: BulkSystemSettingUpdate,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.bulk_update_settings(
        db, data.settings, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/webhooks/broadcast", response_model=WebhookBroadcastResponse)
async def broadcast_social_webhook(
    request: Request,
    data: WebhookBroadcastRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Broadcast announcements and release highlights to Discord and Telegram webhooks."""
    return await AdminService.broadcast_webhook(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )



@router.get("/storage/config", response_model=StorageConfigPayload)
async def get_storage_configuration(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve storage provider configuration with masked secret access key."""
    return await AdminService.get_storage_config_masked(db)


@router.post("/storage/config", response_model=StorageConfigPayload)
async def update_storage_configuration(
    request: Request,
    data: StorageConfigPayload,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Save storage provider configuration and audit changes."""
    return await AdminService.update_storage_config(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/storage/test", response_model=StorageTestResponse)
async def test_storage_connectivity(
    request: Request,
    data: StorageTestRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Run real-time 4-phase diagnostic probe against configured S3/R2 storage."""
    return await AdminService.test_storage_connection(db, data, actor=current_user)


@router.get("/storage/stats", response_model=StorageStatsResponse)
async def get_storage_statistics(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get metrics on cached vs uncached anime covers and banners."""
    return await AdminService.get_storage_stats(db)


@router.post("/storage/cache-batch", response_model=StorageBatchCacheResponse)
async def trigger_storage_cache_batch(
    request: Request,
    data: StorageBatchCacheRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Batch-cache external anime images into configured R2/S3 storage."""
    return await AdminService.batch_cache_storage_images(
        db, limit=data.limit, force_refresh=data.force_refresh, actor=current_user
    )


@router.post("/storage/backfill/start", response_model=StorageBackfillStatusResponse)
async def start_storage_backfill_job(
    data: StorageBackfillStartRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
):
    """Start continuous RPM-safe background backfill to cache all uncached anime images."""
    res = await AdminService.start_storage_backfill(
        rpm_limit=data.rpm_limit, chunk_size=data.chunk_size, actor=current_user
    )
    return StorageBackfillStatusResponse(**res)


@router.post("/storage/backfill/stop", response_model=StorageBackfillStatusResponse)
async def stop_storage_backfill_job(
    _: Annotated[User, Depends(require_permission("settings:write"))],
):
    """Pause or abort the active continuous background backfill."""
    res = AdminService.stop_storage_backfill()
    return StorageBackfillStatusResponse(**res)


@router.get("/storage/backfill/status", response_model=StorageBackfillStatusResponse)
async def get_storage_backfill_status(
    _: Annotated[User, Depends(require_permission("settings:read"))],
):
    """Poll the real-time status and progress of the continuous storage backfill worker."""
    res = AdminService.get_storage_backfill_status()
    return StorageBackfillStatusResponse(**res)


@router.get("/auth-security/config", response_model=AuthSecurityConfigPayload)
async def get_auth_security_configuration(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve Email OTP and OAuth provider configuration with masked credentials."""
    return await AdminService.get_auth_security_config(db)


@router.post("/auth-security/config", response_model=AuthSecurityConfigPayload)
async def update_auth_security_configuration(
    request: Request,
    data: AuthSecurityConfigPayload,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update Email OTP and OAuth provider configuration with secret preservation."""
    return await AdminService.update_auth_security_config(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/auth-security/test-email", response_model=AuthSecurityTestEmailResponse)
async def test_email_delivery_connectivity(
    request: Request,
    data: AuthSecurityTestEmailRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Run real-time 4-phase SMTP diagnostic probe and send a test verification email."""
    return await AdminService.test_email_delivery(db, data, actor=current_user)


@router.post("/auth-security/test-sms", response_model=ServiceVerificationProbeResponse)
async def test_sms_delivery_connectivity(
    data: AuthSecurityTestSmsRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify SMS gateway configuration, credentials, and optionally dispatch a test SMS probe."""
    return await AdminService.test_sms_delivery(db, data, actor=current_user)


@router.post("/auth-security/test-oauth", response_model=ServiceVerificationProbeResponse)
async def test_oauth_provider_connectivity(
    data: AuthSecurityTestOAuthRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verify Google, GitHub, or Discord OAuth configuration and upstream API reachability."""
    return await AdminService.test_oauth_connectivity(db, data, actor=current_user)


@router.get("/service-verification/overview", response_model=ServiceVerificationOverviewResponse)
async def get_service_verification_overview(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    hours: int = Query(24, ge=1, le=168),
):
    """Get unified health states, running status, diagnosis reasons, and latency across all services."""
    return await AdminService.get_service_verification_overview(db, hours=hours)


@router.post("/service-verification/check-all", response_model=ServiceHealthCheckAllResponse)
async def run_service_verification_check_all(
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Actively probe all configured runtime, auth, storage, and AI services and record telemetry."""
    return await AdminService.run_service_live_checks(db, actor=current_user)


@router.get("/service-verification/logs", response_model=ServiceDeliveryLogPagination)
async def get_service_verification_logs(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    service_type: Optional[str] = Query(None),
    status_filter: Optional[str] = Query(None, alias="status"),
    search: Optional[str] = Query(None),
    page: int = Query(1, ge=1),
    per_page: int = Query(25, ge=1, le=100),
):
    """List paginated verification and delivery event logs across Email, SMS, OAuth, and Webhooks."""
    return await AdminService.list_service_delivery_logs(
        db,
        service_type=service_type,
        status_filter=status_filter,
        search=search,
        page=page,
        per_page=per_page,
    )


@router.get("/auth-security/stats", response_model=AuthSecurityStatsResponse)
async def get_auth_security_statistics(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get metrics on verified users, OAuth signups, and pending OTPs."""
    return await AdminService.get_auth_security_stats(db)


@router.get("/redis/config", response_model=RedisConfigResponse)
async def get_redis_configuration(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve Redis cache configuration with masked password."""
    return await AdminService.get_redis_config_masked(db)


@router.post("/redis/config", response_model=RedisConfigResponse)
async def update_redis_configuration(
    request: Request,
    data: RedisConfigPayload,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Save Redis configuration and hot-reload runtime connection pool."""
    return await AdminService.update_redis_config(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@router.post("/redis/test", response_model=RedisTestResponse)
async def test_redis_connectivity(
    request: Request,
    data: RedisTestRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Run real-time 4-phase non-destructive diagnostic probe against Redis."""
    res = await AdminService.test_redis_connection(db, data)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="redis.test",
        target_type="system_setting",
        target_id="redis_config",
        summary=f"Redis connection diagnostic {'passed' if res.success else 'failed'}",
        changes={"success": res.success, "latency_ms": res.latency_ms},
        ip_address=_client_ip(request),
    )
    return res


@router.get("/redis/stats", response_model=RedisStatsResponse)
async def get_redis_statistics(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get live memory footprint, hit/miss ratio, and cached key counts."""
    return await AdminService.get_redis_stats(db)



@router.post("/backup")
async def download_database_backup(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("backups:create"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create and stream an online SQLite snapshot or PostgreSQL pg_dump backup."""
    from app.services.backup_service import BackupService

    url = settings.resolved_database_url
    is_pg = BackupService._is_postgres_url(url)
    try:
        if is_pg:
            snapshot = await BackupService.create_postgres_dump(db_url=url)
        else:
            snapshot = await asyncio.to_thread(BackupService.create_sqlite_snapshot, url)
    except Exception as exc:
        logger.error("Failed to create database snapshot: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to create database snapshot. Please check server logs.",
        )

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="backup.download",
        target_type="system",
        target_id=snapshot["filename"],
        summary=f"Downloaded {snapshot['engine']} backup {snapshot['filename']}",
        ip_address=_client_ip(request),
    )

    return FileResponse(
        path=snapshot["path"],
        filename=snapshot["filename"],
        media_type="application/octet-stream",
    )


@router.get("/backups")
async def list_database_backups(
    current_user: Annotated[User, Depends(require_permission("backups:create"))],
):
    """List available managed database snapshots (.db and .dump) and disk usage."""
    return {"backups": AdminService.list_backups()}


@router.post("/backups/create")
async def create_managed_database_backup(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("backups:create"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create a managed SQLite/PostgreSQL backup, prune old copies, verify restore, and upload offsite if configured."""
    from app.services.backup_service import BackupService

    try:
        snapshot = await BackupService.create_managed_backup_async(upload_offsite=True)
    except Exception as exc:
        logger.error("Managed database backup failed: %s", exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Managed database backup failed. Please check server logs.",
        )
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="backup.create",
        target_type="system",
        target_id=snapshot["filename"],
        summary=(
            f"Created managed {snapshot.get('engine')} snapshot {snapshot['filename']} "
            f"({snapshot['size_mb']} MB, integrity: {snapshot['integrity']})"
        ),
        ip_address=_client_ip(request),
    )
    return snapshot


@router.post("/backups/verify-restore")
async def verify_backup_restore_drill(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("backups:create"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    filename: Optional[str] = Query(None, description="Optional existing backup filename; defaults to latest backup or a fresh snapshot."),
):
    """Execute a non-destructive backup restore drill into an isolated temporary database."""
    from app.services.backup_service import BACKUP_FILENAME_RE, BackupService

    backups_dir = BackupService.backup_dir()
    target_path: Optional[Path] = None
    if filename:
        if not BACKUP_FILENAME_RE.match(filename):
            raise HTTPException(status_code=400, detail="Invalid backup filename format")
        candidate = (backups_dir / filename).resolve()
        if not candidate.is_relative_to(backups_dir) or not candidate.exists():
            raise HTTPException(status_code=404, detail="Backup file not found")
        target_path = candidate
    else:
        existing = BackupService.list_backups()
        if existing:
            target_path = (backups_dir / existing[0]["filename"]).resolve()
        else:
            created = await BackupService.create_managed_backup_async(
                upload_offsite=False, verify_restore=False
            )
            target_path = (backups_dir / created["filename"]).resolve()

    try:
        result = await BackupService.verify_backup_restore_async(target_path)
    except Exception as exc:
        logger.error("Backup restore verification failed for %s: %s", target_path.name, exc, exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Backup restore verification failed. Check server logs.",
        )

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="backup.verify_restore",
        target_type="system",
        target_id=target_path.name,
        summary=f"Verified restore integrity of {target_path.name} ({result.get('integrity')})",
        ip_address=_client_ip(request),
    )
    return result


@router.get("/backups/integrity")
async def check_database_integrity(
    current_user: Annotated[User, Depends(require_permission("backups:create"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Run PRAGMA integrity check (SQLite) or connection & row-count check (PostgreSQL)."""
    url = settings.resolved_database_url
    if not url.startswith("sqlite"):
        anime_count = (await db.execute(select(func.count(Anime.id)))).scalar_one()
        user_count = (await db.execute(select(func.count(User.id)))).scalar_one()
        return {
            "integrity": "ok",
            "engine": "postgresql",
            "anime_count": int(anime_count or 0),
            "user_count": int(user_count or 0),
            "verified_at": format_utc_iso(utc_now()),
        }
    return await asyncio.to_thread(AdminService.verify_database_integrity)


@router.get("/backups/{filename}/download")
async def download_named_backup(
    filename: str,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("backups:create"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Download a specific stored database snapshot (.db or .dump) by filename."""
    from app.services.backup_service import BACKUP_FILENAME_RE, BackupService

    if not BACKUP_FILENAME_RE.match(filename):
        raise HTTPException(status_code=400, detail="Invalid backup filename format")
    backups_dir = BackupService.backup_dir()
    backup_file = (backups_dir / filename).resolve()
    if not backup_file.is_relative_to(backups_dir) or not backup_file.exists():
        raise HTTPException(status_code=404, detail="Backup file not found")
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="backup.download",
        target_type="system",
        target_id=filename,
        summary=f"Downloaded managed snapshot {filename}",
        ip_address=_client_ip(request),
    )
    return FileResponse(
        path=str(backup_file),
        filename=filename,
        media_type="application/octet-stream",
    )


# ─── User Issue Reports & Moderation ─────────────────────────────────────────

@router.get("/reports", response_model=ReportListResponse)
async def list_admin_reports(
    current_user: Annotated[User, Depends(require_permission("reports:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    category: Optional[str] = None,
    status: Optional[str] = None,
    severity: Optional[str] = None,
    target_type: Optional[str] = None,
    search: Optional[str] = None,
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
):
    """Paginated list of all user-submitted issue reports and feedback."""
    return await report_service.list_reports_admin(
        db=db,
        category=category,
        status_filter=status,
        severity=severity,
        target_type=target_type,
        search=search,
        page=page,
        per_page=per_page,
    )


@router.get("/reports/{report_id}", response_model=ReportResponse)
async def get_admin_report_detail(
    report_id: int,
    current_user: Annotated[User, Depends(require_permission("reports:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieve full detail of an issue report including diagnostics."""
    report = await db.get(UserReport, report_id)
    if not report:
        raise HTTPException(status_code=404, detail="Report not found")
    return ReportResponse.model_validate(report)


@router.patch("/reports/{report_id}", response_model=ReportResponse)
async def update_admin_report(
    report_id: int,
    data: ReportAdminUpdateRequest,
    current_user: Annotated[User, Depends(require_permission("reports:manage"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update report status, severity, assign admin, and add internal notes."""
    updated = await report_service.update_report_admin(
        db=db,
        report_id=report_id,
        payload=data,
        admin_user=current_user,
    )
    return ReportResponse.model_validate(updated)


# ─── Granular Notification Controls & Broadcasts ─────────────────────────────

@router.get("/notifications/stats", response_model=AdminNotificationStatsResponse)
async def get_admin_notification_stats(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Return notification breakdown, active anime bell subscriptions, OS tokens, and active flags."""
    return await NotificationService.admin_get_stats(db)


@router.post("/notifications/broadcast")
async def broadcast_admin_notification(
    request: Request,
    payload: AdminNotificationBroadcastRequest,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Send a targeted or global staff notification respecting global notification kill switches."""
    flags = await NotificationService.get_notification_flags(db)
    if not bool(flags.get("feature_notifications_enabled", True)):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Global notifications are disabled via feature_notifications_enabled.",
        )
    sent = await NotificationService.admin_broadcast(db, payload)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="notification.broadcast",
        target_type="notification",
        target_id=str(payload.target_user_id or "all"),
        summary=f"Broadcast '{payload.title}' ({payload.category}) to {sent} user(s)",
        changes=payload.model_dump(),
        ip_address=_client_ip(request),
    )
    return {"sent_count": sent}


@router.post("/notifications/dispatch", response_model=AdminNotificationDispatchResponse)
async def dispatch_admin_notifications_now(
    request: Request,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Trigger an immediate pass of watchlist airing + interest match + retention cleanup."""
    res = await NotificationService.run_periodic_dispatch(db)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="notification.dispatch",
        target_type="notification",
        target_id="scheduler",
        summary=f"Manual notification dispatch (wl={res.watchlist_created}, interest={res.interest_created})",
        changes=res.model_dump(),
        ip_address=_client_ip(request),
    )
    return res


# ─── Admin Community Tournaments Control ────────────────────────────────────

async def _resolve_tournament_competitors(
    db: AsyncSession,
    anime_ids: List[int],
) -> List[dict[str, Any]]:
    from app.api.community import resolve_tournament_competitors

    return await resolve_tournament_competitors(db, anime_ids)


@router.get("/tournaments", response_model=List[AdminTournamentItem])
async def admin_list_tournaments(
    _: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """List all admin-managed and seasonal tournaments."""
    from app.api.community import to_admin_tournament_model
    from app.models.community import CommunityTournament

    rows = list((await db.execute(select(CommunityTournament))).scalars().all())
    rows.sort(
        key=lambda t: (
            0 if t.status == "active" else 1,
            t.created_at.isoformat() if t.created_at else "",
        )
    )
    return [await to_admin_tournament_model(db, t) for t in rows]


@router.post(
    "/tournaments",
    response_model=AdminTournamentItem,
    status_code=status.HTTP_201_CREATED,
)
async def admin_create_tournament(
    request: Request,
    payload: AdminTournamentUpsertRequest,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create a custom anime bracket tournament with 2, 4, or 8 selected competitors."""
    import uuid
    from datetime import timezone
    from sqlalchemy import update
    from app.api.community import to_admin_tournament_model
    from app.models.community import CommunityTournament

    competitors = await _resolve_tournament_competitors(db, payload.anime_ids)
    new_id = f"tournament_{uuid.uuid4().hex[:8]}"
    now = datetime.now(timezone.utc)
    if payload.status == "active":
        await db.execute(
            update(CommunityTournament)
            .where(CommunityTournament.status == "active")
            .values(status="completed", updated_at=now)
        )

    t = CommunityTournament(
        id=new_id,
        title=payload.title.strip(),
        season=payload.season.strip().upper(),
        year=payload.year,
        status=payload.status,
        host_handle=current_user.username,
        created_by_admin=True,
        competitors_json=json.dumps(competitors),
        created_at=now,
        updated_at=now,
    )
    db.add(t)
    await db.commit()
    await db.refresh(t)

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.create",
        target_type="tournament",
        target_id=new_id,
        summary=f"Created tournament '{t.title}' ({len(competitors)} competitors, status={payload.status})",
        changes=payload.model_dump(),
        ip_address=_client_ip(request),
    )
    return await to_admin_tournament_model(db, t)


@router.patch("/tournaments/{tournament_id}", response_model=AdminTournamentItem)
async def admin_update_tournament(
    tournament_id: str,
    request: Request,
    payload: AdminTournamentUpsertRequest,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update an existing tournament's metadata, status, or competitors."""
    from datetime import timezone
    from sqlalchemy import delete, update
    from app.api.community import to_admin_tournament_model
    from app.models.community import CommunityTournament, CommunityTournamentVote

    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")

    competitors = await _resolve_tournament_competitors(db, payload.anime_ids)
    try:
        old_ids = [int(c["anime_id"]) for c in json.loads(target.competitors_json or "[]")]
    except (ValueError, TypeError):
        old_ids = []
    new_ids = [int(c["anime_id"]) for c in competitors]

    now = datetime.now(timezone.utc)
    if payload.status == "active":
        await db.execute(
            update(CommunityTournament)
            .where(CommunityTournament.id != tournament_id, CommunityTournament.status == "active")
            .values(status="completed", updated_at=now)
        )
    if old_ids != new_ids:
        await db.execute(
            delete(CommunityTournamentVote).where(CommunityTournamentVote.tournament_id == tournament_id)
        )

    target.title = payload.title.strip()
    target.season = payload.season.strip().upper()
    target.year = payload.year
    target.status = payload.status
    target.competitors_json = json.dumps(competitors)
    target.updated_at = now
    await db.commit()
    await db.refresh(target)

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.update",
        target_type="tournament",
        target_id=tournament_id,
        summary=f"Updated tournament '{target.title}'",
        changes=payload.model_dump(),
        ip_address=_client_ip(request),
    )
    return await to_admin_tournament_model(db, target)


@router.post("/tournaments/{tournament_id}/activate", response_model=AdminTournamentItem)
async def admin_activate_tournament(
    tournament_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Set the specified tournament as the active seasonal/community tournament."""
    from datetime import timezone
    from sqlalchemy import update
    from app.api.community import to_admin_tournament_model
    from app.models.community import CommunityTournament

    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")

    now = datetime.now(timezone.utc)
    await db.execute(
        update(CommunityTournament)
        .where(CommunityTournament.id != tournament_id, CommunityTournament.status == "active")
        .values(status="completed", updated_at=now)
    )
    target.status = "active"
    target.updated_at = now
    await db.commit()
    await db.refresh(target)

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.activate",
        target_type="tournament",
        target_id=tournament_id,
        summary=f"Activated tournament '{target.title}'",
        changes={"status": "active"},
        ip_address=_client_ip(request),
    )
    return await to_admin_tournament_model(db, target)


@router.post("/tournaments/{tournament_id}/reset-votes", response_model=AdminTournamentItem)
async def admin_reset_tournament_votes(
    tournament_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Clear all cast votes for a tournament."""
    from datetime import timezone
    from sqlalchemy import delete
    from app.api.community import to_admin_tournament_model
    from app.models.community import CommunityTournament, CommunityTournamentVote

    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")

    await db.execute(
        delete(CommunityTournamentVote).where(CommunityTournamentVote.tournament_id == tournament_id)
    )
    target.updated_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(target)

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.reset_votes",
        target_type="tournament",
        target_id=tournament_id,
        summary=f"Reset votes for tournament '{target.title}'",
        changes={},
        ip_address=_client_ip(request),
    )
    return await to_admin_tournament_model(db, target)


@router.delete("/tournaments/{tournament_id}", status_code=status.HTTP_204_NO_CONTENT)
async def admin_delete_tournament(
    tournament_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a tournament from the registry."""
    from app.models.community import CommunityTournament

    target = (
        await db.execute(select(CommunityTournament).where(CommunityTournament.id == tournament_id))
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Tournament not found")
    title = target.title
    await db.delete(target)
    await db.commit()

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="tournament.delete",
        target_type="tournament",
        target_id=tournament_id,
        summary=f"Deleted tournament '{title}'",
        changes={},
        ip_address=_client_ip(request),
    )


@router.get("/settings/gif-provider")
async def admin_get_gif_provider_settings(
    _: Annotated[User, Depends(require_permission("settings:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Return masked write-only GIF provider configuration (never returns plaintext keys)."""
    from app.services.gif_service import GifService

    return await GifService.get_admin_config(db)


@router.patch("/settings/gif-provider")
async def admin_update_gif_provider_settings(
    request: Request,
    payload: dict,
    current_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Persist encrypted GIF provider API keys (KLIPY / GIPHY) and active provider."""
    from app.services.gif_service import GifProviderConfigUpdate, GifService

    validated = GifProviderConfigUpdate.model_validate(payload)
    updated = await GifService.update_admin_config(db, validated, current_user.username)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="settings.gif_provider.update",
        target_type="setting",
        target_id="gif_provider_config",
        summary=f"Updated GIF provider settings (active={updated.provider})",
        changes={
            "provider": updated.provider,
            "klipy_key_updated": bool(validated.klipy_api_key and validated.klipy_api_key.strip()),
            "klipy_key_cleared": validated.clear_klipy_key,
            "giphy_key_updated": bool(validated.giphy_api_key and validated.giphy_api_key.strip()),
            "giphy_key_cleared": validated.clear_giphy_key,
        },
        ip_address=_client_ip(request),
    )
    return updated


@router.post("/settings/gif-provider/test")
async def admin_test_gif_provider_settings(
    payload: dict,
    _: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Run a safe live connectivity probe against the configured or candidate GIF API key."""
    from app.services.gif_service import GifProviderTestRequest, GifService

    validated = GifProviderTestRequest.model_validate(payload)
    return await GifService.test_connection(db, validated)
