from typing import Annotated
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.database import get_read_db
from app.schemas.voice_actor import VoiceActorDetailResponse
from app.services.voice_actor_service import VoiceActorService

router = APIRouter(prefix="/voice-actors", tags=["Voice Actors & Cast"])


@router.get("/{identifier}", response_model=VoiceActorDetailResponse)
async def get_voice_actor(
    identifier: str,
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """Retrieve complete profile, biography, social media links, and voiced works for a voice actor."""
    va = await VoiceActorService.get_voice_actor_detail(db, identifier)
    if not va:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Voice actor '{identifier}' not found in database or catalog",
        )
    return va
