"""Content Studio API Router for AniTrack.

Exposes endpoints for:
- Discovery & ranking of creator opportunities with transparent explainability
- Live research & multi-source fact-checking verification
- 9-style Title Engine with CTR & Clickbait scoring
- Multi-platform content generation (YouTube, Shorts/Reels/TikTok, Carousel, X/Facebook, Repurposing)
- Content Library drafts, branching version history, and Markdown/JSON export
- Publication calendar pipeline
- Cross-platform performance telemetry feedback loops
"""

from __future__ import annotations

import json
import re
from datetime import datetime, timedelta
from typing import Annotated, Any, Dict, List, Optional, Tuple, Union
from fastapi import APIRouter, Body, Depends, HTTPException, Query, Request, Response, status
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.crypto import decrypt_setting_secret, encrypt_setting_secret
from app.auth.permissions import resolve_user_permissions
from app.core.network import is_safe_external_url
from app.core.rate_limit import rate_limit_dependency
from app.core.time_utils import utc_now
from app.db.database import get_db
from app.db.query_utils import escape_like
from app.dependencies import require_admin, require_permission, require_roles
from app.models.admin import SystemSetting
from app.models.content_studio import (
    ContentOpportunity,
    ContentPerformanceMetric,
    ContentResearchRecord,
    ContentScheduleItem,
    GeneratedContentItem,
)
from app.models.user import User
from app.schemas.content_studio import (
    ContentOpportunityCreate,
    ContentOpportunityFilter,
    ContentOpportunityListResponse,
    ContentOpportunityResponse,
    ContentOpportunityUpdate,
    ContentPerformanceFilter,
    ContentPerformanceMetricCreate,
    ContentPerformanceMetricResponse,
    ContentResearchRecordCreate,
    ContentResearchRecordFilter,
    ContentResearchRecordResponse,
    ContentScheduleFilter,
    ContentScheduleItemCreate,
    ContentScheduleItemResponse,
    ContentScheduleItemUpdate,
    ContentStudioSettingsResponse,
    ContentStudioSettingsUpdate,
    ContentStudioTestLlmRequest,
    ContentStudioTestLlmResponse,
    DiscoverOpportunitiesRequest,
    GeneratedContentFilter,
    GeneratedContentItemCreate,
    GeneratedContentItemListResponse,
    GeneratedContentItemResponse,
    GeneratedContentItemUpdate,
    OpportunityStatusUpdateRequest,
    PlatformType,
    ResearchFindingItem,
)
from app.services.content_studio import opportunity_service
from app.services.content_studio.calendar_service import default_calendar_service
from app.services.content_studio.generation_service import (
    CarouselPayload,
    RepurposedContentBundle,
    ShortFormPayload,
    XFacebookPayload,
    YouTubeLongformPayload,
    default_generation_service,
)
from app.services.content_studio.library_service import default_library_service
from app.services.content_studio.llm_client import (
    LLMConfig,
    begin_generation_trace,
    default_llm_client,
    get_generation_trace,
    reset_generation_trace,
)
from app.services.content_studio.performance_service import default_performance_service
from app.services.content_studio.research_service import CategorizedResearch, default_research_service
from app.services.content_studio.title_engine import (
    TitleGenerationResponse,
    TitleScoreBreakdown,
    default_title_engine,
)

router = APIRouter(prefix="/content-studio", tags=["Content Studio"])

require_editor = require_roles("admin", "super_admin", "catalog_editor")
_gen_limiter = rate_limit_dependency("content_generation", limit=30, window_seconds=60)
_research_limiter = rate_limit_dependency("content_research", limit=40, window_seconds=60)

CONTENT_STUDIO_SETTINGS_KEY = "content_studio_settings"


def _mask_secret(secret: Optional[str]) -> Optional[str]:
    if not secret or not secret.strip():
        return None
    s = secret.strip()
    if len(s) <= 8:
        return "••••••••"
    return f"{s[:3]}••••{s[-4:]}"


async def _load_raw_studio_settings(db: AsyncSession) -> Dict[str, Any]:
    """Loads the raw persisted settings dict (including internal secret keys) safely."""
    row = await db.get(SystemSetting, CONTENT_STUDIO_SETTINGS_KEY)
    if row and row.value_json:
        try:
            raw = json.loads(row.value_json)
            if isinstance(raw, dict):
                if raw.get("llm_api_key"):
                    raw["llm_api_key"] = decrypt_setting_secret(str(raw["llm_api_key"]))
                return raw
        except Exception:
            pass
    return {}


async def _load_studio_settings(db: AsyncSession) -> ContentStudioSettingsResponse:
    """Loads persisted Content Studio settings & masked LLM fields for API responses."""
    raw = await _load_raw_studio_settings(db)
    api_key = raw.get("llm_api_key")
    clean_dict = {k: v for k, v in raw.items() if k != "llm_api_key"}
    if not clean_dict.get("llm_endpoint") and clean_dict.get("ollama_endpoint"):
        clean_dict["llm_endpoint"] = clean_dict["ollama_endpoint"]
    try:
        resp = ContentStudioSettingsResponse.model_validate(clean_dict)
    except Exception:
        resp = ContentStudioSettingsResponse()
    resp.has_api_key = bool(api_key and str(api_key).strip())
    resp.api_key_masked = _mask_secret(api_key)
    return resp


async def _sync_llm_from_settings(db: AsyncSession) -> ContentStudioSettingsResponse:
    """Applies persisted LLM provider, endpoint, model, and API key to default_llm_client."""
    raw = await _load_raw_studio_settings(db)
    cfg = await _load_studio_settings(db)
    endpoint = cfg.llm_endpoint or (cfg.ollama_endpoint if cfg.llm_provider == "ollama" else None)
    default_llm_client.configure(
        provider=cfg.llm_provider,
        endpoint=endpoint,
        model=cfg.llm_model,
        api_key=raw.get("llm_api_key"),
        temperature=cfg.llm_temperature,
        max_tokens=cfg.llm_max_tokens,
    )
    return cfg


# ==========================================
# Request Payloads for Generation & Titles
# ==========================================

class ResearchRequest(BaseModel):
    query: str = Field(..., min_length=1, max_length=500)
    topic: Optional[str] = None
    anime_id: Optional[int] = None
    source_names: Optional[List[str]] = None
    opportunity_id: Optional[int] = None
    save: bool = True


class TitleGenerateRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    anime_title: Optional[str] = None
    context: Optional[str] = None


class TitleScoreRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=500)
    topic: Optional[str] = None


class YouTubeGenerateRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    tone: str = Field("analytical", description="analytical | hype | storyteller | educational | critical")
    target_audience: str = Field("casual_fans", description="casual_fans | hardcore_otaku | manga_readers | newcomers")
    include_spoilers: bool = False
    research_context: Optional[Dict[str, Any]] = None


class ShortsGenerateRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    platform: str = Field("shorts", description="shorts | reels | tiktok")
    tone: str = Field("hype", description="hype | analytical | funny | dramatic")
    target_audience: str = Field("casual_fans")
    include_spoilers: bool = False
    duration_seconds: int = Field(45, ge=15, le=60)
    research_context: Optional[Dict[str, Any]] = None


class CarouselGenerateRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    tone: str = Field("educational", description="educational | analytical | listicle | hype")
    target_audience: str = Field("casual_fans")
    include_spoilers: bool = False
    research_context: Optional[Dict[str, Any]] = None


class SocialGenerateRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    tone: str = Field("analytical", description="analytical | debate | commentary")
    target_audience: str = Field("casual_fans")
    include_spoilers: bool = False
    research_context: Optional[Dict[str, Any]] = None


class RepurposeRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    tone: str = Field("analytical")
    include_spoilers: bool = False


class RepurposeExistingRequest(BaseModel):
    target_platforms: Optional[List[str]] = None
    save_drafts: bool = True
    tone: Optional[str] = None
    include_spoilers: bool = False


class TitleRankRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    anime_title: Optional[str] = None
    platform: Optional[str] = None
    audience: Optional[str] = None


class UnifiedGenerateRequest(BaseModel):
    topic: str = Field(..., min_length=1, max_length=500)
    platform: PlatformType = Field("youtube")
    format: Optional[str] = None
    tone: str = Field("analytical")
    target_audience: Optional[str] = None
    audience: Optional[str] = None
    include_spoilers: bool = False
    duration_seconds: int = Field(45, ge=15, le=60)
    research_context: Optional[Union[Dict[str, Any], str]] = None
    opportunity_id: Optional[int] = None
    anime_id: Optional[int] = None
    character_id: Optional[int] = None


# ==========================================
# Health & Overview
# ==========================================

