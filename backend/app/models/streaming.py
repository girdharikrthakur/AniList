from typing import Optional
from sqlalchemy import Boolean, ForeignKey, Index, Integer, String
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.db.database import Base


class StreamingLink(Base):
    __tablename__ = "streaming_links"
    __table_args__ = (
        Index("ix_streaming_links_anime_site", "anime_id", "site"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)

    site: Mapped[str] = mapped_column(String(100), nullable=False)  # Crunchyroll, Netflix, Muse Asia, Ani-One, etc.
    url: Mapped[str] = mapped_column(String(1000), nullable=False)
    icon_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    color: Mapped[Optional[str]] = mapped_column(String(20), nullable=True)
    type: Mapped[str] = mapped_column(String(50), default="streaming", nullable=False)
    region_codes: Mapped[Optional[str]] = mapped_column(String(120), nullable=True)
    is_free_with_ads: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    audio_languages_csv: Mapped[Optional[str]] = mapped_column(String(200), nullable=True)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="streaming_links")
