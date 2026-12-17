from datetime import datetime
from typing import Optional
from sqlalchemy import Boolean, Float, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column
from app.core.time_utils import utc_now
from app.db.database import Base
from app.models.base import UTCDateTime


class SecurityIpQuarantine(Base):
    """Persistent IP quarantine jail synchronized across multi-worker processes via Redis + DB."""

    __tablename__ = "security_ip_quarantines"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    ip_address: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    reason: Mapped[str] = mapped_column(String(300), nullable=False, default="Automated security containment")
    quarantined_by: Mapped[str] = mapped_column(String(120), nullable=False, default="system")
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, index=True)
    expires_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True, index=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )


class SecurityIncidentRecord(Base):
    """Persistent security incident kill-chain dossier shared across worker processes."""

    __tablename__ = "security_incidents"

    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    title: Mapped[str] = mapped_column(String(240), nullable=False)
    severity: Mapped[str] = mapped_column(String(20), nullable=False, index=True)
    threat_type: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    source_ip: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    location_hint: Mapped[Optional[str]] = mapped_column(String(240), nullable=True)
    target_endpoint: Mapped[str] = mapped_column(String(240), nullable=False)
    status: Mapped[str] = mapped_column(String(32), nullable=False, index=True)
    is_quarantined: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    threat_score: Mapped[float] = mapped_column(Float, nullable=False, default=0.0)
    attack_flow_json: Mapped[str] = mapped_column(Text, nullable=False, default="[]")
    detected_at: Mapped[datetime] = mapped_column(UTCDateTime, default=utc_now, nullable=False, index=True)
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime, default=utc_now, onupdate=utc_now, nullable=False
    )

    __table_args__ = (
        Index("ix_security_incidents_ip_type_detected", "source_ip", "threat_type", "detected_at"),
    )
