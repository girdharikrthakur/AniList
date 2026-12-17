import io
import uuid
from PIL import Image
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.user import User


@pytest.mark.asyncio
async def test_community_feed_social_editor_interactions_and_comments():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin_user = User(
                email=f"cadmin_{uid}@anitrack.com",
                username=f"cadmin_{uid}",
                role="super_admin",
                is_active=True,
            )
            normal_user = User(
                email=f"cuser_{uid}@anitrack.com",
                username=f"cuser_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([admin_user, normal_user])
            await db.commit()
            await db.refresh(admin_user)
            await db.refresh(normal_user)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})
            user_token = create_access_token({"sub": str(normal_user.id), "role": "user"})

        admin_headers = {"Authorization": f"Bearer {admin_token}"}
        user_headers = {"Authorization": f"Bearer {user_token}"}

        # 1. Admin creates a rich News article with YouTube block
        news_payload = {
            "post_type": "news",
            "title": "Season Finale Broadcast Announced",
            "category_tag": "News",
            "source_name": "AniTrack Desk",
            "style": {"accent": "cyan", "font_style": "serif", "layout": "editorial"},
            "content_blocks": [
                {"id": "b1", "type": "heading", "level": 2, "text": "Broadcast Details"},
                {"id": "b2", "type": "paragraph", "text": "Special 1-hour episode airs Friday."},
                {"id": "b3", "type": "youtube", "url": "https://youtu.be/dQw4w9WgXcQ", "caption": "Trailer"},
            ],
        }
        res = await client.post("/api/v1/community/posts", json=news_payload, headers=admin_headers)
        assert res.status_code == 201, res.text
        news_post = res.json()
        assert news_post["post_type"] == "news"
        assert news_post["content_blocks"][2]["video_id"] == "dQw4w9WgXcQ"

        # 2. Regular user cannot create 'news' post or submit rich editorial blocks,
        #    but CAN create lightweight Twitter-style 'social' posts
        denied = await client.post("/api/v1/community/posts", json=news_payload, headers=user_headers)
        assert denied.status_code == 403

        rich_social_denied = await client.post(
            "/api/v1/community/posts",
            json={
                "post_type": "social",
                "title": "Editorial Scorecard Attempt",
                "category_tag": "Discussion",
                "content_blocks": [
                    {"id": "s1", "type": "paragraph", "text": "Body"},
                    {"id": "s2", "type": "rating_card", "title": "Scorecard", "scores": {"Animation": 10.0}},
                ],
            },
            headers=user_headers,
        )
        assert rich_social_denied.status_code == 403

        social_payload = {
            "post_type": "social",
            "status": "published",
            "title": "My Top 3 Sakuga Moments",
            "category_tag": "Discussion",
            "content_blocks": [
                {"id": "s1", "type": "paragraph", "text": "Look at that key animation cut!"},
                {"id": "s2", "type": "spoiler", "title": "Spoiler Note", "text": "Final episode twist!"},
            ],
        }
        res2 = await client.post("/api/v1/community/posts", json=social_payload, headers=user_headers)
        assert res2.status_code == 201, res2.text
        social_post = res2.json()
        post_id = social_post["id"]
        # Lightweight social posts publish directly when the user clicks Post
        assert social_post["status"] == "published"

        # 3. Feed listing returns cards with interactions only (NO comments field!)
        feed_res = await client.get("/api/v1/community/posts?post_type=social", headers=admin_headers)
        assert feed_res.status_code == 200
        feed_items = feed_res.json()["items"]
        matched = [item for item in feed_items if item["id"] == post_id]
        assert len(matched) == 1
        assert "comments" not in matched[0]

        # 4. Interactions toggle (like + reaction)
        inter_res = await client.post(
            f"/api/v1/community/posts/{post_id}/interact",
            json={"kind": "like", "reaction_type": "fire"},
            headers=admin_headers,
        )
        assert inter_res.status_code == 200
        assert inter_res.json()["likes_count"] == 1
        assert inter_res.json()["viewer_liked"] is True
        assert inter_res.json()["viewer_reaction"] == "fire"

        # 5. Author edits their published social post -> stays published
        edit_res = await client.patch(
            f"/api/v1/community/posts/{post_id}",
            json={
                "title": "My Top 5 Sakuga Moments (Updated)",
                "content_blocks": [
                    {"id": "s1", "type": "paragraph", "text": "Updated body text."},
                ],
            },
            headers=user_headers,
        )
        assert edit_res.status_code == 200
        assert edit_res.json()["title"] == "My Top 5 Sakuga Moments (Updated)"
        assert edit_res.json()["edited_at"] is not None
        assert edit_res.json()["status"] == "published"

        # Moderator can reject a post, and author editing a rejected post goes to pending_review until re-approved
        rej_res = await client.post(
            f"/api/v1/admin/community/posts/{post_id}/review",
            json={"action": "reject", "review_notes": "Needs clarification"},
            headers=admin_headers,
        )
        assert rej_res.status_code == 200
        assert rej_res.json()["status"] == "rejected"

        resubmit_res = await client.patch(
            f"/api/v1/community/posts/{post_id}",
            json={"status": "published", "body": "Clarified details."},
            headers=user_headers,
        )
        assert resubmit_res.status_code == 200
        assert resubmit_res.json()["status"] == "pending_review"

        re_approve = await client.post(
            f"/api/v1/admin/community/posts/{post_id}/review",
            json={"action": "approve", "review_notes": "Modifications verified"},
            headers=admin_headers,
        )
        assert re_approve.status_code == 200
        assert re_approve.json()["status"] == "published"

        # 6. Full-page comments + nested reply
        c1_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            json={"body": "Totally agree on #1!"},
            headers=admin_headers,
        )
        assert c1_res.status_code == 201
        parent_id = c1_res.json()["id"]

        c2_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            json={"body": "Thanks! Which studio is your favorite?", "parent_id": parent_id},
            headers=user_headers,
        )
        assert c2_res.status_code == 201

        detail_res = await client.get(f"/api/v1/community/posts/{post_id}", headers=user_headers)
        assert detail_res.status_code == 200
        detail = detail_res.json()
        assert detail["comments_count"] == 2
        assert len(detail["comments"]) == 1
        assert len(detail["comments"][0]["replies"]) == 1

        # 7. User follow toggle
        author_id = social_post["author"]["id"]
        follow_res = await client.post(
            f"/api/v1/community/users/{author_id}/follow", headers=admin_headers
        )
        assert follow_res.status_code == 200
        assert follow_res.json()["following"] is True

        # 8. Upload image attachment
        img_buf = io.BytesIO()
        Image.new("RGB", (10, 10), color="blue").save(img_buf, format="PNG")
        img_buf.seek(0)
        upload_res = await client.post(
            "/api/v1/uploads/images",
            files={"file": ("panel.png", img_buf, "image/png")},
            headers=user_headers,
        )
        assert upload_res.status_code == 201
        assert upload_res.json()["url"].startswith("/media/uploads/")

        # 9. Reviewer notes & reviewer identity must be hidden from unauthenticated public viewers
        public_detail = await client.get(f"/api/v1/community/posts/{post_id}")
        assert public_detail.status_code == 200
        assert public_detail.json()["review_notes"] is None
        assert public_detail.json()["reviewer_username"] is None
        assert public_detail.json()["reviewer_id"] is None


