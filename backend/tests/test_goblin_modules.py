import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User
from app.services.goblin_service import GOBLIN_FLAG_KEYS


async def _make_users():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"gob_admin_{uid}@anitrack.com",
            username=f"gob_admin_{uid}",
            role="super_admin",
            is_active=True,
        )
        regular = User(
            email=f"gob_user_{uid}@anitrack.com",
            username=f"gob_user_{uid}",
            role="user",
            is_active=True,
        )
        anime = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 100000,
            title_romaji=f"Goblin Slayer Chronicle {uid}",
            title_english=f"Goblin Chronicle {uid}",
            format="TV",
            episodes=12,
            duration=24,
            avg_score=8.6,
            popularity=42000,
            trending=180,
        )
        db.add_all([admin, regular, anime])
        await db.commit()
        await db.refresh(admin)
        await db.refresh(regular)
        await db.refresh(anime)
        admin_tok = create_access_token({"sub": str(admin.id), "role": "super_admin"})
        user_tok = create_access_token({"sub": str(regular.id), "role": "user"})
        return admin_tok, user_tok, anime.id


@pytest.mark.asyncio
async def test_goblin_flags_rbac_and_no_seed_meta_leak():
    admin_tok, user_tok, _ = await _make_users()
    admin_headers = {"Authorization": f"Bearer {admin_tok}"}
    user_headers = {"Authorization": f"Bearer {user_tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Regular user cannot access admin Goblin Studio or toggle flags
        assert (await client.get("/api/v1/admin/goblin/overview", headers=user_headers)).status_code == 403
        assert (
            await client.post(
                "/api/v1/admin/settings/bulk",
                headers=user_headers,
                json={"settings": {"page_goblin_list_enabled": False}},
            )
        ).status_code == 403

        # Public conspiracy auto-seeds starter cases & memos idempotently
        consp_res = await client.get("/api/v1/goblin/conspiracy")
        assert consp_res.status_code == 200, consp_res.text
        body = consp_res.json()
        assert len(body["cases"]) >= 4
        assert len(body["stories"]) >= 4
        assert body["daily_case"] is not None

        # Internal seed marker must NEVER leak via public flags endpoint
        flags_res = await client.get("/api/v1/system/flags")
        assert flags_res.status_code == 200
        flags = flags_res.json()["flags"]
        assert "sync_meta:goblin_conspiracy_seeded" not in flags

        # Admin can toggle every Goblin flag off and back on
        res_off = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={"settings": {k: False for k in GOBLIN_FLAG_KEYS}},
        )
        assert res_off.status_code == 200, res_off.text

        # Master disable blocks both public endpoints cleanly
        assert (await client.get("/api/v1/goblin/list")).status_code == 403
        assert (await client.get("/api/v1/goblin/conspiracy")).status_code == 403

        # Re-enable all flags so other tests start cleanly
        res_on = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={"settings": {k: True for k in GOBLIN_FLAG_KEYS}},
        )
        assert res_on.status_code == 200, res_on.text


@pytest.mark.asyncio
async def test_goblin_list_crud_and_sub_section_flags():
    admin_tok, user_tok, anime_id = await _make_users()
    admin_headers = {"Authorization": f"Bearer {admin_tok}"}
    user_headers = {"Authorization": f"Bearer {user_tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Ensure all Goblin flags enabled
        await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={"settings": {k: True for k in GOBLIN_FLAG_KEYS}},
        )

        # Regular user cannot mutate Goblin List (admin-only curation)
        assert (
            await client.post(
                "/api/v1/admin/goblin/list",
                headers=user_headers,
                json={
                    "anime_id": anime_id,
                    "week_label": "2026-W50",
                    "category": "weekly_pick",
                    "goblin_verdict": "Sneaky user try",
                },
            )
        ).status_code == 403

        # Admin creates weekly pick hero + hidden gem + prior archive week
        w1 = await client.post(
            "/api/v1/admin/goblin/list",
            headers=admin_headers,
            json={
                "anime_id": anime_id,
                "week_label": "2026-W50",
                "category": "weekly_pick",
                "is_hero": True,
                "priority": 1,
                "goblin_verdict": "Sharp pacing from frame one.",
                "chaos_score": 92,
                "custom_badge": "CHIEF PICK",
            },
        )
        assert w1.status_code == 201, w1.text
        entry1_id = w1.json()["id"]

        gem = await client.post(
            "/api/v1/admin/goblin/list",
            headers=admin_headers,
            json={
                "anime_id": anime_id,
                "week_label": "2026-W50",
                "category": "hidden_gem",
                "is_hero": False,
                "priority": 2,
                "goblin_verdict": "Underrated nocturnal sleeper hit.",
                "chaos_score": 88,
            },
        )
        assert gem.status_code == 201, gem.text
        gem_id = gem.json()["id"]

        arch = await client.post(
            "/api/v1/admin/goblin/list",
            headers=admin_headers,
            json={
                "anime_id": anime_id,
                "week_label": "2026-W49",
                "category": "weekly_pick",
                "priority": 1,
                "goblin_verdict": "Last week archive drop.",
            },
        )
        assert arch.status_code == 201, arch.text
        arch_id = arch.json()["id"]

        pub = await client.get("/api/v1/goblin/list")
        assert pub.status_code == 200
        data = pub.json()
        assert data["hero_pick"]["id"] == entry1_id
        assert len(data["weeks"]) >= 2
        assert any(i["category"] == "hidden_gem" for i in data["items"])

        # Turn off hero, hidden_gems, and archives independently
        await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={
                "settings": {
                    "goblin_list_hero_enabled": False,
                    "goblin_list_hidden_gems_enabled": False,
                    "goblin_list_archives_enabled": False,
                }
            },
        )
        filtered = (await client.get("/api/v1/goblin/list")).json()
        assert filtered["hero_pick"] is None
        assert len(filtered["weeks"]) == 1
        assert all(i["category"] != "hidden_gem" for i in filtered["items"])

        # Clean up & restore flags
        for eid in (entry1_id, gem_id, arch_id):
            await client.delete(f"/api/v1/admin/goblin/list/{eid}", headers=admin_headers)
        await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_headers,
            json={"settings": {k: True for k in GOBLIN_FLAG_KEYS}},
        )


