from datetime import datetime, timedelta, timezone
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, update

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import AdminAuditLog
from app.models.community import FeedPost, PostComment, PostHashtag, UserBlock
from app.models.notifications import UserNotification
from app.models.user import User


async def _seed_actors():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"cp_admin_{uid}@anitrack.com",
            username=f"cp_admin_{uid}",
            role="super_admin",
            is_active=True,
        )
        alice = User(
            email=f"cp_alice_{uid}@anitrack.com",
            username=f"cp_alice_{uid}",
            role="user",
            is_active=True,
        )
        bob = User(
            email=f"cp_bob_{uid}@anitrack.com",
            username=f"cp_bob_{uid}",
            role="user",
            is_active=True,
        )
        blocked = User(
            email=f"cp_blk_{uid}@anitrack.com",
            username=f"cp_blk_{uid}",
            role="user",
            is_active=True,
        )
        db.add_all([admin, alice, bob, blocked])
        await db.commit()
        for obj in (admin, alice, bob, blocked):
            await db.refresh(obj)
        db.add(UserBlock(blocker_id=alice.id, blocked_id=blocked.id, reason="test"))
        await db.commit()
        tokens = {
            "admin": create_access_token({"sub": str(admin.id), "role": "super_admin"}),
            "alice": create_access_token({"sub": str(alice.id), "role": "user"}),
            "bob": create_access_token({"sub": str(bob.id), "role": "user"}),
            "blocked": create_access_token({"sub": str(blocked.id), "role": "user"}),
        }
        return admin, alice, bob, blocked, tokens


@pytest.mark.asyncio
async def test_utc_timestamps_have_z_suffix():
    _admin, alice, bob, _blocked, tokens = await _seed_actors()
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        create_res = await client.post(
            "/api/v1/community/posts",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={
                "post_type": "social",
                "title": "UTC Check",
                "body": "Testing explicit UTC Z timestamps",
                "category_tag": "Discussion",
                "status": "published",
            },
        )
        assert create_res.status_code in (200, 201), create_res.text
        post_data = create_res.json()
        post_id = post_data["id"]
        assert post_data["created_at"].endswith("Z")

        feed_res = await client.get("/api/v1/community/posts?post_type=social")
        assert feed_res.status_code == 200
        item = next(p for p in feed_res.json()["items"] if p["id"] == post_id)
        assert item["created_at"].endswith("Z")

        comment_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            headers={"Authorization": f"Bearer {tokens['bob']}"},
            json={"body": "Fresh reply"},
        )
        assert comment_res.status_code in (200, 201), comment_res.text
        comment_data = comment_res.json()
        assert comment_data["created_at"].endswith("Z")

        replies_res = await client.get(
            f"/api/v1/community/profiles/{bob.username}/tabs?tab=replies"
        )
        assert replies_res.status_code == 200, replies_res.text
        replies = replies_res.json()["replies"]
        assert len(replies) >= 1
        assert replies[0]["created_at"].endswith("Z")


@pytest.mark.asyncio
async def test_edit_window_free_60s_vs_pro_unlimited_and_drafts():
    _admin, alice, _bob, _blocked, tokens = await _seed_actors()
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        # Published post editable within 60s
        pub_res = await client.post(
            "/api/v1/community/posts",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={
                "post_type": "social",
                "title": "Initial",
                "body": "Initial published body",
                "category_tag": "Discussion",
                "status": "published",
            },
        )
        assert pub_res.status_code in (200, 201), pub_res.text
        post_id = pub_res.json()["id"]

        ok_edit = await client.patch(
            f"/api/v1/community/posts/{post_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Edited quickly within window"},
        )
        assert ok_edit.status_code == 200, ok_edit.text

        # Draft post older than 60s stays editable for Free user
        draft_res = await client.post(
            "/api/v1/community/posts",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={
                "post_type": "social",
                "title": "Old Draft",
                "body": "Draft body",
                "category_tag": "Discussion",
                "status": "draft",
            },
        )
        assert draft_res.status_code in (200, 201), draft_res.text
        draft_id = draft_res.json()["id"]

        # Create comment and backdate both published post & comment > 60s
        comment_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Initial comment"},
        )
        assert comment_res.status_code in (200, 201), comment_res.text
        comment_id = comment_res.json()["id"]

        old_ts = datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(seconds=120)
        async with async_session_factory() as db:
            await db.execute(
                update(FeedPost)
                .where(FeedPost.id.in_([post_id, draft_id]))
                .values(created_at=old_ts)
            )
            await db.execute(
                update(PostComment)
                .where(PostComment.id == comment_id)
                .values(created_at=old_ts)
            )
            await db.commit()

        # Draft still editable
        draft_edit = await client.patch(
            f"/api/v1/community/posts/{draft_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Updated old draft"},
        )
        assert draft_edit.status_code == 200, draft_edit.text

        # Free user blocked on >60s published post & comment
        late_post = await client.patch(
            f"/api/v1/community/posts/{post_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Too late edit"},
        )
        assert late_post.status_code == 403, late_post.text

        late_comment = await client.patch(
            f"/api/v1/community/comments/{comment_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Too late comment edit"},
        )
        assert late_comment.status_code == 403, late_comment.text

        # Non-admin cannot toggle Pro
        denied_pro = await client.patch(
            f"/api/v1/admin/users/{alice.id}/pro",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"is_pro": True},
        )
        assert denied_pro.status_code == 403

        # Admin toggles Alice to Pro + audit log recorded
        grant_pro = await client.patch(
            f"/api/v1/admin/users/{alice.id}/pro",
            headers={"Authorization": f"Bearer {tokens['admin']}"},
            json={"is_pro": True},
        )
        assert grant_pro.status_code == 200, grant_pro.text
        assert grant_pro.json()["is_pro"] is True

        async with async_session_factory() as db:
            logs = (
                await db.execute(
                    select(AdminAuditLog).where(
                        AdminAuditLog.action == "user.pro_toggle",
                        AdminAuditLog.target_id == str(alice.id),
                    )
                )
            ).scalars().all()
            assert len(logs) >= 1

        # Pro user can now edit >60s published post & comment and author.is_pro is True
        pro_post = await client.patch(
            f"/api/v1/community/posts/{post_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Updated as Pro"},
        )
        assert pro_post.status_code == 200, pro_post.text
        assert pro_post.json()["author"]["is_pro"] is True

        pro_comment = await client.patch(
            f"/api/v1/community/comments/{comment_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": "Updated comment as Pro"},
        )
        assert pro_comment.status_code == 200, pro_comment.text
        assert pro_comment.json()["author"]["is_pro"] is True


