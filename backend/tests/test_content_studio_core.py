"""Tests for Content Studio core models, schemas, and opportunity service."""

from datetime import datetime, timedelta
import pytest
import pytest_asyncio
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.database import async_session_factory
from app.models.anime import Anime
from app.models.character import Character
from app.models.analytics import BehaviorEvent
from app.models.admin import SearchTelemetry


@pytest_asyncio.fixture
async def db_session():
    """Async session fixture for content studio tests."""
    async with async_session_factory() as session:
        yield session
from app.models.content_studio import (
    ContentOpportunity,
    ContentResearchRecord,
    GeneratedContentItem,
    ContentScheduleItem,
    ContentPerformanceMetric,
)
from app.schemas.content_studio import (
    ContentOpportunityCreate,
    ContentOpportunityFilter,
    ContentOpportunityResponse,
    ContentOpportunityUpdate,
    GeneratedContentItemCreate,
    GeneratedContentItemResponse,
    GeneratedContentItemUpdate,
    ContentResearchRecordCreate,
    ContentResearchRecordResponse,
    ContentScheduleItemCreate,
    ContentScheduleItemResponse,
    ContentPerformanceMetricCreate,
    ContentPerformanceMetricResponse,
    OpportunityRationale,
)
from app.services.content_studio.opportunity_service import (
    discover_opportunities,
    get_opportunity_by_id,
    update_opportunity_status,
    list_opportunities,
    create_opportunity,
    update_opportunity,
    delete_opportunity,
)


@pytest_asyncio.fixture
async def sample_anime_and_character(db_session: AsyncSession):
    """Seed test anime and character for content studio tests."""
    import uuid
    suffix = uuid.uuid4().hex[:6]
    anime = Anime(
        title_romaji=f"Sousou no Frieren {suffix}",
        title_english=f"Frieren: Beyond Journey's End {suffix}",
        status="RELEASING",
        format="TV",
        episodes=28,
        season="FALL",
        season_year=2026,
        avg_score=9.2,
        popularity=600000,
        trending=5,
    )
    db_session.add(anime)
    await db_session.flush()

    character = Character(
        anime_id=anime.id,
        name_full=f"Frieren {suffix}",
        role="MAIN",
        favorites=45000,
    )
    db_session.add(character)
    await db_session.flush()

    # Seed behavior events
    now = datetime.utcnow()
    for i in range(10):
        db_session.add(
            BehaviorEvent(
                session_id=f"sess_{i}",
                event_name="anime_view",
                category="engagement",
                anime_id=anime.id,
                duration_ms=45000,
                created_at=now - timedelta(days=i % 6),
            )
        )
    db_session.add(
        BehaviorEvent(
            session_id="sess_fav",
            event_name="watchlist_add",
            category="engagement",
            anime_id=anime.id,
            created_at=now - timedelta(days=1),
        )
    )

    # Seed search telemetry
    db_session.add(
        SearchTelemetry(
            query="frieren",
            result_count=1,
            searched_at=now - timedelta(days=2),
        )
    )

    await db_session.commit()
    await db_session.refresh(anime)
    await db_session.refresh(character)
    return anime, character