@pytest.mark.asyncio
async def test_community_moderation_policy_review_toggle_and_blocked_terms():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin = User(
                email=f"mod_admin_{uid}@anitrack.com",
                username=f"mod_admin_{uid}",
                role="admin",
                is_active=True,
            )
            member = User(
                email=f"mod_user_{uid}@anitrack.com",
                username=f"mod_user_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([admin, member])
            await db.commit()
            await db.refresh(admin)
            await db.refresh(member)

            admin_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(admin.id), 'role': 'admin'})}"
            }
            user_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(member.id), 'role': 'user'})}"
            }

        try:
            # Non-moderator user cannot read or update moderation policy
            assert (
                await client.get("/api/v1/admin/community/moderation-policy", headers=user_headers)
            ).status_code == 403

            # Admin enables social_post_review_required and sets blocked_post_terms
            upd = await client.put(
                "/api/v1/admin/community/moderation-policy",
                json={
                    "social_post_review_required": True,
                    "blocked_post_terms": ["forbidden-spoiler-link", "  SPAMWORD  ", "spamword"],
                },
                headers=admin_headers,
            )
            assert upd.status_code == 200, upd.text
            policy = upd.json()
            assert policy["social_post_review_required"] is True
            assert policy["blocked_post_terms"] == ["forbidden-spoiler-link", "SPAMWORD"]

            # 1. Blocked word inside title, body, or block rejects with 422
            blocked_res = await client.post(
                "/api/v1/community/posts",
                json={
                    "post_type": "social",
                    "status": "published",
                    "title": "Check this spamword",
                    "body": "Normal body",
                    "category_tag": "Discussion",
                },
                headers=user_headers,
            )
            assert blocked_res.status_code == 422

            blocked_blk_res = await client.post(
                "/api/v1/community/posts",
                json={
                    "post_type": "social",
                    "status": "published",
                    "category_tag": "Discussion",
                    "content_blocks": [
                        {"id": "b1", "type": "spoiler", "title": "Safe", "text": "Contains FORBIDDEN-SPOILER-LINK"},
                    ],
                },
                headers=user_headers,
            )
            assert blocked_blk_res.status_code == 422

            # 2. Clean post enters pending_review when social_post_review_required is enabled
            pending_res = await client.post(
                "/api/v1/community/posts",
                json={
                    "post_type": "social",
                    "status": "published",
                    "title": "Clean Thoughts",
                    "body": "Great episode direction!",
                    "category_tag": "Discussion",
                },
                headers=user_headers,
            )
            assert pending_res.status_code == 201, pending_res.text
            pending_post = pending_res.json()
            assert pending_post["status"] == "pending_review"

            # Admin approves it and blocked comment is still rejected
            appr = await client.post(
                f"/api/v1/admin/community/posts/{pending_post['id']}/review",
                json={"action": "approve"},
                headers=admin_headers,
            )
            assert appr.status_code == 200
            assert appr.json()["status"] == "published"

            bad_comment = await client.post(
                f"/api/v1/community/posts/{pending_post['id']}/comments",
                json={"body": "Click this forbidden-spoiler-link now"},
                headers=user_headers,
            )
            assert bad_comment.status_code == 422

            # 3. Disable review & clear blocked words -> direct publish & comment succeed
            reset_pol = await client.put(
                "/api/v1/admin/community/moderation-policy",
                json={"social_post_review_required": False, "blocked_post_terms": []},
                headers=admin_headers,
            )
            assert reset_pol.status_code == 200

            direct_res = await client.post(
                "/api/v1/community/posts",
                json={
                    "post_type": "social",
                    "status": "published",
                    "title": "Instant Post",
                    "body": "Auto-published after disabling review.",
                    "category_tag": "Discussion",
                },
                headers=user_headers,
            )
            assert direct_res.status_code == 201
            assert direct_res.json()["status"] == "published"
        finally:
            await client.put(
                "/api/v1/admin/community/moderation-policy",
                json={"social_post_review_required": False, "blocked_post_terms": []},
                headers=admin_headers,
            )


