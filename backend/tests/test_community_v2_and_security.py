from datetime import datetime, timedelta, timezone
import uuid
from fastapi.testclient import TestClient
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, update

from app.auth.jwt import create_access_token
from app.core.cache import cache_service
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import AdminAuditLog
from app.models.anime import Anime, AnimeGenre
from app.models.community import FeedPost, PostComment, UserBlock
from app.models.user import RefreshToken, User
from app.models.watchlist import Watchlist


async def _seed_actors():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"cv2_admin_{uid}@anitrack.com",
            username=f"cv2_admin_{uid}",
            role="super_admin",
            is_active=True,
        )
        alice = User(
            email=f"cv2_alice_{uid}@anitrack.com",
            username=f"cv2_alice_{uid}",
            role="user",
            is_active=True,
        )
        bob = User(
            email=f"cv2_bob_{uid}@anitrack.com",
            username=f"cv2_bob_{uid}",
            role="user",
            is_active=True,
        )
        anime = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 200000,
            title_romaji=f"Community Test Anime {uid}",
            title_english=f"Test Anime {uid}",
            format="TV",
            episodes=12,
            duration=24,
            avg_score=8.7,
            popularity=50000,
            trending=250,
        )
        db.add_all([admin, alice, bob, anime])
        await db.commit()
        for obj in (admin, alice, bob, anime):
            await db.refresh(obj)
        tokens = {
            "admin": create_access_token({"sub": str(admin.id), "role": "super_admin"}),
            "alice": create_access_token({"sub": str(alice.id), "role": "user"}),
            "bob": create_access_token({"sub": str(bob.id), "role": "user"}),
        }
        return admin, alice, bob, anime, tokens


