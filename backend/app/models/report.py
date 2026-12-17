from datetime import datetime
from typing import Optional
from sqlalchemy import ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime


class UserReport(Base, TimestampMixin):
    """User issue, data correction, UI/UX glitch, and community moderation reports."""

    __tablename__ = "user_reports"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    ticket_id: Mapped[str] = mapped_column(String(32), unique=True, index=True, nullable=False)

    # Reporter reference (optional for guest submissions)
    reporter_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), index=True, nullable=True
    )
    reporter_email: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)

    # Classification & Workflow
    category: Mapped[str] = mapped_column(String(40), index=True, nullable=False)
    # "ui_ux" | "data_error" | "bug" | "content_violation" | "feature_request" | "other"

    severity: Mapped[str] = mapped_column(String(20), default="medium", nullable=False)
    # "low" | "medium" | "high" | "critical"

    status: Mapped[str] = mapped_column(String(20), default="open", index=True, nullable=False)
    # "open" | "in_review" | "investigating" | "resolved" | "rejected" | "duplicate"

    # Core Content
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    steps_to_reproduce: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    expected_behavior: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    actual_behavior: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    # Target Entity Linkage
    target_type: Mapped[Optional[str]] = mapped_column(String(40), index=True, nullable=True)
    # "anime" | "character" | "voice_actor" | "feed_post" | "comment" | "general"
    target_id: Mapped[Optional[str]] = mapped_column(String(100), index=True, nullable=True)
    target_metadata_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    # Environment Diagnostics
    platform: Mapped[str] = mapped_column(String(40), nullable=False, default="unknown")
    app_version: Mapped[str] = mapped_column(String(40), nullable=False, default="0.1.0")
    os_version: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    device_model: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    screen_resolution: Mapped[Optional[str]] = mapped_column(String(60), nullable=True)
    active_route: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)

    # Attachment & Diagnostic Breadcrumbs
    screenshot_url: Mapped[Optional[str]] = mapped_column(String(1000), nullable=True)
    diagnostics_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    ip_address: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)

    # Admin Moderation / Resolution
    assigned_admin_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    admin_notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    resolution_summary: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    resolved_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)

    # Relationships
    reporter = relationship("User", foreign_keys=[reporter_id], lazy="noload")
    assigned_admin = relationship("User", foreign_keys=[assigned_admin_id], lazy="noload")

    __table_args__ = (
        Index("idx_reports_cat_status_created", "category", "status", "created_at"),
        Index("ix_user_reports_assigned_admin_id", "assigned_admin_id"),
    )
