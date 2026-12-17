from datetime import datetime
from typing import Dict, List, Literal, Optional
from pydantic import Field

from app.schemas.base import UtcBaseModel as BaseModel

NotificationCategory = Literal[
    "watchlist_airing",
    "episode_reminder",
    "episode_drop",
    "interest_match",
    "blog_news",
    "system",
]


class NotificationItemResponse(BaseModel):
    id: int
    category: NotificationCategory
    title: str
    body: str
    anime_id: Optional[int] = None
    post_id: Optional[int] = None
    route: Optional[str] = None
    image_url: Optional[str] = None
    dedupe_key: str
    is_read: bool
    read_at: Optional[datetime] = None
    created_at: datetime

    model_config = {"from_attributes": True}


class NotificationListResponse(BaseModel):
    items: List[NotificationItemResponse] = Field(default_factory=list)
    total: int = 0
    unread_count: int = 0
    notifications_enabled: bool = True


class NotificationSubscriptionItem(BaseModel):
    anime_id: int
    notify_episodes: bool = True
    notify_premiere: bool = True
    lead_minutes: int = Field(default=15, ge=0, le=1440)
    created_at: Optional[datetime] = None

    model_config = {"from_attributes": True}


class NotificationSubscriptionUpsert(BaseModel):
    notify_episodes: bool = True
    notify_premiere: bool = True
    lead_minutes: int = Field(default=15, ge=0, le=1440)


class NotificationSubscriptionListResponse(BaseModel):
    items: List[NotificationSubscriptionItem] = Field(default_factory=list)


class DeviceTokenRegisterRequest(BaseModel):
    platform: Literal["android", "ios", "windows", "macos", "linux", "web"]
    push_token: str = Field(..., min_length=4, max_length=512)
    device_name: Optional[str] = Field(default=None, max_length=120)


class DeviceTokenRegisterResponse(BaseModel):
    registered: bool
    platform: str


class AdminNotificationBroadcastRequest(BaseModel):
    category: NotificationCategory = "system"
    title: str = Field(..., min_length=2, max_length=200)
    body: str = Field(..., min_length=2, max_length=1000)
    route: Optional[str] = Field(default=None, max_length=255)
    anime_id: Optional[int] = None
    target_user_id: Optional[int] = None


class AdminNotificationDispatchResponse(BaseModel):
    watchlist_created: int = 0
    interest_created: int = 0
    cleaned_expired: int = 0


class AdminNotificationStatsResponse(BaseModel):
    total_notifications: int = 0
    unread_notifications: int = 0
    by_category: Dict[str, int] = Field(default_factory=dict)
    active_subscriptions: int = 0
    registered_devices_by_platform: Dict[str, int] = Field(default_factory=dict)
    flags: Dict[str, object] = Field(default_factory=dict)
