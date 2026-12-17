"""Content Calendar Service for Content Studio.

Provides scheduling, publishing calendar pipeline management, timeline queries,
and automatic synchronization with GeneratedContentItem status lifecycle.
"""

from __future__ import annotations

import logging
from datetime import datetime
from typing import List, Optional
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.time_utils import ensure_utc, utc_now
from app.models.content_studio import ContentScheduleItem, GeneratedContentItem
from app.schemas.content_studio import (
    ContentScheduleFilter,
    ContentScheduleItemCreate,
    ContentScheduleItemUpdate,
)

logger = logging.getLogger("anitrack.content_studio.calendar_service")


class CalendarService:
    """Manages the content release calendar and publication pipeline."""

    async def create_schedule_item(
        self,
        db: AsyncSession,
        payload: ContentScheduleItemCreate,
    ) -> ContentScheduleItem:
        """Schedules a content item for publication at a specific datetime."""
        # Verify content item exists
        content_item = await db.get(GeneratedContentItem, payload.content_id)
        if not content_item:
            raise ValueError(f"Content item with id {payload.content_id} not found.")

        now = utc_now()
        item = ContentScheduleItem(
            content_id=payload.content_id,
            scheduled_for=ensure_utc(payload.scheduled_for) or now,
            platform=payload.platform,
            status=payload.status,
            notes=payload.notes,
            created_at=now,
        )
        db.add(item)

        # Update content status to scheduled if currently in idea/draft/approved
        if content_item.status in {"idea", "draft", "in_review", "approved"}:
            content_item.status = "scheduled"
            content_item.updated_at = now

        await db.commit()
        # Re-fetch with eager-loaded content_item to avoid MissingGreenlet on async lazy-load
        return await self.get_schedule_item(db, item.id)

    async def get_schedule_item(
        self,
        db: AsyncSession,
        schedule_id: int,
    ) -> Optional[ContentScheduleItem]:
        """Retrieves a single schedule entry with content item relation."""
        stmt = (
            select(ContentScheduleItem)
            .options(selectinload(ContentScheduleItem.content_item))
            .where(ContentScheduleItem.id == schedule_id)
        )
        res = await db.execute(stmt)
        return res.scalar_one_or_none()

    async def update_schedule_item(
        self,
        db: AsyncSession,
        schedule_id: int,
        payload: ContentScheduleItemUpdate,
    ) -> Optional[ContentScheduleItem]:
        """Updates schedule details and propagates status changes to the content item."""
        item = await self.get_schedule_item(db, schedule_id)
        if not item:
            return None

        update_data = payload.model_dump(exclude_unset=True)
        if "scheduled_for" in update_data and update_data["scheduled_for"] is not None:
            update_data["scheduled_for"] = ensure_utc(update_data["scheduled_for"])
        for key, val in update_data.items():
            if hasattr(item, key):
                setattr(item, key, val)

        # If marked as published, sync the content item status
        if payload.status == "published" and item.content_item:
            item.content_item.status = "published"
            item.content_item.updated_at = utc_now()
        elif payload.status == "cancelled" and item.content_item and item.content_item.status == "scheduled":
            item.content_item.status = "approved"
            item.content_item.updated_at = utc_now()

        await db.commit()
        await db.refresh(item)
        return item

    async def delete_schedule_item(
        self,
        db: AsyncSession,
        schedule_id: int,
    ) -> bool:
        """Removes a schedule item from the calendar and resets draft status."""
        item = await self.get_schedule_item(db, schedule_id)
        if not item:
            return False

        if item.content_item and item.content_item.status == "scheduled":
            item.content_item.status = "approved"
            item.content_item.updated_at = utc_now()

        await db.delete(item)
        await db.commit()
        return True

    async def list_schedule_items(
        self,
        db: AsyncSession,
        filter_params: ContentScheduleFilter,
    ) -> List[ContentScheduleItem]:
        """Queries calendar items filtered by content_id, platform, status, or date range."""
        query = select(ContentScheduleItem).options(
            selectinload(ContentScheduleItem.content_item)
        )

        if filter_params.content_id:
            query = query.where(ContentScheduleItem.content_id == filter_params.content_id)
        if filter_params.platform:
            query = query.where(ContentScheduleItem.platform == filter_params.platform)
        if filter_params.status:
            query = query.where(ContentScheduleItem.status == filter_params.status)
        if filter_params.from_date:
            query = query.where(ContentScheduleItem.scheduled_for >= ensure_utc(filter_params.from_date))
        if filter_params.to_date:
            query = query.where(ContentScheduleItem.scheduled_for <= ensure_utc(filter_params.to_date))

        query = (
            query.order_by(ContentScheduleItem.scheduled_for.asc())
            .offset(filter_params.offset)
            .limit(filter_params.limit)
        )
        res = await db.execute(query)
        return list(res.scalars().all())


default_calendar_service = CalendarService()
