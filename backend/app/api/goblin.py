from typing import Annotated, List, Optional
from fastapi import APIRouter, Depends, Query, Request, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.network import extract_client_ip
from app.core.rate_limit import rate_limit_dependency
from app.db.database import get_db, get_read_db
from app.dependencies import (
    get_current_user,
    get_current_user_optional,
    require_admin,
    require_permission,
    require_roles,
)
from app.models.user import User
from app.schemas.goblin import (
    GoblinAdminOverviewResponse,
    GoblinAutoCurateRequest,
    GoblinConspiracyCaseCreate,
    GoblinConspiracyCaseItem,
    GoblinConspiracyCaseUpdate,
    GoblinConspiracyPublicResponse,
    GoblinConspiracyScoreResult,
    GoblinConspiracyScoreSubmit,
    GoblinConspiracyStoryCreate,
    GoblinConspiracyStoryItem,
    GoblinConspiracyStoryUpdate,
    GoblinListEntryCreate,
    GoblinListEntryItem,
    GoblinListEntryUpdate,
    GoblinListPublicResponse,
    GoblinListSectionCreate,
    GoblinListSectionItem,
    GoblinListSectionUpdate,
    GoblinListTabCreate,
    GoblinListTabItem,
    GoblinListTabUpdate,
    GoblinReorderRequest,
    GoblinStoryVoteRequest,
    GoblinStoryVoteResult,
)
from app.services.goblin_service import GoblinService

router = APIRouter(prefix="/goblin", tags=["Goblin Modules"])
admin_router = APIRouter(prefix="/admin/goblin", tags=["Admin Goblin Studio"])


def _client_ip(request: Request) -> Optional[str]:
    return extract_client_ip(request)


# ─── Public Client Routes ─────────────────────────────────────────────────────


@router.get("/list", response_model=GoblinListPublicResponse)
async def get_goblin_list(
    db: Annotated[AsyncSession, Depends(get_read_db)],
    tab: Optional[str] = Query(None, max_length=60),
    week: Optional[str] = Query(None, max_length=48),
    category: Optional[str] = Query(None, max_length=40),
):
    return await GoblinService.get_public_list(db, tab=tab, week=week, category=category)


@router.get("/conspiracy", response_model=GoblinConspiracyPublicResponse)
async def get_goblin_conspiracy(
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)],
):
    return await GoblinService.get_public_conspiracy(
        db, user_id=current_user.id if current_user else None
    )


@router.post(
    "/conspiracy/cases/{case_id}/score",
    response_model=GoblinConspiracyScoreResult,
    dependencies=[Depends(rate_limit_dependency("goblin_conspiracy_score", 30, 60))],
)
async def submit_conspiracy_case_score(
    case_id: int,
    data: GoblinConspiracyScoreSubmit,
    db: Annotated[AsyncSession, Depends(get_db)],
    current_user: Annotated[Optional[User], Depends(get_current_user_optional)],
):
    return await GoblinService.submit_case_score(
        db,
        case_id,
        data,
        user_id=current_user.id if current_user else None,
    )


