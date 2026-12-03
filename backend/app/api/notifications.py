from typing import Annotated, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession
from app.db.database import get_db, get_read_db
from app.dependencies import get_current_user
from app.models.user import User
from app.schemas.notifications import (
    DeviceTokenRegisterRequest,
    DeviceTokenRegisterResponse,
    NotificationListResponse,
    NotificationSubscriptionItem,
    NotificationSubscriptionListResponse,
    NotificationSubscriptionUpsert,
)
from app.services.notification_service import NotificationService

router = APIRouter(prefix="/notifications", tags=["Notifications"])


@router.get("", response_model=NotificationListResponse)
async def list_notifications(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    category: Optional[str] = Query(None, description="Optional category filter"),
    unread_only: bool = Query(False),
    limit: int = Query(50, ge=1, le=100),
):
    """Retrieve the signed-in user's persistent notifications and unread count."""
    return await NotificationService.list_user_notifications(
        db,
        current_user,
        category=category,
        unread_only=unread_only,
        limit=limit,
    )


@router.post("/{notification_id}/read", status_code=status.HTTP_204_NO_CONTENT)
async def mark_notification_read(
    notification_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await NotificationService.mark_read(db, current_user, notification_id)


@router.post("/read-all")
async def mark_all_notifications_read(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    updated = await NotificationService.mark_all_read(db, current_user)
    return {"marked_read": updated}


@router.delete("/{notification_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_notification(
    notification_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await NotificationService.delete_notification(db, current_user, notification_id)


@router.get("/subscriptions", response_model=NotificationSubscriptionListResponse)
async def list_anime_notification_subscriptions(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """List anime reminder subscriptions toggled from anime cards & airing schedule."""
    return await NotificationService.list_subscriptions(db, current_user)


@router.put("/subscriptions/{anime_id}", response_model=NotificationSubscriptionItem)
async def upsert_anime_notification_subscription(
    anime_id: int,
    payload: NotificationSubscriptionUpsert,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    flags = await NotificationService.get_notification_flags(db)
    if not bool(flags.get("feature_notifications_enabled", True)):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Notifications are currently disabled by an administrator.",
        )
    return await NotificationService.upsert_subscription(db, current_user, anime_id, payload)


@router.delete("/subscriptions/{anime_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_anime_notification_subscription(
    anime_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await NotificationService.delete_subscription(db, current_user, anime_id)


@router.post("/devices", response_model=DeviceTokenRegisterResponse)
async def register_notification_device(
    payload: DeviceTokenRegisterRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Register or refresh an active client device/platform endpoint for notifications."""
    await NotificationService.register_device_token(db, current_user, payload)
    return DeviceTokenRegisterResponse(registered=True, platform=payload.platform)
