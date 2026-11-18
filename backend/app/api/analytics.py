import asyncio
from datetime import datetime, timezone
import logging
from typing import Annotated, List, Optional, Tuple
from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.db.database import async_session_factory, get_db, get_read_db
from app.dependencies import (
    get_current_user,
    get_current_user_optional,
    require_permission,
)
from app.models.user import User
from app.schemas.analytics import (
    BehaviorAnalyticsSummary,
    BehaviorEventBatchRequest,
    BehaviorEventBatchResponse,
    ClearHistoryResponse,
    CohortRetentionResponse,
    ContentPackRequest,
    ContentPackResponse,
    CreatorOpportunitiesResponse,
    PersonalizedRecommendationsResponse,
    UserBehaviorInsightsResponse,
)
from app.services.analytics_service import AnalyticsService

logger = logging.getLogger("anitrack.analytics")
router = APIRouter(tags=["Analytics & Behavior Learning"])

_analytics_queue: List[Tuple[BehaviorEventBatchRequest, Optional[int]]] = []
_queue_lock = asyncio.Lock()
_MAX_QUEUE_BATCH = 50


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
)
async def ingest_behavior_events(
    batch: BehaviorEventBatchRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Ingest batched user/guest behavioral telemetry respecting analytics opt-out."""
    if settings.ANALYTICS_ASYNC_BUFFER:
        async with _queue_lock:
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
            "summary": summary.model_dump(),
            "cohorts": cohorts.model_dump(),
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
