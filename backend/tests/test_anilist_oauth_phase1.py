import json
import uuid
import httpx
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.auth.crypto import decrypt_setting_secret
from app.auth.oauth import create_oauth_state, verify_oauth_state
from app.config import settings
from app.db.database import async_session_factory
from app.main import app
from app.models.user import OAuthAccount, User
from app.services.auth_service import AuthService
from app.services.sync.anilist_client import AniListAuthError, AniListClient
from app.services.sync.http_pool import http_pool


@pytest.mark.asyncio
async def test_anilist_oauth_authorize_url_callback_link_and_unlink(monkeypatch):
    monkeypatch.setattr(settings, "ANILIST_CLIENT_ID", "test-anilist-client-id")
    monkeypatch.setattr(settings, "ANILIST_CLIENT_SECRET", "test-anilist-client-secret")
    monkeypatch.setattr(settings, "ANILIST_REDIRECT_URI", "anitrack://oauth/anilist/callback")

    # Mock external HTTP transport for AniList OAuth token & Viewer GraphQL endpoints
    al_user_id = 900000 + int(uuid.uuid4().hex[:5], 16)
    al_username = f"anilist_tester_{uuid.uuid4().hex[:6]}"
    al_access_token = f"al_jwt_{uuid.uuid4().hex}_" + ("x" * 600)

    def handler(request: httpx.Request) -> httpx.Response:
        if str(request.url) == settings.ANILIST_OAUTH_TOKEN_URL:
            payload = json.loads(request.content.decode("utf-8"))
            if payload.get("code") == "bad-code":
                return httpx.Response(400, json={"error": "invalid_grant"})
            assert payload["grant_type"] == "authorization_code"
            assert payload["client_id"] == "test-anilist-client-id"
            assert payload["client_secret"] == "test-anilist-client-secret"
            assert payload["code"] == "valid-auth-code"
            return httpx.Response(
                200,
                json={
                    "token_type": "Bearer",
                    "expires_in": 31536000,
                    "access_token": al_access_token,
                    "refresh_token": "al_refresh_xyz",
                },
            )
        if str(request.url) == settings.ANILIST_GRAPHQL_URL:
            auth_header = request.headers.get("Authorization", "")
            assert auth_header == f"Bearer {al_access_token}"
            return httpx.Response(
                200,
                json={
                    "data": {
                        "Viewer": {
                            "id": al_user_id,
                            "name": al_username,
                            "siteUrl": f"https://anilist.co/user/{al_username}",
                            "avatar": {"large": "https://s4.anilist.co/avatar.jpg", "medium": None},
                            "options": {"titleLanguage": "ROMAJI", "displayAdultContent": False},
                            "mediaListOptions": {"scoreFormat": "POINT_10_DECIMAL"},
                            "statistics": {"anime": {"count": 12, "meanScore": 82.0, "episodesWatched": 144}},
                        }
                    }
                },
            )
        raise AssertionError(f"Unexpected HTTP call: {request.url}")

    transport = httpx.MockTransport(handler)
    real_async_client = httpx.AsyncClient

    class PatchedAsyncClient(httpx.AsyncClient):
        def __init__(self, *args, **kwargs):
            kwargs["transport"] = transport
            super().__init__(*args, **kwargs)

    monkeypatch.setattr("app.auth.oauth.httpx.AsyncClient", PatchedAsyncClient)
    pool_client = real_async_client(transport=transport, timeout=10.0)
    monkeypatch.setattr(http_pool, "get_client", lambda name, timeout=15.0: pool_client)

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            # 1. Public login URL issues valid CSRF state & real AniList endpoint URL
            url_res = await client.get("/api/v1/auth/anilist/login-url")
            assert url_res.status_code == 200
            url_data = url_res.json()
            assert "https://anilist.co/api/v2/oauth/authorize?" in url_data["authorize_url"]
            assert "client_id=test-anilist-client-id" in url_data["authorize_url"]
            state = url_data["state"]
            assert verify_oauth_state(state, expected_purpose="login")

            # 2. Untrusted redirect_uri rejected
            bad_redir = await client.get(
                "/api/v1/auth/anilist/login-url",
                params={"redirect_uri": "https://evil.example.com/steal"},
            )
            assert bad_redir.status_code == 400

            # 3. Invalid CSRF state rejected
            bad_state_res = await client.post(
                "/api/v1/auth/anilist/callback",
                json={"code": "valid-auth-code", "state": "forged-state-value"},
            )
            assert bad_state_res.status_code == 401

            # 4. Invalid auth code returns 401
            bad_code_res = await client.post(
                "/api/v1/auth/anilist/callback",
                json={"code": "bad-code", "state": state},
            )
            assert bad_code_res.status_code == 401

            # 5. Valid OAuth2 callback exchanges token, fetches Viewer, encrypts token in DB
            cb_res = await client.post(
                "/api/v1/auth/anilist/callback",
                json={"code": "valid-auth-code", "state": state},
            )
            assert cb_res.status_code == 200
            cb_data = cb_res.json()
            assert cb_data["access_token"]
            jwt_headers = {"Authorization": f"Bearer {cb_data['access_token']}"}
            user_id = cb_data["user"]["id"]

            # 6. Verify stored token is AES-GCM encrypted (never plaintext) and decrypts cleanly
            async with async_session_factory() as db:
                acc = (
                    await db.execute(
                        select(OAuthAccount).where(
                            OAuthAccount.user_id == user_id,
                            OAuthAccount.provider == "anilist",
                        )
                    )
                ).scalar_one()
                assert acc.access_token is not None
                assert acc.access_token.startswith("enc:")
                assert al_access_token not in acc.access_token
                assert decrypt_setting_secret(acc.access_token) == al_access_token

                token_out, al_uid_out = await AuthService.get_anilist_access_token(db, user_id)
                assert token_out == al_access_token
                assert al_uid_out == al_user_id

            # 7. Link status returns real Viewer info
            status_res = await client.get("/api/v1/auth/anilist/status", headers=jwt_headers)
            assert status_res.status_code == 200
            st = status_res.json()
            assert st["linked"] is True
            assert st["anilist_user_id"] == al_user_id
            assert st["anilist_username"] == al_username
            assert st["is_expired"] is False

            # 8. Unlink removes AniList OAuth row cleanly
            unlink_res = await client.delete("/api/v1/auth/anilist/unlink", headers=jwt_headers)
            assert unlink_res.status_code == 204
            status_after = await client.get("/api/v1/auth/anilist/status", headers=jwt_headers)
            assert status_after.status_code == 200
            assert status_after.json()["linked"] is False

            # Cleanup test user
            async with async_session_factory() as db:
                u = await db.get(User, user_id)
                if u:
                    await db.delete(u)
                    await db.commit()
            from app.dependencies import invalidate_user_auth_cache
            await invalidate_user_auth_cache(user_id)
    finally:
        await pool_client.aclose()


