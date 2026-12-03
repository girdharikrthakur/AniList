import json
from typing import Annotated, Any, Dict, List, Literal, Optional
from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db, get_read_db
from app.dependencies import get_current_user, get_current_user_optional
from app.models.user import User
from app.schemas.scrobble import (
    ScrobbleConfirmRequest,
    ScrobbleEventIngest,
    ScrobbleEventListResponse,
    ScrobbleEventResponse,
    ScrobbleMappingResponse,
    ScrobbleTokenCreateRequest,
    ScrobbleTokenCreateResponse,
    ScrobbleTokenResponse,
    ScrobbleWebhookCreateRequest,
    ScrobbleWebhookCreateResponse,
    ScrobbleWebhookResponse,
)
from app.services.scrobble import (
    ScrobbleProcessorService,
    ScrobbleTokenService,
    ScrobbleWebhookService,
)

router = APIRouter(prefix="/scrobble", tags=["Scrobble"])

_MAX_WEBHOOK_BODY_BYTES = 256 * 1024  # 256 KB strict cap


async def get_scrobble_ingest_user(
    db: Annotated[AsyncSession, Depends(get_db)],
    jwt_user: Annotated[Optional[User], Depends(get_current_user_optional)],
    x_scrobble_token: Annotated[Optional[str], Header(alias="X-Scrobble-Token")] = None,
) -> User:
    """
    Authenticate either a logged-in AniTrack JWT user or a scoped X-Scrobble-Token.
    Scoped scrobble tokens are isolated strictly to scrobble ingest & ping routes.
    """
    if x_scrobble_token:
        return await ScrobbleTokenService.authenticate(db=db, raw_token=x_scrobble_token)
    if jwt_user is not None:
        return jwt_user
    raise HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Authentication required (JWT Bearer or X-Scrobble-Token)",
    )


@router.get(
    "/status",
    dependencies=[Depends(rate_limit_dependency("scrobble_status", limit=60, window_seconds=60))],
)
async def get_scrobble_connection_status(
    current_user: Annotated[User, Depends(get_scrobble_ingest_user)],
):
    """Verify scrobble token or JWT connectivity without exposing sensitive user fields."""
    enabled, threshold, auto_complete, allow_rewatch = (
        ScrobbleProcessorService._get_user_scrobble_prefs(current_user)
    )
    return {
        "authenticated": True,
        "username": current_user.username,
        "scrobble_enabled": enabled,
        "threshold_percent": threshold,
        "auto_complete": auto_complete,
        "allow_rewatch": allow_rewatch,
    }


