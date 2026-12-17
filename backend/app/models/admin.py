from datetime import datetime
from typing import Optional
from sqlalchemy import Boolean, ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime


class AdminAuditLog(Base):
    __tablename__ = "admin_audit_logs"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    actor_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), index=True, nullable=True
    )
    actor_username: Mapped[str] = mapped_column(String(80), nullable=False)
    action: Mapped[str] = mapped_column(String(80), index=True, nullable=False)
    target_type: Mapped[str] = mapped_column(String(50), index=True, nullable=False)
    target_id: Mapped[Optional[str]] = mapped_column(String(80), nullable=True)
    summary: Mapped[str] = mapped_column(String(500), nullable=False)
    changes_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    ip_address: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )


class EditorialCuration(Base, TimestampMixin):
    __tablename__ = "editorial_curations"
    __table_args__ = (
        Index("ix_editorial_curations_surface_active_del", "surface", "is_active", "is_deleted"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    surface: Mapped[str] = mapped_column(String(30), index=True, nullable=False)  # "hero" | "podium" | "collection"
    slot_key: Mapped[str] = mapped_column(String(60), index=True, nullable=False)  # e.g. "slot_1", "2024", "Classics", "staff_picks"
    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False
    )
    priority: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    custom_title: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    custom_subtitle: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    custom_banner: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    is_deleted: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False, index=True)
    deleted_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    deleted_by_id: Mapped[Optional[int]] = mapped_column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)


class SystemSetting(Base):
    __tablename__ = "system_settings"

    key: Mapped[str] = mapped_column(String(100), primary_key=True)
    value_json: Mapped[str] = mapped_column(Text, nullable=False)
    description: Mapped[Optional[str]] = mapped_column(String(300), nullable=True)
    updated_by: Mapped[Optional[str]] = mapped_column(String(80), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )


class SearchTelemetry(Base):
    __tablename__ = "search_telemetry"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    query: Mapped[str] = mapped_column(String(200), index=True, nullable=False)
    result_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    searched_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )
