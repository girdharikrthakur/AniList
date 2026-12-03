import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_admin_tournaments_crud_and_voting_lock():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin = User(
                email=f"tadmin_{uid}@anitrack.com",
                username=f"tadmin_{uid}",
                role="admin",
                is_active=True,
            )
            member = User(
                email=f"tuser_{uid}@anitrack.com",
                username=f"tuser_{uid}",
                role="user",
                is_active=True,
            )
            animes = [
                Anime(
                    title_romaji=f"Tourney Fighter {i} {uid}",
                    title_english=f"Fighter {i}",
                    avg_score=85.0 + i,
                    popularity=10000 + i * 1000,
                    status="FINISHED",
                    format="TV",
                    is_custom=True,
                )
                for i in range(4)
            ]
            db.add_all([admin, member, *animes])
            await db.commit()
            for obj in [admin, member, *animes]:
                await db.refresh(obj)
            admin_token = create_access_token({"sub": str(admin.id), "role": "admin"})
            user_token = create_access_token({"sub": str(member.id), "role": "user"})
            anime_ids = [a.id for a in animes]

        admin_headers = {"Authorization": f"Bearer {admin_token}"}
        user_headers = {"Authorization": f"Bearer {user_token}"}

        # Non-admin denied
        denied = await client.get("/api/v1/admin/tournaments", headers=user_headers)
        assert denied.status_code == 403

        # Admin creates a 4-competitor active tournament
        create_resp = await client.post(
            "/api/v1/admin/tournaments",
            json={
                "title": f"Spring Clash {uid}",
                "season": "SPRING",
                "year": 2026,
                "status": "active",
                "anime_ids": anime_ids,
            },
            headers=admin_headers,
        )
        assert create_resp.status_code in (200, 201), create_resp.text
        created = create_resp.json()
        tid = created["id"]
        assert created["title"] == f"Spring Clash {uid}"
        assert created["status"] == "active"
        assert len(created["competitors"]) == 4

        # Community endpoint sees it and returns matchups
        comm_list = await client.get("/api/v1/community/tournaments", headers=user_headers)
        assert comm_list.status_code == 200
        assert any(item["id"] == tid for item in comm_list.json())

        curr = await client.get(
            f"/api/v1/community/tournaments/current?tournament_id={tid}",
            headers=user_headers,
        )
        assert curr.status_code == 200
        curr_data = curr.json()
        assert curr_data["id"] == tid
        assert len(curr_data["matchups"]) == 3
        m_id = curr_data["matchups"][0]["id"]
        winner_id = curr_data["matchups"][0]["competitor1"]["anime_id"]

        # Vote succeeds while active
        vote_ok = await client.post(
            "/api/v1/community/tournaments/matchups/vote",
            json={"tournament_id": tid, "matchup_id": m_id, "anime_id": winner_id},
            headers=user_headers,
        )
        assert vote_ok.status_code == 200, vote_ok.text
        assert vote_ok.json()["status"] == "voted"
        after_vote = await client.get(
            f"/api/v1/community/tournaments/current?tournament_id={tid}",
            headers=user_headers,
        )
        assert after_vote.status_code == 200
        assert after_vote.json()["matchups"][0]["competitor1"]["votes"] >= 1

        # Reset votes clears tallies
        reset_resp = await client.post(
            f"/api/v1/admin/tournaments/{tid}/reset-votes",
            headers=admin_headers,
        )
        assert reset_resp.status_code == 200, reset_resp.text
        assert reset_resp.json()["total_votes"] == 0

        # Mark completed -> voting must be rejected
        patch_resp = await client.patch(
            f"/api/v1/admin/tournaments/{tid}",
            json={
                "title": f"Spring Clash {uid}",
                "season": "SPRING",
                "year": 2026,
                "status": "completed",
                "anime_ids": anime_ids,
            },
            headers=admin_headers,
        )
        assert patch_resp.status_code == 200, patch_resp.text
        assert patch_resp.json()["status"] == "completed"

        vote_locked = await client.post(
            "/api/v1/community/tournaments/matchups/vote",
            json={"tournament_id": tid, "matchup_id": m_id, "anime_id": winner_id},
            headers=user_headers,
        )
        assert vote_locked.status_code == 409

        # Re-activate via activate endpoint
        act_resp = await client.post(
            f"/api/v1/admin/tournaments/{tid}/activate",
            headers=admin_headers,
        )
        assert act_resp.status_code == 200
        assert act_resp.json()["status"] == "active"

        # Clean up via DELETE
        del_resp = await client.delete(
            f"/api/v1/admin/tournaments/{tid}",
            headers=admin_headers,
        )
        assert del_resp.status_code in (200, 204)


