from datetime import date, datetime
from typing import TYPE_CHECKING, List, Optional
from sqlalchemy import Boolean, Date, Float, ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import TimestampMixin, UTCDateTime

if TYPE_CHECKING:
    from app.models.character import Character
    from app.models.episode import Episode
    from app.models.rating import AnimeRating
    from app.models.streaming import StreamingLink
    from app.models.watchlist import Watchlist


class Anime(Base, TimestampMixin):
    __tablename__ = "anime"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anilist_id: Mapped[Optional[int]] = mapped_column(Integer, unique=True, index=True, nullable=True)
    mal_id: Mapped[Optional[int]] = mapped_column(Integer, index=True, nullable=True)

    title_romaji: Mapped[str] = mapped_column(String(500), index=True, nullable=False)
    title_english: Mapped[Optional[str]] = mapped_column(String(500), index=True, nullable=True)
    title_native: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)

    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    cover_image_large: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    cover_image_medium: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    banner_image: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)

    status: Mapped[Optional[str]] = mapped_column(String(50), index=True, nullable=True)  # RELEASING, FINISHED, etc.
    format: Mapped[Optional[str]] = mapped_column(String(50), index=True, nullable=True)  # TV, MOVIE, OVA, ONA, SPECIAL
    episodes: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    duration: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)  # minutes per episode
    season: Mapped[Optional[str]] = mapped_column(String(20), nullable=True)  # SPRING, SUMMER, FALL, WINTER
    season_year: Mapped[Optional[int]] = mapped_column(Integer, index=True, nullable=True)
    start_date: Mapped[Optional[date]] = mapped_column(Date, index=True, nullable=True)
    end_date: Mapped[Optional[date]] = mapped_column(Date, index=True, nullable=True)

    avg_score: Mapped[Optional[float]] = mapped_column(Float, index=True, nullable=True)
    popularity: Mapped[Optional[int]] = mapped_column(Integer, index=True, nullable=True)
    trending: Mapped[Optional[int]] = mapped_column(Integer, index=True, nullable=True)

    imdb_id: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)
    imdb_rating: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    imdb_votes: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)

    # Media, Ratings & Origin Expansion
    trailer_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    trailer_site: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)
    trailer_thumbnail: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)

    age_rating: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)  # PG-13, R-17+, etc.
    age_rating_guide: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)

    country_of_origin: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)  # JP, CN, KR
    original_source: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)  # MANGA, LIGHT_NOVEL, ORIGINAL, etc.

    synonyms_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    staff_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    broadcast_day: Mapped[Optional[str]] = mapped_column(String(20), nullable=True)
    broadcast_time: Mapped[Optional[str]] = mapped_column(String(20), nullable=True)
    next_airing_episode_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    source: Mapped[str] = mapped_column(String(50), default="anilist", nullable=False)  # "anilist", "jikan", "custom"
    is_custom: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    fetched_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)

    # Cached JSON payloads for Franchise Relations & Theme Songs (Zero external hit guarantee)
    relations_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    themes_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    # Manga / Light Novel Adaptation Source Bridge ("Where the Anime Left Off")
    manga_source_type: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)  # "Manga", "Light Novel", "Webtoon"
    manga_start_chapter: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)  # e.g. "102"
    manga_start_volume: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)  # e.g. "12"
    manga_adapted_range: Mapped[Optional[str]] = mapped_column(String(80), nullable=True)  # e.g. "Ch. 1–60"
    manga_adaptation_notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    manga_skipped_notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    manga_read_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    manga_source_anilist_id: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    manga_verification_source: Mapped[Optional[str]] = mapped_column(String(50), nullable=True)

    # Soft Delete & Tombstone Archival
    is_deleted: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False, index=True)
    deleted_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    deleted_by_id: Mapped[Optional[int]] = mapped_column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)

    # Relationships
    genres: Mapped[List["AnimeGenre"]] = relationship("AnimeGenre", back_populates="anime", cascade="all, delete-orphan")
    tags: Mapped[List["AnimeTag"]] = relationship("AnimeTag", back_populates="anime", cascade="all, delete-orphan")
    characters: Mapped[List["Character"]] = relationship("Character", back_populates="anime", cascade="all, delete-orphan")
    episodes_list: Mapped[List["Episode"]] = relationship("Episode", back_populates="anime", cascade="all, delete-orphan")
    streaming_links: Mapped[List["StreamingLink"]] = relationship("StreamingLink", back_populates="anime", cascade="all, delete-orphan")
    audio_tracks: Mapped[List["AnimeAudioTrack"]] = relationship("AnimeAudioTrack", back_populates="anime", cascade="all, delete-orphan", lazy="noload")
    studios: Mapped[List["AnimeStudio"]] = relationship("AnimeStudio", back_populates="anime", cascade="all, delete-orphan")
    watchlist_entries: Mapped[List["Watchlist"]] = relationship("Watchlist", back_populates="anime", cascade="all, delete-orphan")
    anitrack_ratings: Mapped[List["AnimeRating"]] = relationship("AnimeRating", back_populates="anime", cascade="all, delete-orphan")
    images: Mapped[List["AnimeImage"]] = relationship("AnimeImage", back_populates="anime", cascade="all, delete-orphan", lazy="noload")

    __table_args__ = (
        Index("idx_anime_status_popularity", "status", "popularity"),
        Index("idx_anime_season_year_pop", "season_year", "season", "popularity"),
        Index("idx_anime_score_popularity", "avg_score", "popularity"),
        Index("idx_anime_year_score", "season_year", "avg_score"),
        # High-performance catalog covering indexes for tombstone filtering (WHERE is_deleted = false)
        Index("idx_anime_active_popularity", "is_deleted", "popularity"),
        Index("idx_anime_active_score", "is_deleted", "avg_score"),
        Index("idx_anime_active_trending", "is_deleted", "trending"),
        Index("idx_anime_active_status_pop", "is_deleted", "status", "popularity"),
        Index("idx_anime_active_format_pop", "is_deleted", "format", "popularity"),
        Index("idx_anime_active_season_pop", "is_deleted", "season_year", "season", "popularity"),
    )


