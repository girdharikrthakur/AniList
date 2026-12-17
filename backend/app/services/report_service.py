import asyncio
import base64
from datetime import datetime, timezone
import io
import json
import logging
from pathlib import Path
import secrets
from typing import Any, Dict, List, Optional, Tuple
from fastapi import HTTPException, status
from PIL import Image
from sqlalchemy import desc, func, select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.uploads import MEDIA_ROOT, _matches_image_magic
from app.core.cache import cache_service
from app.core.time_utils import utc_now
from app.models.report import UserReport
from app.models.user import User
from app.schemas.report import ReportAdminUpdateRequest, ReportCreateRequest, ReportListResponse, ReportResponse

logger = logging.getLogger("anitrack.reports")
# Store sensitive user report screenshots outside public MEDIA_ROOT
REPORTS_DIR = MEDIA_ROOT.parent / "private_media" / "reports"


def _generate_ticket_id() -> str:
    """Generate a high-entropy, human-friendly ticket ID: REP-YYYY-XXXXXX."""
    year = datetime.now(timezone.utc).year
    suffix = secrets.token_hex(3).upper()
    return f"REP-{year}-{suffix}"


def _save_screenshot_base64_sync(raw_b64: str) -> str:
    """Validate, re-encode via Pillow (strip EXIF/polyglot payloads), and write screenshot."""
    REPORTS_DIR.mkdir(parents=True, exist_ok=True)

    clean_b64 = raw_b64.strip()
    if len(clean_b64) > 8_500_000:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Screenshot payload exceeds maximum allowed size.",
        )
    if "," in clean_b64:
        clean_b64 = clean_b64.split(",", 1)[1].strip()

    try:
        data = base64.b64decode(clean_b64, validate=True)
    except Exception as e:
        logger.warning(f"Malformed base64 screenshot upload: {e}")
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Malformed or invalid base64 screenshot data.",
        )

    if len(data) > 6 * 1024 * 1024:  # 6 MB cap
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Screenshot file size exceeds 6MB limit",
        )

    if _matches_image_magic(data, ".png"):
        ext, pil_format = ".png", "PNG"
    elif _matches_image_magic(data, ".jpg"):
        ext, pil_format = ".jpg", "JPEG"
    elif _matches_image_magic(data, ".webp"):
        ext, pil_format = ".webp", "WEBP"
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid image format. Must be PNG, JPEG, or WEBP.",
        )

    try:
        with Image.open(io.BytesIO(data)) as img:
            img.verify()
        with Image.open(io.BytesIO(data)) as img:
            if pil_format == "JPEG" and img.mode in ("RGBA", "P", "LA"):
                img = img.convert("RGB")
            out = io.BytesIO()
            img.save(out, format=pil_format)
            sanitized_bytes = out.getvalue()
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Corrupted or unsupported screenshot image data.",
        )

    filename = f"screenshot_{datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S')}_{secrets.token_hex(4)}{ext}"
    target_path = REPORTS_DIR / filename
    target_path.write_bytes(sanitized_bytes)
    return f"/media/reports/{filename}"


async def check_report_rate_limit(client_ip: Optional[str], user_id: Optional[int]) -> None:
    """Enforce 5 reports per 15 minutes sliding-window rate limit."""
    identifier = f"user_{user_id}" if user_id else f"ip_{client_ip or 'unknown'}"
    cache_key = f"rl:report:{identifier}"

    allowed, remaining, retry_after = await cache_service.check_rate_limit(
        key=cache_key,
        limit=5,
        window_seconds=900,
    )
    if not allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=f"You have submitted too many reports recently. Please wait {retry_after} seconds before submitting again.",
        )


async def create_user_report(
    db: AsyncSession,
    payload: ReportCreateRequest,
    current_user: Optional[User] = None,
    client_ip: Optional[str] = None,
) -> UserReport:
    """Create and persist a new user issue / data / UI report."""
    await check_report_rate_limit(client_ip, current_user.id if current_user else None)

    screenshot_url: Optional[str] = None
    if payload.screenshot_base64:
        screenshot_url = await asyncio.to_thread(_save_screenshot_base64_sync, payload.screenshot_base64)

    ticket_id = _generate_ticket_id()
    # Ensure ticket uniqueness
    existing = await db.scalar(select(UserReport.id).where(UserReport.ticket_id == ticket_id))
    if existing:
        ticket_id = _generate_ticket_id()

    target_meta_str = json.dumps(payload.target_metadata) if payload.target_metadata else None
    diag_str = json.dumps(payload.diagnostics) if payload.diagnostics else None

    report = UserReport(
        ticket_id=ticket_id,
        reporter_id=current_user.id if current_user else None,
        reporter_email=payload.reporter_email or (current_user.email if current_user else None),
        category=payload.category,
        severity=payload.severity,
        status="open",
        title=payload.title.strip(),
        description=payload.description.strip(),
        steps_to_reproduce=payload.steps_to_reproduce.strip() if payload.steps_to_reproduce else None,
        expected_behavior=payload.expected_behavior.strip() if payload.expected_behavior else None,
        actual_behavior=payload.actual_behavior.strip() if payload.actual_behavior else None,
        target_type=payload.target_type,
        target_id=payload.target_id,
        target_metadata_json=target_meta_str,
        platform=payload.platform,
        app_version=payload.app_version,
        os_version=payload.os_version,
        device_model=payload.device_model,
        screen_resolution=payload.screen_resolution,
        active_route=payload.active_route,
        screenshot_url=screenshot_url,
        diagnostics_json=diag_str,
        ip_address=client_ip,
    )

    db.add(report)
    await db.commit()
    await db.refresh(report)

    logger.info(f"Created issue report ticket={ticket_id} category={report.category} by user={report.reporter_id or 'guest'}")
    return report


