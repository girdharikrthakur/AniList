import json
import re
from typing import Annotated, List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db, get_read_db
from app.models.admin import SearchTelemetry, SystemSetting
from app.schemas.search import (
    QuickIndexResponse,
    SearchDiscoveryResponse,
    SearchResponse,
    SearchSuggestion,
    VibeSearchRequest,
    VibeSearchResponse,
)
from app.services.search_service import SearchService

router = APIRouter(prefix="/search", tags=["Search"])

_search_rate_limit = rate_limit_dependency(
    bucket="search_query",
    limit=60,
    window_seconds=60,
)

_quick_index_rate_limit = rate_limit_dependency(
    bucket="search_quick_index",
    limit=20,
    window_seconds=60,
)


@router.get("/quick-index", response_model=QuickIndexResponse, dependencies=[Depends(_quick_index_rate_limit)])
async def get_quick_index(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    limit: int = Query(1200, ge=100, le=2000, description="Top anime catalog count for client in-memory search"),
    filter_18_plus: bool = Query(True, description="Filter out explicit 18+ content"),
):
    """Compact catalog index of top anime for instant 0ms client-side keystroke search."""
    return await SearchService.get_quick_index(db=db, limit=limit, filter_18_plus=filter_18_plus)


@router.get("", response_model=SearchResponse, dependencies=[Depends(_search_rate_limit)])
async def search_anime(
    request: Request,
    response: Response,
    db: Annotated[AsyncSession, Depends(get_db)],
    q: Optional[str] = Query(None, max_length=200, description="Anime title query"),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=50),
    genre: Optional[str] = Query(None, max_length=60),
    genres: Optional[str] = Query(None, max_length=120, description="Comma-separated genres, e.g. Romance,Comedy"),
    tag: Optional[str] = Query(None, max_length=60, description="Trope/tag filter, e.g. Isekai, Magic"),
    include_tags: Optional[str] = Query(None, max_length=300, description="Comma-separated micro-trope tags to include"),
    exclude_tags: Optional[str] = Query(None, max_length=300, description="Comma-separated micro-trope tags to exclude"),
    tag_mode: str = Query("and", pattern="^(and|or)$", description="Combine include_tags with 'and' or 'or'"),
    min_tag_rank: Optional[int] = Query(None, ge=0, le=100, description="Minimum tag relevance score (0-100)"),
    audio_languages: Optional[str] = Query(None, max_length=120, description="Comma-separated audio languages, e.g. Hindi,Tamil,Telugu"),
    platforms: Optional[str] = Query(None, max_length=200, description="Comma-separated legal streaming platforms"),
    format: Optional[str] = Query(None),
    status: Optional[str] = Query(None),
    season: Optional[str] = Query(None, description="SPRING, SUMMER, FALL, WINTER"),
    min_score: Optional[float] = Query(None, ge=0.0, le=10.0),
    year: Optional[int] = Query(None),
    sort: str = Query("popularity", description="popularity, score, trending, year, title"),
    force_online: bool = Query(False, description="Query upstream online sources immediately"),
    filter_18_plus: bool = Query(True, description="Filter out explicit 18+ content"),
):
    """Full-text search across anime catalog with multi-genre, micro-trope boolean tags, audio dub, platform, season, and sort filtering."""
    result = await SearchService.search(
        db=db,
        query=q,
        page=page,
        per_page=per_page,
        genre=genre,
        genres=genres,
        tag=tag,
        include_tags=include_tags,
        exclude_tags=exclude_tags,
        tag_mode=tag_mode,
        min_tag_rank=min_tag_rank,
        audio_languages=audio_languages,
        platforms=platforms,
        format=format,
        status=status,
        season=season,
        min_score=min_score,
        year=year,
        sort=sort,
        force_online=force_online,
        filter_18_plus=filter_18_plus,
        is_disconnected=request.is_disconnected,
    )
    if q and page == 1 and not await request.is_disconnected():
        clean_q = q.strip()
        is_attack_or_junk = bool(
            re.search(
                r'(\b(select|union|drop|table|from|where|insert|delete|update|alert|script|admin)\b|--|\'|"|<|>|;|=|\btest\b)',
                clean_q,
                re.IGNORECASE,
            )
            or len(clean_q) < 2
            or len(clean_q) > 200
        )
        if not is_attack_or_junk:
            try:
                db.add(SearchTelemetry(query=clean_q, result_count=result.total))
                await db.commit()
            except Exception:
                await db.rollback()
    if getattr(result, "_bg_sync_scheduled", False):
        response.headers["X-Bg-Sync"] = "1"
    return result


@router.get("/suggestions", response_model=List[SearchSuggestion], dependencies=[Depends(_search_rate_limit)])
async def search_suggestions(
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
    q: str = Query(..., min_length=2, max_length=200, description="Query prefix"),
    limit: int = Query(5, ge=1, le=10),
    filter_18_plus: bool = Query(True, description="Filter out explicit 18+ content"),
):
    """Quick autocomplete suggestions for title search."""
    return await SearchService.get_suggestions(
        db=db,
        query=q,
        limit=limit,
        filter_18_plus=filter_18_plus,
        is_disconnected=request.is_disconnected,
    )


@router.get("/discovery", response_model=SearchDiscoveryResponse)
async def search_discovery(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    filter_18_plus: bool = Query(True, description="Filter out explicit 18+ content"),
):
    """Return live trending search terms, catalog genres, and popular tags from database metrics."""
    return await SearchService.get_discovery_metadata(db=db, filter_18_plus=filter_18_plus)


@router.post(
    "/vibe",
    response_model=VibeSearchResponse,
    dependencies=[Depends(rate_limit_dependency("search_vibe", limit=30, window_seconds=60))],
)
async def search_by_vibe(
    db: Annotated[AsyncSession, Depends(get_db)],
    body: VibeSearchRequest,
):
    """Conversational vibe, mood, and aesthetic anime discovery engine."""
    vibe_settings = (
        await db.execute(
            select(SystemSetting.value_json).where(
                SystemSetting.key.in_(["vibe_search_enabled", "feature_vibe_search_enabled"])
            )
        )
    ).scalars().all()
    for s in vibe_settings:
        try:
            if json.loads(s) is False:
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail="Vibe Search is temporarily disabled by system administrator.",
                )
        except (json.JSONDecodeError, TypeError):
            pass

    return await SearchService.vibe_search(db=db, req=body)

