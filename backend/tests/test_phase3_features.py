import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.main import app
from app.models.user import User
from app.db.database import async_session_factory
from app.services.anime_service import AnimeService

MOCK_CYBER_ANIME = {
    "id": 99911,
    "idMal": 99911,
    "title": {"romaji": "Neo Cyberpunk 2099", "english": "Neo Cyberpunk 2099", "native": "ネオサイバー"},
    "description": "A high-stakes rainy lo-fi neon dystopian cyberpunk thriller with hackers and AI androids.",
    "coverImage": {"large": "https://example.com/cyber.jpg", "medium": "https://example.com/cyber_m.jpg"},
    "bannerImage": "https://example.com/cyber_banner.jpg",
    "status": "FINISHED",
    "format": "TV",
    "episodes": 12,
    "duration": 24,
    "season": "FALL",
    "seasonYear": 2024,
    "averageScore": 88,
    "popularity": 15000,
    "trending": 92,
    "genres": ["Sci-Fi", "Action"],
    "tags": [{"name": "Cyberpunk"}, {"name": "Dystopian"}, {"name": "Artificial Intelligence"}],
    "studios": {"nodes": [{"name": "Studio Trigger"}]},
}


@pytest.mark.asyncio
async def test_conversational_vibe_search():
    async with async_session_factory() as db:
        await AnimeService.upsert_from_anilist(db, MOCK_CYBER_ANIME)

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Search for cyberpunk mood vibe
        res = await client.post(
            "/api/v1/search/vibe",
            json={
                "vibe": "rainy lo-fi cyberpunk thriller with hackers",
                "mood_tags": ["dark", "neon"],
                "limit": 10,
            },
        )
        assert res.status_code == 200, res.text
        data = res.json()
        assert "cyberpunk" in data["interpreted_vibe"].lower()
        assert len(data["results"]) >= 1
        top_match = data["results"][0]
        assert top_match["match_score"] >= 70
        assert "Cyberpunk" in top_match["vibe_descriptor"]
        assert len(top_match["reasons"]) >= 1

        # 2. Search for cozy wholesome mood vibe
        res_cozy = await client.post(
            "/api/v1/search/vibe",
            json={
                "vibe": "wholesome coffee shop cozy slice of life",
                "mood_tags": ["cozy", "warm"],
                "limit": 5,
            },
        )
        assert res_cozy.status_code == 200
        cozy_data = res_cozy.json()
        assert len(cozy_data["results"]) >= 1


@pytest.mark.asyncio
async def test_admin_social_webhook_broadcast():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Test unauthenticated request is blocked
        unauth = await client.post(
            "/api/v1/admin/webhooks/broadcast",
            json={
                "title": "New Season Premiere",
                "message": "Frieren Episode 28 is now airing!",
                "test_mode": True,
            },
        )
        assert unauth.status_code in (401, 403)

        # 2. Authenticate as admin via DB & JWT token
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin_user = User(
                email=f"admin_bc_{uid}@anitrack.com",
                username=f"admin_bc_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)
            admin_token = create_access_token(
                {"sub": str(admin_user.id), "role": "super_admin"}
            )
        headers = {"Authorization": f"Bearer {admin_token}"}

        # 3. Test simulated broadcast in test mode
        res = await client.post(
            "/api/v1/admin/webhooks/broadcast",
            headers=headers,
            json={
                "title": "Special Premiere Announcement",
                "message": "Check out our latest seasonal anime spotlight!",
                "target_platforms": ["discord", "telegram"],
                "test_mode": True,
            },
        )
        assert res.status_code == 200, res.text
        data = res.json()
        assert data["success"] is True
        assert data["broadcast_id"].startswith("bc_")
        assert len(data["results"]) == 2
        for r in data["results"]:
            assert r["status"] == "simulated"
