from datetime import datetime
from typing import TYPE_CHECKING, Optional
from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Integer, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.db.database import Base
from app.models.base import TimestampMixin

if TYPE_CHECKING:
    from app.models.anime import Anime
    from app.models.user import User


class AnimeRating(Base, TimestampMixin):
    __tablename__ = "anime_ratings"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    anime_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("anime.id", ondelete="CASCADE"), index=True, nullable=False
    )
    rating: Mapped[int] = mapped_column(Integer, nullable=False)  # 1 to 10

    user: Mapped["User"] = relationship("User")
    anime: Mapped["Anime"] = relationship("Anime", back_populates="anitrack_ratings")

    __table_args__ = (
        UniqueConstraint("user_id", "anime_id", name="uq_user_anime_rating"),
        CheckConstraint("rating >= 1 AND rating <= 10", name="chk_anitrack_rating_range"),
    )
