from typing import Annotated, Optional
from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy.ext.asyncio import AsyncSession
from app.db.database import get_db, get_read_db
from app.dependencies import get_current_user
from app.models.user import User
from app.schemas.watchlist import (
    WatchlistCreate,
    WatchlistImportRequest,
    WatchlistImportResult,
    WatchlistListResponse,
    WatchlistResponse,
    WatchlistStatsResponse,
    WatchlistUpdate,
)
from app.services.watchlist_service import WatchlistService

router = APIRouter(prefix="/watchlist", tags=["Watchlist"])


@router.get("", response_model=WatchlistListResponse)
async def get_my_watchlist(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    status: Optional[str] = Query(None, description="WATCHING, COMPLETED, PLAN_TO_WATCH, DROPPED, PAUSED, REWATCHING"),
    sort: str = Query("updated_at", description="updated_at, score, progress"),
    order: str = Query("desc", description="desc, asc"),
    limit: Optional[int] = Query(None, ge=1, le=500, description="Optional page size limit"),
    offset: int = Query(0, ge=0, description="Optional pagination offset"),
):
    """Get the current user's personal watchlist with counts and averages."""
    return await WatchlistService.get_user_watchlist(
        db=db,
        user_id=current_user.id,
        status_filter=status,
        sort=sort,
        order=order,
        limit=limit,
        offset=offset,
    )


@router.post("", response_model=WatchlistResponse, status_code=status.HTTP_201_CREATED)
async def add_to_watchlist(
    data: WatchlistCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Add an anime entry to the user's watchlist."""
    return await WatchlistService.add_to_watchlist(
        db=db,
        user_id=current_user.id,
        data=data,
    )


@router.patch("/{anime_id}", response_model=WatchlistResponse)
async def update_watchlist(
    anime_id: int,
    data: WatchlistUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Update progress, status, score, or notes for an anime in watchlist."""
    return await WatchlistService.update_watchlist_entry(
        db=db,
        user_id=current_user.id,
        anime_id=anime_id,
        data=data,
    )


@router.delete("/{anime_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_from_watchlist(
    anime_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete an anime from user's watchlist."""
    await WatchlistService.delete_watchlist_entry(
        db=db,
        user_id=current_user.id,
        anime_id=anime_id,
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/stats", response_model=WatchlistStatsResponse)
async def get_watchlist_stats(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get aggregate anime statistics for the authenticated user."""
    return await WatchlistService.get_user_stats(
        db=db,
        user_id=current_user.id,
    )


@router.post("/import", response_model=WatchlistImportResult)
async def import_watchlist(
    data: WatchlistImportRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Bulk import anime watchlist entries from external export or list."""
    return await WatchlistService.import_watchlist(
        db=db,
        user_id=current_user.id,
        items=data.items,
    )
