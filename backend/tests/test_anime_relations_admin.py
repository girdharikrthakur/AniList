import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_custom_anime_with_relations_and_dates():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        async with async_session_factory() as db:
            admin_user = User(
                email=f"rel_admin_{uid}@anitrack.com",
                username=f"rel_admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        admin_headers = {"Authorization": f"Bearer {admin_token}"}

        # 1. Create custom anime with release dates and initial watch order relation
        create_payload = {
            "title_romaji": f"Steins;Gate Custom {uid}",
            "title_english": "Steins;Gate",
            "format": "TV",
            "status": "FINISHED",
            "season": "SPRING",
            "season_year": 2011,
            "start_date": "2011-04-06",
            "end_date": "2011-09-14",
            "episodes": 24,
            "duration": 24,
            "avg_score": 9.1,
            "relations": [
                {
                    "relation": "SEQUEL",
                    "title": "Steins;Gate 0",
                    "type": "TV",
                    "status": "FINISHED",
                    "season_year": 2018,
                    "episodes": 23,
                    "avg_score": 8.5,
                    "story_order_weight": 2,
                    "is_canon": True,
                }
            ],
            "manga_source_type": "Visual Novel",
            "manga_start_chapter": "All Endings",
        }

        res_create = await client.post("/api/v1/admin/anime", json=create_payload, headers=admin_headers)
        assert res_create.status_code == 201
        created = res_create.json()
        anime_id = created["id"]
        assert created["title_romaji"] == create_payload["title_romaji"]

        # 2. Verify detail endpoint returns start_date, end_date, relations, manga fields
        res_detail = await client.get(f"/api/v1/admin/anime/{anime_id}", headers=admin_headers)
        assert res_detail.status_code == 200
        detail = res_detail.json()
        assert detail["start_date"] == "2011-04-06"
        assert detail["end_date"] == "2011-09-14"
        assert detail["manga_source_type"] == "Visual Novel"
        assert len(detail["relations"]) == 1
        assert detail["relations"][0]["title"] == "Steins;Gate 0"
        assert detail["relations"][0]["is_canon"] is True
        assert detail["relations"][0]["story_order_weight"] == 2

        # 3. Add another relation via POST /api/v1/admin/anime/{anime_id}/relations
        new_rel_payload = {
            "relation": "SIDE_STORY",
            "title": "Steins;Gate: Egoistic Poriomania",
            "type": "SPECIAL",
            "status": "FINISHED",
            "season_year": 2012,
            "episodes": 1,
            "avg_score": 8.0,
            "story_order_weight": 1,
            "is_canon": False,
        }
        res_add_rel = await client.post(
            f"/api/v1/admin/anime/{anime_id}/relations",
            json=new_rel_payload,
            headers=admin_headers,
        )
        assert res_add_rel.status_code == 201
        rels = res_add_rel.json()
        assert len(rels) == 2
        assert rels[1]["title"] == "Steins;Gate: Egoistic Poriomania"
        assert rels[1]["is_canon"] is False

        # 4. Update the relation via PUT /api/v1/admin/anime/{anime_id}/relations/1
        update_rel_payload = {
            **new_rel_payload,
            "is_canon": True,
            "story_order_weight": 3,
        }
        res_update_rel = await client.put(
            f"/api/v1/admin/anime/{anime_id}/relations/1",
            json=update_rel_payload,
            headers=admin_headers,
        )
        assert res_update_rel.status_code == 200
        updated_rels = res_update_rel.json()
        assert updated_rels[1]["is_canon"] is True
        assert updated_rels[1]["story_order_weight"] == 3

        # 5. Delete relation via DELETE /api/v1/admin/anime/{anime_id}/relations/0
        res_del_rel = await client.delete(
            f"/api/v1/admin/anime/{anime_id}/relations/0",
            headers=admin_headers,
        )
        assert res_del_rel.status_code == 200
        remaining_rels = res_del_rel.json()
        assert len(remaining_rels) == 1
        assert remaining_rels[0]["title"] == "Steins;Gate: Egoistic Poriomania"
