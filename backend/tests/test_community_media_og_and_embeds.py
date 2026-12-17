import uuid
from unittest.mock import AsyncMock, patch
import pytest
from httpx import ASGITransport, AsyncClient

from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import SystemSetting
from app.models.anime import Anime, AnimeGenre
from app.models.user import User
from app.services import og_unfurl_service


@pytest.mark.asyncio
async def test_og_unfurl_ssrf_protection_parsing_and_flag():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"oguser_{uid}@anitrack.com",
                username=f"oguser_{uid}",
                role="user",
                is_active=True,
            )
            db.add(user)
            await db.commit()
            await db.refresh(user)
            token = create_access_token({"sub": str(user.id), "role": "user"})
        headers = {"Authorization": f"Bearer {token}"}

        # 1. Requires authentication
        anon = await client.post("/api/v1/community/unfurl-link", json={"url": "https://example.com"})
        assert anon.status_code in (401, 403)

        # 2. SSRF blocks loopback, metadata, private IPs, and non-HTTP schemes
        for bad_url in [
            "http://127.0.0.1:8000/api/v1/system/flags",
            "http://localhost/admin",
            "http://169.254.169.254/latest/meta-data/",
            "http://10.0.0.5/internal",
            "http://metadata.google.internal/",
            "ftp://example.com/file",
            "javascript:alert(1)",
        ]:
            blocked = await client.post(
                "/api/v1/community/unfurl-link", json={"url": bad_url}, headers=headers
            )
            assert blocked.status_code == 422, f"Expected 422 for {bad_url}, got {blocked.status_code}"

        # 3. HTML Open Graph extraction + entity escaping + SVG favicon filtering
        sample_html = """
        <html>
          <head>
            <title>Fallback Title</title>
            <link rel="icon" href="/logo.svg" />
            <meta property="og:title" content="Frieren &amp; Beyond &lt;script&gt;alert(1)&lt;/script&gt;" />
            <meta property="og:description" content="Top seasonal fantasy drama details." />
            <meta property="og:site_name" content="Anime News Network" />
            <meta property="og:image" content="/banners/frieren.jpg" />
          </head>
          <body></body>
        </html>
        """
        parsed = og_unfurl_service.parse_open_graph_html(
            sample_html, "https://www.animenewsnetwork.com/news/2026-12-15/frieren"
        )
        assert parsed["domain"] == "animenewsnetwork.com"
        assert parsed["site_name"] == "Anime News Network"
        assert "Frieren & Beyond" in parsed["title"]
        assert "<script>" not in parsed["title"]
        assert parsed["description"] == "Top seasonal fantasy drama details."
        assert parsed["image_url"] == "https://www.animenewsnetwork.com/banners/frieren.jpg"
        assert parsed["favicon_url"] is None  # SVG icon rejected

        # 4. Route honors mocked unfurl + admin feature flag toggle
        with patch(
            "app.services.og_unfurl_service.unfurl_link",
            new=AsyncMock(return_value=parsed),
        ):
            ok = await client.post(
                "/api/v1/community/unfurl-link",
                json={"url": "https://www.animenewsnetwork.com/news/2026-12-15/frieren"},
                headers=headers,
            )
            assert ok.status_code == 200, ok.text
            body = ok.json()
            assert body["domain"] == "animenewsnetwork.com"
            assert body["image_url"] == "https://www.animenewsnetwork.com/banners/frieren.jpg"

        # Toggle community_link_previews_enabled off -> 403
        prev_val = "true"
        async with async_session_factory() as db:
            row = await db.get(SystemSetting, "community_link_previews_enabled")
            if row is not None:
                prev_val = row.value_json
                row.value_json = "false"
            else:
                db.add(
                    SystemSetting(
                        key="community_link_previews_enabled",
                        value_json="false",
                        description="test",
                    )
                )
            await db.commit()
        try:
            disabled_res = await client.post(
                "/api/v1/community/unfurl-link",
                json={"url": "https://www.animenewsnetwork.com/news"},
                headers=headers,
            )
            assert disabled_res.status_code == 403
        finally:
            async with async_session_factory() as db:
                row = await db.get(SystemSetting, "community_link_previews_enabled")
                if row is not None:
                    row.value_json = prev_val
                    await db.commit()


