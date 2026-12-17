from datetime import datetime
from typing import Optional

from sqlalchemy import ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime


class ServiceDeliveryLog(Base):
    """Persistent verification & delivery ledger for email, SMS, OAuth, and webhook services."""

    __tablename__ = "service_delivery_logs"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    service_type: Mapped[str] = mapped_column(String(40), index=True, nullable=False)
    operation: Mapped[str] = mapped_column(String(60), index=True, nullable=False)
    provider: Mapped[str] = mapped_column(String(40), nullable=False)
    status: Mapped[str] = mapped_column(String(24), index=True, nullable=False)
    user_id: Mapped[Optional[int]] = mapped_column(
        Integer,
        ForeignKey("users.id", ondelete="SET NULL"),
        index=True,
        nullable=True,
    )
    target_masked: Mapped[Optional[str]] = mapped_column(String(160), nullable=True)
    latency_ms: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    error_code: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)
    error_detail: Mapped[Optional[str]] = mapped_column(String(500), nullable=True)
    metadata_json: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, index=True, nullable=False
    )

    __table_args__ = (
        Index("idx_service_logs_type_status_created", "service_type", "status", "created_at"),
    )
