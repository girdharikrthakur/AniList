from datetime import datetime
from typing import Optional
from sqlalchemy import Float, ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime


class BehaviorEvent(Base):
    """Privacy-preserving first-party behavioral event stream for UX learning & creator intelligence."""

    __tablename__ = "behavior_events"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    event_version: Mapped[str] = mapped_column(String(16), default="1.0", nullable=False)
    user_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=True
    )
    anonymous_id: Mapped[Optional[str]] = mapped_column(String(64), index=True, nullable=True)
    session_id: Mapped[str] = mapped_column(String(64), index=True, nullable=False)
    device_id: Mapped[Optional[str]] = mapped_column(String(64), index=True, nullable=True)

    event_name: Mapped[str] = mapped_column(String(64), index=True, nullable=False)
    category: Mapped[str] = mapped_column(String(32), index=True, nullable=False)
    screen: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    referrer_route: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)

    entity_type: Mapped[Optional[str]] = mapped_column(String(32), index=True, nullable=True)
    entity_id: Mapped[Optional[str]] = mapped_column(String(64), index=True, nullable=True)

    anime_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), index=True, nullable=True
    )
    post_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("feed_posts.id", ondelete="SET NULL"), index=True, nullable=True
    )

    duration_ms: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    value: Mapped[Optional[float]] = mapped_column(Float, nullable=True)

    device_class: Mapped[Optional[str]] = mapped_column(String(24), index=True, nullable=True)
    platform: Mapped[Optional[str]] = mapped_column(String(24), nullable=True)
    os: Mapped[Optional[str]] = mapped_column(String(32), nullable=True)
    app_version: Mapped[Optional[str]] = mapped_column(String(32), nullable=True)
    properties_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    client_timestamp: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )

    __table_args__ = (
        Index("ix_behavior_events_user_created", "user_id", "created_at"),
        Index("ix_behavior_events_name_created", "event_name", "created_at"),
        Index("ix_behavior_events_anime_created", "anime_id", "created_at"),
        Index("ix_behavior_events_entity", "entity_type", "entity_id", "created_at"),
        Index("ix_behavior_events_session_created", "session_id", "created_at"),
        Index("ix_behavior_events_anon_created", "anonymous_id", "created_at"),
    )


class UserBehaviorProfile(Base):
    """Aggregated time-decayed learned user affinity vectors & viewing habits."""

    __tablename__ = "user_behavior_profiles"

    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    genre_scores_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)
    format_scores_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)
    era_scores_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)
    axis_scores_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)
    active_hours_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)
    device_counts_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)
    feature_counts_json: Mapped[str] = mapped_column(Text, default="{}", nullable=False)

    total_events: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    total_dwell_seconds: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    last_event_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )
