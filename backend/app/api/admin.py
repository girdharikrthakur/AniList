from datetime import datetime
import os
import sqlite3
import tempfile
from typing import Annotated, Dict, List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status
from fastapi.responses import FileResponse
from starlette.background import BackgroundTask
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.permissions import PERMISSION_CATALOG, ROLE_DEFAULT_PERMISSIONS
from app.config import BACKEND_DIR, settings
from app.core.logging_config import get_recent_logs, get_log_stats, get_log_file_path
from app.db.database import get_db
from app.dependencies import require_admin, require_permission, require_roles
from app.models.anime import Anime
from app.models.report import UserReport
from app.models.user import User
from app.schemas.report import (
    ReportAdminUpdateRequest,
    ReportListResponse,
    ReportResponse,
)
from app.services import report_service
from app.schemas.admin import (
    AdminAnalyticsOverview,
    AdminAnimePagination,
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
    SystemSettingItem,
    SystemSettingUpdate,
    StorageBatchCacheRequest,
    StorageBatchCacheResponse,
    StorageConfigPayload,
    StorageStatsResponse,
    StorageTestRequest,
    StorageTestResponse,
    AuthSecurityConfigPayload,
    AuthSecurityStatsResponse,
    AuthSecurityTestEmailRequest,
    AuthSecurityTestEmailResponse,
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
)
from app.schemas.anime import (
    AnimeDetailResponse,
    AnimeImageCreate,
    AnimeImageResponse,
    AnimeRelationItem,
    EpisodeResponse,
    StreamingLinkResponse,
    ThemeSongsItem,
)
from app.schemas.analytics import (
    DeviceEnvironmentStatsResponse,
    RawBehaviorEventsResponse,
    UserBehaviorInsightsResponse,
    UserTimelineResponse,
)
from app.services.admin_service import AdminService
from app.services.analytics_service import AnalyticsService
from app.services.anime_service import AnimeService

router = APIRouter(prefix="/admin", tags=["Admin"])


def _client_ip(request: Request) -> Optional[str]:
    return request.client.host if request.client else None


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

    trailer_url = None
    for link in getattr(anime, "streaming_links", []):
        if "youtube.com" in link.url.lower() or "youtu.be" in link.url.lower():
            trailer_url = link.url
            break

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
        duration=anime.duration,
        season=anime.season,
        season_year=anime.season_year,
        start_date=anime.start_date,
        end_date=anime.end_date,
        avg_score=anime.avg_score,
        popularity=anime.popularity,
        trending=anime.trending,
        source=anime.source,
        is_custom=anime.is_custom,
        fetched_at=anime.fetched_at,
        trailer_url=trailer_url,
        imdb_id=anime.imdb_id,
        imdb_rating=anime.imdb_rating,
        imdb_votes=anime.imdb_votes,
        manga_source_type=anime.manga_source_type,
        manga_start_chapter=anime.manga_start_chapter,
        manga_start_volume=anime.manga_start_volume,
        manga_adaptation_notes=anime.manga_adaptation_notes,
        manga_read_url=anime.manga_read_url,
        genres=genres,
        tags=tags,
        characters=anime.characters or [],
        episodes_list=anime.episodes_list or [],
        streaming_links=anime.streaming_links or [],
        studios=anime.studios or [],
        screenshots=screenshots,
        gallery_images=gallery_images,
        relations=relations_list,
        themes=themes_item,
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
    sort_by: str = Query("updated"),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
):
    """Paginated searchable catalog view for admin data grids."""
    return await AdminService.list_anime(
        db,
        q=q,
        filter_by=filter_by,
        sort_by=sort_by,
        page=page,
        per_page=per_page,
    )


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
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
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
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Remove a franchise relation from an anime."""
    raw = await AdminService.delete_anime_relation(
        db, anime_id, relation_index, actor=current_user, ip_address=_client_ip(request)
    )
    return [AnimeRelationItem.model_validate(r) for r in raw]


@router.delete("/anime/{id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_anime_entry(
    id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("catalog:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete an anime record."""
    await AdminService.delete_anime(
        db, id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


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
    current_user: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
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
    return StreamingLinkResponse.model_validate(link)


@router.delete("/anime/{anime_id}/streaming-links/{link_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_streaming_link(
    anime_id: int,
    link_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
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
    current_user: Annotated[User, Depends(require_roles("catalog_editor"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await AdminService.delete_anime_image(
        db, anime_id, image_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ─── Editorial Curations ──────────────────────────────────────────────────────

@router.get("/curations", response_model=List[EditorialCurationItem])
async def list_curations(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    surface: Optional[str] = Query(None),
):
    return await AdminService.list_curations(db, surface=surface)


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
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await AdminService.bulk_delete_curations(
        db, data.ids, actor=current_user, ip_address=_client_ip(request)
    )


@router.delete("/curations/{curation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_curation(
    curation_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await AdminService.delete_curation(
        db, curation_id, actor=current_user, ip_address=_client_ip(request)
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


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
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Remove a podium pin and revert the slot to algorithmic score ranking."""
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
):
    """Aggregate hardware, platform, hourly distribution and viewport statistics."""
    return await AnalyticsService.get_device_and_environment_stats(db, window_days=window_days)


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
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=200),
):
    """Retrieve fine-grained diagnostics and request logs for external upstreams."""
    return await AdminService.get_source_logs(
        db, source=source, status=status, search=search, page=page, page_size=page_size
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
    current_user: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
    request: Request,
):
    """Manually reset a tripped circuit breaker for an external upstream."""
    reset_ok = await AdminService.reset_source_breaker(
        source, db=db, actor=current_user, ip_address=_client_ip(request)
    )
    return {"success": reset_ok, "message": f"Circuit breaker for source '{source}' has been reset."}


@router.get("/audit-logs", response_model=AdminAuditLogPagination)
async def get_audit_logs(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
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
        filename=f"anitrack_{log_type}_{datetime.utcnow().strftime('%Y%m%d_%H%M%S')}.log",
        media_type="text/plain",
    )


@router.get("/settings", response_model=List[SystemSettingItem])
async def get_system_settings(
    _: Annotated[User, Depends(require_admin)],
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
    return await AdminService.test_redis_connection(db, data)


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
    """Download SQLite database snapshot (or report status for PostgreSQL)."""
    url = settings.resolved_database_url
    if not url.startswith("sqlite"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Direct snapshot download is supported for SQLite backends; use pg_dump for PostgreSQL.",
        )
    db_path = url.replace("sqlite+aiosqlite:///", "")
    if not os.path.exists(db_path):
        db_path = str((BACKEND_DIR / "anitrack.db").resolve())
    if not os.path.exists(db_path):
        raise HTTPException(status_code=404, detail="Database file not found")

    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="backup.download",
        target_type="system",
        target_id="anitrack.db",
        summary="Downloaded SQLite database backup snapshot",
        ip_address=_client_ip(request),
    )

    fd, snapshot_path = tempfile.mkstemp(prefix="anitrack_backup_", suffix=".db")
    os.close(fd)
    try:
        with sqlite3.connect(db_path) as src_conn, sqlite3.connect(snapshot_path) as dst_conn:
            src_conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
            src_conn.backup(dst_conn)
    except Exception as exc:
        if os.path.exists(snapshot_path):
            os.unlink(snapshot_path)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to create database snapshot: {exc}",
        )

    return FileResponse(
        path=snapshot_path,
        filename="anitrack_backup.db",
        media_type="application/octet-stream",
        background=BackgroundTask(os.unlink, snapshot_path),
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