@pytest.mark.asyncio
async def test_goblin_conspiracy_score_and_vote_flow():
    admin_tok, user_tok, _ = await _make_users()
    admin_headers = {"Authorization": f"Bearer {admin_tok}"}
    user_headers = {"Authorization": f"Bearer {user_tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        consp = (await client.get("/api/v1/goblin/conspiracy", headers=user_headers)).json()
        case_id = consp["cases"][0]["id"]
        story_id = consp["stories"][0]["id"]

        # Score submission & best tracking
        s1 = await client.post(
            f"/api/v1/goblin/conspiracy/cases/{case_id}/score",
            headers=user_headers,
            json={"score": 760, "elapsed_seconds": 32, "max_combo": 3},
        )
        assert s1.status_code == 200
        assert s1.json()["is_new_best"] is True

        s2 = await client.post(
            f"/api/v1/goblin/conspiracy/cases/{case_id}/score",
            headers=user_headers,
            json={"score": 500, "elapsed_seconds": 45, "max_combo": 2},
        )
        assert s2.status_code == 200
        assert s2.json()["is_new_best"] is False
        assert s2.json()["best_score"] == 760
        assert s2.json()["solves_count"] == 2

        # Reaction vote toggle: credible -> tinfoil -> clear
        v1 = (
            await client.post(
                f"/api/v1/goblin/conspiracy/stories/{story_id}/vote",
                headers=user_headers,
                json={"vote_type": "credible"},
            )
        ).json()
        assert v1["viewer_vote"] == "credible"
        assert v1["credible_votes"] >= 1

        v2 = (
            await client.post(
                f"/api/v1/goblin/conspiracy/stories/{story_id}/vote",
                headers=user_headers,
                json={"vote_type": "tinfoil"},
            )
        ).json()
        assert v2["viewer_vote"] == "tinfoil"
        assert v2["credible_votes"] == v1["credible_votes"] - 1

        v3 = (
            await client.post(
                f"/api/v1/goblin/conspiracy/stories/{story_id}/vote",
                headers=user_headers,
                json={"vote_type": "tinfoil"},
            )
        ).json()
        assert v3["viewer_vote"] is None

        # Disable reactions flag -> vote endpoint returns 403
        await client.patch(
            "/api/v1/admin/settings/goblin_conspiracy_reactions_enabled",
            headers=admin_headers,
            json={"value": False},
        )
        assert (
            await client.post(
                f"/api/v1/goblin/conspiracy/stories/{story_id}/vote",
                headers=user_headers,
                json={"vote_type": "credible"},
            )
        ).status_code == 403

        # Restore flag
        await client.patch(
            "/api/v1/admin/settings/goblin_conspiracy_reactions_enabled",
            headers=admin_headers,
            json={"value": True},
        )


@pytest.mark.asyncio
async def test_goblin_list_tabs_heroes_sections_and_reorder():
    admin_tok, user_tok, anime_id = await _make_users()
    admin_headers = {"Authorization": f"Bearer {admin_tok}"}
    user_headers = {"Authorization": f"Bearer {user_tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        sync_before = (await client.get("/api/v1/sync/timestamp")).json()["domains"]["catalog"]
        # 1. Create two custom tabs with independent hero configurations
        t1 = await client.post(
            "/api/v1/admin/goblin/list/tabs",
            headers=admin_headers,
            json={
                "slug": "this-week-gems",
                "title": "This Week",
                "icon_key": "flame",
                "sort_order": 1,
                "hero_enabled": True,
                "hero_badge": "TOP DROP",
                "hero_title": "Hero A Spotlight",
                "hero_subtitle": "Curated directly for Tab 1",
                "hero_anime_id": anime_id,
                "hero_cta_label": "Watch Now",
            },
        )
        assert t1.status_code == 201, t1.text
        tab1_id = t1.json()["id"]
        sync_after = (await client.get("/api/v1/sync/timestamp")).json()["domains"]["catalog"]
        assert sync_after != sync_before

        t2 = await client.post(
            "/api/v1/admin/goblin/list/tabs",
            headers=admin_headers,
            json={
                "slug": "late-night-chaos",
                "title": "Midnight Chaos",
                "icon_key": "goblin_king",
                "sort_order": 2,
                "hero_enabled": True,
                "hero_badge": "CHAOS HOUR",
                "hero_title": "Hero B Spotlight",
                "hero_subtitle": "Zero filler picks only",
            },
        )
        assert t2.status_code == 201, t2.text
        tab2_id = t2.json()["id"]

        t1_patch = await client.patch(
            f"/api/v1/admin/goblin/list/tabs/{tab1_id}",
            headers=admin_headers,
            json={"icon_key": "scimitar"},
        )
        assert t1_patch.status_code == 200, t1_patch.text

        # Regular user forbidden from tab/section admin mutations
        assert (
            await client.post(
                "/api/v1/admin/goblin/list/sections",
                headers=user_headers,
                json={"tab_id": tab1_id, "title": "Nope"},
            )
        ).status_code == 403

        # 2. Add two sections to Tab 1 and one section to Tab 2
        s1 = (
            await client.post(
                "/api/v1/admin/goblin/list/sections",
                headers=admin_headers,
                json={"tab_id": tab1_id, "title": "Chief Shelf", "layout_style": "rail", "sort_order": 1},
            )
        ).json()
        s2 = (
            await client.post(
                "/api/v1/admin/goblin/list/sections",
                headers=admin_headers,
                json={"tab_id": tab1_id, "title": "Ranked Grid", "layout_style": "ranked", "sort_order": 2},
            )
        ).json()
        s3 = (
            await client.post(
                "/api/v1/admin/goblin/list/sections",
                headers=admin_headers,
                json={"tab_id": tab2_id, "title": "Chaos Rail", "layout_style": "grid", "sort_order": 1},
            )
        ).json()

        # 3. Assign entries to specific sections and reorder sections
        e1 = (
            await client.post(
                "/api/v1/admin/goblin/list",
                headers=admin_headers,
                json={
                    "section_id": s1["id"],
                    "anime_id": anime_id,
                    "week_label": "2026-W51",
                    "category": "weekly_pick",
                    "goblin_verdict": "Rail item one.",
                },
            )
        ).json()
        e2 = (
            await client.post(
                "/api/v1/admin/goblin/list",
                headers=admin_headers,
                json={
                    "section_id": s3["id"],
                    "anime_id": anime_id,
                    "week_label": "2026-W51",
                    "category": "chaos_pick",
                    "goblin_verdict": "Tab 2 item.",
                },
            )
        ).json()

        await client.post(
            "/api/v1/admin/goblin/list/tabs/reorder",
            headers=admin_headers,
            json={"ids": [tab2_id, tab1_id]},
        )
        await client.post(
            "/api/v1/admin/goblin/list/sections/reorder",
            headers=admin_headers,
            json={"ids": [s2["id"], s1["id"]]},
        )

        pub = (await client.get("/api/v1/goblin/list?tab=this-week-gems")).json()
        assert pub["active_tab_slug"] == "this-week-gems"
        tab1_pub = next(t for t in pub["tabs"] if t["slug"] == "this-week-gems")
        tab2_pub = next(t for t in pub["tabs"] if t["slug"] == "late-night-chaos")
        assert tab1_pub["hero_title"] == "Hero A Spotlight"
        assert tab1_pub["icon_key"] == "scimitar"
        assert tab2_pub["hero_title"] == "Hero B Spotlight"
        assert tab2_pub["icon_key"] == "goblin_king"
        assert tab1_pub["sections"][0]["id"] == s2["id"]
        assert tab1_pub["sections"][1]["items"][0]["id"] == e1["id"]

        # Clean up
        await client.delete(f"/api/v1/admin/goblin/list/{e1['id']}", headers=admin_headers)
        await client.delete(f"/api/v1/admin/goblin/list/{e2['id']}", headers=admin_headers)
        await client.delete(f"/api/v1/admin/goblin/list/tabs/{tab1_id}", headers=admin_headers)
        await client.delete(f"/api/v1/admin/goblin/list/tabs/{tab2_id}", headers=admin_headers)