@pytest.mark.asyncio
async def test_carousel_video_spoiler_rich_anime_and_chat_gif_attachments():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            user = User(
                email=f"mediauser_{uid}@anitrack.com",
                username=f"mediauser_{uid}",
                role="user",
                is_active=True,
            )
            anime = Anime(
                anilist_id=900000 + int(uuid.uuid4().hex[:5], 16) % 90000,
                title_romaji=f"Sousou no Frieren {uid}",
                title_english="Frieren: Beyond Journey's End",
                description="<p>An <b>elven mage</b> embarks on a new journey across the northern plateau.</p>",
                cover_image_large="https://cdn.example.com/frieren_large.jpg",
                format="TV",
                season="FALL",
                season_year=2023,
                episodes=28,
                status="FINISHED",
                avg_score=9.1,
            )
            db.add_all([user, anime])
            await db.commit()
            await db.refresh(user)
            await db.refresh(anime)
            db.add_all(
                [
                    AnimeGenre(anime_id=anime.id, genre="Adventure"),
                    AnimeGenre(anime_id=anime.id, genre="Fantasy"),
                ]
            )
            await db.commit()
            token = create_access_token({"sub": str(user.id), "role": "user"})
            anime_id = anime.id
        headers = {"Authorization": f"Bearer {token}"}

        # 1. Social post with 5-slide mixed Instagram gallery (image, gif, video) + OG embed + Spoiler Shield + Rich Anime
        slides = [
            {"id": f"s{i}", "kind": "image", "url": f"/media/uploads/slide_{i}.jpg", "caption": f"Cap {i}"}
            for i in range(4)
        ] + [
            {"id": "s4", "kind": "video", "url": "/media/uploads/clip.mp4", "caption": "Episode Clip"},
        ]
        post_res = await client.post(
            "/api/v1/community/posts",
            json={
                "post_type": "social",
                "status": "published",
                "title": "Frieren Sakuga Carousel & Episode Analysis",
                "body": "Check these frames and clip!",
                "category_tag": "Showcase",
                "linked_anime_id": anime_id,
                "style": {
                    "spoiler_shield": True,
                    "spoiler_label": "Episode 28 Finale Spoiler",
                },
                "content_blocks": [
                    {"id": "p0", "type": "paragraph", "text": "Check these frames and clip!"},
                    {"id": "g0", "type": "gallery", "attributes": {"items": slides}},
                    {
                        "id": "e0",
                        "type": "embed",
                        "url": "https://myanimelist.net/anime/52991",
                        "title": "Frieren on MAL",
                        "attributes": {
                            "domain": "myanimelist.net",
                            "site_name": "MyAnimeList",
                            "description": "Synopsis and staff.",
                            "image_url": "https://cdn.example.com/mal_og.jpg",
                        },
                    },
                ],
            },
            headers=headers,
        )
        assert post_res.status_code == 201, post_res.text
        created = post_res.json()
        post_id = created["id"]

        # Verify spoiler shield saved for regular user + enriched LinkedAnimeSnippet fields!
        assert created["style"]["spoiler_shield"] is True
        assert created["style"]["spoiler_label"] == "Episode 28 Finale Spoiler"
        la = created["linked_anime"]
        assert la is not None
        assert la["season"] == "FALL"
        assert la["season_year"] == 2023
        assert la["episodes"] == 28
        assert la["status"] == "FINISHED"
        assert set(la["genres"]) >= {"Adventure", "Fantasy"}
        assert "<p>" not in (la["short_description"] or "")
        assert "elven mage" in (la["short_description"] or "")

        # 2. Exceeding 10 slides on social carousel is rejected with 422
        too_many = [{"id": f"x{i}", "kind": "image", "url": f"/media/uploads/{i}.jpg"} for i in range(11)]
        overflow_res = await client.post(
            "/api/v1/community/posts",
            json={
                "post_type": "social",
                "status": "published",
                "body": "Too many slides",
                "content_blocks": [{"id": "g11", "type": "gallery", "attributes": {"items": too_many}}],
            },
            headers=headers,
        )
        assert overflow_res.status_code == 422

        # 3. Post Comment with GIF only (empty text) + Shared Rich Anime Card
        comment_res = await client.post(
            f"/api/v1/community/posts/{post_id}/comments",
            json={
                "body": "",
                "media_url": "/media/uploads/hype.gif",
                "media_type": "gif",
                "linked_anime_id": anime_id,
            },
            headers=headers,
        )
        assert comment_res.status_code == 201, comment_res.text
        c_data = comment_res.json()
        assert c_data["media_url"] == "/media/uploads/hype.gif"
        assert c_data["media_type"] == "gif"
        assert c_data["linked_anime"]["id"] == anime_id
        assert c_data["linked_anime"]["episodes"] == 28

        # 4. Watch Party Room Chat with GIF & Anime card (empty text)
        room_res = await client.post(
            "/api/v1/community/watch-party/rooms",
            json={"anime_id": anime_id, "episode_number": 1, "room_title": "Frieren Ep 1 Live"},
            headers=headers,
        )
        assert room_res.status_code == 201 or room_res.status_code == 200, room_res.text
        room_id = room_res.json()["id"]

        chat_res = await client.post(
            f"/api/v1/community/watch-party/rooms/{room_id}/chat",
            json={
                "timestamp_seconds": 120,
                "message": "",
                "media_url": "/media/uploads/reaction.gif",
                "media_type": "gif",
                "linked_anime_id": anime_id,
            },
            headers=headers,
        )
        assert chat_res.status_code == 200, chat_res.text
        chat_data = chat_res.json()
        assert chat_data["media_url"] == "/media/uploads/reaction.gif"
        assert chat_data["media_type"] == "gif"
        assert chat_data["linked_anime"]["title_english"] == "Frieren: Beyond Journey's End"
        assert "Fantasy" in chat_data["linked_anime"]["genres"]

        # Empty chat without text/media/anime must fail 422
        empty_chat = await client.post(
            f"/api/v1/community/watch-party/rooms/{room_id}/chat",
            json={"timestamp_seconds": 10, "message": "   "},
            headers=headers,
        )
        assert empty_chat.status_code == 422