@pytest.mark.asyncio
async def test_nested_replies_depth_6():
    _admin, alice, bob, _blocked, tokens = await _seed_actors()
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        post_res = await client.post(
            "/api/v1/community/posts",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={
                "post_type": "social",
                "title": "Deep Thread",
                "body": "Nested replies depth test",
                "category_tag": "Discussion",
                "status": "published",
            },
        )
        post_id = post_res.json()["id"]
        parent_id = None
        for depth in range(6):
            r = await client.post(
                f"/api/v1/community/posts/{post_id}/comments",
                headers={"Authorization": f"Bearer {tokens['bob']}"},
                json={"body": f"Depth {depth}", "parent_id": parent_id},
            )
            assert r.status_code in (200, 201), r.text
            parent_id = r.json()["id"]

        detail = await client.get(f"/api/v1/community/posts/{post_id}")
        assert detail.status_code == 200
        node = detail.json()["comments"][0]
        seen_depth = 1
        while node.get("replies"):
            node = node["replies"][0]
            seen_depth += 1
        assert seen_depth == 6


@pytest.mark.asyncio
async def test_mentions_hashtags_suggest_filter_and_notifications():
    _admin, alice, bob, blocked, tokens = await _seed_actors()
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        tag_primary = f"frieren{uuid.uuid4().hex[:5]}"
        tag_old = f"oldtag{uuid.uuid4().hex[:5]}"
        tag_new = f"newtag{uuid.uuid4().hex[:5]}"

        create_res = await client.post(
            "/api/v1/community/posts",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={
                "post_type": "social",
                "title": "Mentions and Tags",
                "body": f"Hey @{bob.username} @{alice.username} @{blocked.username} #{tag_primary} #{tag_old}",
                "category_tag": "Discussion",
                "status": "published",
            },
        )
        assert create_res.status_code in (200, 201), create_res.text
        post_id = create_res.json()["id"]

        # Hashtag filter matches normalized lowercase
        hit = await client.get(
            f"/api/v1/community/posts?post_type=social&hashtag={tag_primary.upper()}"
        )
        assert hit.status_code == 200
        assert any(p["id"] == post_id for p in hit.json()["items"])

        miss = await client.get(
            "/api/v1/community/posts?post_type=social&hashtag=nonexistentxyz999"
        )
        assert miss.status_code == 200
        assert miss.json()["items"] == []

        # Suggest endpoints
        ht_sug = await client.get(
            f"/api/v1/community/hashtags/suggest?q={tag_primary[:6]}"
        )
        assert ht_sug.status_code == 200
        assert any(
            item["tag"] == tag_primary and item["posts_count"] >= 1
            for item in ht_sug.json()["items"]
        )

        mn_sug = await client.get(
            "/api/v1/community/mentions/suggest?q=cp_bob",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
        )
        assert mn_sug.status_code == 200
        assert any(
            item["username"] == bob.username and "is_pro" in item
            for item in mn_sug.json()["items"]
        )

        # Mention notifications: Bob notified; self (Alice) & blocked skipped
        async with async_session_factory() as db:
            notifs = (
                await db.execute(
                    select(UserNotification).where(
                        UserNotification.category == "community_mention",
                        UserNotification.route == f"/post/{post_id}",
                    )
                )
            ).scalars().all()
            notified_user_ids = {n.user_id for n in notifs}
            assert bob.id in notified_user_ids
            assert alice.id not in notified_user_ids
            assert blocked.id not in notified_user_ids

        # Updating post re-indexes hashtags
        upd = await client.patch(
            f"/api/v1/community/posts/{post_id}",
            headers={"Authorization": f"Bearer {tokens['alice']}"},
            json={"body": f"Updated #{tag_primary} #{tag_new}"},
        )
        assert upd.status_code == 200, upd.text
        async with async_session_factory() as db:
            tags = {
                row.tag
                for row in (
                    await db.execute(
                        select(PostHashtag).where(PostHashtag.post_id == post_id)
                    )
                ).scalars().all()
            }
            assert tag_primary in tags
            assert tag_new in tags
            assert tag_old not in tags