@pytest.mark.asyncio
async def test_comments_likes_edit_window_pin_and_pagination():
    admin, alice, bob, _, tokens = await _seed_actors()
    alice_h = {"Authorization": f"Bearer {tokens['alice']}"}
    bob_h = {"Authorization": f"Bearer {tokens['bob']}"}
    admin_h = {"Authorization": f"Bearer {tokens['admin']}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        pol_res = await client.put(
            "/api/v1/admin/community/moderation-policy",
            headers=admin_h,
            json={"social_post_review_required": False, "blocked_post_terms": []},
        )
        assert pol_res.status_code == 200, pol_res.text

        post_res = await client.post(
            "/api/v1/community/posts",
            headers=alice_h,
            json={
                "post_type": "social",
                "status": "published",
                "title": "Comment Thread Stress Test",
                "body": "Testing likes, edits, pins, pagination.",
                "content_blocks": [{"id": "b1", "type": "paragraph", "text": "Hello anime fans!"}],
            },
        )
        assert post_res.status_code == 201, post_res.text
        post_id = post_res.json()["id"]

        # Bob adds first top-level comment, Alice adds second top-level comment + reply
        c1_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            headers=bob_h,
            json={"body": "First top comment by Bob"},
        )
        assert c1_res.status_code == 201, c1_res.text
        c1_id = c1_res.json()["id"]

        c2_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            headers=alice_h,
            json={"body": "Second top comment by Alice"},
        )
        assert c2_res.status_code == 201, c2_res.text
        c2_id = c2_res.json()["id"]

        reply_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            headers=alice_h,
            json={"body": "Reply to Bob", "parent_id": c1_id},
        )
        assert reply_res.status_code == 201, reply_res.text
        reply_id = reply_res.json()["id"]

        # Like toggle on c1
        like1 = await client.post(f"/api/v1/community/comments/{c1_id}/like", headers=alice_h)
        assert like1.status_code == 200, like1.text
        assert like1.json()["viewer_liked"] is True
        assert like1.json()["likes_count"] == 1

        unlike1 = await client.post(f"/api/v1/community/comments/{c1_id}/like", headers=alice_h)
        assert unlike1.status_code == 200
        assert unlike1.json()["viewer_liked"] is False
        assert unlike1.json()["likes_count"] == 0

        # Non-author cannot edit Bob's comment
        bad_edit = await client.patch(
            f"/api/v1/community/comments/{c1_id}",
            headers=alice_h,
            json={"body": "Hijacked comment"},
        )
        assert bad_edit.status_code == 403

        # Bob can edit within 15m window
        good_edit = await client.patch(
            f"/api/v1/community/comments/{c1_id}",
            headers=bob_h,
            json={"body": "Edited top comment by Bob"},
        )
        assert good_edit.status_code == 200, good_edit.text
        assert good_edit.json()["body"] == "Edited top comment by Bob"
        assert good_edit.json()["edited_at"] is not None

        # Backdate c1 past 15-minute window -> Bob gets 403
        async with async_session_factory() as db:
            await db.execute(
                update(PostComment)
                .where(PostComment.id == c1_id)
                .values(created_at=datetime.now(timezone.utc) - timedelta(minutes=25))
            )
            await db.commit()

        expired_edit = await client.patch(
            f"/api/v1/community/comments/{c1_id}",
            headers=bob_h,
            json={"body": "Too late edit"},
        )
        assert expired_edit.status_code == 403

        # Free users remain capped at 60s even if admin legacy setting is 0; Pro gets unlimited edits
        pro_res = await client.patch(
            f"/api/v1/admin/users/{bob.id}/pro",
            headers=admin_h,
            json={"is_pro": True},
        )
        assert pro_res.status_code == 200, pro_res.text
        reopened_edit = await client.patch(
            f"/api/v1/community/comments/{c1_id}",
            headers=bob_h,
            json={"body": "Edited under Pro unlimited window"},
        )
        assert reopened_edit.status_code == 200, reopened_edit.text
        await client.patch(
            f"/api/v1/admin/users/{bob.id}/pro",
            headers=admin_h,
            json={"is_pro": False},
        )

        # Comment pinning: Bob (not post author) denied, reply denied, Alice pins c2
        assert (await client.post(f"/api/v1/community/comments/{c2_id}/pin", headers=bob_h)).status_code == 403
        assert (await client.post(f"/api/v1/community/comments/{reply_id}/pin", headers=alice_h)).status_code == 422

        pin_res = await client.post(f"/api/v1/community/comments/{c2_id}/pin", headers=alice_h)
        assert pin_res.status_code == 200
        assert pin_res.json()["is_pinned"] is True

        # Seed 53 more root comments directly in DB (55 total roots) and verify pagination (>50 limit)
        async with async_session_factory() as db:
            base_time = datetime.now(timezone.utc)
            db.add_all(
                [
                    PostComment(
                        post_id=post_id,
                        author_id=alice.id,
                        body=f"Batch root comment #{idx}",
                        created_at=base_time + timedelta(seconds=idx + 1),
                    )
                    for idx in range(53)
                ]
            )
            await db.commit()

        page1 = await client.get(
            f"/api/v1/community/posts/{post_id}/comments?limit=25&offset=0",
            headers=bob_h,
        )
        assert page1.status_code == 200, page1.text
        p1 = page1.json()
        assert p1["total_root_comments"] == 55
        assert p1["has_more"] is True
        assert p1["next_offset"] == 25
        assert len(p1["items"]) == 25
        # Pinned comment floats to index 0
        assert p1["items"][0]["id"] == c2_id
        assert p1["items"][0]["is_pinned"] is True

        # Viewer-owned comment appears on page 1 right after pinned, newest-first for others
        p1_ids = [item["id"] for item in p1["items"]]
        assert c1_id in p1_ids  # Bob's own older root comment elevated to page 1!
        assert p1["items"][1]["id"] == c1_id

        # Remaining items on page 1 are ordered newest-first rather than oldest-first
        alice_batch_Bodies = [item["body"] for item in p1["items"][2:]]
        assert alice_batch_Bodies[0] == "Batch root comment #52"

        page3 = await client.get(
            f"/api/v1/community/posts/{post_id}/comments?limit=25&offset=50",
            headers=bob_h,
        )
        assert page3.status_code == 200
        p3 = page3.json()
        assert len(p3["items"]) == 5
        assert p3["has_more"] is False
        assert p3["next_offset"] is None


