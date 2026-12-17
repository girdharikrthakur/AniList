"""Phase 7 Gate Verification Tests:
1. ORM N+1 prevention (lazy="noload") & SQL query-count caps across feed, profile, rooms, watchlist stats, search.
2. LIKE/ILIKE wildcard escaping (%, _, \\) across search, community, tier-lists, mentions.
3. Aware UTC storage/comparison & unified Pydantic 'Z' JSON serialization without TypeErrors.
4. Batched notification dedupe, paginated tier-lists, and single-CASE bulk reorder.
5. Alembic upgrade -> downgrade -1 -> upgrade schema parity & index/partial-unique enforcement.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import uuid
from contextlib import contextmanager
from datetime import date, datetime, timezone
from pathlib import Path
from typing import List, Optional

import pytest
import sqlalchemy as sa
from httpx import ASGITransport, AsyncClient
from sqlalchemy import event, select
from sqlalchemy.exc import IntegrityError

from app.auth.jwt import create_access_token
from app.core.time_utils import ensure_utc, format_utc_iso, utc_now
from app.db.database import Base, async_session_factory
from app.db.query_utils import bulk_reorder_column, escape_like
from app.main import app
from app.models.admin import SystemSetting
from app.models.anime import Anime, AnimeImage
from app.models.audio_track import AnimeAudioTrack
from app.models.analytics import BehaviorEvent
from app.models.character import Character, VoiceActor
from app.models.community import (
    CommunityTierList,
    CommunityTierListInteraction,
    FeedPost,
    PostComment,
    PostInteraction,
    UserFollow,
    WatchPartyMessage,
    WatchPartyRoom,
)
from app.models.goblin import GoblinListEntry
from app.models.scrobble import ScrobbleProviderMapping
from app.models.user import User
from app.models.watchlist import Watchlist
from app.schemas.base import UtcBaseModel
from app.services.admin_service import AdminService
from app.services.analytics_service import AnalyticsService
from app.services.notification_service import NotificationService
from tests.conftest import test_engine


@contextmanager
def _capture_sql_queries() -> List[str]:
    """Capture SQL statements executed on the async test engine."""
    queries: List[str] = []

    def _before_execute(_conn, _cursor, statement, _parameters, _context, _executemany):
        queries.append(statement)

    sync_engine = test_engine.sync_engine
    event.listen(sync_engine, "before_cursor_execute", _before_execute)
    try:
        yield queries
    finally:
        event.remove(sync_engine, "before_cursor_execute", _before_execute)


@pytest.mark.asyncio
async def test_phase7_bounded_query_counts_and_noload():
    """Verify feed, profile, watch-party rooms, watchlist stats, and search avoid ORM cascades and N+1 loops."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        creator = User(
            email=f"p7_creator_{uid}@test.local",
            username=f"p7_creator_{uid}",
            display_name="Phase7 Creator",
            hashed_password="x",
            role="user",
            is_active=True,
            is_verified=True,
            profile_completed=True,
        )
        viewer = User(
            email=f"p7_viewer_{uid}@test.local",
            username=f"p7_viewer_{uid}",
            display_name="Phase7 Viewer",
            hashed_password="x",
            role="user",
            is_active=True,
            is_verified=True,
            profile_completed=True,
        )
        db.add_all([creator, viewer])
        await db.flush()

        anime = Anime(
            anilist_id=980000 + (uuid.uuid4().int % 90000),
            title_romaji=f"Phase7Gate ZeroCascade {uid}",
            title_english=f"Phase7Gate ZeroCascade {uid}",
            format="TV",
            status="RELEASING",
            episodes=12,
            avg_score=8.5,
            popularity=5000,
        )
        db.add(anime)
        await db.flush()

        # Attach child relations that previously caused cascade lazy="selectin" queries
        db.add_all(
            [
                AnimeAudioTrack(anime_id=anime.id, language="Japanese", verified_source="test"),
                AnimeAudioTrack(anime_id=anime.id, language="English", verified_source="test"),
                AnimeImage(anime_id=anime.id, image_url="https://example.com/1.jpg", image_type="backdrop"),
                Watchlist(user_id=creator.id, anime_id=anime.id, status="WATCHING", progress=3, score=9.0),
                Watchlist(user_id=viewer.id, anime_id=anime.id, status="COMPLETED", progress=12, score=8.0),
                UserFollow(follower_id=viewer.id, following_id=creator.id),
            ]
        )

        posts = []
        for idx in range(5):
            p = FeedPost(
                author_id=creator.id,
                post_type="social",
                status="published",
                body=f"Phase7 scale test post {idx} #phase7_{uid}",
                linked_anime_id=anime.id,
            )
            db.add(p)
            posts.append(p)
        await db.flush()

        for p in posts:
            db.add(PostInteraction(post_id=p.id, user_id=viewer.id, kind="like"))
            db.add(PostComment(post_id=p.id, author_id=viewer.id, body="Great analysis!", linked_anime_id=anime.id))

        room_id = f"wp_{uid}"
        room = WatchPartyRoom(
            id=room_id,
            host_user_id=creator.id,
            host_handle=creator.username,
            anime_id=anime.id,
            anime_title=anime.title_romaji,
            room_title=f"Phase7 Room {uid}",
            episode_number=1,
        )
        db.add(room)
        await db.flush()

        # Seed >200 WatchPartyMessage rows to confirm bounded slice
        db.add_all(
            [
                WatchPartyMessage(
                    id=f"wpm_{uid}_{i}",
                    room_id=room_id,
                    user_id=viewer.id,
                    user_handle=viewer.username,
                    timestamp_seconds=i,
                    message=f"chat msg {i}",
                    linked_anime_id=anime.id if i % 10 == 0 else None,
                )
                for i in range(215)
            ]
        )
        await db.commit()

        viewer_tok = create_access_token(data={"sub": str(viewer.id)})
        headers = {"Authorization": f"Bearer {viewer_tok}"}
        creator_username = creator.username
        anime_title = anime.title_romaji

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        with _capture_sql_queries() as q_feed:
            res_feed = await client.get("/api/v1/community/posts?post_type=social&page=1&per_page=10", headers=headers)
        assert res_feed.status_code == 200, res_feed.text
        assert len(q_feed) <= 18, f"Feed query count too high ({len(q_feed)}): {q_feed}"
        assert not any("anime_images" in q.lower() for q in q_feed)
        assert not any("anime_audio_tracks" in q.lower() for q in q_feed)

        with _capture_sql_queries() as q_profile:
            res_prof = await client.get(f"/api/v1/community/profiles/{creator_username}", headers=headers)
        assert res_prof.status_code == 200, res_prof.text
        assert len(q_profile) <= 18, f"Profile query count too high ({len(q_profile)}): {q_profile}"

        with _capture_sql_queries() as q_rooms:
            res_rooms = await client.get("/api/v1/community/watch-party/rooms", headers=headers)
        assert res_rooms.status_code == 200, res_rooms.text
        assert len(q_rooms) <= 14, f"WatchParty rooms query count too high ({len(q_rooms)}): {q_rooms}"
        target_room = next((r for r in res_rooms.json() if r["id"] == room_id), None)
        assert target_room is not None
        assert len(target_room["messages"]) == 200
        assert not any("anime_images" in q.lower() for q in q_rooms)

        with _capture_sql_queries() as q_stats:
            res_stats = await client.get("/api/v1/watchlist/stats", headers=headers)
        assert res_stats.status_code == 200, res_stats.text
        assert len(q_stats) <= 8, f"Watchlist stats query count too high ({len(q_stats)}): {q_stats}"
        assert not any("anime_images" in q.lower() or "anime_audio_tracks" in q.lower() for q in q_stats)

        with _capture_sql_queries() as q_search:
            res_search = await client.get(f"/api/v1/search?q={anime_title.split()[0]}&per_page=10", headers=headers)
        assert res_search.status_code == 200, res_search.text
        assert len(q_search) <= 16, f"Search query count too high ({len(q_search)}): {q_search}"


