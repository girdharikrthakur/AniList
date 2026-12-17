"""Content Library Service for Content Studio.

Provides full CRUD, draft versioning (parent_id hierarchy, incremental versions),
status lifecycle transitions, and export utilities (Markdown / JSON) for generated content.
"""

from __future__ import annotations

import json
import logging
from typing import Any, Dict, List, Optional, Tuple
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.time_utils import utc_now
from app.db.query_utils import escape_like
from app.models.content_studio import GeneratedContentItem
from app.schemas.content_studio import (
    GeneratedContentFilter,
    GeneratedContentItemCreate,
    GeneratedContentItemUpdate,
)

logger = logging.getLogger("anitrack.content_studio.library_service")


class LibraryService:
    """Manages content item drafts, version branches, lifecycle states, and exports."""

    async def create_item(
        self,
        db: AsyncSession,
        payload: GeneratedContentItemCreate,
    ) -> GeneratedContentItem:
        """Creates a new generated content draft item."""
        hashtags_json = json.dumps(payload.hashtags) if payload.hashtags else payload.hashtags_json
        research_json = json.dumps(payload.research_context) if payload.research_context else payload.research_context_json
        claims_json = json.dumps(payload.claims_requiring_verification) if payload.claims_requiring_verification else payload.claims_requiring_verification_json

        item = GeneratedContentItem(
            opportunity_id=payload.opportunity_id,
            title=payload.title,
            platform=payload.platform,
            format=payload.format,
            topic=payload.topic,
            anime_id=payload.anime_id,
            character_id=payload.character_id,
            script_body=payload.script_body,
            description=payload.description,
            hook=payload.hook,
            hashtags_json=hashtags_json,
            visual_concept=payload.visual_concept,
            research_context_json=research_json,
            claims_requiring_verification_json=claims_json,
            status=payload.status,
            version=payload.version,
            parent_id=payload.parent_id,
            created_at=utc_now(),
            updated_at=utc_now(),
        )
        db.add(item)
        await db.commit()
        await db.refresh(item)
        return item

    async def get_item(self, db: AsyncSession, item_id: int) -> Optional[GeneratedContentItem]:
        """Retrieves a single generated content item with its relationships."""
        stmt = (
            select(GeneratedContentItem)
            .options(
                selectinload(GeneratedContentItem.anime),
                selectinload(GeneratedContentItem.character),
                selectinload(GeneratedContentItem.schedule_items),
                selectinload(GeneratedContentItem.performance_metrics),
            )
            .where(GeneratedContentItem.id == item_id)
        )
        res = await db.execute(stmt)
        return res.scalar_one_or_none()

    async def update_item(
        self,
        db: AsyncSession,
        item_id: int,
        payload: GeneratedContentItemUpdate,
    ) -> Optional[GeneratedContentItem]:
        """Updates fields of an existing content item."""
        item = await self.get_item(db, item_id)
        if not item:
            return None

        update_data = payload.model_dump(exclude_unset=True)

        if "hashtags" in update_data:
            item.hashtags_json = json.dumps(update_data.pop("hashtags"))
        if "research_context" in update_data:
            item.research_context_json = json.dumps(update_data.pop("research_context"))
        if "claims_requiring_verification" in update_data:
            item.claims_requiring_verification_json = json.dumps(update_data.pop("claims_requiring_verification"))

        for key, val in update_data.items():
            if hasattr(item, key):
                setattr(item, key, val)

        item.updated_at = utc_now()
        await db.commit()
        await db.refresh(item)
        return item

    async def delete_item(self, db: AsyncSession, item_id: int) -> bool:
        """Deletes a content item and cascades to related schedule and metrics."""
        item = await self.get_item(db, item_id)
        if not item:
            return False

        await db.delete(item)
        await db.commit()
        return True

    async def list_items(
        self,
        db: AsyncSession,
        filter_params: GeneratedContentFilter,
    ) -> Tuple[List[GeneratedContentItem], int]:
        """Lists content items matching query filters with total count."""
        base_query = select(GeneratedContentItem)

        if filter_params.platform:
            base_query = base_query.where(GeneratedContentItem.platform == filter_params.platform)
        if filter_params.status:
            base_query = base_query.where(GeneratedContentItem.status == filter_params.status)
        if filter_params.opportunity_id:
            base_query = base_query.where(GeneratedContentItem.opportunity_id == filter_params.opportunity_id)
        if filter_params.anime_id:
            base_query = base_query.where(GeneratedContentItem.anime_id == filter_params.anime_id)
        if filter_params.character_id:
            base_query = base_query.where(GeneratedContentItem.character_id == filter_params.character_id)
        if filter_params.search and filter_params.search.strip():
            search_pat = f"%{escape_like(filter_params.search.strip())}%"
            base_query = base_query.where(
                (GeneratedContentItem.title.ilike(search_pat, escape="\\"))
                | (GeneratedContentItem.topic.ilike(search_pat, escape="\\"))
                | (GeneratedContentItem.script_body.ilike(search_pat, escape="\\"))
            )

        # Count total
        count_stmt = select(func.count()).select_from(base_query.subquery())
        total_res = await db.execute(count_stmt)
        total = total_res.scalar_one()

        # Ordering
        order_col = getattr(GeneratedContentItem, filter_params.order_by, GeneratedContentItem.updated_at)
        if filter_params.order_desc:
            base_query = base_query.order_by(order_col.desc())
        else:
            base_query = base_query.order_by(order_col.asc())

        # Pagination & eager loads
        paginated_stmt = (
            base_query
            .options(
                selectinload(GeneratedContentItem.anime),
                selectinload(GeneratedContentItem.character),
            )
            .offset(filter_params.offset)
            .limit(filter_params.limit)
        )
        items_res = await db.execute(paginated_stmt)
        items = list(items_res.scalars().all())
        return items, total

    async def create_new_version(
        self,
        db: AsyncSession,
        parent_id: int,
        updates: Optional[GeneratedContentItemUpdate] = None,
    ) -> Optional[GeneratedContentItem]:
        """Branches a new revision from an existing item, incrementing version number."""
        parent = await self.get_item(db, parent_id)
        if not parent:
            return None

        # Determine root ID for proper lineage
        root_id = parent.parent_id if parent.parent_id else parent.id

        # Query max existing version under this lineage
        max_v_stmt = (
            select(func.max(GeneratedContentItem.version))
            .where(
                (GeneratedContentItem.id == root_id)
                | (GeneratedContentItem.parent_id == root_id)
            )
        )
        max_v_res = await db.execute(max_v_stmt)
        current_max = max_v_res.scalar_one() or parent.version
        next_version = current_max + 1

        new_item = GeneratedContentItem(
            opportunity_id=parent.opportunity_id,
            title=parent.title,
            platform=parent.platform,
            format=parent.format,
            topic=parent.topic,
            anime_id=parent.anime_id,
            character_id=parent.character_id,
            script_body=parent.script_body,
            description=parent.description,
            hook=parent.hook,
            hashtags_json=parent.hashtags_json,
            visual_concept=parent.visual_concept,
            research_context_json=parent.research_context_json,
            claims_requiring_verification_json=parent.claims_requiring_verification_json,
            status="draft",
            version=next_version,
            parent_id=root_id,
            created_at=utc_now(),
            updated_at=utc_now(),
        )

        if updates:
            update_data = updates.model_dump(exclude_unset=True)
            if "hashtags" in update_data:
                new_item.hashtags_json = json.dumps(update_data.pop("hashtags"))
            if "research_context" in update_data:
                new_item.research_context_json = json.dumps(update_data.pop("research_context"))
            if "claims_requiring_verification" in update_data:
                new_item.claims_requiring_verification_json = json.dumps(update_data.pop("claims_requiring_verification"))
            for key, val in update_data.items():
                if hasattr(new_item, key):
                    setattr(new_item, key, val)

        db.add(new_item)
        await db.commit()
        await db.refresh(new_item)
        return new_item

    async def get_version_history(
        self,
        db: AsyncSession,
        item_id: int,
    ) -> List[GeneratedContentItem]:
        """Retrieves all versions belonging to the same lineage, ordered by version asc."""
        current = await self.get_item(db, item_id)
        if not current:
            return []

        root_id = current.parent_id if current.parent_id else current.id
        stmt = (
            select(GeneratedContentItem)
            .where(
                (GeneratedContentItem.id == root_id)
                | (GeneratedContentItem.parent_id == root_id)
            )
            .order_by(GeneratedContentItem.version.asc())
        )
        res = await db.execute(stmt)
        return list(res.scalars().all())

    def export_as_markdown(self, item: GeneratedContentItem) -> str:
        """Formats a generated content item as a clean Markdown document."""
        lines = [
            f"# {item.title}",
            "",
            f"**Platform:** {item.platform.capitalize()} | **Format:** {item.format} | **Status:** {item.status.upper()} | **Version:** v{item.version}",
            f"**Topic:** {item.topic}",
            f"**Last Updated:** {item.updated_at.strftime('%Y-%m-%d %H:%M:%S UTC') if item.updated_at else 'N/A'}",
            "",
            "---",
            "",
        ]

        if item.hook:
            lines.extend([
                "## Hook",
                f"> {item.hook}",
                "",
            ])

        if item.visual_concept:
            lines.extend([
                "## Visual Concept & Thumbnail",
                item.visual_concept,
                "",
            ])

        if item.script_body:
            lines.extend([
                "## Script / Body",
                item.script_body,
                "",
            ])

        if item.description:
            lines.extend([
                "## Description & Meta",
                item.description,
                "",
            ])

        if item.hashtags_json:
            try:
                tags = json.loads(item.hashtags_json)
                if isinstance(tags, list):
                    lines.extend([
                        "## Hashtags & Tags",
                        " ".join(tags),
                        "",
                    ])
            except Exception:
                pass

        if item.claims_requiring_verification_json:
            try:
                claims = json.loads(item.claims_requiring_verification_json)
                if isinstance(claims, list) and claims:
                    lines.extend([
                        "## Claims Requiring Verification",
                        "\n".join([f"- [ ] {c}" for c in claims]),
                        "",
                    ])
            except Exception:
                pass

        return "\n".join(lines)


default_library_service = LibraryService()
