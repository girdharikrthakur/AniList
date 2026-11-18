"""System and feature flags public endpoints."""
from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.database import get_db
from app.schemas.admin import PublicFeatureFlagsResponse
from app.services.admin_service import AdminService

router = APIRouter(prefix="/system", tags=["System"])


@router.get("/flags", response_model=PublicFeatureFlagsResponse)
async def get_public_feature_flags(
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Fetch public system settings and dynamic feature flags."""
    return await AdminService.get_public_flags(db)