@router.post(
    "/events",
    response_model=ScrobbleEventResponse,
    dependencies=[Depends(rate_limit_dependency("scrobble_ingest", limit=60, window_seconds=60))],
)
async def ingest_scrobble_event(
    payload: ScrobbleEventIngest,
    current_user: Annotated[User, Depends(get_scrobble_ingest_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Ingest a playback progress/completion event from browser extension, WebView, or watcher."""
    return await ScrobbleProcessorService.ingest_event(
        db=db,
        user=current_user,
        payload=payload,
    )


@router.get("/events", response_model=ScrobbleEventListResponse)
async def list_scrobble_events(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
    event_status: Optional[str] = Query(
        None,
        alias="status",
        description="APPLIED, PENDING_CONFIRMATION, IGNORED_DUPLICATE, IGNORED_BELOW_THRESHOLD, REVERTED",
    ),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
):
    """List scrobble history and pending confirmation items for the authenticated user."""
    return await ScrobbleProcessorService.list_events(
        db=db,
        user_id=current_user.id,
        status_filter=event_status,
        limit=limit,
        offset=offset,
    )


@router.post("/events/{event_id}/confirm", response_model=ScrobbleEventResponse)
async def confirm_pending_scrobble(
    event_id: int,
    req: ScrobbleConfirmRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Resolve an ambiguous pending scrobble to a specific Anime and optionally persist mapping."""
    return await ScrobbleProcessorService.confirm_pending_event(
        db=db,
        user=current_user,
        event_id=event_id,
        req=req,
    )


@router.post("/events/{event_id}/revert", response_model=ScrobbleEventResponse)
async def revert_scrobble_event(
    event_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Undo an APPLIED scrobble event and restore the previous watchlist progress/status."""
    return await ScrobbleProcessorService.revert_event(
        db=db,
        user_id=current_user.id,
        event_id=event_id,
    )


@router.get("/mappings", response_model=List[ScrobbleMappingResponse])
async def list_scrobble_mappings(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """List user-verified provider-to-anime mappings."""
    return await ScrobbleProcessorService.list_mappings(db=db, user_id=current_user.id)


@router.delete("/mappings/{mapping_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_scrobble_mapping(
    mapping_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a saved provider-to-anime mapping owned by the current user."""
    await ScrobbleProcessorService.delete_mapping(
        db=db,
        user_id=current_user.id,
        mapping_id=mapping_id,
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/tokens", response_model=List[ScrobbleTokenResponse])
async def list_scrobble_tokens(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """List scoped scrobble API tokens for the current user."""
    return await ScrobbleTokenService.list_tokens(db=db, user_id=current_user.id)


@router.post("/tokens", response_model=ScrobbleTokenCreateResponse, status_code=status.HTTP_201_CREATED)
async def create_scrobble_token(
    req: ScrobbleTokenCreateRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Mint a new scoped scrobble token (plaintext returned once)."""
    return await ScrobbleTokenService.create_token(
        db=db,
        user_id=current_user.id,
        name=req.name,
        expires_in_days=req.expires_in_days,
    )


@router.delete("/tokens/{token_id}", status_code=status.HTTP_204_NO_CONTENT)
async def revoke_scrobble_token(
    token_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Revoke a scoped scrobble token."""
    await ScrobbleTokenService.revoke_token(db=db, user_id=current_user.id, token_id=token_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/webhooks", response_model=List[ScrobbleWebhookResponse])
async def list_scrobble_webhooks(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_read_db)],
):
    """List configured media-server webhook integrations (Plex, Jellyfin, Emby)."""
    return await ScrobbleWebhookService.list_integrations(db=db, user_id=current_user.id)


@router.post("/webhooks", response_model=ScrobbleWebhookCreateResponse, status_code=status.HTTP_201_CREATED)
async def create_scrobble_webhook(
    req: ScrobbleWebhookCreateRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create a signed media-server webhook endpoint (secret returned once)."""
    return await ScrobbleWebhookService.create_integration(
        db=db,
        user_id=current_user.id,
        provider=req.provider,
        label=req.label,
    )


@router.delete("/webhooks/{integration_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_scrobble_webhook(
    integration_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Delete a media-server webhook integration."""
    await ScrobbleWebhookService.delete_integration(
        db=db,
        user_id=current_user.id,
        integration_id=integration_id,
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/webhooks/{provider}/{webhook_id}",
    dependencies=[Depends(rate_limit_dependency("scrobble_webhook", limit=90, window_seconds=60))],
)
async def receive_media_server_webhook(
    provider: Literal["plex", "jellyfin", "emby"],
    webhook_id: str,
    request: Request,
    db: Annotated[AsyncSession, Depends(get_db)],
    x_anitrack_signature: Annotated[Optional[str], Header(alias="X-AniTrack-Signature")] = None,
    x_plex_signature: Annotated[Optional[str], Header(alias="X-Plex-Signature")] = None,
    x_webhook_secret: Annotated[Optional[str], Header(alias="X-Webhook-Secret")] = None,
):
    """Receive and cryptographically verify Plex, Jellyfin, or Emby scrobble webhooks."""
    raw_body = await request.body()
    if len(raw_body) > _MAX_WEBHOOK_BODY_BYTES:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="Webhook payload exceeds 256 KB limit",
        )

    content_type = (request.headers.get("content-type") or "").lower()
    payload_dict: Dict[str, Any] = {}
    if "multipart/form-data" in content_type:
        form = await request.form()
        raw_payload = form.get("payload")
        if isinstance(raw_payload, str):
            try:
                payload_dict = json.loads(raw_payload)
            except json.JSONDecodeError:
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="Invalid JSON in multipart payload field",
                )
    else:
        try:
            parsed = json.loads(raw_body.decode("utf-8")) if raw_body else {}
            if not isinstance(parsed, dict):
                raise ValueError("Payload must be a JSON object")
            payload_dict = parsed
        except Exception:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Invalid JSON webhook body",
            )

    result = await ScrobbleWebhookService.process_incoming_webhook(
        db=db,
        provider=provider,
        webhook_id=webhook_id,
        raw_body=raw_body,
        payload_dict=payload_dict,
        signature_header=x_anitrack_signature or x_plex_signature,
        secret_header=x_webhook_secret,
    )
    if result is None:
        return {"status": "ignored", "reason": "Non-scrobble media event"}
    return result