@pytest.mark.asyncio
async def test_community_rbac_idor_block_xss_and_watch_party_guards():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            analyst = User(
                email=f"analyst_{uid}@anitrack.com",
                username=f"analyst_{uid}",
                role="analyst",
                is_active=True,
            )
            editor = User(
                email=f"editor_{uid}@anitrack.com",
                username=f"editor_{uid}",
                role="catalog_editor",
                is_active=True,
            )
            author = User(
                email=f"author_{uid}@anitrack.com",
                username=f"author_{uid}",
                role="user",
                is_active=True,
            )
            admin = User(
                email=f"tadmin_{uid}@anitrack.com",
                username=f"tadmin_{uid}",
                role="admin",
                is_active=True,
            )
            guest = User(
                email=f"guest_{uid}@anitrack.com",
                username=f"guest_{uid}",
                role="user",
                is_active=True,
            )
            db.add_all([analyst, editor, author, admin, guest])
            ta1 = Anime(
                title_romaji=f"Guard A {uid}",
                title_english=f"Guard A {uid}",
                avg_score=85.0,
                popularity=15000,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            ta2 = Anime(
                title_romaji=f"Guard B {uid}",
                title_english=f"Guard B {uid}",
                avg_score=84.0,
                popularity=14000,
                status="FINISHED",
                format="TV",
                is_custom=True,
            )
            db.add_all([ta1, ta2])
            await db.commit()
            for u in (analyst, editor, author, admin, guest, ta1, ta2):
                await db.refresh(u)
            t_anime_ids = [ta1.id, ta2.id]

            analyst_h = {"Authorization": f"Bearer {create_access_token({'sub': str(analyst.id), 'role': 'analyst'})}"}
            editor_h = {"Authorization": f"Bearer {create_access_token({'sub': str(editor.id), 'role': 'catalog_editor'})}"}
            author_h = {"Authorization": f"Bearer {create_access_token({'sub': str(author.id), 'role': 'user'})}"}
            admin_h = {"Authorization": f"Bearer {create_access_token({'sub': str(admin.id), 'role': 'admin'})}"}
            guest_h = {"Authorization": f"Bearer {create_access_token({'sub': str(guest.id), 'role': 'user'})}"}

        # 1. Block attribute & video_id & SVG validation
        for bad_block in [
            {"id": "x1", "type": "image", "attributes": {"url": "javascript:alert(1)"}},
            {"id": "x2", "type": "image", "url": "https://cdn.example.com/evil.svg"},
            {"id": "x3", "type": "youtube", "video_id": "abc?autoplay=1"},
        ]:
            bad_res = await client.post(
                "/api/v1/community/posts",
                json={"post_type": "social", "title": "Bad", "content_blocks": [bad_block]},
                headers=author_h,
            )
            assert bad_res.status_code == 422

        # 2. Author creates private draft; analyst cannot read, edit, or delete it
        draft_res = await client.post(
            "/api/v1/community/posts",
            json={"post_type": "social", "status": "draft", "title": "Secret Draft", "body": "Private text"},
            headers=author_h,
        )
        assert draft_res.status_code == 201
        draft_id = draft_res.json()["id"]

        assert (await client.get(f"/api/v1/community/posts/{draft_id}", headers=analyst_h)).status_code == 404
        assert (
            await client.patch(
                f"/api/v1/community/posts/{draft_id}",
                json={"title": "Hijacked"},
                headers=analyst_h,
            )
        ).status_code == 403
        assert (
            await client.post(
                "/api/v1/community/posts",
                json={"post_type": "news", "title": "Analyst News", "body": "Body"},
                headers=analyst_h,
            )
        ).status_code == 403

        # catalog_editor (lacks posts:moderate) cannot edit/approve another user's post via PATCH
        assert (
            await client.patch(
                f"/api/v1/community/posts/{draft_id}",
                json={"status": "published"},
                headers=editor_h,
            )
        ).status_code == 403

        # 3. Only admin can create tournaments; non-admins get 403, then admin creates & user votes
        user_create_denied = await client.post(
            "/api/v1/community/tournaments",
            json={
                "title": f"Denied Bracket {uid}",
                "season": "FALL",
                "year": 2026,
                "status": "active",
                "anime_ids": t_anime_ids,
            },
            headers=author_h,
        )
        assert user_create_denied.status_code == 403

        editor_create_denied = await client.post(
            "/api/v1/admin/tournaments",
            json={
                "title": f"Editor Denied Bracket {uid}",
                "season": "FALL",
                "year": 2026,
                "status": "active",
                "anime_ids": t_anime_ids,
            },
            headers=editor_h,
        )
        assert editor_create_denied.status_code == 403

        bracket_res = await client.post(
            "/api/v1/admin/tournaments",
            json={
                "title": f"Guard Bracket {uid}",
                "season": "FALL",
                "year": 2026,
                "status": "active",
                "anime_ids": t_anime_ids,
            },
            headers=admin_h,
        )
        assert bracket_res.status_code == 201
        tid = bracket_res.json()["id"]
        m0 = bracket_res.json()["matchups"][0]
        c1_id = m0["competitor1"]["anime_id"]
        base_votes = m0["competitor1"]["votes"]

        assert (
            await client.post(
                "/api/v1/community/tournaments/matchups/vote",
                json={"tournament_id": tid, "matchup_id": m0["id"], "anime_id": c1_id},
                headers=author_h,
            )
        ).status_code == 200
        # Repeated identical vote does not inflate tally
        assert (
            await client.post(
                "/api/v1/community/tournaments/matchups/vote",
                json={"tournament_id": tid, "matchup_id": m0["id"], "anime_id": c1_id},
                headers=author_h,
            )
        ).status_code == 200
        after_bracket = (
            await client.get(
                f"/api/v1/community/tournaments/current?tournament_id={tid}",
                headers=author_h,
            )
        ).json()
        assert after_bracket["matchups"][0]["competitor1"]["votes"] == base_votes + 1

        # Invalid anime_id rejected with 400
        assert (
            await client.post(
                "/api/v1/community/tournaments/matchups/vote",
                json={"tournament_id": tid, "matchup_id": m0["id"], "anime_id": 99999999},
                headers=author_h,
            )
        ).status_code == 400
        await client.delete(f"/api/v1/admin/tournaments/{tid}", headers=admin_h)

        # 4. Watch party sync restricted to host/admin (403 for non-host guest)
        room_res = await client.post(
            "/api/v1/community/watch-party/rooms",
            json={"anime_id": c1_id, "episode_number": 1, "room_title": "Ep 1 Party"},
            headers=author_h,
        )
        assert room_res.status_code == 200
        rid = room_res.json()["id"]

        guest_sync = await client.post(
            f"/api/v1/community/watch-party/rooms/{rid}/sync",
            json={"is_playing": True, "current_timestamp_seconds": 120},
            headers=guest_h,
        )
        assert guest_sync.status_code == 403

        host_sync = await client.post(
            f"/api/v1/community/watch-party/rooms/{rid}/sync",
            json={"is_playing": True, "current_timestamp_seconds": 120},
            headers=author_h,
        )
        assert host_sync.status_code == 200
        assert host_sync.json()["current_timestamp_seconds"] == 120