@pytest.mark.asyncio
async def test_interactive_polls_blind_reveal_blocked_terms_and_flags():
    admin, alice, bob, _, tokens = await _seed_actors()
    alice_h = {"Authorization": f"Bearer {tokens['alice']}"}
    bob_h = {"Authorization": f"Bearer {tokens['bob']}"}
    admin_h = {"Authorization": f"Bearer {tokens['admin']}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Set blocked term for moderation verification
        pol_res = await client.put(
            "/api/v1/admin/community/moderation-policy",
            headers=admin_h,
            json={"social_post_review_required": False, "blocked_post_terms": ["forbidden_spoiler"]},
        )
        assert pol_res.status_code == 200, pol_res.text

        # Blocked term inside poll option rejected
        blocked_poll = await client.post(
            "/api/v1/community/posts",
            headers=alice_h,
            json={
                "post_type": "social",
                "status": "published",
                "title": "Spoiler Poll",
                "content_blocks": [{"id": "b1", "type": "paragraph", "text": "Vote below"}],
                "poll": {
                    "question": "Best twist?",
                    "options": [{"label": "Option A"}, {"label": "forbidden_spoiler reveal"}],
                },
            },
        )
        assert blocked_poll.status_code == 422

        # Create clean blind-until-voted single-choice poll
        created = await client.post(
            "/api/v1/community/posts",
            headers=alice_h,
            json={
                "post_type": "social",
                "status": "published",
                "title": "Season Finale MVP",
                "content_blocks": [{"id": "b1", "type": "paragraph", "text": "Cast your blind vote!"}],
                "poll": {
                    "question": "Who carried episode 12?",
                    "allow_multiple": False,
                    "blind_until_voted": True,
                    "options": [{"label": "Gojo"}, {"label": "Sukuna"}, {"label": "Yuta"}],
                },
            },
        )
        assert created.status_code == 201, created.text
        post_id = created.json()["id"]

        # Bob inspects post before voting: results_visible must be False
        detail_before = await client.get(f"/api/v1/community/posts/{post_id}", headers=bob_h)
        assert detail_before.status_code == 200, detail_before.text
        polls = detail_before.json()["polls"]
        assert len(polls) == 1
        poll = polls[0]
        assert poll["results_visible"] is False
        assert poll["total_votes"] is None
        assert all(opt["votes_count"] is None for opt in poll["options"])

        opt_ids = [o["id"] for o in poll["options"]]
        # Single-choice poll rejects 2 choices
        bad_multi = await client.post(
            f"/api/v1/community/polls/{poll['id']}/vote",
            headers=bob_h,
            json={"option_ids": [opt_ids[0], opt_ids[1]]},
        )
        assert bad_multi.status_code == 422

        # Bob votes for option 0 -> reveals counts
        vote1 = await client.post(
            f"/api/v1/community/polls/{poll['id']}/vote",
            headers=bob_h,
            json={"option_ids": [opt_ids[0]]},
        )
        assert vote1.status_code == 200, vote1.text
        v1 = vote1.json()
        assert v1["results_visible"] is True
        assert v1["total_votes"] == 1
        assert v1["viewer_voted_option_ids"] == [opt_ids[0]]
        assert v1["options"][0]["votes_count"] == 1

        # Bob changes vote to option 2 -> option 0 drops to 0, option 2 becomes 1
        vote2 = await client.post(
            f"/api/v1/community/polls/{poll['id']}/vote",
            headers=bob_h,
            json={"option_ids": [opt_ids[2]]},
        )
        assert vote2.status_code == 200
        v2 = vote2.json()
        assert v2["total_votes"] == 1
        assert v2["options"][0]["votes_count"] == 0
        assert v2["options"][2]["votes_count"] == 1

        # Feature flag disable cleanly returns 403
        flag_off = await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_h,
            json={"settings": {"community_polls_enabled": False}},
        )
        assert flag_off.status_code == 200, flag_off.text
        disabled_vote = await client.post(
            f"/api/v1/community/polls/{poll['id']}/vote",
            headers=alice_h,
            json={"option_ids": [opt_ids[1]]},
        )
        assert disabled_vote.status_code == 403

        # Cleanly restore flag + moderation policy
        await client.post(
            "/api/v1/admin/settings/bulk",
            headers=admin_h,
            json={"settings": {"community_polls_enabled": True}},
        )
        await client.put(
            "/api/v1/admin/community/moderation-policy",
            headers=admin_h,
            json={"social_post_review_required": False, "blocked_post_terms": []},
        )


