import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.community import FeedPost
from app.models.user import User


@pytest.mark.asyncio
async def test_post_creation_requires_manager_verification_for_regular_users():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            regular_user = User(
                username=f"reg_writer_{uid}",
                email=f"reg_writer_{uid}@example.com",
                role="user",
                is_active=True,
            )
            db.add(regular_user)
            await db.commit()
            await db.refresh(regular_user)

            token = create_access_token({"sub": str(regular_user.id), "role": "user"})
            headers = {"Authorization": f"Bearer {token}"}

            # User submits a post into moderation review (default status="pending_review")
            payload = {
                "post_type": "social",
                "title": "My Exciting Community Post",
                "body": "Here is my regular user review.",
                "category_tag": "Discussion",
            }
            resp = await client.post("/api/v1/community/posts", json=payload, headers=headers)
            assert resp.status_code == 201, resp.text
            data = resp.json()

            # Must remain pending_review, NOT published, and stay hidden from public feed
            assert data["status"] == "pending_review"

            pub_resp = await client.get("/api/v1/community/posts")
            assert pub_resp.status_code == 200
            pub_items = pub_resp.json()["items"]
            assert all(item["id"] != data["id"] for item in pub_items)

            # Explicit status="published" on a safe social post publishes directly for authenticated users
            pub_social = await client.post(
                "/api/v1/community/posts",
                json={
                    "post_type": "social",
                    "status": "published",
                    "title": "Direct Community Post",
                    "body": "Ready for the social timeline.",
                    "category_tag": "Discussion",
                },
                headers=headers,
            )
            assert pub_social.status_code == 201, pub_social.text
            assert pub_social.json()["status"] == "published"


@pytest.mark.asyncio
async def test_manager_can_review_and_publish_post():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            author = User(
                username=f"contrib_{uid}",
                email=f"contrib_{uid}@example.com",
                role="user",
                is_active=True,
            )
            admin = User(
                username=f"chief_{uid}",
                email=f"chief_{uid}@example.com",
                role="admin",
                is_active=True,
            )
            db.add_all([author, admin])
            await db.commit()
            await db.refresh(author)
            await db.refresh(admin)

            # Post created in pending_review
            post = FeedPost(
                author_id=author.id,
                post_type="social",
                status="pending_review",
                title="Pending Approval Post",
                body="Pending body text",
                category_tag="Reviews",
            )
            db.add(post)
            await db.commit()
            await db.refresh(post)

            admin_token = create_access_token({"sub": str(admin.id), "role": "admin"})
            admin_headers = {"Authorization": f"Bearer {admin_token}"}

            # Admin reviews and approves the post
            review_resp = await client.post(
                f"/api/v1/admin/community/posts/{post.id}/review",
                json={"action": "approve", "review_notes": "Meets community standards"},
                headers=admin_headers,
            )
            assert review_resp.status_code == 200, review_resp.text
            review_data = review_resp.json()
            assert review_data["status"] == "published"
            assert review_data["reviewer_id"] == admin.id
            assert review_data["review_notes"] == "Meets community standards"

            # Now it must appear on the public feed
            pub_resp = await client.get("/api/v1/community/posts")
            assert pub_resp.status_code == 200
            pub_ids = [item["id"] for item in pub_resp.json()["items"]]
            assert post.id in pub_ids


@pytest.mark.asyncio
async def test_catalog_editor_cannot_delete_anime_or_bulk_delete():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            editor = User(
                username=f"catalog_jr_{uid}",
                email=f"catalog_jr_{uid}@example.com",
                role="catalog_editor",
                is_active=True,
            )
            anime = Anime(
                title_romaji=f"Protected Anime {uid}",
                status="FINISHED",
            )
            db.add_all([editor, anime])
            await db.commit()
            await db.refresh(editor)
            await db.refresh(anime)

            editor_token = create_access_token({"sub": str(editor.id), "role": "catalog_editor"})
            editor_headers = {"Authorization": f"Bearer {editor_token}"}

            # Junior editor tries to delete single anime -> 403 Forbidden
            del_resp = await client.delete(f"/api/v1/admin/anime/{anime.id}", headers=editor_headers)
            assert del_resp.status_code == 403

            # Junior editor tries to bulk delete anime -> 403 Forbidden
            bulk_del_resp = await client.post(
                "/api/v1/admin/anime/bulk-delete",
                json={"ids": [anime.id]},
                headers=editor_headers,
            )
            assert bulk_del_resp.status_code == 403

            # Ensure anime still exists in DB
            existing = (await db.execute(select(Anime).where(Anime.id == anime.id))).scalar_one_or_none()
            assert existing is not None


