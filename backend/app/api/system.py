"""System and feature flags public endpoints."""
from typing import Annotated

from fastapi import APIRouter, Depends, Request, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.anime import check_etag_and_set_cache_headers
from app.db.database import get_db
from app.schemas.admin import PublicFeatureFlagsResponse
from app.services.admin_service import AdminService

router = APIRouter(prefix="/system", tags=["System"])


@router.get("/flags", response_model=PublicFeatureFlagsResponse)
async def get_public_feature_flags(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Fetch public system settings and dynamic feature flags with HTTP caching."""
    flags = await AdminService.get_public_flags(db)
    flags_json = flags.model_dump_json() if hasattr(flags, "model_dump_json") else str(flags)
    cached_304 = check_etag_and_set_cache_headers(
        response,
        "system:flags",
        request=request,
        max_age=180,
        stale_while_revalidate=3600,
        content=flags_json,
    )
    if cached_304:
        return cached_304

    return flags
