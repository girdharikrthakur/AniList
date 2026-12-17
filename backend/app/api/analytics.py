import asyncio
from datetime import datetime, timezone
import logging
from typing import Annotated, List, Optional, Tuple
from fastapi import APIRouter, Depends, Query, Request, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.core.rate_limit import rate_limit_dependency
from app.db.database import async_session_factory, get_db, get_read_db
from app.dependencies import (
    get_current_user,
    get_current_user_optional,
    require_permission,
    require_roles,
)
from app.models.user import User
from app.schemas.analytics import (
    AnimeDiscoveryAnalytics,
    AutomatedInsightsEngineResponse,
    BehaviorAnalyticsSummary,
    BehaviorEventBatchRequest,
    BehaviorEventBatchResponse,
    ClearHistoryResponse,
    CohortRetentionResponse,
    ContentIntelligenceResponse,
    ContentPackRequest,
    ContentPackResponse,
    CreatorOpportunitiesResponse,
    DeviceTelemetryAnalytics,
    DynamicFunnelResponse,
    ErrorMonitoringResponse,
    PerformanceAnalyticsResponse,
    PersonalizedRecommendationsResponse,
    RetentionPurgeResponse,
    SearchAnalyticsResponse,
    SessionExplorerResponse,
    UserAnalyticsOverview,
    UserBehaviorInsightsResponse,
    UserBehaviourAnalyticsResponse,
    UserInterestIntelligenceResponse,
)
from app.services.analytics_service import AnalyticsService

logger = logging.getLogger("anitrack.analytics")
router = APIRouter(tags=["Analytics & Behavior Learning"])

_analytics_queue: List[Tuple[BehaviorEventBatchRequest, Optional[int]]] = []
_queue_lock = asyncio.Lock()
_MAX_QUEUE_BATCH = 50
_MAX_QUEUE_LIMIT = 10000


async def flush_analytics_buffer() -> int:
    """Drain queued analytics batches inside a single DB session."""
    async with _queue_lock:
        if not _analytics_queue:
            return 0
        pending = _analytics_queue[:]
        _analytics_queue.clear()

    flushed = 0
    async with async_session_factory() as db:
        for batch_req, uid in pending:
            user_obj = await db.get(User, uid) if uid else None
            try:
                res = await AnalyticsService.ingest_event_batch(
                    db, batch=batch_req, current_user=user_obj
                )
                flushed += res.accepted
            except Exception as exc:
                logger.warning("Buffered analytics batch flush error: %s", exc)
    return flushed