@pytest.mark.asyncio
async def test_soft_delete_and_restore_anime():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin = User(
                username=f"admin_del_{uid}",
                email=f"admin_del_{uid}@example.com",
                role="admin",
                is_active=True,
            )
            anime = Anime(
                title_romaji=f"SoftDelete Target {uid}",
                status="FINISHED",
                is_deleted=False,
            )
            db.add_all([admin, anime])
            await db.commit()
            await db.refresh(admin)
            await db.refresh(anime)

            token = create_access_token({"sub": str(admin.id), "role": "admin"})
            headers = {"Authorization": f"Bearer {token}"}

            # 1. Soft delete the anime
            del_resp = await client.delete(f"/api/v1/admin/anime/{anime.id}", headers=headers)
            assert del_resp.status_code == 204

            # Verify it's soft-deleted in DB via fresh session
            async with async_session_factory() as check_db:
                db_row = (await check_db.execute(select(Anime).where(Anime.id == anime.id))).scalar_one_or_none()
                assert db_row is not None
                assert db_row.is_deleted is True
                assert db_row.deleted_at is not None
                assert db_row.deleted_by_id == admin.id

            # Verify it appears in trash filter
            trash_resp = await client.get("/api/v1/admin/anime?filter_by=trash", headers=headers)
            assert trash_resp.status_code == 200
            trash_ids = [item["id"] for item in trash_resp.json()["items"]]
            assert anime.id in trash_ids

            # Verify it does NOT appear in standard active listing
            active_resp = await client.get("/api/v1/admin/anime?filter_by=all", headers=headers)
            assert active_resp.status_code == 200
            active_ids = [item["id"] for item in active_resp.json()["items"]]
            assert anime.id not in active_ids

            # 2. Restore the anime
            restore_resp = await client.post(f"/api/v1/admin/anime/{anime.id}/restore", headers=headers)
            assert restore_resp.status_code == 200
            restored_data = restore_resp.json()
            assert restored_data["id"] == anime.id
            assert restored_data["is_deleted"] is False

            # Verify it's restored in DB and active catalog
            async with async_session_factory() as check_db2:
                restored_db_row = (await check_db2.execute(select(Anime).where(Anime.id == anime.id))).scalar_one_or_none()
                assert restored_db_row is not None
                assert restored_db_row.is_deleted is False
                assert restored_db_row.deleted_at is None


@pytest.mark.asyncio
async def test_separation_of_duties_author_cannot_self_approve_post():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            mod_author = User(
                username=f"mod_author_{uid}",
                email=f"mod_author_{uid}@example.com",
                role="moderator",
                is_active=True,
            )
            peer_reviewer = User(
                username=f"peer_mod_{uid}",
                email=f"peer_mod_{uid}@example.com",
                role="moderator",
                is_active=True,
            )
            db.add_all([mod_author, peer_reviewer])
            await db.commit()
            await db.refresh(mod_author)
            await db.refresh(peer_reviewer)

            post = FeedPost(
                author_id=mod_author.id,
                post_type="social",
                status="pending_review",
                title=f"Moderator Authored Post {uid}",
                body="Testing separation of duties policy.",
                category_tag="General",
            )
            db.add(post)
            await db.commit()
            await db.refresh(post)

            author_token = create_access_token({"sub": str(mod_author.id), "role": "moderator"})
            author_headers = {"Authorization": f"Bearer {author_token}"}

            # Author attempts to approve their own post -> 403 Forbidden
            self_approve_resp = await client.post(
                f"/api/v1/admin/community/posts/{post.id}/review",
                json={"action": "approve", "review_notes": "Self approval attempt"},
                headers=author_headers,
            )
            assert self_approve_resp.status_code == 403
            assert "Separation of duties violation" in self_approve_resp.json()["detail"]

            # Independent peer reviewer approves the post -> 200 OK
            peer_token = create_access_token({"sub": str(peer_reviewer.id), "role": "moderator"})
            peer_headers = {"Authorization": f"Bearer {peer_token}"}
            peer_resp = await client.post(
                f"/api/v1/admin/community/posts/{post.id}/review",
                json={"action": "approve", "review_notes": "Peer approved by independent moderator"},
                headers=peer_headers,
            )
            assert peer_resp.status_code == 200
            assert peer_resp.json()["status"] == "published"
            assert peer_resp.json()["reviewer_id"] == peer_reviewer.id