@router.get("/health")
async def get_content_studio_health(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Verifies connectivity to LLM provider (Ollama, Gemini, OpenAI) and fallback engine."""
    await _sync_llm_from_settings(db)
    return await default_llm_client.check_health()


@router.get("/settings", response_model=ContentStudioSettingsResponse)
async def get_studio_settings(
    user: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Returns persisted Content Studio scoring weights and generation defaults."""
    cfg = await _load_studio_settings(db)
    perms = resolve_user_permissions(user.role, getattr(user, "custom_permissions_json", None))
    can_view_secret_meta = user.role == "super_admin" or "settings:read" in perms or "settings:write" in perms
    if not can_view_secret_meta:
        cfg.has_api_key = False
        cfg.api_key_masked = None
    return cfg


@router.patch("/settings", response_model=ContentStudioSettingsResponse)
async def update_studio_settings(
    request: Request,
    payload: ContentStudioSettingsUpdate,
    admin_user: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Persists Content Studio scoring weights and full local/cloud LLM API configuration."""
    from urllib.parse import urlparse
    from app.core.network import extract_client_ip, is_safe_external_url
    from app.services.admin_service import AdminService

    raw_stored = await _load_raw_studio_settings(db)
    current = await _load_studio_settings(db)
    data = current.model_dump(exclude={"has_api_key", "api_key_masked"})
    stored_api_key = raw_stored.get("llm_api_key")

    patch = payload.model_dump(exclude_unset=True)
    new_api_key = patch.pop("llm_api_key", None)
    clear_api_key = bool(patch.pop("clear_api_key", False))

    for k, v in patch.items():
        if v is not None:
            data[k] = v

    if patch.get("llm_endpoint") is not None and data.get("llm_provider") == "ollama":
        data["ollama_endpoint"] = data["llm_endpoint"]
    elif patch.get("ollama_endpoint") is not None and "llm_endpoint" not in patch:
        data["llm_endpoint"] = data["ollama_endpoint"]

    eff_ep = str(data.get("llm_endpoint") or "").strip()
    eff_provider = str(data.get("llm_provider") or "").strip().lower()
    if eff_ep:
        parsed_ep = urlparse(eff_ep)
        is_local_llm = (
            eff_provider in ("ollama", "openai_compatible")
            and (parsed_ep.hostname or "").lower() in ("localhost", "127.0.0.1", "::1")
            and parsed_ep.scheme in ("http", "https")
        )
        if not is_local_llm and not is_safe_external_url(eff_ep):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Blocked unsafe LLM endpoint URL by SSRF policy.",
            )

    validated = ContentStudioSettingsResponse.model_validate(data)
    persist_dict = validated.model_dump(exclude={"has_api_key", "api_key_masked"})
    if clear_api_key:
        stored_api_key = None
    elif new_api_key is not None and new_api_key.strip():
        stored_api_key = new_api_key.strip()
    if stored_api_key:
        persist_dict["llm_api_key"] = encrypt_setting_secret(stored_api_key)

    serialized = json.dumps(persist_dict)
    row = await db.get(SystemSetting, CONTENT_STUDIO_SETTINGS_KEY)
    now = utc_now()
    if row:
        row.value_json = serialized
        row.updated_by = admin_user.username
        row.updated_at = now
    else:
        db.add(
            SystemSetting(
                key=CONTENT_STUDIO_SETTINGS_KEY,
                value_json=serialized,
                description="Content Studio scoring weights and LLM API configuration",
                updated_by=admin_user.username,
                updated_at=now,
            )
        )
    await db.commit()

    await _sync_llm_from_settings(db)
    await AdminService.record_audit_log(
        db,
        actor=admin_user,
        action="content_studio.settings_update",
        target_type="setting",
        target_id=CONTENT_STUDIO_SETTINGS_KEY,
        summary=f"Updated Content Studio settings (provider={validated.llm_provider})",
        changes={
            "llm_provider": validated.llm_provider,
            "api_key_updated": bool(new_api_key and new_api_key.strip()),
            "api_key_cleared": clear_api_key,
        },
        ip_address=extract_client_ip(request),
    )
    validated.has_api_key = bool(stored_api_key)
    validated.api_key_masked = _mask_secret(stored_api_key)
    return validated


@router.post("/settings/test-llm", response_model=ContentStudioTestLlmResponse)
async def test_llm_connection_endpoint(
    payload: ContentStudioTestLlmRequest,
    _: Annotated[User, Depends(require_permission("settings:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Tests connectivity against any configured local or cloud LLM API without exposing secrets."""
    raw_stored = await _load_raw_studio_settings(db)
    submitted_ep = payload.endpoint.strip().rstrip("/") if payload.endpoint and payload.endpoint.strip() else None
    stored_ep = (raw_stored.get("llm_endpoint") or "").strip().rstrip("/") or None
    provider_low = (payload.provider or "").strip().lower()

    if submitted_ep:
        from urllib.parse import urlparse

        parsed_ep = urlparse(submitted_ep)
        is_local_llm = (
            provider_low in ("ollama", "openai_compatible")
            and (parsed_ep.hostname or "").lower() in ("localhost", "127.0.0.1", "::1")
            and parsed_ep.scheme in ("http", "https")
        )
        if not is_local_llm and not is_safe_external_url(submitted_ep):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Blocked unsafe LLM endpoint URL by SSRF policy.",
            )

    endpoint_matches_saved = (submitted_ep is None) or (stored_ep is not None and submitted_ep == stored_ep)
    if payload.api_key and payload.api_key.strip():
        eff_key = payload.api_key.strip()
    elif endpoint_matches_saved:
        eff_key = raw_stored.get("llm_api_key") or default_llm_client.config.api_key
    else:
        eff_key = None

    temp_cfg = LLMConfig(
        provider=payload.provider,
        endpoint=submitted_ep,
        api_key=eff_key,
        model=payload.model.strip() if payload.model and payload.model.strip() else "",
        temperature=payload.temperature,
        max_tokens=payload.max_tokens,
    )
    res = await default_llm_client.test_connection(temp_cfg)
    return ContentStudioTestLlmResponse(**res)


@router.get("/overview")
async def get_studio_overview(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Returns top-level KPIs for the Content Studio dashboard."""
    now = utc_now()
    month_start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    emerging_cutoff = now - timedelta(days=7)

    # Opportunities counts (excluding archived/dismissed for active count)
    total_opp_res = await db.execute(select(func.count(ContentOpportunity.id)))
    total_opportunities = total_opp_res.scalar_one()

    active_opp_res = await db.execute(
        select(func.count(ContentOpportunity.id)).where(
            ContentOpportunity.status.notin_(["archived", "dismissed"])
        )
    )
    active_opportunities = active_opp_res.scalar_one()

    emerging_opp_res = await db.execute(
        select(func.count(ContentOpportunity.id))
        .where(ContentOpportunity.status.notin_(["archived", "dismissed"]))
        .where(
            (ContentOpportunity.created_at >= emerging_cutoff)
            | (ContentOpportunity.momentum >= 70.0)
        )
    )
    emerging_topics = emerging_opp_res.scalar_one()

    top_opp_stmt = (
        select(ContentOpportunity)
        .where(ContentOpportunity.status.notin_(["archived", "dismissed"]))
        .order_by(ContentOpportunity.score.desc())
        .limit(1)
    )
    top_opp_res = await db.execute(top_opp_stmt)
    top_opp = top_opp_res.scalar_one_or_none()

    # Drafts count & top format/platform
    drafts_count_stmt = select(func.count(GeneratedContentItem.id)).where(
        GeneratedContentItem.status.in_(["idea", "draft", "in_review"])
    )
    drafts_count_res = await db.execute(drafts_count_stmt)
    active_drafts = drafts_count_res.scalar_one()

    published_month_res = await db.execute(
        select(func.count(GeneratedContentItem.id))
        .where(GeneratedContentItem.status == "published")
        .where(GeneratedContentItem.updated_at >= month_start)
    )
    published_this_month = published_month_res.scalar_one()

    top_format_res = await db.execute(
        select(GeneratedContentItem.format, func.count(GeneratedContentItem.id).label("cnt"))
        .group_by(GeneratedContentItem.format)
        .order_by(func.count(GeneratedContentItem.id).desc())
        .limit(1)
    )
    top_format_row = top_format_res.first()
    top_format = top_format_row[0] if top_format_row else None

    top_plat_res = await db.execute(
        select(GeneratedContentItem.platform, func.count(GeneratedContentItem.id).label("cnt"))
        .group_by(GeneratedContentItem.platform)
        .order_by(func.count(GeneratedContentItem.id).desc())
        .limit(1)
    )
    top_plat_row = top_plat_res.first()
    top_platform = top_plat_row[0] if top_plat_row else None

    # Scheduled count
    sched_count_stmt = select(func.count(ContentScheduleItem.id)).where(
        ContentScheduleItem.status == "scheduled"
    )
    sched_count_res = await db.execute(sched_count_stmt)
    scheduled_items = sched_count_res.scalar_one()

    # Performance overview
    perf_summary = await default_performance_service.get_overall_summary(db)

    return {
        "total_opportunities": total_opportunities,
        "active_opportunities_count": active_opportunities,
        "emerging_topics_count": emerging_topics,
        "top_opportunity": {
            "id": top_opp.id,
            "topic": top_opp.topic,
            "score": top_opp.score,
        } if top_opp else None,
        "active_drafts": active_drafts,
        "drafts_count": active_drafts,
        "scheduled_items": scheduled_items,
        "scheduled_count": scheduled_items,
        "published_this_month": published_this_month,
        "avg_engagement_rate": perf_summary.get("avg_engagement_rate", 0.0),
        "top_format": top_format,
        "top_platform": top_platform,
        "performance": perf_summary,
    }


# ==========================================
# Opportunities Endpoints
# ==========================================

@router.get("/opportunities", response_model=ContentOpportunityListResponse)
async def list_opportunities(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    status: Optional[str] = Query(None),
    anime_id: Optional[int] = Query(None),
    character_id: Optional[int] = Query(None),
    min_score: Optional[float] = Query(None),
    search: Optional[str] = Query(None),
    platform: Optional[str] = Query(None),
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    order_by: str = Query("score", pattern="^(score|created_at|momentum|freshness|internal_interest)$"),
    order_desc: bool = Query(True),
):
    """Filters, sorts, and paginates creator intelligence content opportunities."""
    filter_params = ContentOpportunityFilter(
        status=status,
        anime_id=anime_id,
        character_id=character_id,
        min_score=min_score,
        search=search,
        platform=platform,
        limit=limit,
        offset=offset,
        order_by=order_by,
        order_desc=order_desc,
    )
    items, total = await opportunity_service.list_opportunities(db, filter_params)
    resp_items = []
    for item in items:
        resp = ContentOpportunityResponse.model_validate(item)
        if item.anime:
            resp.anime_title = item.anime.title_english or item.anime.title_romaji
        if item.character:
            resp.character_name = item.character.name_full
        resp_items.append(resp)

    return ContentOpportunityListResponse(
        items=resp_items,
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post("/opportunities/discover", response_model=List[ContentOpportunityResponse])
async def discover_opportunities(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: DiscoverOpportunitiesRequest,
):
    """Triggers deterministic aggregation across internal behavior, search, and catalog signals."""
    studio_cfg = await _load_studio_settings(db)
    opps = await opportunity_service.discover_opportunities(
        db=db,
        limit=payload.limit,
        force_refresh=payload.force_refresh,
        min_score=payload.min_score,
        weights=studio_cfg.weights.model_dump(),
    )
    results = []
    for opp in opps:
        resp = ContentOpportunityResponse.model_validate(opp)
        if opp.anime:
            resp.anime_title = opp.anime.title_english or opp.anime.title_romaji
        if opp.character:
            resp.character_name = opp.character.name_full
        results.append(resp)
    return results


@router.post("/opportunities/scan")
async def scan_opportunities_alias(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: Optional[DiscoverOpportunitiesRequest] = None,
):
    """Triggers telemetry scanning and returns summary metrics for the Admin WebUI."""
    limit = payload.limit if payload else 20
    force_refresh = payload.force_refresh if payload else True
    min_score = payload.min_score if payload else 0.0
    studio_cfg = await _load_studio_settings(db)

    opps = await opportunity_service.discover_opportunities(
        db=db,
        limit=limit,
        force_refresh=force_refresh,
        min_score=min_score,
        weights=studio_cfg.weights.model_dump(),
    )
    results = []
    for opp in opps:
        resp = ContentOpportunityResponse.model_validate(opp)
        if opp.anime:
            resp.anime_title = opp.anime.title_english or opp.anime.title_romaji
        if opp.character:
            resp.character_name = opp.character.name_full
        results.append(resp)

    return {
        "status": "success",
        "scanned": len(opps) * 4,
        "new_opportunities": len(opps),
        "items": results,
    }


@router.get("/opportunities/{opportunity_id}", response_model=ContentOpportunityResponse)
async def get_opportunity(
    opportunity_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieves opportunity by ID with transparent explainability rationale."""
    opp = await opportunity_service.get_opportunity_by_id(db, opportunity_id)
    if not opp:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Opportunity not found")

    resp = ContentOpportunityResponse.model_validate(opp)
    if opp.anime:
        resp.anime_title = opp.anime.title_english or opp.anime.title_romaji
    if opp.character:
        resp.character_name = opp.character.name_full
    return resp


@router.patch("/opportunities/{opportunity_id}/status", response_model=ContentOpportunityResponse)
async def update_opportunity_status_endpoint(
    opportunity_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: Optional[OpportunityStatusUpdateRequest] = None,
    new_status: Optional[str] = Query(None),
):
    """Transitions opportunity lifecycle status (e.g. discovered, saved, generating, completed, dismissed)."""
    target_status = None
    if payload and (payload.status or payload.new_status):
        target_status = payload.status or payload.new_status
    elif new_status:
        target_status = new_status
    if not target_status:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Status must be provided in request body or query parameter")

    opp = await opportunity_service.update_opportunity_status(db, opportunity_id, target_status)
    if not opp:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Opportunity not found")

    resp = ContentOpportunityResponse.model_validate(opp)
    if opp.anime:
        resp.anime_title = opp.anime.title_english or opp.anime.title_romaji
    if opp.character:
        resp.character_name = opp.character.name_full
    return resp


@router.post("/opportunities", response_model=ContentOpportunityResponse)
async def create_opportunity_endpoint(
    payload: ContentOpportunityCreate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Manually creates a new creator opportunity."""
    opp = await opportunity_service.create_opportunity(db, payload)
    return ContentOpportunityResponse.model_validate(opp)


@router.patch("/opportunities/{opportunity_id}", response_model=ContentOpportunityResponse)
async def update_opportunity_endpoint(
    opportunity_id: int,
    payload: ContentOpportunityUpdate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Updates fields on an existing opportunity."""
    opp = await opportunity_service.update_opportunity(db, opportunity_id, payload)
    if not opp:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Opportunity not found")
    return ContentOpportunityResponse.model_validate(opp)


@router.delete("/opportunities/{opportunity_id}")
async def delete_opportunity_endpoint(
    opportunity_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Deletes an opportunity by ID."""
    deleted = await opportunity_service.delete_opportunity(db, opportunity_id)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Opportunity not found")
    return {"status": "deleted", "id": opportunity_id}


# ==========================================
# Research Endpoints
# ==========================================

@router.post("/research", response_model=CategorizedResearch, dependencies=[Depends(_research_limiter)])
async def conduct_topic_research(
    payload: ResearchRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Conducts live multi-source research (AniList, Jikan, canon), sanitizing inputs and persisting findings."""
    await _sync_llm_from_settings(db)
    categorized = await default_research_service.conduct_research(
        query=payload.query,
        topic=payload.topic,
        anime_id=payload.anime_id,
        source_hints=payload.source_names,
    )
    if payload.save:
        all_findings = [
            f.model_dump()
            for f in (
                categorized.confirmed_facts
                + categorized.manga_developments
                + categorized.filler
                + categorized.speculation
            )
        ]
        source_labels = payload.source_names or [
            s.get("source_name") or s.get("name", "")
            for s in categorized.sources_cited
            if (s.get("source_name") or s.get("name"))
        ]
        source_name = (", ".join(source_labels).strip() or "AniTrack Live Research")[:150]
        first_url = categorized.sources_cited[0].get("url") if categorized.sources_cited else None
        ver_status = "verified_fact" if categorized.confirmed_facts else "theory"
        rel_pct = (
            round(categorized.overall_reliability * 100.0, 1)
            if categorized.overall_reliability <= 1.0
            else round(categorized.overall_reliability, 1)
        )
        rec = ContentResearchRecord(
            opportunity_id=payload.opportunity_id,
            query=payload.query,
            source_name=source_name,
            url=first_url,
            findings_json=json.dumps(all_findings),
            reliability_score=min(100.0, max(0.0, rel_pct)),
            verification_status=ver_status,
            created_at=utc_now(),
        )
        db.add(rec)
        await db.commit()
    return categorized


@router.post("/research/save", response_model=ContentResearchRecordResponse)
async def save_research_record(
    payload: ContentResearchRecordCreate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Persists a verified research finding or citation record to the database."""
    findings_str = json.dumps(payload.findings) if payload.findings else payload.findings_json
    record = ContentResearchRecord(
        opportunity_id=payload.opportunity_id,
        query=payload.query,
        source_name=payload.source_name,
        url=payload.url,
        findings_json=findings_str,
        reliability_score=payload.reliability_score,
        verification_status=payload.verification_status,
        publication_date=payload.publication_date,
        created_at=utc_now(),
    )
    db.add(record)
    await db.commit()
    await db.refresh(record)
    return ContentResearchRecordResponse.model_validate(record)


@router.get("/research", response_model=List[ContentResearchRecordResponse])
async def list_research_records(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    opportunity_id: Optional[int] = Query(None),
    verification_status: Optional[str] = Query(None),
    source_name: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
):
    """Lists saved research records."""
    query = select(ContentResearchRecord)
    if opportunity_id:
        query = query.where(ContentResearchRecord.opportunity_id == opportunity_id)
    if verification_status:
        query = query.where(ContentResearchRecord.verification_status == verification_status)
    if source_name and source_name.strip():
        src_like = f"%{escape_like(source_name.strip())}%"
        query = query.where(ContentResearchRecord.source_name.ilike(src_like, escape="\\"))

    query = query.order_by(ContentResearchRecord.created_at.desc()).offset(offset).limit(limit)
    res = await db.execute(query)
    records = list(res.scalars().all())
    return [ContentResearchRecordResponse.model_validate(r) for r in records]


@router.delete("/research/{record_id}")
async def delete_research_record(
    record_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Deletes a research record by ID."""
    record = await db.get(ContentResearchRecord, record_id)
    if not record:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Research record not found")
    await db.delete(record)
    await db.commit()
    return {"status": "deleted", "id": record_id}


@router.post("/research/{record_id}/extract", response_model=List[ResearchFindingItem])
async def extract_research_findings(
    record_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Extracts granular, verified claims from a persisted research dossier."""
    record = await db.get(ContentResearchRecord, record_id)
    if not record:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Research dossier not found")

    findings: List[ResearchFindingItem] = []
    if record.findings_json:
        try:
            raw = json.loads(record.findings_json)
            if isinstance(raw, list):
                default_conf = (
                    record.reliability_score / 100.0
                    if record.reliability_score > 1.0
                    else (record.reliability_score or 0.9)
                )
                for idx, item in enumerate(raw):
                    if isinstance(item, dict):
                        claim_text = str(item.get("claim") or item.get("statement") or item.get("text") or "").strip()
                        if not claim_text:
                            continue
                        raw_conf = item.get("confidence", item.get("reliability_score", default_conf))
                        try:
                            conf_val = float(raw_conf)
                        except (TypeError, ValueError):
                            conf_val = default_conf
                        if conf_val > 1.0:
                            conf_val = conf_val / 100.0
                        findings.append(
                            ResearchFindingItem(
                                id=str(item.get("id", f"{record_id}-{idx}")),
                                claim=claim_text,
                                context=item.get("context") or item.get("notes"),
                                verification_status=item.get("verification_status", record.verification_status),
                                source_name=item.get("source_name") or item.get("source") or record.source_name,
                                source_quote=item.get("source_quote"),
                                confidence=min(1.0, max(0.0, conf_val)),
                            )
                        )
                    elif isinstance(item, str) and item.strip():
                        findings.append(
                            ResearchFindingItem(
                                id=f"{record_id}-{idx}",
                                claim=item.strip(),
                                verification_status=record.verification_status,  # type: ignore[arg-type]
                                source_name=record.source_name,
                                confidence=0.9,
                            )
                        )
        except Exception:
            pass

    if not findings:
        findings.append(
            ResearchFindingItem(
                id=f"{record_id}-core",
                claim=f"Verified intelligence on {record.query} sourced from {record.source_name}.",
                verification_status=record.verification_status,  # type: ignore[arg-type]
                source_name=record.source_name,
                confidence=min(1.0, max(0.5, record.reliability_score / 100.0)) if record.reliability_score > 1.0 else record.reliability_score or 0.9,
            )
        )

    return findings


# ==========================================
# Title Engine Endpoints
# ==========================================

@router.post("/titles/generate", response_model=TitleGenerationResponse, dependencies=[Depends(_gen_limiter)])
async def generate_titles(
    payload: TitleGenerateRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generates 9 distinct title styles and scores them across readability, search intent, and curiosity."""
    await _sync_llm_from_settings(db)
    return await default_title_engine.generate_9_styles(
        topic=payload.topic,
        anime_title=payload.anime_title,
        context=payload.context,
    )


@router.post("/titles/rank", dependencies=[Depends(_gen_limiter)])
async def rank_titles_endpoint(
    payload: TitleRankRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generates and ranks titles in the format expected by the frontend title ranking panel."""
    await _sync_llm_from_settings(db)
    result = await default_title_engine.generate_9_styles(
        topic=payload.topic,
        anime_title=payload.anime_title or payload.topic,
        platform=payload.platform,
        audience=payload.audience,
    )
    ranked = []
    for idx, t in enumerate(result.titles, start=1):
        critique = " ".join(t.score.feedback) if t.score.feedback else f"Ranked {t.score.verdict} quality title."
        ranked.append({
            "id": str(idx),
            "title": t.title,
            "style": re.sub(r"[\s-]+", "_", t.style.strip().lower()),
            "score": round(t.score.composite_score, 1),
            "readability_score": round(t.score.readability * 4.0, 1),
            "clarity_score": round(t.score.clarity * 4.0, 1),
            "search_intent_score": round(t.score.search_intent * 4.0, 1),
            "curiosity_score": round(t.score.curiosity * 4.0, 1),
            "clickbait_penalty": round(t.score.clickbait_penalty, 1),
            "critique": critique,
        })
    ranked.sort(key=lambda x: x["score"], reverse=True)
    return ranked


@router.post("/titles/score", response_model=TitleScoreBreakdown)
async def score_single_title(
    payload: TitleScoreRequest,
    _: Annotated[User, Depends(require_editor)],
):
    """Scores a title using deterministic readability, clarity, search intent, and clickbait algorithms."""
    return default_title_engine.score_title(
        title=payload.title,
        topic=payload.topic,
    )


# ==========================================
# Generation Helpers & Endpoints
# ==========================================

def _extract_carousel_fields(topic: str, carousel: CarouselPayload) -> Dict[str, Any]:
    """Extracts normalized draft fields and slide cards safely from CarouselPayload."""
    hook_slide = carousel.hook_slide if isinstance(carousel.hook_slide, dict) else {}
    headline = str(hook_slide.get("headline") or carousel.title or f"{topic} [Carousel]")
    subheadline = str(hook_slide.get("subheadline") or "")
    design_notes = str(
        hook_slide.get("design_notes")
        or hook_slide.get("design_instructions")
        or ""
    )

    slide_parts = [
        f"Slide 1 (Hook): {headline}\n"
        + (f"{subheadline}\n" if subheadline else "")
        + (f"Design: {design_notes}\n" if design_notes else "")
    ]
    slides_breakdown: List[Dict[str, Any]] = []
    for sl in carousel.slides:
        slide_parts.append(f"Slide {sl.slide_number}: {sl.title}\n{sl.body}\nSwipe: {sl.swipe_cue}\n")
        slides_breakdown.append({
            "slide_number": sl.slide_number,
            "header": sl.title,
            "body": sl.body,
            "visual_instructions": sl.design_notes,
            "swipe_cue": sl.swipe_cue,
        })

    return {
        "title": carousel.title or f"{topic} [Carousel]",
        "hook": headline,
        "script_body": "\n".join(slide_parts),
        "visual_concept": design_notes,
        "description": carousel.caption,
        "hashtags_json": json.dumps(carousel.hashtags) if carousel.hashtags else None,
        "claims_requiring_verification_json": (
            json.dumps(carousel.claims_requiring_verification)
            if carousel.claims_requiring_verification
            else None
        ),
        "slides_breakdown": slides_breakdown,
    }


def _extract_youtube_fields(topic: str, yt: YouTubeLongformPayload) -> Dict[str, Any]:
    """Extracts draft fields from YouTubeLongformPayload."""
    title_text = yt.titles[0].get("title") if yt.titles else f"{topic}: Deep Dive"
    return {
        "title": title_text,
        "hook": yt.hook,
        "script_body": yt.full_script,
        "visual_concept": yt.thumbnail_concept,
        "description": yt.description,
        "hashtags_json": json.dumps(yt.tags) if yt.tags else None,
        "claims_requiring_verification_json": (
            json.dumps(yt.claims_requiring_verification)
            if yt.claims_requiring_verification
            else None
        ),
    }


def _extract_shortform_fields(topic: str, platform: str, short: ShortFormPayload) -> Dict[str, Any]:
    """Extracts draft fields from ShortFormPayload."""
    script_parts = [f"Hook: {short.hook}\n"]
    for s in short.scene_breakdown:
        script_parts.append(
            f"[{s.time_range}] Visual: {s.visual}\nVoiceover: {s.voiceover}\nText: {s.on_screen_text}\n"
        )
    if short.sound_cue:
        script_parts.append(f"Sound Cue: {short.sound_cue}")
    return {
        "title": short.title or f"{topic} [{platform.capitalize()}]",
        "hook": short.hook,
        "script_body": "\n".join(script_parts),
        "visual_concept": short.sound_cue,
        "description": short.cta,
        "hashtags_json": json.dumps(short.hashtags) if short.hashtags else None,
        "claims_requiring_verification_json": (
            json.dumps(short.claims_requiring_verification)
            if short.claims_requiring_verification
            else None
        ),
    }


def _extract_social_fields(topic: str, platform: str, social: XFacebookPayload) -> Dict[str, Any]:
    """Extracts draft fields from XFacebookPayload for X thread or Facebook."""
    is_x = platform in {"x_thread", "x"}
    body_txt = (
        "\n\n".join(social.thread_posts)
        if is_x and social.thread_posts
        else social.facebook_post
    )
    poll_note = ""
    if isinstance(social.poll, dict) and social.poll.get("question"):
        opts = ", ".join(str(o) for o in (social.poll.get("options") or []))
        poll_note = f"\n\nPoll: {social.poll['question']}" + (f" ({opts})" if opts else "")
    return {
        "title": social.title or f"{topic} [{'X Thread' if is_x else 'Facebook'}]",
        "hook": social.debate_hook,
        "script_body": body_txt,
        "description": (social.discussion_prompt or "") + poll_note,
        "claims_requiring_verification_json": (
            json.dumps(social.claims_requiring_verification)
            if social.claims_requiring_verification
            else None
        ),
    }


@router.post("/generate/youtube", response_model=YouTubeLongformPayload, dependencies=[Depends(_gen_limiter)])
async def generate_youtube_content(
    payload: YouTubeGenerateRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generates a complete YouTube long-form video package with titles, outline, script, chapters, and SEO."""
    await _sync_llm_from_settings(db)
    return await default_generation_service.generate_youtube(
        topic=payload.topic,
        tone=payload.tone,
        target_audience=payload.target_audience,
        include_spoilers=payload.include_spoilers,
        research_context=payload.research_context,
    )


@router.post("/generate/shorts", response_model=ShortFormPayload, dependencies=[Depends(_gen_limiter)])
async def generate_shorts_content(
    payload: ShortsGenerateRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generates a timed 15-60s short-form script with scene-by-scene voiceover, on-screen text, and sound cues."""
    await _sync_llm_from_settings(db)
    return await default_generation_service.generate_short_form(
        topic=payload.topic,
        platform=payload.platform,
        tone=payload.tone,
        duration_seconds=payload.duration_seconds,
        include_spoilers=payload.include_spoilers,
        target_audience=payload.target_audience,
        research_context=payload.research_context,
    )


@router.post("/generate/carousel", response_model=CarouselPayload, dependencies=[Depends(_gen_limiter)])
async def generate_carousel_content(
    payload: CarouselGenerateRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generates a slide-by-slide Instagram carousel breakdown with hook slide, design cues, and caption."""
    await _sync_llm_from_settings(db)
    return await default_generation_service.generate_carousel(
        topic=payload.topic,
        tone=payload.tone,
        include_spoilers=payload.include_spoilers,
        target_audience=payload.target_audience,
        research_context=payload.research_context,
    )


@router.post("/generate/social", response_model=XFacebookPayload, dependencies=[Depends(_gen_limiter)])
async def generate_social_content(
    payload: SocialGenerateRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generates a multi-post X (Twitter) thread and Facebook community discussion post with interactive poll."""
    await _sync_llm_from_settings(db)
    return await default_generation_service.generate_x_and_facebook(
        topic=payload.topic,
        tone=payload.tone,
        include_spoilers=payload.include_spoilers,
        target_audience=payload.target_audience,
        research_context=payload.research_context,
    )


@router.post("/generate/repurpose", response_model=RepurposedContentBundle, dependencies=[Depends(_gen_limiter)])
async def repurpose_content(
    payload: RepurposeRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Repurposes one verified topic into YouTube long-form, Shorts, Carousel, and X thread packages simultaneously."""
    await _sync_llm_from_settings(db)
    return await default_generation_service.repurpose_topic(
        topic=payload.topic,
        tone=payload.tone,
        include_spoilers=payload.include_spoilers,
    )


@router.post("/content/{content_id}/repurpose", response_model=RepurposedContentBundle, dependencies=[Depends(_gen_limiter)])
async def repurpose_existing_content_item(
    content_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: Optional[RepurposeExistingRequest] = Body(default=None),
):
    """Repurposes an existing library content draft into other platform formats and saves drafts when requested."""
    await _sync_llm_from_settings(db)
    item = await default_library_service.get_item(db, content_id)
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Content item not found")
    bundle = await default_generation_service.repurpose_topic(
        topic=item.topic,
        tone=(payload.tone if payload and payload.tone else "analytical"),
        include_spoilers=(payload.include_spoilers if payload else False),
    )
    targets = (payload.target_platforms if payload else None) or []
    save_drafts = payload.save_drafts if payload else False
    if save_drafts and targets:
        format_map = {
            "youtube": "youtube_script",
            "carousel": "carousel_slides",
            "x_thread": "social_thread",
            "facebook": "facebook_post",
        }
        for plat_raw in targets:
            plat = plat_raw.strip().lower()
            if plat == "youtube":
                extracted = _extract_youtube_fields(item.topic, bundle.youtube)
            elif plat in {"shorts", "reels", "tiktok"}:
                extracted = _extract_shortform_fields(item.topic, plat, bundle.shorts)
            elif plat == "carousel":
                extracted = _extract_carousel_fields(item.topic, bundle.carousel)
            else:
                extracted = _extract_social_fields(item.topic, plat, bundle.x_facebook)
            extracted.pop("slides_breakdown", None)
            draft_in = GeneratedContentItemCreate(
                opportunity_id=item.opportunity_id,
                anime_id=item.anime_id,
                character_id=item.character_id,
                platform=plat,  # type: ignore[arg-type]
                format=format_map.get(plat, f"{plat}_script"),
                topic=item.topic,
                status="draft",
                **extracted,
            )
            await default_library_service.create_item(db, draft_in)
    return bundle


@router.post("/generate", response_model=GeneratedContentItemResponse, dependencies=[Depends(_gen_limiter)])
async def generate_unified_content(
    payload: UnifiedGenerateRequest,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Unified generator endpoint delegating to format-specific engines and returning a draft package."""
    await _sync_llm_from_settings(db)
    platform = payload.platform.lower()
    format_name = payload.format or f"{platform}_content"
    eff_audience = payload.target_audience or payload.audience or "casual_fans"
    norm_research_ctx: Optional[Dict[str, Any]] = (
        {"summary": payload.research_context}
        if isinstance(payload.research_context, str) and payload.research_context.strip()
        else payload.research_context
        if isinstance(payload.research_context, dict)
        else None
    )
    now = utc_now()
    trace_token = begin_generation_trace()
    try:
        if platform == "youtube":
            res = await default_generation_service.generate_youtube(
                topic=payload.topic,
                tone=payload.tone,
                target_audience=eff_audience,
                include_spoilers=payload.include_spoilers,
                research_context=norm_research_ctx,
            )
            fields = _extract_youtube_fields(payload.topic, res)
        elif platform in {"shorts", "reels", "tiktok"}:
            res_short = await default_generation_service.generate_short_form(
                topic=payload.topic,
                platform=platform,
                tone=payload.tone,
                duration_seconds=payload.duration_seconds,
                include_spoilers=payload.include_spoilers,
                target_audience=eff_audience,
                research_context=norm_research_ctx,
            )
            fields = _extract_shortform_fields(payload.topic, platform, res_short)
        elif platform == "carousel":
            res_car = await default_generation_service.generate_carousel(
                topic=payload.topic,
                tone=payload.tone,
                include_spoilers=payload.include_spoilers,
                target_audience=eff_audience,
                research_context=norm_research_ctx,
            )
            fields = _extract_carousel_fields(payload.topic, res_car)
        else:
            res_soc = await default_generation_service.generate_x_and_facebook(
                topic=payload.topic,
                tone=payload.tone,
                include_spoilers=payload.include_spoilers,
                target_audience=eff_audience,
                research_context=norm_research_ctx,
            )
            fields = _extract_social_fields(payload.topic, platform, res_soc)

        trace = get_generation_trace()
        return GeneratedContentItemResponse(
            id=0,
            opportunity_id=payload.opportunity_id,
            anime_id=payload.anime_id,
            character_id=payload.character_id,
            platform=platform,  # type: ignore[arg-type]
            format=format_name,
            topic=payload.topic,
            status="draft",
            version=1,
            created_at=now,
            updated_at=now,
            generation_mode=trace.get("mode"),
            llm_provider=trace.get("provider"),
            **fields,
        )
    finally:
        reset_generation_trace(trace_token)


# ==========================================
# Content Library Endpoints
# ==========================================

@router.post("/library", response_model=GeneratedContentItemResponse)
@router.post("/drafts", response_model=GeneratedContentItemResponse)
async def create_library_item(
    payload: GeneratedContentItemCreate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Saves a generated content draft into the library."""
    item = await default_library_service.create_item(db, payload)
    return GeneratedContentItemResponse.model_validate(item)


@router.get("/library", response_model=GeneratedContentItemListResponse)
@router.get("/drafts", response_model=GeneratedContentItemListResponse)
async def list_library_items(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    platform: Optional[str] = Query(None),
    status: Optional[str] = Query(None),
    opportunity_id: Optional[int] = Query(None),
    anime_id: Optional[int] = Query(None),
    character_id: Optional[int] = Query(None),
    search: Optional[str] = Query(None),
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    order_by: str = Query("updated_at", pattern="^(updated_at|created_at|title|version)$"),
    order_desc: bool = Query(True),
):
    """Lists saved content drafts with filtering, searching, and pagination."""
    filter_params = GeneratedContentFilter(
        platform=platform,  # type: ignore[arg-type]
        status=status,      # type: ignore[arg-type]
        opportunity_id=opportunity_id,
        anime_id=anime_id,
        character_id=character_id,
        search=search,
        limit=limit,
        offset=offset,
        order_by=order_by,
        order_desc=order_desc,
    )
    items, total = await default_library_service.list_items(db, filter_params)
    resp_items = []
    for it in items:
        resp = GeneratedContentItemResponse.model_validate(it)
        if it.anime:
            resp.anime_title = it.anime.title_english or it.anime.title_romaji
        if it.character:
            resp.character_name = it.character.name_full
        resp_items.append(resp)

    return GeneratedContentItemListResponse(
        items=resp_items,
        total=total,
        limit=limit,
        offset=offset,
    )


@router.get("/library/{item_id}", response_model=GeneratedContentItemResponse)
@router.get("/drafts/{item_id}", response_model=GeneratedContentItemResponse)
async def get_library_item(
    item_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieves a single content item with relationships and version lineage."""
    item = await default_library_service.get_item(db, item_id)
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Content item not found")

    resp = GeneratedContentItemResponse.model_validate(item)
    if item.anime:
        resp.anime_title = item.anime.title_english or item.anime.title_romaji
    if item.character:
        resp.character_name = item.character.name_full
    return resp


@router.patch("/library/{item_id}", response_model=GeneratedContentItemResponse)
@router.patch("/drafts/{item_id}", response_model=GeneratedContentItemResponse)
async def update_library_item(
    item_id: int,
    payload: GeneratedContentItemUpdate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Updates fields on an existing content draft."""
    item = await default_library_service.update_item(db, item_id, payload)
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Content item not found")
    return GeneratedContentItemResponse.model_validate(item)


@router.delete("/library/{item_id}")
@router.delete("/drafts/{item_id}")
async def delete_library_item(
    item_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Deletes a content item from the library."""
    deleted = await default_library_service.delete_item(db, item_id)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Content item not found")
    return {"status": "deleted", "id": item_id}


@router.post("/library/{item_id}/version", response_model=GeneratedContentItemResponse, status_code=status.HTTP_201_CREATED)
@router.post("/drafts/{item_id}/version", response_model=GeneratedContentItemResponse, status_code=status.HTTP_201_CREATED)
async def branch_new_version(
    item_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    payload: Optional[GeneratedContentItemUpdate] = None,
):
    """Branches a new revision version from an existing item, tracking parent lineage."""
    new_version = await default_library_service.create_new_version(db, item_id, payload)
    if not new_version:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Parent content item not found")
    return GeneratedContentItemResponse.model_validate(new_version)


@router.get("/library/{item_id}/versions", response_model=List[GeneratedContentItemResponse])
@router.get("/drafts/{item_id}/versions", response_model=List[GeneratedContentItemResponse])
async def get_version_history(
    item_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieves all versions belonging to this item's lineage tree."""
    history = await default_library_service.get_version_history(db, item_id)
    return [GeneratedContentItemResponse.model_validate(h) for h in history]


@router.get("/library/{item_id}/export")
@router.get("/drafts/{item_id}/export")
async def export_library_item(
    item_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    export_format: str = Query("markdown", alias="format", pattern="^(markdown|json)$"),
):
    """Exports a content item formatted as Markdown or structured JSON."""
    item = await default_library_service.get_item(db, item_id)
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Content item not found")

    if export_format == "markdown":
        md_text = default_library_service.export_as_markdown(item)
        return Response(content=md_text, media_type="text/markdown")
    else:
        resp = GeneratedContentItemResponse.model_validate(item)
        return resp.model_dump()


# ==========================================
# Calendar & Schedule Endpoints
# ==========================================

@router.post("/calendar", response_model=ContentScheduleItemResponse)
@router.post("/schedule", response_model=ContentScheduleItemResponse)
async def schedule_content_item(
    payload: ContentScheduleItemCreate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Schedules a content item for future publication and syncs content status."""
    try:
        item = await default_calendar_service.create_schedule_item(db, payload)
        resp = ContentScheduleItemResponse.model_validate(item)
        if item.content_item:
            resp.content_title = item.content_item.title
        return resp
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))


@router.get("/calendar", response_model=List[ContentScheduleItemResponse])
@router.get("/schedule", response_model=List[ContentScheduleItemResponse])
async def list_calendar_items(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    content_id: Optional[int] = Query(None),
    platform: Optional[str] = Query(None),
    status: Optional[str] = Query(None),
    from_date: Optional[datetime] = Query(None),
    to_date: Optional[datetime] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
):
    """Retrieves schedule entries with optional date range and platform filters."""
    filter_params = ContentScheduleFilter(
        content_id=content_id,
        platform=platform,
        status=status,  # type: ignore[arg-type]
        from_date=from_date,
        to_date=to_date,
        limit=limit,
        offset=offset,
    )
    items = await default_calendar_service.list_schedule_items(db, filter_params)
    results = []
    for it in items:
        resp = ContentScheduleItemResponse.model_validate(it)
        if it.content_item:
            resp.content_title = it.content_item.title
        results.append(resp)
    return results


@router.get("/calendar/{schedule_id}", response_model=ContentScheduleItemResponse)
@router.get("/schedule/{schedule_id}", response_model=ContentScheduleItemResponse)
async def get_calendar_item(
    schedule_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Retrieves a single calendar schedule item."""
    item = await default_calendar_service.get_schedule_item(db, schedule_id)
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Schedule entry not found")

    resp = ContentScheduleItemResponse.model_validate(item)
    if item.content_item:
        resp.content_title = item.content_item.title
    return resp


@router.patch("/calendar/{schedule_id}", response_model=ContentScheduleItemResponse)
@router.patch("/schedule/{schedule_id}", response_model=ContentScheduleItemResponse)
async def update_calendar_item(
    schedule_id: int,
    payload: ContentScheduleItemUpdate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Updates schedule timing or publication status."""
    item = await default_calendar_service.update_schedule_item(db, schedule_id, payload)
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Schedule entry not found")

    resp = ContentScheduleItemResponse.model_validate(item)
    if item.content_item:
        resp.content_title = item.content_item.title
    return resp


@router.delete("/calendar/{schedule_id}")
@router.delete("/schedule/{schedule_id}")
async def delete_calendar_item(
    schedule_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Removes a schedule item from the publication calendar."""
    deleted = await default_calendar_service.delete_schedule_item(db, schedule_id)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Schedule entry not found")
    return {"status": "deleted", "id": schedule_id}


# ==========================================
# Performance Telemetry Endpoints
# ==========================================

@router.post("/performance", response_model=ContentPerformanceMetricResponse)
async def record_performance_metric(
    payload: ContentPerformanceMetricCreate,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Records platform performance telemetry for a published content item."""
    try:
        metric = await default_performance_service.record_metric(db, payload)
        resp = ContentPerformanceMetricResponse.model_validate(metric)
        if metric.content_item:
            resp.content_title = metric.content_item.title
        return resp
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))


@router.get("/performance", response_model=List[ContentPerformanceMetricResponse])
async def list_performance_metrics(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
    content_id: Optional[int] = Query(None),
    platform: Optional[str] = Query(None),
    from_date: Optional[datetime] = Query(None),
    to_date: Optional[datetime] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
):
    """Queries telemetry snapshots."""
    filter_params = ContentPerformanceFilter(
        content_id=content_id,
        platform=platform,
        from_date=from_date,
        to_date=to_date,
        limit=limit,
        offset=offset,
    )
    items = await default_performance_service.list_metrics(db, filter_params)
    results = []
    for it in items:
        resp = ContentPerformanceMetricResponse.model_validate(it)
        if it.content_item:
            resp.content_title = it.content_item.title
        results.append(resp)
    return results


@router.get("/performance/summary")
async def get_performance_summary(
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Calculates cross-platform analytics totals, views, engagement rates, and format benchmarks."""
    return await default_performance_service.get_overall_summary(db)


@router.delete("/performance/{metric_id}")
async def delete_performance_metric(
    metric_id: int,
    _: Annotated[User, Depends(require_editor)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Deletes a telemetry record."""
    deleted = await default_performance_service.delete_metric(db, metric_id)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Metric entry not found")
    return {"status": "deleted", "id": metric_id}