@pytest.mark.asyncio
async def test_tier_list_save_visibility_update_and_delete():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            owner = User(
                email=f"tlowner_{uid}@anitrack.com",
                username=f"tlowner_{uid}",
                role="user",
                is_active=True,
            )
            other = User(
                email=f"tlother_{uid}@anitrack.com",
                username=f"tlother_{uid}",
                role="user",
                is_active=True,
            )
            a1 = Anime(
                title_romaji=f"Tier Gem {uid}",
                title_english=f"Tier Gem {uid}",
                avg_score=91.0,
                popularity=50000,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            a2 = Anime(
                title_romaji=f"Tier Solid {uid}",
                title_english=f"Tier Solid {uid}",
                avg_score=84.0,
                popularity=30000,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            db.add_all([owner, other, a1, a2])
            await db.commit()
            for obj in [owner, other, a1, a2]:
                await db.refresh(obj)
            owner_token = create_access_token({"sub": str(owner.id), "role": "user"})
            other_token = create_access_token({"sub": str(other.id), "role": "user"})
            a1_id, a2_id = a1.id, a2.id

        owner_headers = {"Authorization": f"Bearer {owner_token}"}
        other_headers = {"Authorization": f"Bearer {other_token}"}

        # Save private tier list
        create_resp = await client.post(
            "/api/v1/community/tier-lists",
            json={
                "title": f"My Private Rank {uid}",
                "visibility": "private",
                "rows": [
                    {"tier": "S", "anime_ids": [a1_id]},
                    {"tier": "A", "anime_ids": [a2_id]},
                ],
            },
            headers=owner_headers,
        )
        assert create_resp.status_code in (200, 201), create_resp.text
        tl = create_resp.json()
        tl_id = tl["id"]
        assert tl["visibility"] == "private"
        hydrated_ids = {
            anime["id"]
            for row in tl["rows"]
            for anime in row.get("animes", [])
        }
        assert hydrated_ids == {a1_id, a2_id}

        # Scope=mine shows it to owner, scope=community hides private list from others
        mine_resp = await client.get("/api/v1/community/tier-lists?scope=mine", headers=owner_headers)
        assert mine_resp.status_code == 200
        assert any(item["id"] == tl_id for item in mine_resp.json())

        comm_resp = await client.get("/api/v1/community/tier-lists?scope=community", headers=other_headers)
        assert comm_resp.status_code == 200
        assert all(item["id"] != tl_id for item in comm_resp.json())

        # Non-owner cannot update or delete
        forbidden_put = await client.put(
            f"/api/v1/community/tier-lists/{tl_id}",
            json={
                "title": "Hijacked",
                "visibility": "public",
                "rows": [{"tier": "S", "anime_ids": [a1_id]}],
            },
            headers=other_headers,
        )
        assert forbidden_put.status_code == 403

        # Owner publishes update
        upd_resp = await client.put(
            f"/api/v1/community/tier-lists/{tl_id}",
            json={
                "title": f"Published Rank {uid}",
                "visibility": "public",
                "rows": [{"tier": "S", "anime_ids": [a1_id, a2_id]}],
            },
            headers=owner_headers,
        )
        assert upd_resp.status_code == 200, upd_resp.text
        assert upd_resp.json()["visibility"] == "public"
        assert upd_resp.json()["title"] == f"Published Rank {uid}"

        # Now visible in community scope
        comm_resp2 = await client.get("/api/v1/community/tier-lists?scope=community", headers=other_headers)
        assert any(item["id"] == tl_id for item in comm_resp2.json())

        # Non-owner still cannot delete
        forbidden_del = await client.delete(
            f"/api/v1/community/tier-lists/{tl_id}",
            headers=other_headers,
        )
        assert forbidden_del.status_code == 403

        # Owner deletes cleanly
        del_resp = await client.delete(
            f"/api/v1/community/tier-lists/{tl_id}",
            headers=owner_headers,
        )
        assert del_resp.status_code in (200, 204)


@pytest.mark.asyncio
async def test_watch_party_room_close_permissions():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            host = User(
                email=f"wphost_{uid}@anitrack.com",
                username=f"wphost_{uid}",
                role="user",
                is_active=True,
            )
            guest = User(
                email=f"wpguest_{uid}@anitrack.com",
                username=f"wpguest_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([host, guest])
            existing_anime = (
                await db.execute(select(Anime).where(Anime.anilist_id == 88822))
            ).scalar_one_or_none()
            if existing_anime is None:
                existing_anime = Anime(
                    anilist_id=88822,
                    title_romaji=f"Watch Party Test Anime {uid}",
                    title_english="Watch Party Test Anime",
                    status="FINISHED",
                    format="TV",
                    episodes=12,
                )
                db.add(existing_anime)
            await db.commit()
            await db.refresh(host)
            await db.refresh(guest)
            await db.refresh(existing_anime)
            wp_anime_id = existing_anime.id
            host_token = create_access_token({"sub": str(host.id), "role": "user"})
            guest_token = create_access_token({"sub": str(guest.id), "role": "user"})

        host_headers = {"Authorization": f"Bearer {host_token}"}
        guest_headers = {"Authorization": f"Bearer {guest_token}"}

        create_room = await client.post(
            "/api/v1/community/watch-party/rooms",
            json={
                "anime_id": wp_anime_id,
                "episode_number": 1,
                "room_title": f"Movie Night {uid}",
            },
            headers=host_headers,
        )
        assert create_room.status_code in (200, 201), create_room.text
        room_id = create_room.json()["id"]

        # Guest cannot close host's room
        guest_del = await client.delete(
            f"/api/v1/community/watch-party/rooms/{room_id}",
            headers=guest_headers,
        )
        assert guest_del.status_code == 403

        # Host closes room
        host_del = await client.delete(
            f"/api/v1/community/watch-party/rooms/{room_id}",
            headers=host_headers,
        )
        assert host_del.status_code in (200, 204)

        # Room is gone
        rooms_after = await client.get("/api/v1/community/watch-party/rooms", headers=host_headers)
        assert rooms_after.status_code == 200
        assert all(r["id"] != room_id for r in rooms_after.json())


@pytest.mark.asyncio
async def test_community_tournament_empty_default_and_admin_only_crud():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin = User(
                email=f"tadmin_{uid}@anitrack.com",
                username=f"tadmin_{uid}",
                role="admin",
                is_active=True,
            )
            other = User(
                email=f"cother_{uid}@anitrack.com",
                username=f"cother_{uid}",
                role="user",
                is_active=True,
            )
            a1 = Anime(
                title_romaji=f"Empty Test A {uid}",
                title_english=f"Empty Test A {uid}",
                avg_score=86.0,
                popularity=11000,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            a2 = Anime(
                title_romaji=f"Empty Test B {uid}",
                title_english=f"Empty Test B {uid}",
                avg_score=87.0,
                popularity=12000,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            db.add_all([admin, other, a1, a2])
            await db.commit()
            for obj in [admin, other, a1, a2]:
                await db.refresh(obj)
            admin_token = create_access_token({"sub": str(admin.id), "role": "admin"})
            other_token = create_access_token({"sub": str(other.id), "role": "user"})
            a1_id, a2_id = a1.id, a2.id

        admin_headers = {"Authorization": f"Bearer {admin_token}"}
        other_headers = {"Authorization": f"Bearer {other_token}"}

        # Without created tournaments, /current should return empty rather than prefilled mock data
        empty_curr = await client.get("/api/v1/community/tournaments/current", headers=other_headers)
        assert empty_curr.status_code == 200
        assert empty_curr.json()["status"] == "empty"
        assert empty_curr.json()["matchups"] == []

        # Non-admin user cannot create tournaments via community API
        denied_create = await client.post(
            "/api/v1/community/tournaments",
            json={
                "title": f"User Bracket {uid}",
                "season": "FALL",
                "year": 2026,
                "status": "active",
                "anime_ids": [a1_id, a2_id],
            },
            headers=other_headers,
        )
        assert denied_create.status_code == 403

        # Admin creates a 2-anime tournament via admin API
        c_resp = await client.post(
            "/api/v1/admin/tournaments",
            json={
                "title": f"Admin Bracket {uid}",
                "season": "FALL",
                "year": 2026,
                "status": "active",
                "anime_ids": [a1_id, a2_id],
            },
            headers=admin_headers,
        )
        assert c_resp.status_code == 201, c_resp.text
        created = c_resp.json()
        tid = created["id"]
        assert created["matchups"][0]["winner_anime_id"] is None

        # Non-admin user cannot edit, reset votes, or delete
        assert (
            await client.patch(
                f"/api/v1/community/tournaments/{tid}",
                json={
                    "title": "Hijacked",
                    "season": "FALL",
                    "year": 2026,
                    "status": "active",
                    "anime_ids": [a1_id, a2_id],
                },
                headers=other_headers,
            )
        ).status_code == 403
        assert (
            await client.post(
                f"/api/v1/community/tournaments/{tid}/reset-votes",
                headers=other_headers,
            )
        ).status_code == 403
        assert (
            await client.delete(
                f"/api/v1/community/tournaments/{tid}",
                headers=other_headers,
            )
        ).status_code == 403

        # Admin edits and then deletes cleanly
        edit_resp = await client.patch(
            f"/api/v1/admin/tournaments/{tid}",
            json={
                "title": f"Edited Bracket {uid}",
                "season": "WINTER",
                "year": 2026,
                "status": "active",
                "anime_ids": [a1_id, a2_id],
            },
            headers=admin_headers,
        )
        assert edit_resp.status_code == 200
        assert edit_resp.json()["title"] == f"Edited Bracket {uid}"

        del_resp = await client.delete(
            f"/api/v1/admin/tournaments/{tid}",
            headers=admin_headers,
        )
        assert del_resp.status_code == 204

        empty_after = await client.get("/api/v1/community/tournaments/current", headers=other_headers)
        assert empty_after.json()["status"] == "empty"


@pytest.mark.asyncio
async def test_user_preferences_glass_transparency_persistence():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"glass_{uid}@anitrack.com",
                username=f"glass_{uid}",
                role="user",
                is_active=True,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)
            token = create_access_token({"sub": str(user.id), "role": "user"})

        headers = {"Authorization": f"Bearer {token}"}

        patch_resp = await client.patch(
            "/api/v1/auth/preferences",
            json={"glassmorphism_enabled": True, "glass_transparency": 0.68},
            headers=headers,
        )
        assert patch_resp.status_code == 200, patch_resp.text
        assert patch_resp.json()["preferences"]["glass_transparency"] == 0.68

        get_resp = await client.get("/api/v1/auth/preferences", headers=headers)
        assert get_resp.status_code == 200
        assert get_resp.json()["preferences"]["glass_transparency"] == 0.68
