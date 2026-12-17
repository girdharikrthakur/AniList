import json
from datetime import datetime
from typing import Any, Dict, List, Optional
from pydantic import ConfigDict, Field, field_serializer, field_validator

from app.schemas.base import UtcBaseModel as BaseModel
from app.auth.crypto import sign_media_path


VALID_CATEGORIES = {
    "ui_ux",
    "data_error",
    "bug",
    "content_violation",
    "feature_request",
    "other",
}

VALID_SEVERITIES = {"low", "medium", "high", "critical"}

VALID_STATUSES = {
    "open",
    "in_review",
    "investigating",
    "resolved",
    "rejected",
    "duplicate",
}


class ReportCreateRequest(BaseModel):
    category: str = Field(..., description="Report category")
    title: str = Field(..., min_length=3, max_length=200)
    description: str = Field(..., min_length=10, max_length=4000)
    severity: str = Field(default="medium")
    steps_to_reproduce: Optional[str] = Field(default=None, max_length=2000)
    expected_behavior: Optional[str] = Field(default=None, max_length=2000)
    actual_behavior: Optional[str] = Field(default=None, max_length=2000)
    target_type: Optional[str] = Field(default=None, max_length=40)
    target_id: Optional[str] = Field(default=None, max_length=100)
    target_metadata: Optional[Dict[str, Any]] = None
    reporter_email: Optional[str] = Field(default=None, max_length=255)
    platform: str = Field(default="windows", max_length=40)
    app_version: str = Field(default="0.1.0", max_length=40)
    os_version: Optional[str] = Field(default=None, max_length=100)
    device_model: Optional[str] = Field(default=None, max_length=100)
    screen_resolution: Optional[str] = Field(default=None, max_length=60)
    active_route: Optional[str] = Field(default=None, max_length=255)
    diagnostics: Optional[Dict[str, Any]] = None
    screenshot_base64: Optional[str] = None

    @field_validator("category")
    @classmethod
    def validate_category(cls, v: str) -> str:
        clean = v.lower().strip()
        if clean not in VALID_CATEGORIES:
            raise ValueError(f"Invalid category: {v}. Must be one of: {', '.join(sorted(VALID_CATEGORIES))}")
        return clean

    @field_validator("severity")
    @classmethod
    def validate_severity(cls, v: str) -> str:
        clean = v.lower().strip()
        if clean not in VALID_SEVERITIES:
            raise ValueError(f"Invalid severity: {v}. Must be one of: {', '.join(sorted(VALID_SEVERITIES))}")
        return clean


class ReportResponse(BaseModel):
    id: int
    ticket_id: str
    category: str
    severity: str
    status: str
    title: str
    description: str
    steps_to_reproduce: Optional[str] = None
    expected_behavior: Optional[str] = None
    actual_behavior: Optional[str] = None
    target_type: Optional[str] = None
    target_id: Optional[str] = None
    target_metadata_json: Optional[str] = None
    platform: str
    app_version: str
    os_version: Optional[str] = None
    device_model: Optional[str] = None
    screen_resolution: Optional[str] = None
    active_route: Optional[str] = None
    screenshot_url: Optional[str] = None
    diagnostics_json: Optional[str] = None
    reporter_id: Optional[int] = None
    reporter_email: Optional[str] = None
    assigned_admin_id: Optional[int] = None
    admin_notes: Optional[str] = None
    resolution_summary: Optional[str] = None
    created_at: datetime
    resolved_at: Optional[datetime] = None

    model_config = {"from_attributes": True}

    @field_serializer("screenshot_url", check_fields=False)
    def _sign_screenshot_url(self, val: Optional[str]) -> Optional[str]:
        if val and val.startswith("/media/reports/") and "?exp=" not in val:
            return sign_media_path(val, expires_in=86400)
        return val


class ReportSummaryResponse(BaseModel):
    ticket_id: str
    status: str
    category: str
    severity: str
    title: str
    resolution_summary: Optional[str] = None
    created_at: datetime
    resolved_at: Optional[datetime] = None

    model_config = {"from_attributes": True}

    @field_serializer("screenshot_url", check_fields=False)
    def _sign_screenshot_url(self, val: Optional[str]) -> Optional[str]:
        if val and val.startswith("/media/reports/") and "?exp=" not in val:
            return sign_media_path(val, expires_in=86400)
        return val


class ReportAdminUpdateRequest(BaseModel):
    status: Optional[str] = None
    severity: Optional[str] = None
    assigned_admin_id: Optional[int] = None
    admin_notes: Optional[str] = Field(default=None, max_length=4000)
    resolution_summary: Optional[str] = Field(default=None, max_length=500)

    @field_validator("status")
    @classmethod
    def validate_status(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        clean = v.lower().strip()
        if clean not in VALID_STATUSES:
            raise ValueError(f"Invalid status: {v}. Must be one of: {', '.join(sorted(VALID_STATUSES))}")
        return clean

    @field_validator("severity")
    @classmethod
    def validate_severity(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        clean = v.lower().strip()
        if clean not in VALID_SEVERITIES:
            raise ValueError(f"Invalid severity: {v}. Must be one of: {', '.join(sorted(VALID_SEVERITIES))}")
        return clean


class ReportListResponse(BaseModel):
    total: int
    items: List[ReportResponse]
    page: int
    per_page: int
    open_count: int = 0
    investigating_count: int = 0
    resolved_count: int = 0