@router.post(
    "/conspiracy/stories/{story_id}/vote",
    response_model=GoblinStoryVoteResult,
    dependencies=[Depends(rate_limit_dependency("goblin_story_vote", 30, 60))],
)
async def vote_conspiracy_story(
    story_id: int,
    data: GoblinStoryVoteRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.toggle_story_vote(
        db, story_id, data, user_id=current_user.id
    )


# ─── Admin Studio Routes ──────────────────────────────────────────────────────


@admin_router.get("/overview", response_model=GoblinAdminOverviewResponse)
async def get_goblin_admin_overview(
    _: Annotated[User, Depends(require_admin)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.get_admin_overview(db)


@admin_router.post("/list", response_model=GoblinListEntryItem, status_code=status.HTTP_201_CREATED)
async def create_goblin_list_entry(
    request: Request,
    data: GoblinListEntryCreate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.create_list_entry(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/list/auto-curate", response_model=List[GoblinListEntryItem])
async def auto_curate_goblin_list(
    request: Request,
    data: GoblinAutoCurateRequest,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.auto_curate_list_from_catalog(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.patch("/list/{entry_id}", response_model=GoblinListEntryItem)
async def update_goblin_list_entry(
    entry_id: int,
    request: Request,
    data: GoblinListEntryUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.update_list_entry(
        db, entry_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.delete("/list/{entry_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_goblin_list_entry(
    entry_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.delete_list_entry(
        db, entry_id, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/list/entries/reorder", status_code=status.HTTP_204_NO_CONTENT)
async def reorder_goblin_list_entries(
    request: Request,
    data: GoblinReorderRequest,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.reorder_entries(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/list/tabs", response_model=GoblinListTabItem, status_code=status.HTTP_201_CREATED)
async def create_goblin_list_tab(
    request: Request,
    data: GoblinListTabCreate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.create_tab(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.patch("/list/tabs/{tab_id}", response_model=GoblinListTabItem)
async def update_goblin_list_tab(
    tab_id: int,
    request: Request,
    data: GoblinListTabUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.update_tab(
        db, tab_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.delete("/list/tabs/{tab_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_goblin_list_tab(
    tab_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.delete_tab(
        db, tab_id, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/list/tabs/reorder", status_code=status.HTTP_204_NO_CONTENT)
async def reorder_goblin_list_tabs(
    request: Request,
    data: GoblinReorderRequest,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.reorder_tabs(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/list/sections", response_model=GoblinListSectionItem, status_code=status.HTTP_201_CREATED)
async def create_goblin_list_section(
    request: Request,
    data: GoblinListSectionCreate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.create_section(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.patch("/list/sections/{section_id}", response_model=GoblinListSectionItem)
async def update_goblin_list_section(
    section_id: int,
    request: Request,
    data: GoblinListSectionUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.update_section(
        db, section_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.delete("/list/sections/{section_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_goblin_list_section(
    section_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.delete_section(
        db, section_id, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/list/sections/reorder", status_code=status.HTTP_204_NO_CONTENT)
async def reorder_goblin_list_sections(
    request: Request,
    data: GoblinReorderRequest,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.reorder_sections(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post(
    "/conspiracy/cases",
    response_model=GoblinConspiracyCaseItem,
    status_code=status.HTTP_201_CREATED,
)
async def create_goblin_case(
    request: Request,
    data: GoblinConspiracyCaseCreate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.create_case(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.patch("/conspiracy/cases/{case_id}", response_model=GoblinConspiracyCaseItem)
async def update_goblin_case(
    case_id: int,
    request: Request,
    data: GoblinConspiracyCaseUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.update_case(
        db, case_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.delete("/conspiracy/cases/{case_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_goblin_case(
    case_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.delete_case(
        db, case_id, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post(
    "/conspiracy/stories",
    response_model=GoblinConspiracyStoryItem,
    status_code=status.HTTP_201_CREATED,
)
async def create_goblin_story(
    request: Request,
    data: GoblinConspiracyStoryCreate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.create_story(
        db, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.patch("/conspiracy/stories/{story_id}", response_model=GoblinConspiracyStoryItem)
async def update_goblin_story(
    story_id: int,
    request: Request,
    data: GoblinConspiracyStoryUpdate,
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    return await GoblinService.update_story(
        db, story_id, data, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.delete("/conspiracy/stories/{story_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_goblin_story(
    story_id: int,
    request: Request,
    current_user: Annotated[User, Depends(require_roles("admin", "super_admin"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await GoblinService.delete_story(
        db, story_id, actor=current_user, ip_address=_client_ip(request)
    )


@admin_router.post("/conspiracy/seed-defaults")
async def seed_goblin_defaults(
    current_user: Annotated[User, Depends(require_permission("curations:write"))],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    cases_added, stories_added = await GoblinService.ensure_default_seed(db, force=True)
    return {
        "cases_added": cases_added,
        "stories_added": stories_added,
        "actor": current_user.username,
    }
