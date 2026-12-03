from datetime import date, datetime
from typing import Optional
from sqlalchemy import Boolean, Date, DateTime, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.db.database import Base


class Episode(Base):
    __tablename__ = "episodes"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)

    number: Mapped[int] = mapped_column(Integer, nullable=False)
    title: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    air_date: Mapped[Optional[date]] = mapped_column(Date, nullable=True)
    is_filler: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_recap: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    canon_type: Mapped[Optional[str]] = mapped_column(String(30), nullable=True)
    # manga_canon, mixed_canon, anime_canon, filler, recap
    synopsis: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    thumbnail_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="episodes_list")

    __table_args__ = (
        UniqueConstraint("anime_id", "number", name="uq_anime_episode_number"),
    )


class EpisodeNote(Base):
    __tablename__ = "episode_notes"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)
    episode_number: Mapped[int] = mapped_column(Integer, nullable=False, index=True)
    note_text: Mapped[str] = mapped_column(Text, nullable=False)
    rating: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    is_spoiler: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.utcnow, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow, nullable=False)

    __table_args__ = (
        UniqueConstraint("user_id", "anime_id", "episode_number", name="uq_user_anime_episode_note"),
    )
