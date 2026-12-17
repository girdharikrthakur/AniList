from datetime import datetime
from typing import TYPE_CHECKING, List, Optional
from sqlalchemy import (
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime

if TYPE_CHECKING:
    from app.models.anime import Anime
    from app.models.character import Character


class ContentOpportunity(Base):
    """Data-backed creator intelligence opportunity identifying high-demand anime and character topics."""

    __tablename__ = "content_opportunities"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    topic: Mapped[str] = mapped_column(String(500), index=True, nullable=False)
    anime_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), index=True, nullable=True
    )
    character_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("characters.id", ondelete="SET NULL"), index=True, nullable=True
    )

    # 6 Deterministic Signals + Composite Score (0.0 - 100.0)
    score: Mapped[float] = mapped_column(Float, default=0.0, index=True, nullable=False)
    internal_interest: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)  # 25%
    momentum: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)           # 20%
    external_signals: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)   # 20%
    search_interest: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)    # 10%
    content_gap: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)        # 15%
    freshness: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)          # 10%

    # Explainability & Recommendations
    rationale_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    target_platforms_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    recommended_formats_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    # Status & Timestamps
    status: Mapped[str] = mapped_column(String(50), default="discovered", index=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationships
    anime: Mapped[Optional["Anime"]] = relationship("Anime", foreign_keys=[anime_id])
    character: Mapped[Optional["Character"]] = relationship("Character", foreign_keys=[character_id])
    research_records: Mapped[List["ContentResearchRecord"]] = relationship(
        "ContentResearchRecord", back_populates="opportunity", cascade="save-update, merge"
    )
    generated_items: Mapped[List["GeneratedContentItem"]] = relationship(
        "GeneratedContentItem", back_populates="opportunity"
    )

    __table_args__ = (
        Index("ix_content_opp_score_status", "score", "status"),
        Index("ix_content_opp_anime_created", "anime_id", "created_at"),
    )


class ContentResearchRecord(Base):
    """Verified research records, external citations, and fact-checking data for content generation."""

    __tablename__ = "content_research_records"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    opportunity_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("content_opportunities.id", ondelete="SET NULL"), index=True, nullable=True
    )
    query: Mapped[str] = mapped_column(String(500), nullable=False)
    source_name: Mapped[str] = mapped_column(String(100), nullable=False)
    url: Mapped[Optional[str]] = mapped_column(String(1000), nullable=True)
    findings_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    reliability_score: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    verification_status: Mapped[str] = mapped_column(
        String(50), default="verified_fact", index=True, nullable=False
    )  # 'verified_fact', 'speculation', 'theory'
    publication_date: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    # Relationships
    opportunity: Mapped[Optional["ContentOpportunity"]] = relationship(
        "ContentOpportunity", back_populates="research_records"
    )

    __table_args__ = (
        Index("ix_research_opp_status", "opportunity_id", "verification_status"),
    )


class GeneratedContentItem(Base):
    """Multi-platform generated content drafts, scripts, carousels, and threads."""

    __tablename__ = "generated_content_items"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    opportunity_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("content_opportunities.id", ondelete="SET NULL"), index=True, nullable=True
    )
    title: Mapped[str] = mapped_column(String(500), index=True, nullable=False)
    platform: Mapped[str] = mapped_column(
        String(50), index=True, nullable=False
    )  # 'youtube', 'shorts', 'reels', 'tiktok', 'carousel', 'x_thread', 'facebook'
    format: Mapped[str] = mapped_column(String(50), nullable=False)
    topic: Mapped[str] = mapped_column(String(500), nullable=False)
    anime_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), index=True, nullable=True
    )
    character_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("characters.id", ondelete="SET NULL"), index=True, nullable=True
    )

    # Content Bodies & Concepts
    script_body: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    hook: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    hashtags_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    visual_concept: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    research_context_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    claims_requiring_verification_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    # Status, Versioning & Hierarchy
    status: Mapped[str] = mapped_column(
        String(50), default="idea", index=True, nullable=False
    )  # 'idea', 'draft', 'in_review', 'approved', 'scheduled', 'published', 'archived'
    version: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    parent_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("generated_content_items.id", ondelete="SET NULL"), index=True, nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )

    # Relationships
    opportunity: Mapped[Optional["ContentOpportunity"]] = relationship(
        "ContentOpportunity", back_populates="generated_items"
    )
    anime: Mapped[Optional["Anime"]] = relationship("Anime", foreign_keys=[anime_id])
    character: Mapped[Optional["Character"]] = relationship("Character", foreign_keys=[character_id])
    parent: Mapped[Optional["GeneratedContentItem"]] = relationship(
        "GeneratedContentItem", remote_side=[id], back_populates="children"
    )
    children: Mapped[List["GeneratedContentItem"]] = relationship(
        "GeneratedContentItem", back_populates="parent"
    )
    schedule_items: Mapped[List["ContentScheduleItem"]] = relationship(
        "ContentScheduleItem", back_populates="content_item", cascade="all, delete-orphan"
    )
    performance_metrics: Mapped[List["ContentPerformanceMetric"]] = relationship(
        "ContentPerformanceMetric", back_populates="content_item", cascade="all, delete-orphan"
    )

    __table_args__ = (
        Index("ix_generated_platform_status", "platform", "status"),
        Index("ix_generated_anime_created", "anime_id", "created_at"),
    )


class ContentScheduleItem(Base):
    """Calendar scheduling and publishing pipeline for studio content items."""

    __tablename__ = "content_schedule_items"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    content_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("generated_content_items.id", ondelete="CASCADE"), index=True, nullable=False
    )
    scheduled_for: Mapped[datetime] = mapped_column(UTCDateTime, index=True, nullable=False)
    platform: Mapped[str] = mapped_column(String(50), nullable=False)
    status: Mapped[str] = mapped_column(String(50), default="scheduled", index=True, nullable=False)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    # Relationships
    content_item: Mapped["GeneratedContentItem"] = relationship(
        "GeneratedContentItem", back_populates="schedule_items"
    )

    __table_args__ = (
        Index("ix_content_schedule_time_status", "scheduled_for", "status"),
    )


class ContentPerformanceMetric(Base):
    """Multi-platform performance telemetry and audience engagement loop."""

    __tablename__ = "content_performance_metrics"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    content_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("generated_content_items.id", ondelete="CASCADE"), index=True, nullable=False
    )
    platform: Mapped[str] = mapped_column(String(50), nullable=False)

    # Consumption Metrics
    views: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    watch_time_sec: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    avg_view_duration_sec: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    retention_rate: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)

    # Engagement Metrics
    likes: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    comments: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    shares: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    saves: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    subscribers_gained: Mapped[int] = mapped_column(Integer, default=0, nullable=False)

    # Discovery & Conversion
    impressions: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    ctr: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    engagement_rate: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    recorded_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, index=True, nullable=False)

    # Relationships
    content_item: Mapped["GeneratedContentItem"] = relationship(
        "GeneratedContentItem", back_populates="performance_metrics"
    )

    __table_args__ = (
        Index("ix_content_perf_content_time", "content_id", "recorded_at"),
    )
