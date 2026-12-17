from datetime import datetime
from typing import List, Optional
from sqlalchemy import Boolean, Float, ForeignKey, Index, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime


class Watchlist(Base, TimestampMixin):
    __tablename__ = "watchlist"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)

    status: Mapped[str] = mapped_column(String(50), default="PLAN_TO_WATCH", nullable=False)
    # WATCHING, COMPLETED, PLAN_TO_WATCH, DROPPED, PAUSED, REWATCHING
    progress: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    total_rewatches: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    score: Mapped[Optional[float]] = mapped_column(Float, nullable=True)  # 0.0 to 10.0
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    is_private: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    started_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    completed_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)

    # AniList Two-Way Synchronization Metadata
    anilist_entry_id: Mapped[Optional[int]] = mapped_column(Integer, nullable=True, index=True)
    anilist_updated_at: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    sync_status: Mapped[str] = mapped_column(String(24), default="LOCAL_ONLY", nullable=False)
    # LOCAL_ONLY, SYNCED, PENDING_PUSH, CONFLICT
    last_synced_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)

    user: Mapped["User"] = relationship("User", back_populates="watchlist")
    anime: Mapped["Anime"] = relationship("Anime", back_populates="watchlist_entries")
    history: Mapped[List["WatchlistHistory"]] = relationship("WatchlistHistory", back_populates="watchlist_entry", cascade="all, delete-orphan")

    __table_args__ = (
        UniqueConstraint("user_id", "anime_id", name="uq_user_anime_watchlist"),
        Index("idx_watchlist_user_status_updated", "user_id", "status", "updated_at"),
    )


class WatchlistHistory(Base):
    __tablename__ = "watchlist_history"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    watchlist_id: Mapped[int] = mapped_column(Integer, ForeignKey("watchlist.id", ondelete="CASCADE"), index=True, nullable=False)

    field_changed: Mapped[str] = mapped_column(String(50), nullable=False)
    old_value: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    new_value: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    changed_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    watchlist_entry: Mapped["Watchlist"] = relationship("Watchlist", back_populates="history")