@pytest.mark.asyncio
async def test_anilist_graphql_client_user_collections_mutations_and_401_isolation(monkeypatch):
    client_al = AniListClient(base_url="https://graphql.anilist.co")
    calls = []

    def handler(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content.decode("utf-8"))
        query = body.get("query", "")
        variables = body.get("variables", {})
        calls.append((request.headers.get("Authorization"), variables))

        if request.headers.get("Authorization") == "Bearer expired-token":
            return httpx.Response(401, json={"errors": [{"message": "Invalid token"}]})

        if "MediaListCollection" in query:
            chunk = variables["chunk"]
            if chunk == 1:
                return httpx.Response(
                    200,
                    json={
                        "data": {
                            "MediaListCollection": {
                                "hasNextChunk": True,
                                "lists": [
                                    {
                                        "name": "Watching",
                                        "status": "WATCHING",
                                        "entries": [{"id": 10, "mediaId": 1, "progress": 3, "status": "WATCHING"}],
                                    }
                                ],
                            }
                        }
                    },
                )
            return httpx.Response(
                200,
                json={
                    "data": {
                        "MediaListCollection": {
                            "hasNextChunk": False,
                            "lists": [
                                {
                                    "name": "Completed",
                                    "status": "COMPLETED",
                                    "entries": [
                                        {"id": 10, "mediaId": 1, "progress": 3, "status": "WATCHING"},
                                        {"id": 11, "mediaId": 2, "progress": 12, "status": "COMPLETED"},
                                    ],
                                }
                            ],
                        }
                    }
                },
            )
        if "SaveMediaListEntry" in query:
            return httpx.Response(
                200,
                json={
                    "data": {
                        "SaveMediaListEntry": {
                            "id": 99,
                            "mediaId": variables["mediaId"],
                            "status": variables.get("status", "WATCHING"),
                            "progress": variables.get("progress", 5),
                            "score": variables.get("score", 8.5),
                            "updatedAt": 1733170000,
                        }
                    }
                },
            )
        if "DeleteMediaListEntry" in query:
            return httpx.Response(200, json={"data": {"DeleteMediaListEntry": {"deleted": True}}})
        if "MediaTagCollection" in query:
            return httpx.Response(
                200,
                json={
                    "data": {
                        "MediaTagCollection": [
                            {"name": "Kingdom Building", "category": "Theme-Other", "description": "Statecraft", "isAdult": False}
                        ]
                    }
                },
            )
        raise AssertionError(f"Unexpected query: {query}")

    pool_client = httpx.AsyncClient(transport=httpx.MockTransport(handler), timeout=10.0)
    monkeypatch.setattr(http_pool, "get_client", lambda name, timeout=15.0: pool_client)

    try:
        # Paginates MediaListCollection chunks & deduplicates entry id=10
        entries = await client_al.get_all_media_list_entries("good-token", user_id=77)
        assert [e["id"] for e in entries] == [10, 11]

        saved = await client_al.save_media_list_entry(
            "good-token", media_id=1535, status="WATCHING", progress=5, score=8.5
        )
        assert saved["id"] == 99
        assert saved["progress"] == 5

        assert await client_al.delete_media_list_entry("good-token", 99) is True

        tags = await client_al.get_media_tag_collection()
        assert len(tags) == 1
        assert tags[0]["name"] == "Kingdom Building"

        # 401 raises AniListAuthError without opening shared AniList circuit breaker
        with pytest.raises(AniListAuthError):
            await client_al.get_viewer("expired-token")
        assert http_pool.breaker("anilist").is_open is False
    finally:
        await pool_client.aclose()


def test_oauth_state_expiry_and_user_binding():
    s = create_oauth_state(purpose="link", user_id=42)
    assert verify_oauth_state(s, expected_purpose="link", expected_user_id=42) is True
    assert verify_oauth_state(s, expected_purpose="link", expected_user_id=99) is False
    assert verify_oauth_state(s, expected_purpose="login") is False
