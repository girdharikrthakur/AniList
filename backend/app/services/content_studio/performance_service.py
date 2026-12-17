"""Content Performance Telemetry & Feedback Service for Content Studio.

Tracks cross-platform audience engagement, watch time, retention, impressions,
and engagement rates. Provides analytical summaries to feed back into generator decisions.
"""

from __future__ import annotations

import logging
from datetime import datetime
from typing import Any, Dict, List, Optional
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.time_utils import ensure_utc, utc_now
from app.models.content_studio import ContentPerformanceMetric, GeneratedContentItem
from app.schemas.content_studio import (
    ContentPerformanceFilter,
    ContentPerformanceMetricCreate,
)

logger = logging.getLogger("anitrack.content_studio.performance_service")


class PerformanceService:
    """Manages performance metrics, telemetry ingestion, and analytics feedback loops."""

    async def record_metric(
        self,
        db: AsyncSession,
        payload: ContentPerformanceMetricCreate,
    ) -> ContentPerformanceMetric:
        """Records a new platform performance snapshot for a published content item."""
        # Check content item existence
        item = await db.get(GeneratedContentItem, payload.content_id)
        if not item:
            raise ValueError(f"Content item with id {payload.content_id} not found.")

        # Compute engagement rate if zero or unset
        engagement_rate = payload.engagement_rate
        if engagement_rate == 0.0 and payload.views > 0:
            total_interactions = payload.likes + payload.comments + payload.shares + payload.saves
            engagement_rate = round((total_interactions / payload.views) * 100.0, 2)

        metric = ContentPerformanceMetric(
            content_id=payload.content_id,
            platform=payload.platform,
            views=payload.views,
            watch_time_sec=payload.watch_time_sec,
            avg_view_duration_sec=payload.avg_view_duration_sec,
            retention_rate=payload.retention_rate,
            likes=payload.likes,
            comments=payload.comments,
            shares=payload.shares,
            saves=payload.saves,
            subscribers_gained=payload.subscribers_gained,
            impressions=payload.impressions,
            ctr=payload.ctr,
            engagement_rate=engagement_rate,
            recorded_at=ensure_utc(payload.recorded_at) or utc_now(),
        )
        db.add(metric)
        await db.commit()
        # Re-fetch with eager-loaded content_item to avoid MissingGreenlet on async lazy-load
        return await self.get_metric(db, metric.id)

    async def get_metric(
        self,
        db: AsyncSession,
        metric_id: int,
    ) -> Optional[ContentPerformanceMetric]:
        """Retrieves a single telemetry record with content item relation."""
        stmt = (
            select(ContentPerformanceMetric)
            .options(selectinload(ContentPerformanceMetric.content_item))
            .where(ContentPerformanceMetric.id == metric_id)
        )
        res = await db.execute(stmt)
        return res.scalar_one_or_none()

    async def delete_metric(
        self,
        db: AsyncSession,
        metric_id: int,
    ) -> bool:
        """Deletes a metric entry."""
        metric = await self.get_metric(db, metric_id)
        if not metric:
            return False

        await db.delete(metric)
        await db.commit()
        return True

    async def list_metrics(
        self,
        db: AsyncSession,
        filter_params: ContentPerformanceFilter,
    ) -> List[ContentPerformanceMetric]:
        """Queries telemetry snapshots matching the provided filters."""
        query = select(ContentPerformanceMetric).options(
            selectinload(ContentPerformanceMetric.content_item)
        )

        if filter_params.content_id:
            query = query.where(ContentPerformanceMetric.content_id == filter_params.content_id)
        if filter_params.platform:
            query = query.where(ContentPerformanceMetric.platform == filter_params.platform)
        if filter_params.from_date:
            query = query.where(ContentPerformanceMetric.recorded_at >= ensure_utc(filter_params.from_date))
        if filter_params.to_date:
            query = query.where(ContentPerformanceMetric.recorded_at <= ensure_utc(filter_params.to_date))

        query = (
            query.order_by(ContentPerformanceMetric.recorded_at.desc())
            .offset(filter_params.offset)
            .limit(filter_params.limit)
        )
        res = await db.execute(query)
        return list(res.scalars().all())

    async def get_overall_summary(self, db: AsyncSession) -> Dict[str, Any]:
        """Aggregates all studio performance telemetry across platforms, utilizing latest snapshots per item."""
        latest_ids_subq = (
            select(func.max(ContentPerformanceMetric.id).label("max_id"))
            .group_by(ContentPerformanceMetric.content_id, ContentPerformanceMetric.platform)
            .subquery()
        )

        stmt = (
            select(
                func.count(ContentPerformanceMetric.id).label("total_records"),
                func.sum(ContentPerformanceMetric.views).label("total_views"),
                func.sum(ContentPerformanceMetric.watch_time_sec).label("total_watch_time_sec"),
                func.sum(ContentPerformanceMetric.likes).label("total_likes"),
                func.sum(ContentPerformanceMetric.comments).label("total_comments"),
                func.sum(ContentPerformanceMetric.shares).label("total_shares"),
                func.sum(ContentPerformanceMetric.saves).label("total_saves"),
                func.sum(ContentPerformanceMetric.subscribers_gained).label("total_subs_gained"),
                func.avg(ContentPerformanceMetric.retention_rate).label("avg_retention"),
                func.avg(ContentPerformanceMetric.ctr).label("avg_ctr"),
                func.avg(ContentPerformanceMetric.engagement_rate).label("avg_engagement"),
            )
            .where(ContentPerformanceMetric.id.in_(select(latest_ids_subq.c.max_id)))
        )
        res = await db.execute(stmt)
        row = res.first()

        total_records = row.total_records if row and row.total_records else 0
        total_views = row.total_views if row and row.total_views else 0
        total_watch_time = row.total_watch_time_sec if row and row.total_watch_time_sec else 0.0

        # Platform breakdown
        plat_stmt = (
            select(
                ContentPerformanceMetric.platform,
                func.count(ContentPerformanceMetric.id).label("count"),
                func.sum(ContentPerformanceMetric.views).label("views"),
                func.avg(ContentPerformanceMetric.engagement_rate).label("engagement"),
            )
            .where(ContentPerformanceMetric.id.in_(select(latest_ids_subq.c.max_id)))
            .group_by(ContentPerformanceMetric.platform)
        )
        plat_res = await db.execute(plat_stmt)
        platforms_data = [
            {
                "platform": p.platform,
                "posts_tracked": p.count,
                "views": p.views or 0,
                "avg_engagement": round(p.engagement or 0.0, 2),
            }
            for p in plat_res.all()
        ]

        return {
            "total_records": total_records,
            "total_views": total_views,
            "total_watch_time_hours": round(total_watch_time / 3600.0, 1),
            "total_interactions": (
                (row.total_likes or 0)
                + (row.total_comments or 0)
                + (row.total_shares or 0)
                + (row.total_saves or 0)
            ) if row else 0,
            "subscribers_gained": row.total_subs_gained if row and row.total_subs_gained else 0,
            "avg_retention_rate": round(row.avg_retention or 0.0, 2) if row else 0.0,
            "avg_ctr": round(row.avg_ctr or 0.0, 2) if row else 0.0,
            "avg_engagement_rate": round(row.avg_engagement or 0.0, 2) if row else 0.0,
            "platform_breakdown": platforms_data,
        }


default_performance_service = PerformanceService()