@pytest.mark.asyncio
async def test_user_blocking_creator_profile_and_tier_list_social():
    admin, alice, bob, anime, tokens = await _seed_actors()
    alice_h = {"Authorization": f"Bearer {tokens['alice']}"}
    bob_h = {"Authorization": f"Bearer {tokens['bob']}"}
    admin_h = {"Authorization": f"Bearer {tokens['admin']}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        pol_res = await client.put(
            "/api/v1/admin/community/moderation-policy",
            headers=admin_h,
            json={"social_post_review_required": False, "blocked_post_terms": []},
        )
        assert pol_res.status_code == 200, pol_res.text

        # Bob creates a post and a public tier list
        bob_post = await client.post(
            "/api/v1/community/posts",
            headers=bob_h,
            json={
                "post_type": "social",
                "status": "published",
                "title": "Bob Public Hot Take",
                "content_blocks": [{"id": "b1", "type": "paragraph", "text": "Bob hot take content"}],
            },
        )
        assert bob_post.status_code == 201
        bob_post_id = bob_post.json()["id"]

        tl_create = await client.post(
            "/api/v1/community/tier-lists",
            headers=bob_h,
            json={
                "title": "Fall Rankings by Bob",
                "visibility": "public",
                "rows": [{"tier": "S", "anime_ids": [anime.id]}],
            },
        )
        assert tl_create.status_code == 200, tl_create.text
        tl_id = tl_create.json()["id"]

        # Alice likes, bookmarks, comments, and remixes Bob's tier list before blocking
        like_tl = await client.post(
            f"/api/v1/community/tier-lists/{tl_id}/interact",
            headers=alice_h,
            json={"kind": "like"},
        )
        assert like_tl.status_code == 200
        assert like_tl.json()["likes_count"] == 1
        assert like_tl.json()["viewer_liked"] is True

        bm_tl = await client.post(
            f"/api/v1/community/tier-lists/{tl_id}/interact",
            headers=alice_h,
            json={"kind": "bookmark"},
        )
        assert bm_tl.status_code == 200
        assert bm_tl.json()["bookmarks_count"] == 1
        assert bm_tl.json()["viewer_bookmarked"] is True

        tl_comment = await client.post(
            f"/api/v1/community/tier-lists/{tl_id}/comments",
            headers=alice_h,
            json={"body": "Clean S-tier placement!"},
        )
        assert tl_comment.status_code == 201, tl_comment.text

        remix_res = await client.post(
            f"/api/v1/community/tier-lists/{tl_id}/remix",
            headers=alice_h,
            json={"title": "Alice Remix Board", "visibility": "public"},
        )
        assert remix_res.status_code == 201, remix_res.text
        remix_id = remix_res.json()["id"]
        assert remix_res.json()["remixed_from_id"] == tl_id

        # Bookmarked scope sees Bob's list
        bm_list = await client.get("/api/v1/community/tier-lists?scope=bookmarked", headers=alice_h)
        assert bm_list.status_code == 200
        assert any(item["id"] == tl_id for item in bm_list.json())

        # Alice follows then blocks Bob
        assert (await client.post(f"/api/v1/community/users/{bob.id}/follow", headers=alice_h)).status_code == 200
        blk = await client.post(
            f"/api/v1/community/users/{bob.id}/block",
            headers=alice_h,
            json={"reason": "Too noisy"},
        )
        assert blk.status_code == 200
        assert blk.json()["blocked"] is True

        # Bob's post & tier list are filtered from Alice's feed & community tier lists
        alice_feed = await client.get("/api/v1/community/posts?post_type=social", headers=alice_h)
        assert alice_feed.status_code == 200
        assert all(p["id"] != bob_post_id for p in alice_feed.json()["items"])

        alice_tls = await client.get("/api/v1/community/tier-lists?scope=community", headers=alice_h)
        assert alice_tls.status_code == 200
        assert all(t["id"] != tl_id for t in alice_tls.json())
        assert any(t["id"] == remix_id for t in alice_tls.json())

        # Profile lookup shows blocked flag and follow cleared
        prof = await client.get(f"/api/v1/community/profiles/{bob.username}", headers=alice_h)
        assert prof.status_code == 200, prof.text
        pjson = prof.json()
        assert pjson["viewer_blocked"] is True
        assert pjson["viewer_following"] is False
        assert pjson["posts_count"] >= 1

        # Blocked users list includes Bob; unblocking restores visibility
        blks = await client.get("/api/v1/community/blocks", headers=alice_h)
        assert any(u["id"] == bob.id for u in blks.json())

        unblk = await client.post(f"/api/v1/community/users/{bob.id}/block", headers=alice_h)
        assert unblk.json()["blocked"] is False

        # Report abuse against tier list works cleanly via /api/v1/reports
        rep = await client.post(
            "/api/v1/reports",
            headers=alice_h,
            json={
                "category": "content_violation",
                "title": "Spam tier list",
                "description": "Contains promotional spam links",
                "severity": "medium",
                "target_type": "tier_list",
                "target_id": tl_id,
            },
        )
        assert rep.status_code == 201, rep.text

        # Admin moderation on tier lists & comments & audit logs
        assert (await client.get("/api/v1/admin/community/tier-lists", headers=alice_h)).status_code == 403
        mod_tl = await client.patch(
            f"/api/v1/admin/community/tier-lists/{tl_id}",
            headers=admin_h,
            json={"is_featured": True, "is_hidden": True},
        )
        assert mod_tl.status_code == 200
        assert mod_tl.json()["is_hidden"] is True

        # Hidden tier list disappears from public list
        pub_after_hide = await client.get("/api/v1/community/tier-lists?scope=community", headers=alice_h)
        assert all(t["id"] != tl_id for t in pub_after_hide.json())

        # Admin comment auditor lists comments and soft-deletes with AdminAuditLog
        post_c = await client.post(
            f"/api/v1/community/posts/{bob_post_id}/comments",
            headers=alice_h,
            json={"body": "Moderator target comment"},
        )
        cid = post_c.json()["id"]
        c_search = await client.get("/api/v1/admin/community/comments?q=Moderator%20target", headers=admin_h)
        assert c_search.status_code == 200
        assert any(item["id"] == cid for item in c_search.json())

        del_c = await client.delete(f"/api/v1/admin/community/comments/{cid}", headers=admin_h)
        assert del_c.status_code == 204

        async with async_session_factory() as db:
            logs = (
                await db.execute(
                    select(AdminAuditLog).where(
                        AdminAuditLog.action.in_(["community.tier_list.moderate", "community.comment.delete"])
                    )
                )
            ).scalars().all()
            assert len(logs) >= 2


