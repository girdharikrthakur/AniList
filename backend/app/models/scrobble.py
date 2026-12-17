from datetime import datetime
from typing import Optional
from sqlalchemy import (
    Boolean,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime


class ScrobbleToken(Base):
    """Scoped API token used by browser extensions and desktop watchers for episode scrobbling."""

    __tablename__ = "scrobble_tokens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    name: Mapped[str] = mapped_column(String(100), nullable=False)
    token_prefix: Mapped[str] = mapped_column(String(20), nullable=False)
    token_hash: Mapped[str] = mapped_column(String(128), unique=True, index=True, nullable=False)
    scopes: Mapped[str] = mapped_column(String(120), default="scrobble:write", nullable=False)
    is_revoked: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False, index=True)
    expires_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    last_used_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    user = relationship("User")

    __table_args__ = (
        Index("idx_scrobble_tokens_user_active", "user_id", "is_revoked"),
    )


class ScrobbleProviderMapping(Base, TimestampMixin):
    """Cached and user-verified mapping from a streaming provider series slug to an AniTrack Anime ID."""

    __tablename__ = "scrobble_provider_mappings"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=True
    )
    provider: Mapped[str] = mapped_column(String(50), index=True, nullable=False)
    provider_series_id: Mapped[str] = mapped_column(String(255), index=True, nullable=False)
    normalized_title: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False
    )
    season_number: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    episode_offset: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    confidence: Mapped[float] = mapped_column(Float, default=1.0, nullable=False)
    verified_by_user: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    anime = relationship("Anime")

    __table_args__ = (
        UniqueConstraint(
            "user_id",
            "provider",
            "provider_series_id",
            name="uq_scrobble_mapping_user_provider_series",
        ),
        Index("idx_scrobble_mapping_provider_series", "provider", "provider_series_id"),
        Index(
            "uq_scrobble_mapping_global_provider_series",
            "provider",
            "provider_series_id",
            unique=True,
            postgresql_where=text("user_id IS NULL"),
            sqlite_where=text("user_id IS NULL"),
        ),
    )


class ScrobbleEvent(Base):
    """Immutable audit log, idempotency ledger, and pending-match queue for episode scrobbling."""

    __tablename__ = "scrobble_events"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    anime_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), index=True, nullable=True
    )
    provider: Mapped[str] = mapped_column(String(50), index=True, nullable=False)
    provider_series_id: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    provider_url: Mapped[Optional[str]] = mapped_column(String(1000), nullable=True)
    raw_title: Mapped[str] = mapped_column(String(500), nullable=False)
    season_number: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    parsed_episode: Mapped[int] = mapped_column(Integer, nullable=False)
    applied_episode: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    progress_percent: Mapped[float] = mapped_column(Float, nullable=False)
    watched_seconds: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    duration_seconds: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    idempotency_key: Mapped[str] = mapped_column(String(128), nullable=False)
    status: Mapped[str] = mapped_column(String(40), index=True, nullable=False)
    confidence: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    candidate_anime_ids_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    previous_watchlist_status: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)
    previous_progress: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    previous_was_created: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    reason: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )

    anime = relationship("Anime")

    __table_args__ = (
        UniqueConstraint("user_id", "idempotency_key", name="uq_scrobble_event_user_idempotency"),
        Index("idx_scrobble_events_user_status_created", "user_id", "status", "created_at"),
    )


class ScrobbleWebhookIntegration(Base):
    """Per-user signed webhook receiver config for media servers (Plex, Jellyfin, Emby)."""

    __tablename__ = "scrobble_webhook_integrations"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    provider: Mapped[str] = mapped_column(String(50), nullable=False)  # plex, jellyfin, emby
    label: Mapped[str] = mapped_column(String(100), nullable=False)
    webhook_id: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    secret_encrypted: Mapped[str] = mapped_column(String(500), nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    last_event_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    user = relationship("User")