@pytest.mark.asyncio
async def test_phase7_like_wildcard_escape_safety():
    """Verify %, _, and \\ in query filters match literally instead of acting as SQL LIKE wildcards."""
    assert escape_like("100%_test\\path") == "100\\%\\_test\\\\path"

    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        u = User(
            email=f"like_{uid}@test.local",
            username=f"like_pct_{uid}",
            display_name="Like Escape User",
            hashed_password="x",
            role="user",
            is_active=True,
            is_verified=True,
            profile_completed=True,
        )
        u_decoy = User(
            email=f"likex_{uid}@test.local",
            username=f"likeApctX{uid}",
            display_name="Decoy",
            hashed_password="x",
            role="user",
            is_active=True,
            is_verified=True,
            profile_completed=True,
        )
        db.add_all([u, u_decoy])
        await db.flush()

        a_lit = Anime(
            anilist_id=970000 + (uuid.uuid4().int % 90000),
            title_romaji=f"Percent_100%_{uid}",
            title_english=f"Percent_100%_{uid}",
            format="TV",
            status="FINISHED",
            popularity=100,
        )
        a_decoy = Anime(
            anilist_id=971000 + (uuid.uuid4().int % 80000),
            title_romaji=f"CompletelyRegular_{uid}",
            title_english=f"CompletelyRegular_{uid}",
            format="TV",
            status="FINISHED",
            popularity=999,
        )
        db.add_all([a_lit, a_decoy])
        await db.flush()

        p_lit = FeedPost(
            author_id=u.id,
            post_type="social",
            status="published",
            body=f"Literal 77%_tag {uid}",
        )
        p_decoy = FeedPost(
            author_id=u.id,
            post_type="social",
            status="published",
            body=f"Plain normal post {uid}",
        )
        t_lit = CommunityTierList(
            id=f"tl_lit_{uid}",
            user_id=u.id,
            user_handle=u.username,
            title=f"Tier 88%_Literal {uid}",
            visibility="public",
            rows_json="[]",
        )
        t_decoy = CommunityTierList(
            id=f"tl_dec_{uid}",
            user_id=u.id,
            user_handle=u.username,
            title=f"Tier Normal {uid}",
            visibility="public",
            rows_json="[]",
        )
        db.add_all([p_lit, p_decoy, t_lit, t_decoy])
        await db.commit()
        tok = create_access_token(data={"sub": str(u.id)})
        headers = {"Authorization": f"Bearer {tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res_posts = await client.get("/api/v1/community/posts", params={"post_type": "social", "q": "77%_tag"}, headers=headers)
        assert res_posts.status_code == 200
        bodies = [p["excerpt"] for p in res_posts.json()["items"]]
        assert any(f"Literal 77%_tag {uid}" in b for b in bodies)
        assert not any(f"Plain normal post {uid}" in b for b in bodies)

        res_tiers = await client.get("/api/v1/community/tier-lists", params={"scope": "community", "q": "88%_Literal"}, headers=headers)
        assert res_tiers.status_code == 200
        titles = [t["title"] for t in res_tiers.json()]
        assert f"Tier 88%_Literal {uid}" in titles
        assert f"Tier Normal {uid}" not in titles

        res_mentions = await client.get("/api/v1/community/mentions/suggest", params={"q": "like_pct_"}, headers=headers)
        assert res_mentions.status_code == 200
        handles = [m["username"] for m in res_mentions.json()["items"]]
        assert f"like_pct_{uid}" in handles
        assert f"likeApctX{uid}" not in handles

        res_search = await client.get("/api/v1/search", params={"q": "100%_"}, headers=headers)
        assert res_search.status_code == 200
        found_titles = [item["title_romaji"] for item in res_search.json()["items"]]
        assert not any(f"CompletelyRegular_{uid}" == t for t in found_titles)


@pytest.mark.asyncio
async def test_phase7_aware_utc_and_json_z_serialization():
    """Verify aware UTC storage/comparisons, UtcBaseModel 'Z' formatting, and zero naive/aware TypeErrors."""
    now = utc_now()
    assert now.tzinfo == timezone.utc
    assert ensure_utc(datetime(2026, 5, 1, 12, 0, 0)).tzinfo == timezone.utc
    assert format_utc_iso(datetime(2026, 5, 1, 12, 0, 0)) == "2026-05-01T12:00:00Z"

    class _Nested(UtcBaseModel):
        at: datetime
        day: date

    class _Outer(UtcBaseModel):
        created_at: datetime
        opt_at: Optional[datetime] = None
        items: List[_Nested]
        timestamps: List[datetime]
        label: str

    payload = _Outer(
        created_at=datetime(2026, 6, 1, 8, 30, 0),
        opt_at=None,
        items=[_Nested(at=now, day=date(2026, 6, 1))],
        timestamps=[datetime(2026, 6, 2, 0, 0, 0)],
        label="utc-check",
    ).model_dump(mode="json")

    assert payload["created_at"].endswith("Z")
    assert payload["opt_at"] is None
    assert payload["items"][0]["at"].endswith("Z")
    assert payload["items"][0]["day"] == "2026-06-01"
    assert payload["timestamps"][0].endswith("Z")

    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        u = User(
            email=f"utc_{uid}@test.local",
            username=f"utc_{uid}",
            hashed_password="x",
            role="admin",
            is_active=True,
            is_verified=True,
            profile_completed=True,
        )
        db.add(u)
        setting = SystemSetting(
            key=f"p7_utc_flag_{uid}",
            value_json="true",
            updated_by="pytest",
        )
        db.add(setting)
        await db.flush()
        db.add(
            BehaviorEvent(
                user_id=u.id,
                session_id=f"sess_{uid}",
                event_name="anime_view",
                category="engagement",
                device_class="desktop",
                created_at=utc_now(),
            )
        )
        await db.commit()
        await db.refresh(u)
        assert u.created_at.tzinfo == timezone.utc

        # Regression checks for previous naive vs aware crashes
        flags_resp = await AdminService.get_public_flags(db)
        assert flags_resp.updated_at.tzinfo is not None

        summary = await AnalyticsService._compute_platform_behavior_analytics(db, window_days=7)
        assert summary.total_events >= 1

        tok = create_access_token(data={"sub": str(u.id)})
        headers = {"Authorization": f"Bearer {tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        me_res = await client.get("/api/v1/auth/me", headers=headers)
        assert me_res.status_code == 200
        assert me_res.json()["created_at"].endswith("Z")


@pytest.mark.asyncio
async def test_phase7_batching_sql_pagination_and_bulk_reorder():
    """Verify batched notification inserts, tier-list SQL limit/offset pagination, and single-CASE reorder."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        users = []
        for i in range(4):
            u = User(
                email=f"p7b_{uid}_{i}@test.local",
                username=f"p7b_{uid}_{i}",
                hashed_password="x",
                role="user",
                is_active=True,
                is_verified=True,
                profile_completed=True,
            )
            db.add(u)
            users.append(u)
        await db.flush()

        # Pre-seed duplicate for user[0] and insert batch with duplicate key inside payloads
        first_count = await NotificationService._bulk_create_notifications_if_new(
            db,
            [
                {
                    "user_id": users[0].id,
                    "category": "system",
                    "title": "Pre",
                    "body": "Pre body",
                    "dedupe_key": f"p7_{uid}_0",
                }
            ],
        )
        assert first_count == 1
        second_count = await NotificationService._bulk_create_notifications_if_new(
            db,
            [
                {
                    "user_id": users[0].id,
                    "category": "system",
                    "title": "Dup existing",
                    "body": "Dup",
                    "dedupe_key": f"p7_{uid}_0",
                },
                {
                    "user_id": users[1].id,
                    "category": "system",
                    "title": "New 1",
                    "body": "Body 1",
                    "dedupe_key": f"p7_{uid}_1",
                },
                {
                    "user_id": users[1].id,
                    "category": "system",
                    "title": "Dup in batch",
                    "body": "Dup",
                    "dedupe_key": f"p7_{uid}_1",
                },
                {
                    "user_id": users[2].id,
                    "category": "system",
                    "title": "New 2",
                    "body": "Body 2",
                    "dedupe_key": f"p7_{uid}_2",
                },
            ],
        )
        assert second_count == 2

        # Seed 4 tier lists owned by users[0], bookmark 3 of them
        tiers = []
        for idx in range(4):
            t = CommunityTierList(
                id=f"p7_tl_{uid}_{idx}",
                user_id=users[0].id,
                user_handle=users[0].username,
                title=f"PageTier {uid} #{idx}",
                visibility="public",
                rows_json="[]",
            )
            db.add(t)
            tiers.append(t)
        await db.flush()
        for t in tiers[:3]:
            db.add(CommunityTierListInteraction(tier_list_id=t.id, user_id=users[0].id, kind="bookmark"))

        # Seed GoblinListEntry rows for single-statement CASE reorder
        anime = Anime(
            anilist_id=960000 + (uuid.uuid4().int % 80000),
            title_romaji=f"Goblin Order {uid}",
            format="TV",
            status="FINISHED",
        )
        db.add(anime)
        await db.flush()

        g_entries = []
        for idx in range(3):
            g = GoblinListEntry(
                anime_id=anime.id,
                week_label=f"Week_{uid}",
                category="weekly_pick",
                priority=idx + 1,
                goblin_verdict=f"Verdict {idx}",
            )
            db.add(g)
            g_entries.append(g)
        await db.flush()

        reversed_ids = [g_entries[2].id, g_entries[0].id, g_entries[1].id]
        with _capture_sql_queries() as q_reorder:
            await bulk_reorder_column(db, GoblinListEntry, "priority", reversed_ids, start=10)
        assert len(q_reorder) == 1, f"Expected single CASE UPDATE, got {len(q_reorder)}"
        await db.commit()

        refreshed = (
            await db.execute(select(GoblinListEntry).where(GoblinListEntry.id.in_(reversed_ids)))
        ).scalars().all()
        prio_by_id = {row.id: row.priority for row in refreshed}
        assert prio_by_id[g_entries[2].id] == 10
        assert prio_by_id[g_entries[0].id] == 11
        assert prio_by_id[g_entries[1].id] == 12

        tok = create_access_token(data={"sub": str(users[0].id)})
        headers = {"Authorization": f"Bearer {tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        for scope_name in ("community", "mine", "bookmarked"):
            r_page = await client.get(
                "/api/v1/community/tier-lists",
                params={"scope": scope_name, "limit": 2, "offset": 1},
                headers=headers,
            )
            assert r_page.status_code == 200, r_page.text
            assert len(r_page.json()) <= 2


@pytest.mark.asyncio
async def test_phase7_alembic_roundtrip_indexes_and_constraints():
    """Verify clean Alembic upgrade/downgrade/upgrade parity, all Phase 7 indexes, and partial unique constraints."""
    backend_dir = Path(__file__).resolve().parents[1]
    with tempfile.NamedTemporaryFile(suffix=".db", delete=False) as tf:
        temp_db_path = Path(tf.name)

    try:
        async_url = f"sqlite+aiosqlite:///{temp_db_path.as_posix()}"
        sync_url = f"sqlite:///{temp_db_path.as_posix()}"
        env = dict(os.environ)
        env["DATABASE_URL"] = async_url
        env["APP_ENV"] = "test"

        for cmd_args in (["upgrade", "head"], ["downgrade", "-1"], ["upgrade", "head"]):
            proc = subprocess.run(
                [sys.executable, "-m", "alembic", *cmd_args],
                cwd=str(backend_dir),
                env=env,
                capture_output=True,
                text=True,
                timeout=60,
            )
            assert proc.returncode == 0, f"alembic {cmd_args} failed:\n{proc.stdout}\n{proc.stderr}"

        eng = sa.create_engine(sync_url)
        try:
            insp = sa.inspect(eng)
            db_tables = set(insp.get_table_names()) - {"alembic_version", "anime_fts"}
            meta_tables = set(Base.metadata.tables.keys())
            assert meta_tables - db_tables == set()

            for tname in sorted(meta_tables):
                db_cols = {c["name"] for c in insp.get_columns(tname)}
                meta_cols = {c.name for c in Base.metadata.tables[tname].columns}
                assert meta_cols - db_cols == set(), f"Missing cols on {tname}"
                db_idxs = {i["name"] for i in insp.get_indexes(tname)}
                meta_idxs = {i.name for i in Base.metadata.tables[tname].indexes}
                assert meta_idxs - db_idxs == set(), f"Missing idxs on {tname}"

            # Spot-check Phase 7 new composite indexes exist
            assert "ix_oauth_accounts_user_id" in {i["name"] for i in insp.get_indexes("oauth_accounts")}
            assert "ix_refresh_tokens_user_revoked_expires" in {i["name"] for i in insp.get_indexes("refresh_tokens")}
            assert "ix_feed_posts_author_status_created" in {i["name"] for i in insp.get_indexes("feed_posts")}
            assert "ix_user_notif_cat_created" in {i["name"] for i in insp.get_indexes("user_notifications")}
            assert "uq_scrobble_mapping_global_provider_series" in {
                i["name"] for i in insp.get_indexes("scrobble_provider_mappings")
            }
        finally:
            eng.dispose()
    finally:
        temp_db_path.unlink(missing_ok=True)

    # Verify partial unique constraint on ScrobbleProviderMapping (user_id IS NULL) & VoiceActor uniqueness in DB
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        u1 = User(email=f"sc1_{uid}@t.local", username=f"sc1_{uid}", hashed_password="x", role="user", is_active=True)
        u2 = User(email=f"sc2_{uid}@t.local", username=f"sc2_{uid}", hashed_password="x", role="user", is_active=True)
        anime = Anime(anilist_id=950000 + (uuid.uuid4().int % 80000), title_romaji=f"Scrob {uid}", format="TV")
        db.add_all([u1, u2, anime])
        await db.flush()
        anime_id = anime.id

        # Different users can map the same global series slug independently
        db.add_all(
            [
                ScrobbleProviderMapping(
                    user_id=u1.id, provider="crunchyroll", provider_series_id=f"slug-{uid}", anime_id=anime_id
                ),
                ScrobbleProviderMapping(
                    user_id=u2.id, provider="crunchyroll", provider_series_id=f"slug-{uid}", anime_id=anime_id
                ),
                ScrobbleProviderMapping(
                    user_id=None, provider="crunchyroll", provider_series_id=f"slug-{uid}", anime_id=anime_id
                ),
            ]
        )
        await db.commit()

        # Second global mapping (user_id IS NULL) with same (provider, provider_series_id) MUST fail
        db.add(
            ScrobbleProviderMapping(
                user_id=None, provider="crunchyroll", provider_series_id=f"slug-{uid}", anime_id=anime_id
            )
        )
        with pytest.raises(IntegrityError):
            await db.commit()
        await db.rollback()

        # VoiceActor uniqueness per (character_id, name_full, language)
        ch = Character(anime_id=anime_id, name_full=f"Hero {uid}")
        db.add(ch)
        await db.flush()
        db.add(VoiceActor(character_id=ch.id, name_full=f"VA {uid}", language="Japanese"))
        await db.commit()
        db.add(VoiceActor(character_id=ch.id, name_full=f"VA {uid}", language="Japanese"))
        with pytest.raises(IntegrityError):
            await db.commit()
        await db.rollback()