@router.post(
    "/analytics/events",
    response_model=BehaviorEventBatchResponse,
    status_code=status.HTTP_202_ACCEPTED,
    dependencies=[Depends(rate_limit_dependency("analytics_events", limit=120, window_seconds=60))],
)
async def ingest_behavior_events(
    batch: BehaviorEventBatchRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Ingest batched user/guest behavioral telemetry respecting analytics opt-out."""
    if settings.ANALYTICS_ASYNC_BUFFER:
        async with _queue_lock:
            if len(_analytics_queue) >= _MAX_QUEUE_LIMIT:
                # Drop oldest buffered item cleanly to prevent unbounded RAM growth
                _analytics_queue.pop(0)
            _analytics_queue.append((batch, current_user.id if current_user else None))
            should_flush = len(_analytics_queue) >= _MAX_QUEUE_BATCH
        if should_flush:
            asyncio.create_task(flush_analytics_buffer())
        return BehaviorEventBatchResponse(
            accepted=len(batch.events),
            skipped_opt_out=False,
            profile_updated=False,
        )

    return await AnalyticsService.ingest_event_batch(
        db,
        batch=batch,
        current_user=current_user,
    )


@router.get("/analytics/me/insights", response_model=UserBehaviorInsightsResponse)
async def get_my_behavior_insights(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Return learned viewing insights, genre affinities, and privacy settings summary."""
    return await AnalyticsService.get_user_behavior_insights(db, user=current_user)


@router.delete("/analytics/me/history", response_model=ClearHistoryResponse)
async def clear_my_behavior_history(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete all recorded behavioral events and reset learned taste profile for current user."""
    return await AnalyticsService.clear_user_history(db, user=current_user)


@router.get("/analytics/recommendations", response_model=PersonalizedRecommendationsResponse)
async def get_personalized_recommendations(
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
    limit: int = Query(12, ge=1, le=30),
):
    """Return adaptive anime recommendations learned from watchlist + implicit behavior signals."""
    return await AnalyticsService.get_personalized_recommendations(
        db,
        current_user=current_user,
        limit=limit,
    )


@router.get("/admin/analytics/behavior", response_model=BehaviorAnalyticsSummary)
async def get_admin_behavior_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=90),
):
    """Product-wide behavioral analytics, funnels, Search CTR, and actionable UX insights."""
    return await AnalyticsService.get_platform_behavior_analytics(db, window_days=days)


@router.get("/admin/analytics/creator-opportunities", response_model=CreatorOpportunitiesResponse)
async def get_creator_opportunities(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    limit: int = Query(8, ge=1, le=20),
):
    """Rank breakout anime, search demand gaps, hidden gems, and debate topics for YT/Social posts."""
    return await AnalyticsService.get_creator_opportunities(db, limit=limit)


@router.post("/admin/analytics/content-pack", response_model=ContentPackResponse)
async def generate_creator_content_pack(
    payload: ContentPackRequest,
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generate ready-to-post YouTube, Shorts/Reels, X Thread, and IG Carousel copy from real stats."""
    return await AnalyticsService.generate_content_pack(db, req=payload)


@router.get("/admin/analytics/cohorts", response_model=CohortRetentionResponse)
async def get_admin_cohort_retention(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    weeks: int = Query(8, ge=2, le=24),
):
    """Calculate weekly user retention matrix (Day 1, 7, 14, 30) for recent signups."""
    return await AnalyticsService.get_cohort_retention(db, weeks=weeks)


@router.get("/admin/analytics/users", response_model=UserAnalyticsOverview)
async def get_admin_user_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 1: User Analytics (DAU/WAU/MAU, user retention, growth delta, session duration)."""
    return await AnalyticsService.get_user_analytics_overview(db, window_days=days)


@router.get("/admin/analytics/discovery", response_model=AnimeDiscoveryAnalytics)
async def get_admin_anime_discovery_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 2: Anime Discovery Analytics (most viewed anime, status/season trends, genres, studios, cast)."""
    return await AnalyticsService.get_anime_discovery_analytics(db, window_days=days)


@router.get("/admin/analytics/search", response_model=SearchAnalyticsResponse)
async def get_admin_search_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 3: Search Analytics (query volume, zero-results, abandonment rate, filter usage)."""
    return await AnalyticsService.get_search_analytics(db, window_days=days)


@router.get("/admin/analytics/behaviour", response_model=UserBehaviourAnalyticsResponse)
async def get_admin_user_behaviour_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 4: User Behaviour Analytics (entry/exit pages, journey flows, interaction counts)."""
    return await AnalyticsService.get_user_behaviour_analytics(db, window_days=days)


@router.get("/admin/analytics/funnel", response_model=DynamicFunnelResponse)
async def get_admin_dynamic_funnel(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    name: str = Query("Discovery to Completion", max_length=80),
    days: int = Query(30, ge=1, le=180),
):
    """Module 4: Funnel Analytics (multi-stage conversion, dropoff percentages, stage latency)."""
    return await AnalyticsService.get_dynamic_funnel(db, funnel_name=name, window_days=days)


@router.get("/admin/analytics/interests", response_model=UserInterestIntelligenceResponse)
async def get_admin_user_interest_intelligence(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
    min_cohort: int = Query(5, ge=1, le=50),
):
    """Module 5: User Interest Intelligence (aggregate taste preferences, archetypes, active hours)."""
    return await AnalyticsService.get_user_interest_intelligence(db, window_days=days, min_cohort_size=min_cohort)


@router.get("/admin/analytics/telemetry", response_model=DeviceTelemetryAnalytics)
async def get_admin_device_telemetry_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
    user_id: Optional[int] = Query(None, description="Optional user ID filter for user-scoped device fleet"),
):
    """Module 6: Device Telemetry (OS, screen resolution, DPR, device error rates)."""
    return await AnalyticsService.get_device_telemetry_analytics(db, window_days=days, user_id=user_id)


@router.get("/admin/analytics/performance", response_model=PerformanceAnalyticsResponse)
async def get_admin_performance_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 7: Performance & Image Monitoring (route latency, Web Vitals, image failure rates)."""
    return await AnalyticsService.get_performance_analytics(db, window_days=days)


@router.get("/admin/analytics/errors", response_model=ErrorMonitoringResponse)
async def get_admin_error_monitoring(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 8: Error Monitoring (fingerprinted error groups, severity, affected sessions, status)."""
    return await AnalyticsService.get_error_monitoring(db, window_days=days)


@router.get("/admin/analytics/content-intelligence", response_model=ContentIntelligenceResponse)
async def get_admin_content_intelligence(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Module 9: Database & Content Intelligence (catalog completeness, missing assets, sync status)."""
    return await AnalyticsService.get_content_intelligence(db)


@router.get("/admin/analytics/sessions", response_model=SessionExplorerResponse)
async def get_admin_session_explorer(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    page: int = Query(1, ge=1),
    per_page: int = Query(25, ge=5, le=100),
):
    """Module 10: Pseudonymous Session Explorer (reconstructed session journeys and error correlation)."""
    return await AnalyticsService.get_session_explorer(db, page=page, per_page=per_page)


@router.get("/admin/analytics/automated-insights", response_model=AutomatedInsightsEngineResponse)
async def get_admin_automated_insights(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    days: int = Query(30, ge=1, le=180),
):
    """Module 11: Automated Analytics Insights Engine (evidence-backed findings and recommendations)."""
    return await AnalyticsService.get_automated_insights_engine(db, window_days=days)


@router.get("/admin/analytics/export")
async def export_admin_analytics(
    _: Annotated[User, Depends(require_permission("analytics:read"))],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    format: str = Query("csv", pattern="^(csv|json)$"),
):
    """Export complete platform behavioral analytics and cohort metrics for BI."""
    if format == "json":
        summary = await AnalyticsService.get_platform_behavior_analytics(db, window_days=30)
        cohorts = await AnalyticsService.get_cohort_retention(db, weeks=8)
        return {
            "summary": summary.model_dump(mode="json"),
            "cohorts": cohorts.model_dump(mode="json"),
        }

    csv_data = await AnalyticsService.generate_analytics_csv(db)
    filename = f"anitrack_analytics_{datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S')}.csv"
    return Response(
        content=csv_data,
        media_type="text/csv",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "Cache-Control": "no-cache",
        },
    )


@router.post("/admin/analytics/retention/purge", response_model=RetentionPurgeResponse)
async def purge_expired_telemetry(
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
    retention_days: int = Query(90, ge=7, le=365, description="Retention horizon in days. Events older than this will be permanently pruned."),
):
    """Purge raw telemetry events and search queries older than the retention threshold (admin+ only)."""
    from app.services.admin_service import AdminService
    from app.core.network import extract_client_ip

    res = await AnalyticsService.prune_expired_telemetry(db, retention_days=retention_days)
    await AdminService.record_audit_log(
        db,
        actor=current_user,
        action="analytics.retention_purge",
        target_type="analytics",
        target_id=f"older_than_{retention_days}d",
        summary=f"Purged telemetry older than {retention_days} days",
        changes={"retention_days": retention_days},
        ip_address=extract_client_ip(request),
    )
    return res