@pytest.mark.asyncio
async def test_content_studio_models_and_relationships(db_session: AsyncSession, sample_anime_and_character):
    """Test model creation, foreign keys, relationships, and cascades."""
    anime, character = sample_anime_and_character

    # 1. ContentOpportunity
    opp = ContentOpportunity(
        topic="Frieren - The Essence of Time",
        anime_id=anime.id,
        character_id=character.id,
        score=88.5,
        internal_interest=85.0,
        momentum=80.0,
        external_signals=92.0,
        search_interest=75.0,
        content_gap=95.0,
        freshness=90.0,
        rationale_json='{"summary": "Top tier candidate", "why_selected": ["High score"]}',
        target_platforms_json='["youtube", "shorts"]',
        recommended_formats_json='["deep_dive_script", "short_form_video"]',
        status="discovered",
    )
    db_session.add(opp)
    await db_session.commit()
    await db_session.refresh(opp)
    assert opp.id is not None
    assert opp.anime.id == anime.id
    assert opp.character.id == character.id

    # 2. ContentResearchRecord
    research = ContentResearchRecord(
        opportunity_id=opp.id,
        query="Frieren mana suppression mechanics",
        source_name="Official Anime Guidebook",
        url="https://example.com/frieren-guide",
        findings_json='{"rule": "Continuous suppression hides 90% of mana"}',
        reliability_score=0.95,
        verification_status="verified_fact",
    )
    db_session.add(research)
    await db_session.commit()
    await db_session.refresh(research)
    assert research.id is not None
    assert research.opportunity.id == opp.id

    # 3. GeneratedContentItem
    content_item = GeneratedContentItem(
        opportunity_id=opp.id,
        title="Why Frieren Conceals Her True Mana",
        platform="youtube",
        format="deep_dive_script",
        topic=opp.topic,
        anime_id=anime.id,
        character_id=character.id,
        script_body="[HOOK] For a thousand years, one mage tricked the entire demon race...",
        description="A full retrospective on Frieren's mana technique.",
        hook="For a thousand years, one mage tricked the entire demon race...",
        hashtags_json='["#frieren", "#anime", "#lore"]',
        visual_concept="Slow pan across grimoires with subtle magical glow.",
        claims_requiring_verification_json='["Demon species cannot detect suppressed aura"]',
        status="draft",
        version=1,
    )
    db_session.add(content_item)
    await db_session.commit()
    await db_session.refresh(content_item)
    assert content_item.id is not None

    # 4. ContentScheduleItem
    schedule = ContentScheduleItem(
        content_id=content_item.id,
        scheduled_for=datetime.utcnow() + timedelta(days=2),
        platform="youtube",
        status="scheduled",
        notes="Schedule for Thursday peak viewing window",
    )
    db_session.add(schedule)
    await db_session.commit()
    await db_session.refresh(schedule)
    assert schedule.id is not None
    assert schedule.content_item.id == content_item.id

    # 5. ContentPerformanceMetric
    metric = ContentPerformanceMetric(
        content_id=content_item.id,
        platform="youtube",
        views=25400,
        watch_time_sec=184000.0,
        avg_view_duration_sec=420.5,
        retention_rate=68.2,
        likes=1980,
        comments=240,
        shares=115,
        saves=450,
        subscribers_gained=85,
        impressions=120000,
        ctr=8.4,
        engagement_rate=11.2,
    )
    db_session.add(metric)
    await db_session.commit()
    await db_session.refresh(metric)
    assert metric.id is not None
    assert metric.content_item.id == content_item.id

    # Verify cascading relationships
    fetched_opp = await get_opportunity_by_id(db_session, opp.id)
    assert len(fetched_opp.research_records) == 1
    assert len(fetched_opp.generated_items) == 1


@pytest.mark.asyncio
async def test_schemas_validation_and_parsing():
    """Test Pydantic v2 schemas: serialization, validator parsing, and model dump."""
    # Test Opportunity Response with JSON string unpacking
    opp_resp = ContentOpportunityResponse(
        id=1,
        topic="Jujutsu Kaisen Season 3 Speculation",
        score=78.2,
        internal_interest=80.0,
        momentum=75.0,
        external_signals=85.0,
        search_interest=70.0,
        content_gap=82.0,
        freshness=65.0,
        status="discovered",
        rationale_json='{"summary": "Trending search", "why_selected": ["High interest"]}',
        target_platforms_json='["youtube", "shorts", "tiktok"]',
        recommended_formats_json='["deep_dive_script", "short_form_video"]',
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow(),
    )
    assert opp_resp.rationale == {"summary": "Trending search", "why_selected": ["High interest"]}
    assert opp_resp.target_platforms == ["youtube", "shorts", "tiktok"]
    assert opp_resp.recommended_formats == ["deep_dive_script", "short_form_video"]

    # Test GeneratedContentItemResponse parsing
    item_resp = GeneratedContentItemResponse(
        id=10,
        title="Gojo Domain Expansion Breakdown",
        platform="shorts",
        format="short_form_video",
        topic="Gojo Satoru Abilities",
        status="approved",
        version=1,
        hashtags_json='["#gojo", "#jjk", "#domain"]',
        claims_requiring_verification_json='["Six Eyes prevents CE depletion"]',
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow(),
    )
    assert item_resp.hashtags == ["#gojo", "#jjk", "#domain"]
    assert item_resp.claims_requiring_verification == ["Six Eyes prevents CE depletion"]


@pytest.mark.asyncio
async def test_opportunity_service_discovery_and_signals(db_session: AsyncSession, sample_anime_and_character):
    """Test deterministic signal calculations and explainability in opportunity_service."""
    anime, character = sample_anime_and_character

    # Run discovery
    opportunities = await discover_opportunities(
        db_session,
        limit=10,
        force_refresh=True,
    )
    assert len(opportunities) > 0

    # Find the opportunity for our sample anime
    frieren_opp = next(
        (o for o in opportunities if o.anime_id == anime.id and o.character_id is None),
        None,
    )
    assert frieren_opp is not None

    # Verify signals presence and bounds
    assert 0.0 <= frieren_opp.internal_interest <= 100.0
    assert 0.0 <= frieren_opp.momentum <= 100.0
    assert 0.0 <= frieren_opp.external_signals <= 100.0
    assert 0.0 <= frieren_opp.search_interest <= 100.0
    assert 0.0 <= frieren_opp.content_gap <= 100.0
    assert 0.0 <= frieren_opp.freshness <= 100.0
    assert 0.0 <= frieren_opp.score <= 100.0

    # Verify explainability rationale
    resp = ContentOpportunityResponse.model_validate(frieren_opp)
    assert resp.rationale is not None
    assert "summary" in resp.rationale
    assert len(resp.rationale["why_selected"]) > 0
    assert "platform_fit" in resp.rationale
    assert "youtube" in resp.rationale["platform_fit"]
    assert len(resp.target_platforms) > 0
    assert len(resp.recommended_formats) > 0


