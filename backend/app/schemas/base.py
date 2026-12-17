"""Shared Pydantic base models ensuring consistent UTC ISO-8601 'Z' JSON formatting."""

from datetime import datetime
from typing import Annotated, Any

from pydantic import BaseModel, PlainSerializer, field_serializer

from app.core.time_utils import format_utc_iso

UtcDateTime = Annotated[
    datetime,
    PlainSerializer(
        lambda v: format_utc_iso(v) if isinstance(v, datetime) else v,
        return_type=str,
        when_used="json-unless-none",
    ),
]


class UtcBaseModel(BaseModel):
    """Pydantic BaseModel that serializes any datetime field with canonical UTC 'Z' in JSON mode."""

    @field_serializer("*", when_used="json", check_fields=False)
    def _serialize_utc_fields(self, value: Any) -> Any:
        if isinstance(value, datetime):
            return format_utc_iso(value)
        if isinstance(value, list) and any(isinstance(item, datetime) for item in value):
            return [
                format_utc_iso(item) if isinstance(item, datetime) else item
                for item in value
            ]
        if isinstance(value, dict) and any(isinstance(v, datetime) for v in value.values()):
            return {
                k: format_utc_iso(v) if isinstance(v, datetime) else v
                for k, v in value.items()
            }
        return value