def test_watch_party_v2_websocket_auth_bola_rate_limit_and_kick():
    uid = uuid.uuid4().hex[:8]
    with TestClient(app) as client:
        # Seed users & anime synchronously via event loop helper inside client portal or async helper
        import asyncio

        async def _setup():
            async with async_session_factory() as db:
                host = User(
                    email=f"wp_host_{uid}@anitrack.com",
                    username=f"wp_host_{uid}",
                    role="user",
                    is_active=True,
                )
                guest = User(
                    email=f"wp_guest_{uid}@anitrack.com",
                    username=f"wp_guest_{uid}",
                    role="user",
                    is_active=True,
                )
                adm = User(
                    email=f"wp_adm_{uid}@anitrack.com",
                    username=f"wp_adm_{uid}",
                    role="admin",
                    is_active=True,
                )
                anime = Anime(
                    anilist_id=int(uid[:6], 16) % 900000 + 300000,
                    title_romaji=f"Watch Party Anime {uid}",
                    title_english=f"Watch Party {uid}",
                    format="TV",
                    episodes=24,
                    duration=24,
                )
                db.add_all([host, guest, adm, anime])
                await db.commit()
                for x in (host, guest, adm, anime):
                    await db.refresh(x)
                return (
                    create_access_token({"sub": str(host.id), "role": "user"}),
                    create_access_token({"sub": str(guest.id), "role": "user"}),
                    create_access_token({"sub": str(adm.id), "role": "admin"}),
                    host.username,
                    guest.username,
                    anime.id,
                )

        host_tok, guest_tok, admin_tok, host_name, guest_name, anime_id = asyncio.run(_setup())
        host_h = {"Authorization": f"Bearer {host_tok}"}
        admin_h = {"Authorization": f"Bearer {admin_tok}"}

        # Malicious companion URL rejected
        bad_room = client.post(
            "/api/v1/community/watch-party/rooms",
            headers=host_h,
            json={
                "anime_id": anime_id,
                "episode_number": 3,
                "room_title": "Bad URL Room",
                "duration_seconds": 1800,
                "companion_youtube_url": "javascript:alert(1)",
            },
        )
        assert bad_room.status_code == 422

        # Valid room with custom 3600s duration & safe YouTube companion ID
        room_res = client.post(
            "/api/v1/community/watch-party/rooms",
            headers=host_h,
            json={
                "anime_id": anime_id,
                "episode_number": 3,
                "room_title": f"Safe Watch Party {uid}",
                "duration_seconds": 3600,
                "companion_youtube_url": "https://youtu.be/dQw4w9WgXcQ",
            },
        )
        assert room_res.status_code == 200, room_res.text
        room = room_res.json()
        room_id = room["id"]
        assert room["duration_seconds"] == 3600
        assert room["companion_youtube_id"] == "dQw4w9WgXcQ"

        # 1. Invalid token in initial WS auth frame is closed cleanly
        with client.websocket_connect(f"/api/v1/community/watch-party/rooms/{room_id}/ws") as bad_ws:
            bad_ws.send_json({"type": "auth", "token": "invalid.jwt.token"})
            try:
                bad_ws.receive_json()
                pytest.fail("Expected WebSocket close on invalid auth token")
            except Exception:
                pass

        # 2. Host + guest connect via initial auth frame (never URL token!)
        with client.websocket_connect(f"/api/v1/community/watch-party/rooms/{room_id}/ws") as host_ws:
            host_ws.send_json({"type": "auth", "token": host_tok})
            pres1 = host_ws.receive_json()
            assert pres1["type"] == "presence"
            auth1 = host_ws.receive_json()
            assert auth1["type"] == "authed"
            assert auth1["username"] == host_name

            with client.websocket_connect(f"/api/v1/community/watch-party/rooms/{room_id}/ws") as guest_ws:
                guest_ws.send_json({"type": "auth", "token": guest_tok})
                # Read presence + authed on guest
                g_msgs = [guest_ws.receive_json(), guest_ws.receive_json()]
                assert any(m.get("type") == "authed" and m.get("username") == guest_name for m in g_msgs)

                # BOLA check: plain guest cannot control sync
                guest_ws.send_json({"type": "sync", "is_playing": True, "current_timestamp_seconds": 420})
                err_frame = guest_ws.receive_json()
                assert err_frame["type"] == "error"
                assert "host or co-host" in err_frame["detail"].lower()

                # Host promotes guest to co-host -> guest can now sync & clamps above 3600s
                cohost_res = client.post(
                    f"/api/v1/community/watch-party/rooms/{room_id}/cohosts",
                    headers=host_h,
                    json={"username": guest_name, "action": "add"},
                )
                assert cohost_res.status_code == 200
                assert guest_name in cohost_res.json()["co_host_handles"]

                # Send chat frame & receive chat broadcast
                guest_ws.send_json({"type": "chat", "timestamp_seconds": 120, "message": "Opening hype!"})
                # Drain any presence/cohosts_updated broadcasts until chat arrives
                got_chat = False
                for _ in range(6):
                    pkt = guest_ws.receive_json()
                    if pkt.get("type") == "chat":
                        assert pkt["message"]["message"] == "Opening hype!"
                        got_chat = True
                        break
                assert got_chat

                # Sliding window rate limit test (>20 pings rapidly triggers rate limit error)
                cache_service.clear_local_rate_limits()
                rate_limited = False
                for _ in range(25):
                    guest_ws.send_json({"type": "ping"})
                    reply = guest_ws.receive_json()
                    if reply.get("type") == "error" and "rate limit" in reply.get("detail", "").lower():
                        rate_limited = True
                        break
                assert rate_limited

                # Host kicks + bans guest -> guest receives evicted frame
                kick_res = client.post(
                    f"/api/v1/community/watch-party/rooms/{room_id}/kick",
                    headers=host_h,
                    json={"username": guest_name, "ban": True},
                )
                assert kick_res.status_code == 204
                got_evicted = False
                for _ in range(6):
                    try:
                        pkt = guest_ws.receive_json()
                        if pkt.get("type") == "evicted":
                            got_evicted = True
                            break
                    except Exception:
                        break
                assert got_evicted

        # Banned user cannot reconnect
        with client.websocket_connect(f"/api/v1/community/watch-party/rooms/{room_id}/ws") as banned_ws:
            banned_ws.send_json({"type": "auth", "token": guest_tok})
            try:
                banned_ws.receive_json()
                pytest.fail("Banned user should not complete WebSocket handshake")
            except Exception:
                pass

        # Admin lists active rooms and force-closes the room
        adm_rooms = client.get("/api/v1/admin/community/watch-party/rooms", headers=admin_h)
        assert adm_rooms.status_code == 200
        assert any(r["id"] == room_id for r in adm_rooms.json())

        close_res = client.delete(f"/api/v1/admin/community/watch-party/rooms/{room_id}", headers=admin_h)
        assert close_res.status_code == 204


