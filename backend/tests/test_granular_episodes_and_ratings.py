import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.episode import Episode
from app.models.user import User


@pytest.mark.asyncio
async def test_episode_rating_upsert_and_bounds():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"user_{uid}@anitrack.com",
            username=f"user_{uid}",
            role="user",
            is_active=True,
        )
        db.add(user)
        anime = Anime(
            title_romaji=f"Anime {uid}",
            title_english=f"Anime {uid}",
            episodes=12,
            duration=24,
            status="FINISHED",
            format="TV",
            is_custom=True,
        )
        db.add(anime)
        await db.commit()
        await db.refresh(user)
        await db.refresh(anime)

        ep1 = Episode(
            anime_id=anime.id,
            number=1,
            title="Premiere",
            is_filler=False,
            is_recap=False,
        )
        db.add(ep1)
        await db.commit()

        token = create_access_token({"sub": str(user.id), "role": "user"})
        headers = {"Authorization": f"Bearer {token}"}

    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        # 1. Successful episode rating upsert (8.5)
        res = await client.put(
            f"/api/v1/anime/{anime.id}/episodes/1/rating",
            headers=headers,
            json={"rating": 8.5},
        )
        assert res.status_code == 200, res.text
        data = res.json()
        assert data["episode_number"] == 1
        assert data["rating"] == 8.5
        assert data["note_text"] == ""

        # 2. Rating update to 9.5
        update_res = await client.put(
            f"/api/v1/anime/{anime.id}/episodes/1/rating",
            headers=headers,
            json={"rating": 9.5},
        )
        assert update_res.status_code == 200
        assert update_res.json()["rating"] == 9.5

        # 3. Validation bounds: rating below 1.0 must fail with 422
        low_res = await client.put(
            f"/api/v1/anime/{anime.id}/episodes/1/rating",
            headers=headers,
            json={"rating": 0.5},
        )
        assert low_res.status_code == 422

        # 4. Validation bounds: rating above 10.0 must fail with 422
        high_res = await client.put(
            f"/api/v1/anime/{anime.id}/episodes/1/rating",
            headers=headers,
            json={"rating": 10.5},
        )
        assert high_res.status_code == 422

        # 5. Verify notes listing reflects the rating
        list_res = await client.get(
            f"/api/v1/anime/{anime.id}/episodes/notes",
            headers=headers,
        )
        assert list_res.status_code == 200
        notes = list_res.json()
        assert len(notes) >= 1
        ep_entry = next(n for n in notes if n["episode_number"] == 1)
        assert ep_entry["rating"] == 9.5
