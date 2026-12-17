from datetime import datetime
from typing import Optional
from sqlalchemy import Boolean, Float, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime


class ExternalSourceLog(Base):
    __tablename__ = "external_source_logs"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    source: Mapped[str] = mapped_column(String(50), index=True, nullable=False)  # anilist, imdb, jikan, kitsu, background_sync
    action: Mapped[str] = mapped_column(String(100), index=True, nullable=False)  # get_anime_by_id, get_imdb_details, etc.
    item_identifier: Mapped[Optional[str]] = mapped_column(String(100), index=True, nullable=True)  # anilist:167152, imdb:tt12345, title
    status: Mapped[str] = mapped_column(String(30), index=True, nullable=False)  # SUCCESS, FAILED, RATE_LIMITED, TIMEOUT, CIRCUIT_OPEN
    is_cached: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    http_status: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    error_message: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    latency_ms: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    request_meta: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )

    __table_args__ = (
        Index("ix_source_logs_source_status_created", "source", "status", "created_at"),
    )
