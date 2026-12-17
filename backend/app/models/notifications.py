from datetime import datetime
from typing import Optional
from sqlalchemy import Boolean, ForeignKey, Index, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime


class UserNotification(Base):
    """Per-user inbox notification covering watchlist airings, interests, posts, and staff alerts."""

    __tablename__ = "user_notifications"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    # Categories: 'watchlist_airing' | 'episode_reminder' | 'episode_drop' | 'interest_match' | 'blog_news' | 'system'
    category: Mapped[str] = mapped_column(String(32), index=True, nullable=False)
    title: Mapped[str] = mapped_column(String(220), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    anime_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=True
    )
    post_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("feed_posts.id", ondelete="CASCADE"), index=True, nullable=True
    )
    route: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    image_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    dedupe_key: Mapped[str] = mapped_column(String(160), nullable=False)
    is_read: Mapped[bool] = mapped_column(Boolean, default=False, index=True, nullable=False)
    read_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )

    __table_args__ = (
        UniqueConstraint("user_id", "dedupe_key", name="uq_user_notification_dedupe"),
        Index("ix_user_notifications_user_unread", "user_id", "is_read", "created_at"),
        Index("ix_user_notif_cat_created", "category", "created_at"),
    )


class AnimeNotificationSubscription(Base):
    """Explicit per-anime reminder opt-in toggled from anime cards or airing schedule."""

    __tablename__ = "anime_notification_subscriptions"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False
    )
    notify_episodes: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    notify_premiere: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    lead_minutes: Mapped[int] = mapped_column(Integer, default=15, nullable=False)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    __table_args__ = (
        UniqueConstraint("user_id", "anime_id", name="uq_user_anime_notif_sub"),
    )


class UserDeviceToken(Base):
    """Registered client push/OS device endpoint for multi-platform notification telemetry."""

    __tablename__ = "user_device_tokens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    # 'android' | 'ios' | 'windows' | 'macos' | 'linux' | 'web'
    platform: Mapped[str] = mapped_column(String(24), index=True, nullable=False)
    push_token: Mapped[str] = mapped_column(String(512), nullable=False)
    device_name: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    last_seen_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    __table_args__ = (
        UniqueConstraint("user_id", "platform", "push_token", name="uq_user_device_push_token"),
    )
