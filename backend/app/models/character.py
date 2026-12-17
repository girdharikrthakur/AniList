from typing import List, Optional
from sqlalchemy import ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.db.database import Base


class Character(Base):
    __tablename__ = "characters"
    __table_args__ = (
        UniqueConstraint("anime_id", "anilist_char_id", name="uq_anime_character"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anilist_char_id: Mapped[Optional[int]] = mapped_column(Integer, index=True, nullable=True)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)

    name_full: Mapped[str] = mapped_column(String(255), index=True, nullable=False)
    name_native: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    image_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    role: Mapped[str] = mapped_column(String(50), default="SUPPORTING", nullable=False)  # MAIN, SUPPORTING, BACKGROUND
    favorites: Mapped[Optional[int]] = mapped_column(Integer, default=0, nullable=True)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="characters")
    voice_actors: Mapped[List["VoiceActor"]] = relationship("VoiceActor", back_populates="character", cascade="all, delete-orphan")


class VoiceActor(Base):
    __tablename__ = "voice_actors"
    __table_args__ = (
        UniqueConstraint("character_id", "name_full", "language", name="uq_voice_actor_char_name_lang"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    character_id: Mapped[int] = mapped_column(Integer, ForeignKey("characters.id", ondelete="CASCADE"), index=True, nullable=False)

    name_full: Mapped[str] = mapped_column(String(255), index=True, nullable=False)
    image_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    language: Mapped[str] = mapped_column(String(50), default="Japanese", nullable=False)  # Japanese, English, etc.
    nationality: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)

    character: Mapped["Character"] = relationship("Character", back_populates="voice_actors")