@pytest.mark.asyncio
async def test_opportunity_status_workflow_and_crud(db_session: AsyncSession, sample_anime_and_character):
    """Test opportunity lifecycle transitions and CRUD."""
    anime, character = sample_anime_and_character

    # Create manual opportunity
    create_input = ContentOpportunityCreate(
        topic="Solo Leveling Shadow Monarch Evolution",
        anime_id=anime.id,
        score=76.5,
        internal_interest=70.0,
        momentum=75.0,
        external_signals=80.0,
        search_interest=72.0,
        content_gap=85.0,
        freshness=80.0,
        status="discovered",
        target_platforms=["youtube", "shorts"],
        recommended_formats=["deep_dive_script"],
    )
    created = await create_opportunity(db_session, create_input)
    assert created.id is not None
    assert created.topic == "Solo Leveling Shadow Monarch Evolution"
    assert created.status == "discovered"

    # Status updates
    saved = await update_opportunity_status(db_session, created.id, "saved")
    assert saved.status == "saved"

    generating = await update_opportunity_status(db_session, created.id, "generating")
    assert generating.status == "generating"

    completed = await update_opportunity_status(db_session, created.id, "completed")
    assert completed.status == "completed"

    # Filter query
    items, total = await list_opportunities(
        db_session,
        ContentOpportunityFilter(status="completed", limit=10),
    )
    assert total >= 1
    assert any(item.id == created.id for item in items)

    # Delete
    deleted = await delete_opportunity(db_session, created.id)
    assert deleted is True

    # Confirm non-existence
    assert await get_opportunity_by_id(db_session, created.id) is None


@pytest.mark.asyncio
async def test_character_opportunity_and_search_matching(db_session: AsyncSession, sample_anime_and_character):
    """Test character-level opportunity scoring and search matching."""
    anime, character = sample_anime_and_character

    # Add targeted character search
    db_session.add(
        SearchTelemetry(
            query=character.name_full.lower(),
            result_count=0,
            searched_at=datetime.utcnow(),
        )
    )
    await db_session.commit()

    opportunities = await discover_opportunities(db_session, limit=20, force_refresh=True)

    # Verify character opportunity was generated
    char_opp = next(
        (o for o in opportunities if o.character_id == character.id),
        None,
    )
    assert char_opp is not None
    assert "Frieren" in char_opp.topic
    assert char_opp.search_interest >= 25.0

    # Test filtering by platform
    items, total = await list_opportunities(
        db_session,
        ContentOpportunityFilter(platform="youtube", limit=10),
    )
    assert total > 0
    assert all("youtube" in (item.target_platforms_json or "") for item in items)

    # Test ordering by momentum
    ordered_items, _ = await list_opportunities(
        db_session,
        ContentOpportunityFilter(order_by="momentum", order_desc=True, limit=5),
    )
    assert len(ordered_items) > 1
    assert ordered_items[0].momentum >= ordered_items[1].momentum


@pytest.mark.asyncio
async def test_content_gap_diminishing_returns(db_session: AsyncSession, sample_anime_and_character):
    """Test that creating content items for an anime reduces the content gap signal."""
    anime, character = sample_anime_and_character

    # Initial discovery
    initial_opps = await discover_opportunities(db_session, limit=60, force_refresh=True)
    frieren_initial = next((o for o in initial_opps if o.anime_id == anime.id and o.character_id is None), None)
    assert frieren_initial is not None
    initial_gap = frieren_initial.content_gap

    # Create generated content items for this anime
    for i in range(4):
        item = GeneratedContentItem(
            title=f"Coverage Piece #{i}",
            platform="youtube",
            format="deep_dive_script",
            topic="Frieren Coverage",
            anime_id=anime.id,
            status="published",
            version=1,
        )
        db_session.add(item)
    await db_session.commit()

    # Discover again
    refreshed_opps = await discover_opportunities(db_session, limit=60, force_refresh=True)
    frieren_refreshed = next((o for o in refreshed_opps if o.anime_id == anime.id and o.character_id is None), None)
    assert frieren_refreshed is not None

    # Content gap should be significantly lower due to existing coverage
    assert frieren_refreshed.content_gap < initial_gap

