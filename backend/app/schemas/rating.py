from typing import Optional
from pydantic import BaseModel, ConfigDict, Field


class AniTrackRatingSubmit(BaseModel):
    rating: int = Field(..., ge=1, le=10, description="AniTrack star rating from 1 to 10")


class AniTrackRatingResponse(BaseModel):
    anime_id: int
    anitrack_rating: Optional[float] = Field(None, description="Average AniTrack community score 1.0 to 10.0")
    total_ratings: int = Field(0, description="Total number of AniTrack ratings given")
    user_rating: Optional[int] = Field(None, description="The authenticated user's given rating (1 to 10)")

    model_config = ConfigDict(from_attributes=True)
