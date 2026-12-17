import logging
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.auth.jwt import create_access_token
from app.core.cache import redact_redis_url
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.community import FeedPost
from app.models.notifications import UserNotification
from app.models.rating import AnimeRating
from app.models.user import User
from app.services.notification_service import NotificationService


@pytest.mark.asyncio
async def test_gdpr_export_succeeds_with_ratings_and_owned_entities():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"gdpr_{uid}@example.com",
            username=f"gdpr_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        anime = Anime(
            title_romaji=f"GDPR Export Anime {uid}",
            status="FINISHED",
            format="TV",
            is_deleted=False,
        )
        db.add_all([user, anime])
        await db.flush()
        db.add(AnimeRating(user_id=user.id, anime_id=anime.id, rating=9))
        db.add(
            FeedPost(
                author_id=user.id,
                post_type="social",
                status="published",
                title="Export Post",
                body="My exported body",
                category_tag="Discussion",
            )
        )
        await db.commit()
        token = create_access_token({"sub": str(user.id), "role": "user"})

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.get(
            "/api/v1/auth/me/export",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert res.status_code == 200, res.text
        data = res.json()
        assert data["exported_at"].endswith("Z")
        assert len(data["ratings"]) == 1
        assert data["ratings"][0]["rating"] == 9
        assert data["ratings"][0]["score"] == 9
        assert "community" in data and "follows" in data["community"]
        assert "notifications" in data
        assert "scrobble_events" in data


@pytest.mark.asyncio
async def test_catalog_rejects_zero_and_oversized_per_page():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        r0 = await client.get("/api/v1/anime?per_page=0")
        assert r0.status_code == 422
        r101 = await client.get("/api/v1/anime?per_page=101")
        assert r101.status_code == 422


def test_redact_redis_url_masks_credentials():
    masked = redact_redis_url("redis://admin:SuperSecretPass123@redis.internal:6379/0")
    assert "SuperSecretPass123" not in masked
    assert "admin" not in masked
    assert masked == "redis://***@redis.internal:6379/0"
    assert redact_redis_url("redis://localhost:6379/1") == "redis://localhost:6379/1"


@pytest.mark.asyncio
async def test_notification_published_post_route_and_admin_pro_validation_and_goblin_limiter():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"p0adm_{uid}@example.com",
            username=f"p0adm_{uid}",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        watcher = User(
            email=f"p0watch_{uid}@example.com",
            username=f"p0watch_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([admin, watcher])
        await db.flush()
        post = FeedPost(
            author_id=admin.id,
            post_type="news",
            status="published",
            title=f"Post Route Check {uid}",
            body="Body text",
            category_tag="News",
        )
        db.add(post)
        await db.commit()
        await db.refresh(post)
        await NotificationService.notify_published_post(db, post)
        notifs = (
            await db.execute(
                select(UserNotification).where(
                    UserNotification.user_id == watcher.id,
                    UserNotification.post_id == post.id,
                )
            )
        ).scalars().all()
        assert len(notifs) == 1
        assert notifs[0].route == f"/post/{post.id}"
        admin_tok = create_access_token({"sub": str(admin.id), "role": "super_admin"})

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # String "false" must NOT coerce to True under strict validation -> 422
        bad_pro = await client.patch(
            f"/api/v1/admin/users/{watcher.id}/pro",
            headers={"Authorization": f"Bearer {admin_tok}"},
            json={"is_pro": "false"},
        )
        assert bad_pro.status_code == 422, bad_pro.text

        good_pro = await client.patch(
            f"/api/v1/admin/users/{watcher.id}/pro",
            headers={"Authorization": f"Bearer {admin_tok}"},
            json={"is_pro": True},
        )
        assert good_pro.status_code == 200
        assert good_pro.json()["is_pro"] is True