async def get_report_by_ticket(db: AsyncSession, ticket_id: str) -> Optional[UserReport]:
    """Retrieve public/reporter view of a report by ticket ID."""
    stmt = select(UserReport).where(UserReport.ticket_id == ticket_id.strip().upper())
    return await db.scalar(stmt)


async def list_user_reports(db: AsyncSession, user_id: int) -> List[UserReport]:
    """List all reports submitted by a specific authenticated user."""
    stmt = (
        select(UserReport)
        .where(UserReport.reporter_id == user_id)
        .order_by(desc(UserReport.created_at))
        .limit(50)
    )
    result = await db.scalars(stmt)
    return list(result.all())


async def list_reports_admin(
    db: AsyncSession,
    category: Optional[str] = None,
    status_filter: Optional[str] = None,
    severity: Optional[str] = None,
    target_type: Optional[str] = None,
    search: Optional[str] = None,
    page: int = 1,
    per_page: int = 20,
) -> ReportListResponse:
    """Admin paginated list of reports with multi-criteria filters and status aggregates."""
    query = select(UserReport)

    if category:
        query = query.where(UserReport.category == category.lower().strip())
    if status_filter:
        query = query.where(UserReport.status == status_filter.lower().strip())
    if severity:
        query = query.where(UserReport.severity == severity.lower().strip())
    if target_type:
        query = query.where(UserReport.target_type == target_type.lower().strip())
    if search:
        clean_search = search.strip().lower().replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        s = f"%{clean_search}%"
        query = query.where(
            func.lower(UserReport.title).like(s, escape="\\")
            | func.lower(UserReport.ticket_id).like(s, escape="\\")
            | func.lower(UserReport.description).like(s, escape="\\")
        )

    # Count matching items
    count_stmt = select(func.count()).select_from(query.subquery())
    total = (await db.scalar(count_stmt)) or 0

    # Paginated results
    offset = (max(page, 1) - 1) * per_page
    query = query.order_by(desc(UserReport.created_at)).offset(offset).limit(per_page)
    reports = (await db.scalars(query)).all()

    # Aggregate stats across all reports
    open_count = (await db.scalar(select(func.count(UserReport.id)).where(UserReport.status == "open"))) or 0
    investigating_count = (
        await db.scalar(select(func.count(UserReport.id)).where(UserReport.status.in_(["in_review", "investigating"])))
    ) or 0
    resolved_count = (await db.scalar(select(func.count(UserReport.id)).where(UserReport.status == "resolved"))) or 0

    return ReportListResponse(
        total=total,
        items=[ReportResponse.model_validate(r) for r in reports],
        page=page,
        per_page=per_page,
        open_count=open_count,
        investigating_count=investigating_count,
        resolved_count=resolved_count,
    )


async def update_report_admin(
    db: AsyncSession,
    report_id: int,
    payload: ReportAdminUpdateRequest,
    admin_user: User,
) -> UserReport:
    """Admin updates status, notes, assignment, and resolution."""
    report = await db.get(UserReport, report_id)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found")

    if payload.status:
        report.status = payload.status
        if payload.status in {"resolved", "rejected"}:
            report.resolved_at = utc_now()
        elif payload.status in {"open", "investigating", "in_review"}:
            report.resolved_at = None

    if payload.severity:
        report.severity = payload.severity

    if payload.assigned_admin_id is not None:
        if payload.assigned_admin_id > 0:
            assignee = await db.get(User, payload.assigned_admin_id)
            if not assignee:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Assigned admin user not found",
                )
            report.assigned_admin_id = payload.assigned_admin_id
        else:
            report.assigned_admin_id = None

    if payload.admin_notes is not None:
        report.admin_notes = payload.admin_notes.strip()

    if payload.resolution_summary is not None:
        report.resolution_summary = payload.resolution_summary.strip()

    await db.commit()
    await db.refresh(report)

    logger.info(f"Admin {admin_user.username} updated report {report.ticket_id} to status={report.status}")
    return report
