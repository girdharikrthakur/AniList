import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_anitrack_rating_flow():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        # 1. Create a test anime and two users in DB
        async with async_session_factory() as db:
            user1 = User(
                email=f"rater1_{uid}@anitrack.com",
                username=f"rater1_{uid}",
                role="user",
                is_active=True,
            )
            user2 = User(
                email=f"rater2_{uid}@anitrack.com",
                username=f"rater2_{uid}",
                role="user",
                is_active=True,
            )
            anime = Anime(
                title_romaji=f"Rated Anime {uid}",
                title_english=f"Rated Anime {uid}",
                format="TV",
                status="FINISHED",
                avg_score=8.5,
            )
            db.add(user1)
            db.add(user2)
            db.add(anime)
            await db.commit()
            await db.refresh(user1)
            await db.refresh(user2)
            await db.refresh(anime)

            user1_id = user1.id
            user2_id = user2.id
            anime_id = anime.id

            token1 = create_access_token({"sub": str(user1_id), "role": "user"})
            token2 = create_access_token({"sub": str(user2_id), "role": "user"})

        headers1 = {"Authorization": f"Bearer {token1}"}
        headers2 = {"Authorization": f"Bearer {token2}"}

        # 2. Guest checks rating -> no ratings yet
        res_guest = await client.get(f"/api/v1/anime/{anime_id}/anitrack-rating")
        assert res_guest.status_code == 200
        data = res_guest.json()
        assert data["anime_id"] == anime_id
        assert data["anitrack_rating"] is None
        assert data["total_ratings"] == 0
        assert data["user_rating"] is None

        # 3. Guest tries to rate -> 401 Unauthorized
        res_unauth = await client.post(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            json={"rating": 9},
        )
        assert res_unauth.status_code == 401

        # 4. User 1 rates 9 stars
        res_rate1 = await client.post(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            json={"rating": 9},
            headers=headers1,
        )
        assert res_rate1.status_code == 200
        d1 = res_rate1.json()
        assert d1["user_rating"] == 9
        assert d1["anitrack_rating"] == 9.0
        assert d1["total_ratings"] == 1

        # 5. User 2 rates 7 stars
        res_rate2 = await client.post(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            json={"rating": 7},
            headers=headers2,
        )
        assert res_rate2.status_code == 200
        d2 = res_rate2.json()
        assert d2["user_rating"] == 7
        assert d2["anitrack_rating"] == 8.0  # (9 + 7) / 2 = 8.0
        assert d2["total_ratings"] == 2

        # 6. Guest gets rating -> returns average 8.0 with user_rating None
        res_guest2 = await client.get(f"/api/v1/anime/{anime_id}/anitrack-rating")
        assert res_guest2.status_code == 200
        assert res_guest2.json()["anitrack_rating"] == 8.0
        assert res_guest2.json()["total_ratings"] == 2
        assert res_guest2.json()["user_rating"] is None

        # 7. User 1 checks rating -> returns average 8.0 with user_rating 9
        res_u1 = await client.get(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            headers=headers1,
        )
        assert res_u1.status_code == 200
        assert res_u1.json()["anitrack_rating"] == 8.0
        assert res_u1.json()["user_rating"] == 9

        # 8. User 1 updates rating to 10
        res_update = await client.post(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            json={"rating": 10},
            headers=headers1,
        )
        assert res_update.status_code == 200
        assert res_update.json()["user_rating"] == 10
        assert res_update.json()["anitrack_rating"] == 8.5  # (10 + 7) / 2 = 8.5
        assert res_update.json()["total_ratings"] == 2

        # 9. Invalid rating (> 10 or < 1) -> 422
        res_invalid = await client.post(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            json={"rating": 12},
            headers=headers1,
        )
        assert res_invalid.status_code == 422

        # 10. User 1 deletes their rating
        res_del = await client.delete(
            f"/api/v1/anime/{anime_id}/anitrack-rating",
            headers=headers1,
        )
        assert res_del.status_code == 200
        assert res_del.json()["user_rating"] is None
        assert res_del.json()["anitrack_rating"] == 7.0  # Only user 2's 7 remains
        assert res_del.json()["total_ratings"] == 1
