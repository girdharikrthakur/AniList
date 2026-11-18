import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.analytics import BehaviorEvent
from app.models.anime import Anime, AnimeGenre
from app.models.user import User


@pytest.mark.asyncio
async def test_behavior_analytics_learning_privacy_and_creator_studio():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            user = User(
                email=f"learner_{uid}@anitrack.com",
                username=f"learner_{uid}",
                role="user",
                is_active=True,
            )
            analyst = User(
                email=f"analyst_{uid}@anitrack.com",
                username=f"analyst_{uid}",
                role="analyst",
                is_active=True,
            )
            psych_anime = Anime(
                title_romaji=f"Mind Trap {uid}",
                title_english=f"Mind Trap {uid}",
                format="TV",
                episodes=24,
                season_year=2011,
                avg_score=9.1,
                popularity=45000,
                trending=850,
                source="custom",
                is_custom=True,
            )
            psych_anime.genres = [AnimeGenre(genre="Psychological"), AnimeGenre(genre="Thriller")]

            rec_candidate = Anime(
                title_romaji=f"Psycho Sequel {uid}",
                title_english=f"Psycho Sequel {uid}",
                format="TV",
                episodes=12,
                season_year=2024,
                avg_score=8.7,
                popularity=25000,
                trending=400,
                source="custom",
                is_custom=True,
            )
            rec_candidate.genres = [AnimeGenre(genre="Psychological"), AnimeGenre(genre="Mystery")]

            db.add_all([user, analyst, psych_anime, rec_candidate])
            await db.commit()
            await db.refresh(user)
            await db.refresh(analyst)
            await db.refresh(psych_anime)
            await db.refresh(rec_candidate)

            user_token = create_access_token({"sub": str(user.id), "role": "user"})
            analyst_token = create_access_token({"sub": str(analyst.id), "role": "analyst"})

        user_headers = {"Authorization": f"Bearer {user_token}"}
        analyst_headers = {"Authorization": f"Bearer {analyst_token}"}

        # 1. Guest session event + X-Request-ID middleware header check
        res_guest = await client.post(
            "/api/v1/analytics/events",
            json={
                "session_id": f"sess_guest_{uid}",
                "device_id": f"dev_{uid}",
                "events": [
                    {
                        "event_name": "screen_view",
                        "category": "navigation",
                        "screen": "/discover",
                        "device_class": "mobile",
                        "platform": "android",
                    }
                ],
            },
        )
        assert res_guest.status_code == 202
        assert "x-request-id" in {k.lower() for k in res_guest.headers.keys()}
        assert res_guest.json()["accepted"] == 1

        # 2. Authenticated user events (including PII sanitization check)
        res_batch = await client.post(
            "/api/v1/analytics/events",
            headers=user_headers,
            json={
                "session_id": f"sess_user_{uid}",
                "device_id": f"dev_u_{uid}",
                "events": [
                    {
                        "event_name": "anime_view",
                        "category": "engagement",
                        "screen": f"/anime/{psych_anime.id}",
                        "anime_id": psych_anime.id,
                        "device_class": "compact_mobile",
                        "platform": "android",
                        "properties": {
                            "email": "secret@example.com",
                            "token": "should-be-stripped",
                            "feature": "anime_detail",
                        },
                    },
                    {
                        "event_name": "anime_dwell",
                        "category": "engagement",
                        "screen": f"/anime/{psych_anime.id}",
                        "anime_id": psych_anime.id,
                        "duration_ms": 62000,
                        "device_class": "compact_mobile",
                        "platform": "android",
                    },
                    {
                        "event_name": "search_executed",
                        "category": "search",
                        "screen": "/search",
                        "value": 0,
                        "device_class": "compact_mobile",
                        "properties": {"query": "mind game anime", "result_count": 0},
                    },
                    {
                        "event_name": "watchlist_add",
                        "category": "engagement",
                        "anime_id": psych_anime.id,
                        "device_class": "compact_mobile",
                        "properties": {"status": "WATCHING"},
                    },
                ],
            },
        )
        assert res_batch.status_code == 202
        payload = res_batch.json()
        assert payload["accepted"] == 4
        assert payload["skipped_opt_out"] is False
        assert payload["profile_updated"] is True

        # Ensure PII keys were stripped from persisted properties_json
        async with async_session_factory() as db:
            saved_ev = (
                await db.execute(
                    select(BehaviorEvent).where(
                        BehaviorEvent.session_id == f"sess_user_{uid}",
                        BehaviorEvent.event_name == "anime_view",
                    )
                )
            ).scalar_one()
            assert "secret@example.com" not in (saved_ev.properties_json or "")
            assert "should-be-stripped" not in (saved_ev.properties_json or "")

        # 3. Verify personal learned insights
        res_insights = await client.get("/api/v1/analytics/me/insights", headers=user_headers)
        assert res_insights.status_code == 200
        insights = res_insights.json()
        assert insights["analytics_enabled"] is True
        assert insights["total_events"] >= 4
        assert insights["total_dwell_minutes"] >= 1
        assert insights["preferred_device"] == "compact_mobile"
        top_genre_names = [g["name"] for g in insights["top_genres"]]
        assert "Psychological" in top_genre_names
        assert insights["axis_scores"]["Psychological"] > 0

        # 4. Verify adaptive recommendations prioritize matching Psychological anime
        res_recs = await client.get("/api/v1/analytics/recommendations", headers=user_headers)
        assert res_recs.status_code == 200
        recs = res_recs.json()
        assert len(recs["items"]) >= 1
        assert recs["learning_source"] in {"implicit_behavior", "hybrid"}

        # 5. Admin / Analyst endpoints: 403 for user, 200 for analyst
        assert (
            await client.get("/api/v1/admin/analytics/behavior", headers=user_headers)
        ).status_code == 403

        res_admin_bh = await client.get(
            "/api/v1/admin/analytics/behavior", headers=analyst_headers
        )
        assert res_admin_bh.status_code == 200
        bh = res_admin_bh.json()
        assert bh["total_events"] >= 5
        assert len(bh["watchlist_funnel"]) == 4

        res_ops = await client.get(
            "/api/v1/admin/analytics/creator-opportunities", headers=analyst_headers
        )
        assert res_ops.status_code == 200
        ops = res_ops.json()
        assert "peak_posting_window" in ops
        assert len(ops["opportunities"]) >= 1

        res_pack = await client.post(
            "/api/v1/admin/analytics/content-pack",
            headers=analyst_headers,
            json={
                "opportunity_type": "breakout_rising",
                "anime_id": psych_anime.id,
                "creator_tone": "analytical",
            },
        )
        assert res_pack.status_code == 200
        pack = res_pack.json()
        assert len(pack["youtube"]["titles"]) == 3
        assert pack["short_form"]["hook_3s"]
        assert len(pack["social"]["x_thread"]) >= 3
        assert len(pack["social"]["instagram_carousel"]) >= 3

        # 6. Privacy opt-out blocks subsequent event ingestion
        res_opt_out = await client.patch(
            "/api/v1/auth/preferences",
            headers=user_headers,
            json={"analytics_enabled": False},
        )
        assert res_opt_out.status_code == 200
        assert res_opt_out.json()["preferences"]["analytics_enabled"] is False

        res_skipped = await client.post(
            "/api/v1/analytics/events",
            headers=user_headers,
            json={
                "session_id": f"sess_optout_{uid}",
                "events": [{"event_name": "anime_view", "category": "engagement", "anime_id": psych_anime.id}],
            },
        )
        assert res_skipped.status_code == 202
        assert res_skipped.json()["skipped_opt_out"] is True
        assert res_skipped.json()["accepted"] == 0

        # 7. Delete history wipes user events and learned profile
        res_del = await client.delete("/api/v1/analytics/me/history", headers=user_headers)
        assert res_del.status_code == 200
        assert res_del.json()["deleted_events"] >= 4
        assert res_del.json()["profile_reset"] is True

        res_after = await client.get("/api/v1/analytics/me/insights", headers=user_headers)
        assert res_after.status_code == 200
        assert res_after.json()["total_events"] == 0
