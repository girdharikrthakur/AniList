from datetime import datetime
from typing import Optional
from sqlalchemy import ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime


class AnimeAudioTrack(Base):
    """Verified audio track / dub availability per anime title."""

    __tablename__ = "anime_audio_tracks"
    __table_args__ = (
        UniqueConstraint("anime_id", "language", "platform", name="uq_anime_audio_lang_platform"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False
    )
    language: Mapped[str] = mapped_column(String(40), index=True, nullable=False)
    # CONFIRMED, SIMULDUB, SUB, ORIGINAL, PARTIAL
    dub_status: Mapped[str] = mapped_column(String(24), default="CONFIRMED", nullable=False)
    platform: Mapped[str] = mapped_column(String(100), default="", nullable=False)
    # anilist_va, anilist_origin, streaming_metadata, admin_verified
    verified_source: Mapped[str] = mapped_column(String(50), default="anilist_va", nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )

    anime: Mapped["Anime"] = relationship("Anime", back_populates="audio_tracks")
