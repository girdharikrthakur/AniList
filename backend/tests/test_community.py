import io
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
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

        # 2. Regular user cannot create 'news' post, but CAN create 'social' post
        denied = await client.post("/api/v1/community/posts", json=news_payload, headers=user_headers)
        assert denied.status_code == 403

        social_payload = {
            "post_type": "social",
            "title": "My Top 3 Sakuga Moments",
            "category_tag": "Discussion",
            "content_blocks": [
                {"id": "s1", "type": "paragraph", "text": "Look at that key animation cut!"},
                {"id": "s2", "type": "rating_card", "title": "Scorecard", "scores": {"Animation": 10.0}},
            ],
        }
        res2 = await client.post("/api/v1/community/posts", json=social_payload, headers=user_headers)
        assert res2.status_code == 201, res2.text
        social_post = res2.json()
        post_id = social_post["id"]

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

        # 5. Author edits their rich post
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
        upload_res = await client.post(
            "/api/v1/uploads/images",
            files={"file": ("panel.png", io.BytesIO(b"\x89PNG\r\n\x1a\nfake"), "image/png")},
            headers=user_headers,
        )
        assert upload_res.status_code == 201
        assert upload_res.json()["url"].startswith("/media/uploads/")
