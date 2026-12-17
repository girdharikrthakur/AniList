import io
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.models.admin import SystemSetting
from app.models.anime import Anime
from app.models.community import FeedPost, PostComment, PostInteraction, UserFollow
from app.models.user import User
from app.models.watchlist import Watchlist
from app.main import app


def _make_png_bytes(width: int = 900, height: int = 300, color: tuple[int, int, int] = (72, 84, 210)) -> bytes:
    buf = io.BytesIO()
    img = Image.new("RGB", (width, height), color)
    img.save(buf, format="PNG")
    return buf.getvalue()


@pytest.mark.asyncio
async def test_x_style_profile_customization_tabs_pins_and_security_guards():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            alice = User(
                email=f"alice_{uid}@anitrack.com",
                username=f"alice_{uid}",
                display_name="Alice Initial",
                role="user",
                is_verified=True,
                is_active=True,
            )
            bob = User(
                email=f"bob_{uid}@anitrack.com",
                username=f"bob_{uid}",
                display_name="Bob Reviewer",
                role="user",
                is_active=True,
            )
            carol = User(
                email=f"carol_{uid}@anitrack.com",
                username=f"carol_{uid}",
                role="user",
                is_active=True,
            )
            banned = User(
                email=f"banned_{uid}@anitrack.com",
                username=f"banned_{uid}",
                role="user",
                is_active=False,
            )
            anime = Anime(
                anilist_id=int(uuid.uuid4().int % 90000000) + 100000,
                title_romaji=f"Frieren Test {uid}",
                title_english=f"Frieren Test {uid}",
                format="TV",
                episodes=28,
                avg_score=9.1,
            )
            db.add_all([alice, bob, carol, banned, anime])
            await db.commit()
            for obj in (alice, bob, carol, banned, anime):
                await db.refresh(obj)

            alice_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(alice.id), 'role': alice.role})}"
            }
            bob_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(bob.id), 'role': bob.role})}"
            }
            carol_headers = {
                "Authorization": f"Bearer {create_access_token({'sub': str(carol.id), 'role': carol.role})}"
            }

            post1 = FeedPost(
                author_id=alice.id,
                post_type="social",
                status="published",
                title="Pinned Showcase",
                body="Checking out this season!",
                content_blocks_json='[{"id":"img1","type":"image","url":"/media/uploads/sample_art.png","caption":"Key Art"}]',
                category_tag="Showcase",
            )
            draft_post = FeedPost(
                author_id=alice.id,
                post_type="social",
                status="draft",
                title="Secret Draft",
                body="Work in progress",
                category_tag="Discussion",
            )
            bob_post = FeedPost(
                author_id=bob.id,
                post_type="social",
                status="published",
                title="Bob Takes",
                body="Favorite fight scenes",
                category_tag="Discussion",
            )
            db.add_all([post1, draft_post, bob_post])
            await db.commit()
            for obj in (post1, draft_post, bob_post):
                await db.refresh(obj)

            reply_row = PostComment(
                post_id=bob_post.id,
                author_id=alice.id,
                body="Totally agree with episode 10!",
            )
            like_row = PostInteraction(
                post_id=bob_post.id,
                user_id=alice.id,
                kind="like",
                reaction_type="heart",
            )
            wl_public = Watchlist(
                user_id=alice.id,
                anime_id=anime.id,
                status="WATCHING",
                progress=12,
                score=9.5,
                is_private=False,
            )
            # Carol follows Bob & Alice; Bob follows Carol & Alice (mutual setup)
            db.add_all([
                reply_row,
                like_row,
                wl_public,
                UserFollow(follower_id=carol.id, following_id=alice.id),
                UserFollow(follower_id=bob.id, following_id=carol.id),
                UserFollow(follower_id=alice.id, following_id=bob.id),
            ])
            await db.commit()

        # 1. Inactive account returns 404 and cannot be followed
        banned_res = await client.get(f"/api/v1/community/profiles/{banned.username}")
        assert banned_res.status_code == 404
        banned_follow = await client.post(
            f"/api/v1/community/users/{banned.id}/follow",
            headers=bob_headers,
        )
        assert banned_follow.status_code == 404

        # 2. Customize profile with XSS sanitization, accent, and privacy switches
        bad_url_res = await client.patch(
            "/api/v1/community/profiles/me",
            json={"website_url": "javascript:alert(1)"},
            headers=alice_headers,
        )
        assert bad_url_res.status_code == 422

        ssrf_url_res = await client.patch(
            "/api/v1/community/profiles/me",
            json={"website_url": "http://127.0.0.1:8000/internal"},
            headers=alice_headers,
        )
        assert ssrf_url_res.status_code == 422

        userpass_url_res = await client.patch(
            "/api/v1/community/profiles/me",
            json={"website_url": "https://user:pass@example.com"},
            headers=alice_headers,
        )
        assert userpass_url_res.status_code == 422

        patch_res = await client.patch(
            "/api/v1/community/profiles/me",
            json={
                "display_name": "<b>Alice Updated</b>\u202e",
                "bio": "<script>alert(1)</script>Sci-Fi lover @bob_" + uid,
                "location": "Tokyo, JP",
                "website_url": "https://anilist.co/user/alice",
                "profile_accent": "cyan",
                "show_likes_publicly": False,
                "show_watchlist_publicly": True,
            },
            headers=alice_headers,
        )
        assert patch_res.status_code == 200, patch_res.text
        patched = patch_res.json()
        assert patched["display_name"] == "Alice Updated"
        assert "<script>" not in (patched["bio"] or "")
        assert "Sci-Fi lover" in (patched["bio"] or "")
        assert patched["location"] == "Tokyo, JP"
        assert patched["website_url"] == "https://anilist.co/user/alice"
        assert patched["profile_accent"] == "cyan"
        assert patched["show_likes_publicly"] is False
        assert "email" not in patched
        assert "phone_number" not in patched

        # 3. Upload valid banner, reject malicious SVG fake bytes, then delete banner
        bad_banner = await client.post(
            "/api/v1/community/profiles/me/banner",
            files={"file": ("evil.png", b"<svg onload=alert(1)/>", "image/png")},
            headers=alice_headers,
        )
        assert bad_banner.status_code == 400

        small_banner = await client.post(
            "/api/v1/community/profiles/me/banner",
            files={"file": ("tiny.png", _make_png_bytes(40, 40), "image/png")},
            headers=alice_headers,
        )
        assert small_banner.status_code == 400

        ok_banner = await client.post(
            "/api/v1/community/profiles/me/banner",
            files={"file": ("cover.png", _make_png_bytes(900, 300), "image/png")},
            headers=alice_headers,
        )
        assert ok_banner.status_code == 200, ok_banner.text
        assert ok_banner.json()["banner_url"]
        assert "/media/" in ok_banner.json()["banner_url"]

        # 4. Pin & IDOR checks
        idor_pin = await client.post(
            f"/api/v1/community/posts/{bob_post.id}/pin-to-profile",
            headers=alice_headers,
        )
        assert idor_pin.status_code == 403

        draft_pin = await client.post(
            f"/api/v1/community/posts/{draft_post.id}/pin-to-profile",
            headers=alice_headers,
        )
        assert draft_pin.status_code == 400

        ok_pin = await client.post(
            f"/api/v1/community/posts/{post1.id}/pin-to-profile",
            json={"pin": True},
            headers=alice_headers,
        )
        assert ok_pin.status_code == 200
        assert ok_pin.json()["pinned"] is True
        assert ok_pin.json()["pinned_post_id"] == post1.id

        # 5. Fetch full profile as Bob -> sees pinned post, mutual follower (Carol), follows_viewer=True!
        bob_view = await client.get(
            f"/api/v1/community/profiles/@{alice.username}",
            headers=bob_headers,
        )
        assert bob_view.status_code == 200, bob_view.text
        bv = bob_view.json()
        assert bv["display_name"] == "Alice Updated"
        assert bv["is_verified"] is True
        assert bv["follows_viewer"] is True  # Alice follows Bob
        assert bv["pinned_post"]["id"] == post1.id
        assert bv["mutual_followers_count"] == 1
        assert bv["mutual_followers"][0]["username"] == carol.username
        assert len(bv["recent_media_previews"]) == 1

        # Also /me shortcut
        me_view = await client.get("/api/v1/community/profiles/me", headers=alice_headers)
        assert me_view.status_code == 200
        assert me_view.json()["is_self"] is True

        # 6. Tabs & Server-Side Likes Privacy Guard
        bob_likes = await client.get(
            f"/api/v1/community/profiles/{alice.username}/tabs?tab=likes",
            headers=bob_headers,
        )
        assert bob_likes.status_code == 200
        assert bob_likes.json()["is_private"] is True
        assert bob_likes.json()["posts"] == []

        alice_likes = await client.get(
            f"/api/v1/community/profiles/{alice.username}/tabs?tab=likes",
            headers=alice_headers,
        )
        assert alice_likes.status_code == 200
        assert alice_likes.json()["is_private"] is False
        assert len(alice_likes.json()["posts"]) == 1

        replies_tab = await client.get(
            f"/api/v1/community/profiles/{alice.username}/tabs?tab=replies",
            headers=bob_headers,
        )
        assert replies_tab.status_code == 200
        assert len(replies_tab.json()["replies"]) == 1
        assert replies_tab.json()["replies"][0]["post_id"] == bob_post.id

        media_tab = await client.get(
            f"/api/v1/community/profiles/{alice.username}/tabs?tab=media",
            headers=bob_headers,
        )
        assert media_tab.status_code == 200
        assert len(media_tab.json()["media_items"]) == 1

        anime_tab = await client.get(
            f"/api/v1/community/profiles/{alice.username}/tabs?tab=anime",
            headers=bob_headers,
        )
        assert anime_tab.status_code == 200
        assert len(anime_tab.json()["anime_items"]) == 1
        assert anime_tab.json()["anime_items"][0]["anime_id"] == anime.id

        # 7. Connections & Suggested Creators
        followers_res = await client.get(
            f"/api/v1/community/profiles/{alice.username}/connections?tab=followers",
            headers=bob_headers,
        )
        assert followers_res.status_code == 200
        assert followers_res.json()["total"] == 1
        assert followers_res.json()["items"][0]["username"] == carol.username

        suggested_res = await client.get(
            "/api/v1/community/creators/suggested?limit=5",
            headers=carol_headers,
        )
        assert suggested_res.status_code == 200
        assert isinstance(suggested_res.json(), list)

        # 8. Block isolation: Bob blocks Alice -> follow denied (403) + profile stripped
        block_res = await client.post(
            f"/api/v1/community/users/{alice.id}/block",
            headers=bob_headers,
        )
        assert block_res.status_code == 200
        assert block_res.json()["blocked"] is True

        blocked_follow = await client.post(
            f"/api/v1/community/users/{bob.id}/follow",
            headers=alice_headers,
        )
        assert blocked_follow.status_code == 403

        alice_sees_bob_block = await client.get(
            f"/api/v1/community/profiles/{bob.username}",
            headers=alice_headers,
        )
        assert alice_sees_bob_block.status_code == 200
        assert alice_sees_bob_block.json()["is_blocked_by_target"] is True
        assert alice_sees_bob_block.json()["recent_posts"] == []

        # Clean up block & delete banner
        await client.post(f"/api/v1/community/users/{alice.id}/block", headers=bob_headers)
        del_banner = await client.delete(
            "/api/v1/community/profiles/me/banner",
            headers=alice_headers,
        )
        assert del_banner.status_code == 200
        assert del_banner.json()["banner_url"] is None

        # 9. Admin kill switch community_public_profiles_enabled = False
        prev_val = "true"
        async with async_session_factory() as db:
            row = await db.get(SystemSetting, "community_public_profiles_enabled")
            if row is not None:
                prev_val = row.value_json
                row.value_json = "false"
            else:
                db.add(
                    SystemSetting(
                        key="community_public_profiles_enabled",
                        value_json="false",
                        description="test toggle",
                    )
                )
            await db.commit()
        try:
            disabled_res = await client.get(
                f"/api/v1/community/profiles/{alice.username}",
                headers=bob_headers,
            )
            assert disabled_res.status_code == 403
        finally:
            async with async_session_factory() as db:
                row = await db.get(SystemSetting, "community_public_profiles_enabled")
                if row:
                    row.value_json = prev_val
                    await db.commit()
