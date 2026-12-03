import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_anime_compare_endpoint():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            a1 = Anime(
                title_romaji=f"Attack on Titan {uid}",
                title_english="Attack on Titan",
                avg_score=90.0,
                popularity=450000,
                episodes=25,
                duration=24,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            a2 = Anime(
                title_romaji=f"Vinland Saga {uid}",
                title_english="Vinland Saga",
                avg_score=88.0,
                popularity=320000,
                episodes=24,
                duration=24,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            db.add_all([a1, a2])
            await db.commit()
            await db.refresh(a1)
            await db.refresh(a2)
            id1, id2 = a1.id, a2.id

        resp = await client.get(f"/api/v1/anime/compare?id1={id1}&id2={id2}")
        assert resp.status_code == 200
        data = resp.json()
        assert data["anime1"]["id"] == id1
        assert data["anime2"]["id"] == id2
        assert data["score_winner_id"] == id1
        assert data["popularity_winner_id"] == id1
        assert "Attack on Titan" in data["verdict"]


@pytest.mark.asyncio
async def test_tournaments_and_voting_flow():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"voter_{uid}@anitrack.com",
                username=f"voter_{uid}",
                role="user",
                is_active=True,
            )
            admin = User(
                email=f"p2admin_{uid}@anitrack.com",
                username=f"p2admin_{uid}",
                role="admin",
                is_active=True,
            )
            contenders = [
                Anime(
                    title_romaji=f"VoteBracket {i} {uid}",
                    title_english=f"VoteBracket {i}",
                    avg_score=80.0 + i,
                    popularity=20000 + i,
                    status="FINISHED",
                    format="TV",
                    is_custom=True,
                )
                for i in range(4)
            ]
            db.add_all([user, admin, *contenders])
            await db.commit()
            for obj in [user, admin, *contenders]:
                await db.refresh(obj)
            token = create_access_token({"sub": str(user.id), "role": "user"})
            admin_token = create_access_token({"sub": str(admin.id), "role": "admin"})
            auth_headers = {"Authorization": f"Bearer {token}"}
            admin_headers = {"Authorization": f"Bearer {admin_token}"}
            contender_ids = [a.id for a in contenders]

        # 1. Admin creates tournament; regular user is denied
        denied_resp = await client.post(
            "/api/v1/community/tournaments",
            headers=auth_headers,
            json={
                "title": f"Phase 2 Bracket {uid}",
                "season": "SPRING",
                "year": 2026,
                "status": "active",
                "anime_ids": contender_ids,
            },
        )
        assert denied_resp.status_code == 403

        created_resp = await client.post(
            "/api/v1/admin/tournaments",
            headers=admin_headers,
            json={
                "title": f"Phase 2 Bracket {uid}",
                "season": "SPRING",
                "year": 2026,
                "status": "active",
                "anime_ids": contender_ids,
            },
        )
        assert created_resp.status_code == 201, created_resp.text
        t_data = created_resp.json()
        tid = t_data["id"]
        assert t_data["status"] == "active"
        assert len(t_data["matchups"]) == 3

        first_matchup = t_data["matchups"][0]
        matchup_id = first_matchup["id"]
        voted_anime = first_matchup["competitor1"]["anime_id"]

        # 2. Vote in matchup
        vote_payload = {
            "tournament_id": tid,
            "matchup_id": matchup_id,
            "anime_id": voted_anime,
        }
        vote_resp = await client.post(
            "/api/v1/community/tournaments/matchups/vote",
            headers=auth_headers,
            json=vote_payload,
        )
        assert vote_resp.status_code == 200
        assert vote_resp.json()["status"] == "voted"

        # 3. Verify user vote reflected
        after_resp = await client.get(
            f"/api/v1/community/tournaments/current?tournament_id={tid}",
            headers=auth_headers,
        )
        after_data = after_resp.json()
        target_m = next(m for m in after_data["matchups"] if m["id"] == matchup_id)
        assert target_m["user_voted_id"] == voted_anime

        # Cleanup
        del_resp = await client.delete(f"/api/v1/admin/tournaments/{tid}", headers=admin_headers)
        assert del_resp.status_code in (200, 204)


@pytest.mark.asyncio
async def test_community_tier_lists_flow():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"ranker_{uid}@anitrack.com",
                username=f"ranker_{uid}",
                role="user",
                is_active=True,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)
            token = create_access_token({"sub": str(user.id), "role": "user"})
            auth_headers = {"Authorization": f"Bearer {token}"}

        # 1. List existing tier lists
        list_resp = await client.get("/api/v1/community/tier-lists")
        assert list_resp.status_code == 200
        assert isinstance(list_resp.json(), list)

        # 2. Create tier list
        create_payload = {
            "title": f"My 2024 Tier List {uid}",
            "description": "Ranked based on plot depth and animation",
            "rows": [
                {"tier": "S", "anime_ids": [101, 102]},
                {"tier": "A", "anime_ids": [103]},
            ],
        }
        create_resp = await client.post(
            "/api/v1/community/tier-lists",
            headers=auth_headers,
            json=create_payload,
        )
        assert create_resp.status_code == 200
        created = create_resp.json()
        assert created["title"] == create_payload["title"]
        assert created["user_handle"] == user.username
        assert len(created["rows"]) == 2