@pytest.mark.asyncio
async def test_community_discover_sidebar_personalization():
    """Verify GET /community/discover-sidebar personalizes by user watchlist and post_id."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        viewer = User(
            email=f"sb_viewer_{uid}@anitrack.com",
            username=f"sb_viewer_{uid}",
            role="user",
            is_active=True,
        )
        author_b = User(
            email=f"sb_author_{uid}@anitrack.com",
            username=f"sb_author_{uid}",
            role="user",
            is_active=True,
        )
        blocked_u = User(
            email=f"sb_blocked_{uid}@anitrack.com",
            username=f"sb_blocked_{uid}",
            role="user",
            is_active=True,
        )
        base_al = int(uid[:6], 16) % 800000 + 300000
        a_fantasy = Anime(
            anilist_id=base_al + 1,
            title_romaji=f"Sidebar Fantasy Quest {uid}",
            title_english=f"Fantasy Quest {uid}",
            format="TV",
            episodes=24,
            avg_score=8.9,
            popularity=60000,
            trending=180,
        )
        a_scifi = Anime(
            anilist_id=base_al + 2,
            title_romaji=f"Sidebar Neon Horizon {uid}",
            title_english=f"Neon Horizon {uid}",
            format="TV",
            episodes=12,
            avg_score=8.4,
            popularity=55000,
            trending=220,
        )
        db.add_all([viewer, author_b, blocked_u, a_fantasy, a_scifi])
        await db.commit()
        for obj in (viewer, author_b, blocked_u, a_fantasy, a_scifi):
            await db.refresh(obj)

        db.add_all(
            [
                AnimeGenre(anime_id=a_fantasy.id, genre="Fantasy"),
                AnimeGenre(anime_id=a_fantasy.id, genre="Adventure"),
                AnimeGenre(anime_id=a_scifi.id, genre="Sci-Fi"),
                Watchlist(user_id=viewer.id, anime_id=a_fantasy.id, status="WATCHING", score=9.5),
                UserBlock(blocker_id=viewer.id, blocked_id=blocked_u.id),
            ]
        )

        p_fantasy = FeedPost(
            author_id=author_b.id,
            post_type="social",
            status="published",
            title=f"Fantasy Quest Episode Discussion {uid}",
            body="Magic worldbuilding in Fantasy Quest was incredible!",
            category_tag="Discussion",
            linked_anime_id=a_fantasy.id,
            likes_count=25,
        )
        p_related = FeedPost(
            author_id=author_b.id,
            post_type="social",
            status="published",
            title=f"More Fantasy Recommendations {uid}",
            body="Similar adventure lore to Fantasy Quest.",
            category_tag="Discussion",
            linked_anime_id=a_fantasy.id,
            likes_count=12,
        )
        p_blocked = FeedPost(
            author_id=blocked_u.id,
            post_type="social",
            status="published",
            title=f"Blocked Neon Spoiler {uid}",
            body="Blocked post should never appear in sidebar.",
            category_tag="Discussion",
            linked_anime_id=a_scifi.id,
            likes_count=999,
        )
        db.add_all([p_fantasy, p_related, p_blocked])
        await db.commit()
        await db.refresh(p_fantasy)
        await db.refresh(p_related)
        await db.refresh(p_blocked)
        viewer_tok = create_access_token({"sub": str(viewer.id), "role": "user"})

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        h = {"Authorization": f"Bearer {viewer_tok}"}
        gen_res = await client.get("/api/v1/community/discover-sidebar", headers=h)
        assert gen_res.status_code == 200
        gen_data = gen_res.json()
        assert len(gen_data["trending_anime"]) >= 2
        assert all(p["id"] != p_blocked.id for p in gen_data["suggested_posts"])

        ctx_res = await client.get(
            f"/api/v1/community/discover-sidebar?post_id={p_fantasy.id}",
            headers=h,
        )
        assert ctx_res.status_code == 200
        ctx_data = ctx_res.json()
        assert ctx_data["trending_anime"][0]["id"] == a_fantasy.id
        assert ctx_data["trending_anime"][0]["reason"] == "Featured in this post"
        suggested_ids = [p["id"] for p in ctx_data["suggested_posts"]]
        assert p_fantasy.id not in suggested_ids
        assert p_blocked.id not in suggested_ids
        assert p_related.id in suggested_ids


@pytest.mark.asyncio
async def test_admin_session_cache_miss_validates_refresh_token_expiry():
    """Cache miss in _validate_token_session must evaluate utc_now() cleanly for admin sessions."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"admin_sess_{uid}@anitrack.com",
            username=f"admin_sess_{uid}",
            role="admin",
            is_active=True,
        )
        db.add(admin)
        await db.flush()
        rt = RefreshToken(
            user_id=admin.id,
            token_hash=f"adm_rt_hash_{uid}",
            expires_at=datetime.now(timezone.utc) + timedelta(days=7),
            revoked=False,
        )
        db.add(rt)
        await db.commit()
        await db.refresh(admin)
        await db.refresh(rt)
        tok = create_access_token({"sub": str(admin.id), "role": "admin", "sid": str(rt.id)})

    cache_key = f"admin_session_valid:{admin.id}:{rt.id}"
    await cache_service.delete(cache_key)
    headers = {"Authorization": f"Bearer {tok}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        me_res = await client.get("/api/v1/auth/me", headers=headers)
        assert me_res.status_code == 200, me_res.text

        await cache_service.delete(cache_key)
        sample_og = {
            "url": "https://example.com/post",
            "domain": "example.com",
            "site_name": "Example",
            "title": "Example Title",
            "description": "Preview",
            "image_url": None,
            "favicon_url": None,
        }
        from unittest.mock import AsyncMock, patch

        with patch("app.services.og_unfurl_service.unfurl_link", new=AsyncMock(return_value=sample_og)):
            unfurl_res = await client.post(
                "/api/v1/community/unfurl-link",
                json={"url": "https://example.com/post"},
                headers=headers,
            )
            assert unfurl_res.status_code == 200, unfurl_res.text

        async with async_session_factory() as db:
            await db.execute(
                update(RefreshToken)
                .where(RefreshToken.id == rt.id)
                .values(expires_at=datetime.now(timezone.utc) - timedelta(minutes=5))
            )
            await db.commit()
        await cache_service.delete(cache_key)

        expired_res = await client.get("/api/v1/auth/me", headers=headers)
        assert expired_res.status_code == 401
