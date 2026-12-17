import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.character import Character, VoiceActor
from app.models.user import User


@pytest.mark.asyncio
async def test_admin_access_and_custom_anime_flow():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        # 1. Create a super_admin user, moderator user, and normal user
        async with async_session_factory() as db:
            admin_user = User(
                email=f"admin_{uid}@anitrack.com",
                username=f"admin_{uid}",
                role="super_admin",
                is_active=True,
            )
            mod_user = User(
                email=f"mod_{uid}@anitrack.com",
                username=f"mod_{uid}",
                role="moderator",
                is_active=True,
            )
            normal_user = User(
                email=f"user_{uid}@anitrack.com",
                username=f"norm_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([admin_user, mod_user, normal_user])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(mod_user)
            await db.refresh(normal_user)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})
            mod_token = create_access_token({"sub": str(mod_user.id), "role": "moderator"})
            normal_token = create_access_token({"sub": str(normal_user.id), "role": "user"})

        admin_headers = {"Authorization": f"Bearer {admin_token}"}
        mod_headers = {"Authorization": f"Bearer {mod_token}"}
        normal_headers = {"Authorization": f"Bearer {normal_token}"}

        # 2. Normal user gets 403 Forbidden
        res_forbidden = await client.get("/api/v1/admin/dashboard", headers=normal_headers)
        assert res_forbidden.status_code == 403

        # 3. Super Admin gets 200 OK on Dashboard & Analytics Overview
        res_dash = await client.get("/api/v1/admin/dashboard", headers=admin_headers)
        assert res_dash.status_code == 200
        stats = res_dash.json()
        assert "total_anime" in stats
        assert "total_users" in stats
        assert "missing_cover_count" in stats

        res_analytics = await client.get("/api/v1/admin/analytics/overview", headers=admin_headers)
        assert res_analytics.status_code == 200
        analytics = res_analytics.json()
        assert len(analytics["daily_signups"]) == 14

        # 4. Admin creates custom anime
        custom_payload = {
            "title_romaji": f"My Indie Anime {uid}",
            "title_english": f"My Indie Anime {uid}",
            "description": "An original anime created directly from the dashboard.",
            "format": "OVA",
            "status": "FINISHED",
            "episodes": 3,
            "duration": 45,
            "season": "SUMMER",
            "season_year": 2024,
            "avg_score": 9.2,
            "genres": ["Sci-Fi", "Mystery"],
            "studios": ["Studio Trigger Test"],
        }
        res_create = await client.post("/api/v1/admin/anime", json=custom_payload, headers=admin_headers)
        assert res_create.status_code == 201
        created = res_create.json()
        assert created["is_custom"] is True
        assert created["source"] == "custom"
        anime_id = created["id"]

        # 5. Catalog List & PATCH Update
        res_list = await client.get(f"/api/v1/admin/anime?q={uid}&filter_by=custom", headers=admin_headers)
        assert res_list.status_code == 200
        assert res_list.json()["total"] >= 1

        res_patch = await client.patch(
            f"/api/v1/admin/anime/{anime_id}",
            json={"avg_score": 9.5, "genres": ["Sci-Fi", "Action"], "tags": ["Cyberpunk"]},
            headers=admin_headers,
        )
        assert res_patch.status_code == 200
        patched = res_patch.json()
        assert patched["avg_score"] == 9.5
        assert "Action" in patched["genres"]
        assert "Cyberpunk" in patched["tags"]

        # 5b. Add Character + VoiceActor and verify GET /admin/anime/{id} eager-loads cleanly
        async with async_session_factory() as db:
            char = Character(
                anime_id=anime_id,
                name_full="Light Yagami",
                role="MAIN",
            )
            db.add(char)
            await db.flush()
            va = VoiceActor(
                character_id=char.id,
                name_full="Mamoru Miyano",
                language="Japanese",
            )
            db.add(va)
            await db.commit()

        res_detail = await client.get(f"/api/v1/admin/anime/{anime_id}", headers=admin_headers)
        assert res_detail.status_code == 200
        detail_json = res_detail.json()
        assert len(detail_json["characters"]) == 1
        assert detail_json["characters"][0]["voice_actors"][0]["name_full"] == "Mamoru Miyano"

        # 6. Episode Upsert & Streaming Link Add
        res_ep = await client.post(
            f"/api/v1/admin/anime/{anime_id}/episodes",
            json={"number": 1, "title": "Pilot Episode", "is_filler": False},
            headers=admin_headers,
        )
        assert res_ep.status_code == 200
        assert res_ep.json()["title"] == "Pilot Episode"

        res_stream = await client.post(
            f"/api/v1/admin/anime/{anime_id}/streaming-links",
            json={"site": "Crunchyroll", "url": "https://www.crunchyroll.com"},
            headers=admin_headers,
        )
        assert res_stream.status_code == 201
        link_id = res_stream.json()["id"]
        res_del_link = await client.delete(
            f"/api/v1/admin/anime/{anime_id}/streaming-links/{link_id}",
            headers=admin_headers,
        )
        assert res_del_link.status_code == 204

        # 7. Editorial Curation
        res_cur = await client.post(
            "/api/v1/admin/curations",
            json={"surface": "hero", "slot_key": "slot_1", "anime_id": anime_id, "priority": 1},
            headers=admin_headers,
        )
        assert res_cur.status_code == 201
        cur_id = res_cur.json()["id"]
        res_cur_list = await client.get("/api/v1/admin/curations?surface=hero", headers=admin_headers)
        assert res_cur_list.status_code == 200
        assert any(c["id"] == cur_id for c in res_cur_list.json())
        assert (await client.delete(f"/api/v1/admin/curations/{cur_id}", headers=admin_headers)).status_code == 204

        # 8. RBAC User Management & Settings
        res_users = await client.get(f"/api/v1/admin/users?q={uid}", headers=mod_headers)
        assert res_users.status_code == 200
        assert res_users.json()["total"] >= 3

        # Moderator cannot escalate user role (requires super_admin)
        res_mod_role = await client.patch(
            f"/api/v1/admin/users/{normal_user.id}/role",
            json={"role": "catalog_editor"},
            headers=mod_headers,
        )
        assert res_mod_role.status_code == 403

        # Super Admin can assign catalog_editor role & toggle active status
        res_role_ok = await client.patch(
            f"/api/v1/admin/users/{normal_user.id}/role",
            json={"role": "catalog_editor"},
            headers=admin_headers,
        )
        assert res_role_ok.status_code == 200
        assert res_role_ok.json()["role"] == "catalog_editor"

        # Settings read & update
        res_settings = await client.get("/api/v1/admin/settings", headers=admin_headers)
        assert res_settings.status_code == 200
        assert any(s["key"] == "maintenance_mode" for s in res_settings.json())

        # Audit Logs verification
        res_audit = await client.get("/api/v1/admin/audit-logs", headers=admin_headers)
        assert res_audit.status_code == 200
        assert res_audit.json()["total"] >= 1

        # Server Runtime Logs verification
        res_server_logs = await client.get("/api/v1/admin/server-logs", headers=admin_headers)
        assert res_server_logs.status_code == 200
        logs_data = res_server_logs.json()
        assert "items" in logs_data
        assert "stats" in logs_data

        # Server Logs Download endpoint verification
        res_log_download = await client.get("/api/v1/admin/server-logs/download?log_type=app", headers=admin_headers)
        assert res_log_download.status_code == 200
        assert "text/plain" in res_log_download.headers.get("content-type", "")

        # 9. Delete custom anime and verify deletion
        res_del = await client.delete(f"/api/v1/admin/anime/{anime_id}", headers=admin_headers)
        assert res_del.status_code == 204

        res_gone = await client.get(f"/api/v1/admin/anime/{anime_id}", headers=admin_headers)
        assert res_gone.status_code == 404

        # Ratings list endpoint verification (with and without user_id filter)
        res_ratings_all = await client.get("/api/v1/admin/ratings", headers=admin_headers)
        assert res_ratings_all.status_code == 200
        assert "items" in res_ratings_all.json()

        res_ratings_user = await client.get(f"/api/v1/admin/ratings?user_id={normal_user.id}", headers=admin_headers)
        assert res_ratings_user.status_code == 200
        assert "items" in res_ratings_user.json()

        # Trigger manual sync
        res_sync = await client.post("/api/v1/admin/sync/trigger", headers=admin_headers)
        assert res_sync.status_code == 202

        # 10. Verify catalog sorting options (score_desc, popularity_desc, year_desc, title_asc, updated_desc)
        for sort_key in ["score_desc", "popularity_desc", "year_desc", "title_asc", "updated_desc"]:
            res_sort = await client.get(f"/api/v1/admin/anime?sort_by={sort_key}&per_page=5", headers=admin_headers)
            assert res_sort.status_code == 200
            assert "items" in res_sort.json()

        # 11. Verify admin detail endpoint returns full enriched fields and update supports scalar fields
        res_create2 = await client.post(
            "/api/v1/admin/anime",
            json={
                "title_romaji": "FIX07 Admin Rich Metadata Anime",
                "title_english": "FIX07 Admin Rich",
                "format": "TV",
                "status": "RELEASING",
                "season": "SPRING",
                "season_year": 2026,
            },
            headers=admin_headers,
        )
        assert res_create2.status_code == 201
        rich_id = res_create2.json()["id"]

        res_patch = await client.patch(
            f"/api/v1/admin/anime/{rich_id}",
            json={
                "age_rating": "PG-13",
                "age_rating_guide": "Teens 13 or older",
                "country_of_origin": "JP",
                "original_source": "LIGHT_NOVEL",
                "broadcast_day": "Sundays",
                "broadcast_time": "23:00",
                "trailer_url": "https://www.youtube.com/watch?v=test123",
                "trailer_thumbnail": "https://cdn.example/trailer_thumb.jpg",
                "synonyms": ["Alt One", "Alt Two"],
            },
            headers=admin_headers,
        )
        assert res_patch.status_code == 200, res_patch.text
        rich_body = res_patch.json()
        assert rich_body["age_rating"] == "PG-13"
        assert rich_body["age_rating_guide"] == "Teens 13 or older"
        assert rich_body["country_of_origin"] == "JP"
        assert rich_body["original_source"] == "LIGHT_NOVEL"
        assert rich_body["broadcast_day"] == "Sundays"
        assert rich_body["broadcast_time"] == "23:00"
        assert rich_body["trailer_url"] == "https://www.youtube.com/watch?v=test123"
        assert rich_body["trailer_thumbnail"] == "https://cdn.example/trailer_thumb.jpg"
        assert rich_body["synonyms"] == ["Alt One", "Alt Two"]
        assert rich_body["aired_string"] == "Spring 2026"

        await client.delete(f"/api/v1/admin/anime/{rich_id}", headers=admin_headers)

