from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy.ext.asyncio import AsyncSession
from app.core.network import extract_client_ip
from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db
from app.dependencies import get_current_user, get_current_user_optional
from app.models.user import User
from app.schemas.report import ReportCreateRequest, ReportResponse, ReportSummaryResponse
from app.services import report_service

router = APIRouter(prefix="/reports", tags=["Reports"])


@router.post("", response_model=ReportResponse, status_code=status.HTTP_201_CREATED)
async def submit_report(
    payload: ReportCreateRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """Submit a new issue, UI/UX glitch, data correction, or moderation report."""
    client_ip = extract_client_ip(request)
    report = await report_service.create_user_report(
        db=db,
        payload=payload,
        current_user=current_user,
        client_ip=client_ip,
    )
    return ReportResponse.model_validate(report)


@router.get(
    "/ticket/{ticket_id}",
    response_model=ReportSummaryResponse,
    dependencies=[Depends(rate_limit_dependency("reports_ticket_lookup", limit=30, window_seconds=60))],
)
async def get_report_status(
    ticket_id: str,
    db: AsyncSession = Depends(get_db),
):
    """Retrieve public status and resolution summary by ticket ID."""
    report = await report_service.get_report_by_ticket(db, ticket_id)
    if not report:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Report with ticket ID '{ticket_id}' not found.",
        )
    return ReportSummaryResponse.model_validate(report)


@router.get("/my", response_model=List[ReportSummaryResponse])
async def list_my_reports(
    db: AsyncSession = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Retrieve all issue reports submitted by the authenticated user."""
    reports = await report_service.list_user_reports(db, current_user.id)
    return [ReportSummaryResponse.model_validate(r) for r in reports]
