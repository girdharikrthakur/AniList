from typing import List, Optional
from pydantic import BaseModel, ConfigDict, field_validator
from app.schemas.anime import normalize_media_url


class VoiceActorSocialLink(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    site: str
    url: str
    icon: Optional[str] = None


class VoiceActorRoleItem(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    anime_id: Optional[int] = None
    anilist_id: Optional[int] = None
    anime_title: str
    anime_cover: Optional[str] = None
    character_name: str
    character_image: Optional[str] = None
    role_type: str = "MAIN"  # MAIN, SUPPORTING, BACKGROUND
    format: Optional[str] = None  # TV, MOVIE, OVA, ONA, SPECIAL
    year: Optional[int] = None
    score: Optional[float] = None

    @field_validator("anime_cover", "character_image", mode="before")
    @classmethod
    def normalize_role_media(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)


class VoiceActorDetailResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    name_full: str
    name_native: Optional[str] = None
    image_url: Optional[str] = None
    language: str = "Japanese"
    bio: Optional[str] = None
    age: Optional[int] = None
    date_of_birth: Optional[str] = None
    hometown: Optional[str] = None
    gender: Optional[str] = None
    years_active: Optional[str] = None
    favorites: Optional[int] = None
    social_links: List[VoiceActorSocialLink] = []
    roles: List[VoiceActorRoleItem] = []

    @field_validator("image_url", mode="before")
    @classmethod
    def normalize_va_image(cls, v: Optional[str]) -> Optional[str]:
        return normalize_media_url(v)