class AnimeGenre(Base):
    __tablename__ = "anime_genres"

    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), primary_key=True)
    genre: Mapped[str] = mapped_column(String(100), primary_key=True, index=True)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="genres")

    __table_args__ = (
        Index("idx_anime_genres_lookup", "genre", "anime_id"),
    )


class AnimeTag(Base):
    __tablename__ = "anime_tags"

    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), primary_key=True)
    name: Mapped[str] = mapped_column(String(100), primary_key=True, index=True)
    rank: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    is_spoiler: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    category: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="tags")

    __table_args__ = (
        Index("idx_anime_tags_lookup", "name", "anime_id"),
    )


class TagDefinition(Base):
    """Canonical AniList MediaTagCollection entry (categories & descriptions)."""

    __tablename__ = "tag_definitions"

    name: Mapped[str] = mapped_column(String(100), primary_key=True)
    category: Mapped[Optional[str]] = mapped_column(String(100), index=True, nullable=True)
    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    is_adult: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)


class Studio(Base):
    __tablename__ = "studios"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    name: Mapped[str] = mapped_column(String(255), unique=True, index=True, nullable=False)
    is_animation_studio: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    anime_associations: Mapped[List["AnimeStudio"]] = relationship("AnimeStudio", back_populates="studio")


class AnimeStudio(Base):
    __tablename__ = "anime_studios"

    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), primary_key=True)
    studio_id: Mapped[int] = mapped_column(Integer, ForeignKey("studios.id", ondelete="CASCADE"), primary_key=True)
    is_main: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="studios")
    studio: Mapped["Studio"] = relationship("Studio", back_populates="anime_associations")


class AnimeRelation(Base):
    __tablename__ = "anime_relations"

    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), primary_key=True)
    related_anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), primary_key=True)
    relation_type: Mapped[str] = mapped_column(String(50), nullable=False)  # SEQUEL, PREQUEL, SIDE_STORY, etc.

    __table_args__ = (
        Index("idx_anime_relations_reverse", "related_anime_id", "relation_type"),
    )


class AnimeImage(Base, TimestampMixin):
    __tablename__ = "anime_images"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)
    image_url: Mapped[str] = mapped_column(String(1024), nullable=False)
    image_type: Mapped[str] = mapped_column(String(50), default="screenshot", nullable=False)  # screenshot, still, banner, cover, custom
    source: Mapped[str] = mapped_column(String(50), default="admin", nullable=False)           # admin, kitsu, jikan, imdb, user, upload
    caption: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    is_custom: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="images")

    __table_args__ = (
        Index("idx_anime_images_anime_type", "anime_id", "image_type"),
        Index("idx_anime_images_url", "anime_id", "image_url"),
    )


class AiringScheduleEntry(Base, TimestampMixin):
    """Persistent L2 cache and admin-editable slots for the 7-day weekly airing schedule."""

    __tablename__ = "airing_schedule_entries"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)
    anilist_id: Mapped[Optional[int]] = mapped_column(Integer, index=True, nullable=True)
    anilist_schedule_id: Mapped[Optional[int]] = mapped_column(Integer, unique=True, index=True, nullable=True)
    episode: Mapped[int] = mapped_column(Integer, nullable=False)
    airing_at: Mapped[int] = mapped_column(Integer, index=True, nullable=False)
    is_custom_override: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    source: Mapped[str] = mapped_column(String(30), default="anilist", nullable=False)  # "anilist", "admin"
    synced_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)

    anime: Mapped["Anime"] = relationship("Anime")

    __table_args__ = (
        Index("idx_airing_schedule_airing_at", "airing_at"),
        Index("idx_airing_schedule_anime_ep", "anime_id", "episode"),
    )


class AnimeIntegrityAudit(Base, TimestampMixin):
    """Persisted DB completeness and physical storage verification checkpoint per anime."""

    __tablename__ = "anime_integrity_audits"

    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), primary_key=True
    )
    status: Mapped[str] = mapped_column(
        String(32), default="PENDING", index=True, nullable=False
    )  # HEALTHY, PARTIAL, NEEDS_REPAIR, FAILED, PENDING
    completeness_score: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    db_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    storage_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    missing_fields_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    broken_assets_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    uncached_assets_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    last_audited_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, index=True, nullable=True)
    last_repaired_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    consecutive_failures: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    next_retry_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, index=True, nullable=True)
    last_error: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    anime: Mapped["Anime"] = relationship("Anime")

    __table_args__ = (
        Index("idx_integrity_status_retry", "status", "next_retry_at"),
    )
