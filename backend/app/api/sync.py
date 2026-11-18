from datetime import datetime, timezone
from typing import Annotated, Optional

from fastapi import APIRouter, Depends, Response
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.database import get_db
from app.dependencies import get_current_user_optional
from app.models.user import User
from app.services.sync_version_service import (
    SyncVersionService,
    register_sqlalchemy_listeners,
)

register_sqlalchemy_listeners()

router = APIRouter(prefix="/sync", tags=["Sync"])


class SyncDomainsResponse(BaseModel):
    catalog: str
    community: str
    user: Optional[str] = None


class SyncTimestampResponse(BaseModel):
    db_timestamp: str
    domains: SyncDomainsResponse
    server_time: str


@router.get("/timestamp", response_model=SyncTimestampResponse)
async def get_sync_timestamp(
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)] = None,
):
    """Return authoritative global and domain DB update timestamps for client cache validation."""
    user_id = current_user.id if current_user else None
    payload = await SyncVersionService.get_timestamps(db, user_id=user_id)
    response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate"
    response.headers["X-Data-Timestamp"] = payload["db_timestamp"]
    return {
        **payload,
        "server_time": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%fZ"),
    }
