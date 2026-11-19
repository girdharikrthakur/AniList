import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime, AnimeGenre
from app.models.character import Character
from app.models.user import User


@pytest.mark.asyncio
async def test_comprehensive_analytics_modules_end_to_end():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            admin_user = User(
                email=f"superadmin_{uid}@anitrack.com",
                username=f"superadmin_{uid}",
                role="admin",
                is_active=True,
            )
            test_anime = Anime(
                title_romaji=f"Telemetry Hero {uid}",
                title_english=f"Telemetry Hero {uid}",
                format="TV",
                status="FINISHED",
                episodes=12,
                season="FALL",
                season_year=2024,
                avg_score=8.5,
                popularity=30000,
                trending=600,
                source="custom",
                is_custom=True,
            )
            test_anime.genres = [AnimeGenre(genre="Action"), AnimeGenre(genre="Sci-Fi")]
            db.add_all([admin_user, test_anime])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(test_anime)

            char = Character(
                anime_id=test_anime.id,
                name_full=f"Protagonist {uid}",
                role="MAIN",
            )
            db.add(char)
            await db.commit()
            await db.refresh(char)

        token = create_access_token({"sub": str(admin_user.id), "role": "admin"})
        auth_headers = {"Authorization": f"Bearer {token}"}

        # 1. Ingest batched events with new unified schema fields
        sess_id = f"sess_test_{uid}"
        batch_payload = {
            "session_id": sess_id,
            "device_id": f"dev_{uid}",
            "anonymous_id": f"anon_{uid}",
            "os": "windows",
            "app_version": "2.0.0",
            "events": [
                {
                    "event_version": "1.0",
                    "event_name": "page.viewed",
                    "category": "navigation",
                    "screen": "/discover",
                    "referrer_route": "/",
                    "duration_ms": 1200,
                },
                {
                    "event_version": "1.0",
                    "event_name": "anime.searched",
                    "category": "search",
                    "screen": "/search",
                    "value": 5,
                    "properties": {"query": "frieren", "result_count": 5, "has_filters": True},
                },
                {
                    "event_version": "1.0",
                    "event_name": "anime.search.no_results",
                    "category": "search",
                    "screen": "/search",
                    "value": 0,
                    "properties": {"query": "nonexistent anime title", "result_count": 0},
                },
                {
                    "event_version": "1.0",
                    "event_name": "anime.viewed",
                    "category": "discovery",
                    "screen": f"/anime/{test_anime.id}",
                    "anime_id": test_anime.id,
                    "entity_type": "anime",
                    "entity_id": str(test_anime.id),
                    "duration_ms": 15000,
                    "properties": {"surface": "catalog_shelf"},
                },
                {
                    "event_version": "1.0",
                    "event_name": "anime.character.viewed",
                    "category": "discovery",
                    "screen": f"/character/{char.id}",
                    "anime_id": test_anime.id,
                    "entity_type": "character",
                    "entity_id": str(char.id),
                },
                {
                    "event_version": "1.0",
                    "event_name": "anime.watchlist.added",
                    "category": "engagement",
                    "anime_id": test_anime.id,
                },
                {
                    "event_version": "1.0",
                    "event_name": "perf.web_vitals",
                    "category": "performance",
                    "properties": {"lcp_ms": 380.0, "fcp_ms": 140.0, "ttfb_ms": 65.0},
                },
                {
                    "event_version": "1.0",
                    "event_name": "image.load.failed",
                    "category": "diagnostics",
                    "properties": {"domain": "images.anitrack.internal", "anime_id": test_anime.id},
                },
                {
                    "event_version": "1.0",
                    "event_name": "error.captured",
                    "category": "error",
                    "properties": {"source": "anime_details_screen", "message": "Simulated image timeout error"},
                },
            ],
        }

        ingest_res = await client.post("/api/v1/analytics/events", json=batch_payload, headers=auth_headers)
        assert ingest_res.status_code == 202
        ingest_data = ingest_res.json()
        assert ingest_data["accepted"] == 9

        # Test Module 1: User Analytics Overview
        user_res = await client.get("/api/v1/admin/analytics/users?days=30", headers=auth_headers)
        assert user_res.status_code == 200
        u_data = user_res.json()
        assert u_data["total_users"] >= 1
        assert u_data["dau"] >= 1
        assert isinstance(u_data["daily_active_trend"], list)

        # Test Module 2: Anime Discovery Analytics
        disc_res = await client.get("/api/v1/admin/analytics/discovery?days=30", headers=auth_headers)
        assert disc_res.status_code == 200
        d_data = disc_res.json()
        assert d_data["total_anime_views"] >= 1
        assert len(d_data["most_viewed_anime"]) >= 1
        assert d_data["most_viewed_anime"][0]["anime_id"] == test_anime.id
        assert len(d_data["top_characters"]) >= 1

        # Test Module 3: Search Analytics
        search_res = await client.get("/api/v1/admin/analytics/search?days=30", headers=auth_headers)
        assert search_res.status_code == 200
        s_data = search_res.json()
        assert s_data["total_searches"] >= 1
        assert len(s_data["zero_result_queries"]) >= 1

        # Test Module 4: User Behaviour & Funnel
        beh_res = await client.get("/api/v1/admin/analytics/behaviour?days=30", headers=auth_headers)
        assert beh_res.status_code == 200
        b_data = beh_res.json()
        assert "interaction_breakdown" in b_data

        funnel_res = await client.get("/api/v1/admin/analytics/funnel?days=30", headers=auth_headers)
        assert funnel_res.status_code == 200
        f_data = funnel_res.json()
        assert len(f_data["stages"]) >= 3

        # Test Module 5: Interest Intelligence
        int_res = await client.get("/api/v1/admin/analytics/interests?days=30", headers=auth_headers)
        assert int_res.status_code == 200
        i_data = int_res.json()
        assert "top_affinity_genres" in i_data

        # Test Module 6: Device Telemetry
        dev_res = await client.get("/api/v1/admin/analytics/telemetry?days=30", headers=auth_headers)
        assert dev_res.status_code == 200
        dev_data = dev_res.json()
        assert "os_breakdown" in dev_data

        # Test Module 7: Performance Analytics
        perf_res = await client.get("/api/v1/admin/analytics/performance?days=30", headers=auth_headers)
        assert perf_res.status_code == 200
        p_data = perf_res.json()
        assert "web_vitals" in p_data
        assert "image_performance" in p_data
        assert p_data["image_performance"]["failed_image_loads"] >= 1

        # Test Module 8: Error Monitoring
        err_res = await client.get("/api/v1/admin/analytics/errors?days=30", headers=auth_headers)
        assert err_res.status_code == 200
        err_data = err_res.json()
        assert err_data["total_errors"] >= 1
        assert len(err_data["error_groups"]) >= 1
        assert any(g["source"] == "anime_details_screen" for g in err_data["error_groups"])

        # Test Module 9: Content Intelligence
        cont_res = await client.get("/api/v1/admin/analytics/content-intelligence", headers=auth_headers)
        assert cont_res.status_code == 200
        c_data = cont_res.json()
        assert c_data["total_anime"] >= 1
        assert "catalog_completeness_pct" in c_data

        # Test Module 10: Session Explorer
        sess_res = await client.get("/api/v1/admin/analytics/sessions?page=1&per_page=10", headers=auth_headers)
        assert sess_res.status_code == 200
        sess_data = sess_res.json()
        assert sess_data["total_sessions"] >= 1
        assert any(s["session_id"] == sess_id for s in sess_data["sessions"])

        # Test Module 11: Automated Insights Engine
        ins_res = await client.get("/api/v1/admin/analytics/automated-insights?days=30", headers=auth_headers)
        assert ins_res.status_code == 200
        ins_data = ins_res.json()
        assert "insights" in ins_data

        # Test Module 12 / Retention: Privacy Data Retention Purge
        purge_res = await client.post("/api/v1/admin/analytics/retention/purge?retention_days=90", headers=auth_headers)
        assert purge_res.status_code == 200
        purge_data = purge_res.json()
        assert purge_data["retention_days"] == 90
        assert "events_purged" in purge_data
        assert "search_queries_purged" in purge_data
        assert "cutoff_timestamp" in purge_data