@pytest.mark.asyncio
async def test_real_og_unfurl_cache_pinned_url_and_youtube_oembed():
    """Exercise og_unfurl_service.unfurl_link() end-to-end with pinned IPs, large heads, oEmbed, and CacheService."""
    uid = uuid.uuid4().hex[:8]

    class _FakeStreamResp:
        def __init__(self, *, url: str, status_code: int, headers: dict[str, str], body: bytes):
            self.url = url
            self.status_code = status_code
            self.headers = headers
            self.encoding = "utf-8"
            self._body = body

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args):
            return False

        async def aiter_bytes(self):
            for idx in range(0, len(self._body), 65536):
                yield self._body[idx : idx + 65536]

    calls: list[dict] = []

    class _FakeAsyncClient:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args):
            return False

        def stream(self, method, url, headers=None, extensions=None):
            calls.append({"url": url, "headers": dict(headers or {}), "extensions": dict(extensions or {})})
            if "/oembed" in url:
                return _FakeStreamResp(
                    url=url,
                    status_code=200,
                    headers={"content-type": "application/json"},
                    body=(
                        b'{"title":"YouTube Video Title '
                        + uid.encode()
                        + b'","author_name":"AniChannel","thumbnail_url":"https://i.ytimg.com/vi/abc123def45/hqdefault.jpg"}'
                    ),
                )
            if "oembed_case" in url:
                html_body = b"<html><head><title>Before you continue to YouTube</title></head><body></body></html>"
            else:
                # Place og:title past 600 KB to verify >512 KB head streaming works
                padding = b"<!-- " + (b"x" * (620 * 1024)) + b" -->"
                html_body = (
                    b"<html><head>"
                    + padding
                    + b'<meta property="og:title" content="Deep Head Video '
                    + uid.encode()
                    + b'" />'
                    + b'<meta property="og:description" content="Loaded cleanly past 512KB" />'
                    + b'<meta property="og:site_name" content="YouTube" />'
                    + b'<meta property="og:image" content="https://i.ytimg.com/vi/gDui2Yjezmo/maxresdefault.jpg" />'
                    + b"</head><body></body></html>"
                )
            return _FakeStreamResp(
                url="https://[2001:4860:482b:400::]/watch?v=gDui2Yjezmo",
                status_code=200,
                headers={"content-type": "text/html; charset=utf-8"},
                body=html_body,
            )

    with (
        patch.object(
            og_unfurl_service,
            "_ensure_dns_resolves_public",
            new=AsyncMock(return_value="2001:4860:482b:400::"),
        ),
        patch("app.services.og_unfurl_service.httpx.AsyncClient", new=_FakeAsyncClient),
    ):
        deep_url = f"https://www.youtube.com/watch?v=gDui2Yjezmo&case={uid}"
        meta = await og_unfurl_service.unfurl_link(deep_url)
        assert meta["url"] == deep_url
        assert meta["domain"] == "youtube.com"
        assert meta["site_name"] == "YouTube"
        assert meta["title"] == f"Deep Head Video {uid}"
        assert meta["image_url"] == "https://i.ytimg.com/vi/gDui2Yjezmo/maxresdefault.jpg"
        assert len(calls) == 1
        assert calls[0]["url"].startswith("https://[2001:4860:482b:400::]/")
        assert calls[0]["headers"]["Host"] == "www.youtube.com"

        # Second call hits CacheService.get_json without touching network
        cached_meta = await og_unfurl_service.unfurl_link(deep_url)
        assert cached_meta == meta
        assert len(calls) == 1

        # Generic consent page triggers DNS-pinned YouTube oEmbed fallback
        oembed_target = f"https://www.youtube.com/watch?v=oembed_case_{uid}"
        fallback_meta = await og_unfurl_service.unfurl_link(oembed_target)
        assert fallback_meta["url"] == oembed_target
        assert fallback_meta["domain"] == "youtube.com"
        assert fallback_meta["title"] == f"YouTube Video Title {uid}"
        assert fallback_meta["image_url"] == "https://i.ytimg.com/vi/abc123def45/hqdefault.jpg"
        assert "AniChannel" in (fallback_meta["description"] or "")
