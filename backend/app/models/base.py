from datetime import datetime, timezone
from typing import Any, Optional

from sqlalchemy import DateTime
from sqlalchemy.engine import Dialect
from sqlalchemy.orm import Mapped, mapped_column
from sqlalchemy.types import TypeDecorator

from app.core.time_utils import ensure_utc, utc_now
from app.db.database import Base


class UTCDateTime(TypeDecorator):
    """Dialect-safe UTC DateTime storing native TIMESTAMPTZ on Postgres & naive UTC on SQLite."""

    impl = DateTime(timezone=True)
    cache_ok = True

    def load_dialect_impl(self, dialect: Dialect) -> Any:
        if dialect.name == "sqlite":
            return dialect.type_descriptor(DateTime(timezone=False))
        return dialect.type_descriptor(DateTime(timezone=True))

    def process_bind_param(self, value: Any, dialect: Dialect) -> Any:
        if value is None:
            return None
        if isinstance(value, str):
            raw = value[:-1] + "+00:00" if value.endswith("Z") else value
            value = datetime.fromisoformat(raw)
        aware = ensure_utc(value)
        if aware is None:
            return None
        if dialect.name == "sqlite":
            return aware.replace(tzinfo=None)
        return aware

    def process_result_value(self, value: Any, dialect: Dialect) -> Optional[datetime]:
        if value is None:
            return None
        if isinstance(value, str):
            raw = value[:-1] + "+00:00" if value.endswith("Z") else value
            value = datetime.fromisoformat(raw)
        return ensure_utc(value)


class TimestampMixin:
    """Reusable mixin for aware-UTC created_at and updated_at datetime tracking."""

    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )
    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime,
        default=utc_now,
        onupdate=utc_now,
        nullable=False,
    )
