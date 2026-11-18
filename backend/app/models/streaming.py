from typing import Optional
from sqlalchemy import ForeignKey, Integer, String
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.db.database import Base


class StreamingLink(Base):
    __tablename__ = "streaming_links"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    anime_id: Mapped[int] = mapped_column(Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False)

    site: Mapped[str] = mapped_column(String(100), nullable=False)  # Crunchyroll, Netflix, Hulu, etc.
    url: Mapped[str] = mapped_column(String(1000), nullable=False)
    icon_url: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    color: Mapped[Optional[str]] = mapped_column(String(20), nullable=True)
    type: Mapped[str] = mapped_column(String(50), default="streaming", nullable=False)

    anime: Mapped["Anime"] = relationship("Anime", back_populates="streaming_links")
