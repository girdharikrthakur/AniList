import hashlib
import hmac
import json
import uuid
from datetime import datetime, timedelta

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.config import settings
from app.db.database import async_session_factory
from app.main import app
from app.models.anime import Anime
from app.models.scrobble import ScrobbleProviderMapping, ScrobbleToken
from app.models.streaming import StreamingLink
from app.models.watchlist import Watchlist


async def _register_user(client: AsyncClient, tag: str) -> dict:
    uid = uuid.uuid4().hex[:8]
    email = f"{tag}_{uid}@anitrack.com"
    username = f"{tag}_{uid}"
    res = await client.post(
        "/api/v1/auth/register",
        json={"email": email, "username": username, "password": "AnimePassword123!"},
    )
    assert res.status_code == 201, res.text
    return res.json()


async def _seed_anime(
    title_romaji: str,
    title_english: str | None = None,
    episodes: int | None = 12,
    synonyms: list[str] | None = None,
    streaming_url: str | None = None,
) -> int:
    async with async_session_factory() as db:
        anime = Anime(
            anilist_id=int(uuid.uuid4().int % 900_000_000) + 100_000,
            title_romaji=title_romaji,
            title_english=title_english,
            episodes=episodes,
            format="TV",
            status="FINISHED",
            synonyms_json=json.dumps(synonyms or []),
            popularity=50000,
        )
        db.add(anime)
        await db.flush()
        if streaming_url:
            db.add(
                StreamingLink(
                    anime_id=anime.id,
                    site="Crunchyroll",
                    url=streaming_url,
                    type="streaming",
                )
            )
        await db.commit()
        return anime.id


@pytest.mark.asyncio
async def test_scrobble_token_lifecycle_and_scope_isolation():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        user_a = await _register_user(client, "scr_a")
        user_b = await _register_user(client, "scr_b")
        headers_a = {"Authorization": f"Bearer {user_a['access_token']}"}
        headers_b = {"Authorization": f"Bearer {user_b['access_token']}"}

        # 1. Mint scoped token
        create_res = await client.post(
            "/api/v1/scrobble/tokens",
            json={"name": "Chrome Desktop", "expires_in_days": 30},
            headers=headers_a,
        )
        assert create_res.status_code == 201
        token_data = create_res.json()
        raw_token = token_data["raw_token"]
        assert raw_token.startswith("at_scr_")

        # DB stores hash, never raw token
        async with async_session_factory() as db:
            db_tok = (
                await db.execute(select(ScrobbleToken).where(ScrobbleToken.id == token_data["id"]))
            ).scalar_one()
            assert db_tok.token_hash != raw_token
            assert len(db_tok.token_hash) == 64

        # 2. List tokens never returns raw_token
        list_res = await client.get("/api/v1/scrobble/tokens", headers=headers_a)
        assert list_res.status_code == 200
        assert "raw_token" not in list_res.json()[0]

        # 3. Scrobble token authenticates /scrobble/status
        ping_res = await client.get(
            "/api/v1/scrobble/status",
            headers={"X-Scrobble-Token": raw_token},
        )
        assert ping_res.status_code == 200
        assert ping_res.json()["username"] == user_a["user"]["username"]

        # 4. Strict scope isolation: scrobble token CANNOT hit auth/watchlist/admin/token-management routes
        for path in (
            "/api/v1/auth/me",
            "/api/v1/watchlist",
            "/api/v1/scrobble/tokens",
            "/api/v1/admin/dashboard",
        ):
            blocked = await client.get(path, headers={"X-Scrobble-Token": raw_token})
            assert blocked.status_code == 401

        # 5. BOLA / IDOR check: User B cannot revoke User A's token
        idor_del = await client.delete(
            f"/api/v1/scrobble/tokens/{token_data['id']}",
            headers=headers_b,
        )
        assert idor_del.status_code == 404

        # 6. Revoking token immediately blocks further scrobble calls
        rev_res = await client.delete(
            f"/api/v1/scrobble/tokens/{token_data['id']}",
            headers=headers_a,
        )
        assert rev_res.status_code == 204
        after_rev = await client.get(
            "/api/v1/scrobble/status",
            headers={"X-Scrobble-Token": raw_token},
        )
        assert after_rev.status_code == 401

        # 7. Expired token rejected
        exp_res = await client.post(
            "/api/v1/scrobble/tokens",
            json={"name": "Expired Token", "expires_in_days": 1},
            headers=headers_a,
        )
        exp_raw = exp_res.json()["raw_token"]
        async with async_session_factory() as db:
            rec = (
                await db.execute(select(ScrobbleToken).where(ScrobbleToken.id == exp_res.json()["id"]))
            ).scalar_one()
            rec.expires_at = datetime.utcnow() - timedelta(minutes=5)
            await db.commit()
        exp_ping = await client.get(
            "/api/v1/scrobble/status",
            headers={"X-Scrobble-Token": exp_raw},
        )
        assert exp_ping.status_code == 401


@pytest.mark.asyncio
async def test_scrobble_matching_anti_seek_idempotency_and_revert():
    uid = uuid.uuid4().hex[:6]
    anime_id = await _seed_anime(
        title_romaji=f"Sousou no Frieren {uid}",
        title_english=f"Frieren Beyond Journey End {uid}",
        episodes=28,
        streaming_url=f"https://www.crunchyroll.com/series/frieren-{uid}",
    )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        user_a = await _register_user(client, "play_a")
        user_b = await _register_user(client, "play_b")
        headers_a = {"Authorization": f"Bearer {user_a['access_token']}"}
        headers_b = {"Authorization": f"Bearer {user_b['access_token']}"}

        tok_res = await client.post(
            "/api/v1/scrobble/tokens",
            json={"name": "Extension"},
            headers=headers_a,
        )
        scr_headers = {"X-Scrobble-Token": tok_res.json()["raw_token"]}

        # 1. Below progress threshold (45%) -> ignored
        low_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "crunchyroll",
                "provider_series_id": f"frieren-{uid}",
                "raw_title": f"Frieren Beyond Journey End {uid}",
                "episode_number": 1,
                "progress_percent": 45.0,
                "watched_seconds": 600,
                "duration_seconds": 1440,
                "idempotency_key": f"low-{uid}",
            },
            headers=scr_headers,
        )
        assert low_res.status_code == 200
        assert low_res.json()["status"] == "IGNORED_BELOW_THRESHOLD"

        # 2. Seek-skipping guard (92% reached in only 12s of a 24m episode) -> ignored
        seek_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "crunchyroll",
                "provider_series_id": f"frieren-{uid}",
                "raw_title": f"Frieren Beyond Journey End {uid}",
                "episode_number": 1,
                "progress_percent": 92.0,
                "watched_seconds": 12,
                "duration_seconds": 1440,
                "idempotency_key": f"seek-{uid}",
            },
            headers=scr_headers,
        )
        assert seek_res.status_code == 200
        assert seek_res.json()["status"] == "IGNORED_BELOW_THRESHOLD"

        # 3. Legitimate watch (85% and 1200s watched) -> APPLIED & adds to watchlist
        ok_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "crunchyroll",
                "provider_series_id": f"frieren-{uid}",
                "provider_url": f"https://www.crunchyroll.com/series/frieren-{uid}/episode-1",
                "raw_title": f"[SubsPlease] Frieren Beyond Journey End {uid} - 01 [1080p]",
                "episode_number": 1,
                "progress_percent": 85.0,
                "watched_seconds": 1200,
                "duration_seconds": 1440,
                "idempotency_key": f"ok1-{uid}",
            },
            headers=scr_headers,
        )
        assert ok_res.status_code == 200
        ok_data = ok_res.json()
        assert ok_data["status"] == "APPLIED"
        assert ok_data["anime_id"] == anime_id
        assert ok_data["applied_episode"] == 1

        # Verify watchlist created at ep 1 WATCHING
        wl_res = await client.get("/api/v1/watchlist", headers=headers_a)
        assert wl_res.status_code == 200
        items = wl_res.json()["items"]
        assert len(items) == 1
        assert items[0]["anime_id"] == anime_id
        assert items[0]["progress"] == 1
        assert items[0]["status"] == "WATCHING"

        # 4. Idempotency: re-sending exact key returns same event without advancing
        dup_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "crunchyroll",
                "provider_series_id": f"frieren-{uid}",
                "raw_title": f"Frieren Beyond Journey End {uid}",
                "episode_number": 1,
                "progress_percent": 90.0,
                "watched_seconds": 1250,
                "duration_seconds": 1440,
                "idempotency_key": f"ok1-{uid}",
            },
            headers=scr_headers,
        )
        assert dup_res.status_code == 200
        assert dup_res.json()["id"] == ok_data["id"]

        # 5. Episode 2 increments cleanly
        ep2_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "crunchyroll",
                "provider_series_id": f"frieren-{uid}",
                "raw_title": f"Frieren Beyond Journey End {uid}",
                "episode_number": 2,
                "progress_percent": 88.0,
                "watched_seconds": 1260,
                "duration_seconds": 1440,
                "idempotency_key": f"ok2-{uid}",
            },
            headers=scr_headers,
        )
        assert ep2_res.status_code == 200
        assert ep2_res.json()["status"] == "APPLIED"
        assert ep2_res.json()["applied_episode"] == 2

        # 6. User B cannot revert User A's event (BOLA guard)
        idor_revert = await client.post(
            f"/api/v1/scrobble/events/{ep2_res.json()['id']}/revert",
            headers=headers_b,
        )
        assert idor_revert.status_code == 404

        # 7. User A reverts ep 2 -> restores ep 1
        revert_res = await client.post(
            f"/api/v1/scrobble/events/{ep2_res.json()['id']}/revert",
            headers=headers_a,
        )
        assert revert_res.status_code == 200
        assert revert_res.json()["status"] == "REVERTED"

        wl_after_revert = await client.get("/api/v1/watchlist", headers=headers_a)
        assert wl_after_revert.json()["items"][0]["progress"] == 1


@pytest.mark.asyncio
async def test_pending_confirmation_and_mapping_persistence():
    uid = uuid.uuid4().hex[:6]
    s1_id = await _seed_anime(
        title_romaji=f"Arcane Odyssey {uid}",
        episodes=12,
    )
    s2_id = await _seed_anime(
        title_romaji=f"Arcane Odyssey {uid} Season 2",
        episodes=12,
    )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        user_a = await _register_user(client, "map_a")
        headers_a = {"Authorization": f"Bearer {user_a['access_token']}"}

        # Unknown / ambiguous title goes to PENDING_CONFIRMATION without touching watchlist
        pend_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "netflix",
                "provider_series_id": f"nf-ao-{uid}",
                "raw_title": f"Completely Different Localized Name {uid}",
                "episode_number": 3,
                "progress_percent": 90.0,
                "watched_seconds": 1100,
                "duration_seconds": 1300,
                "idempotency_key": f"pend-{uid}",
            },
            headers=headers_a,
        )
        assert pend_res.status_code == 200
        assert pend_res.json()["status"] == "PENDING_CONFIRMATION"

        # Confirm pending match -> links to s2_id and saves mapping
        conf_res = await client.post(
            f"/api/v1/scrobble/events/{pend_res.json()['id']}/confirm",
            json={"anime_id": s2_id, "save_mapping": True, "episode_offset": 0},
            headers=headers_a,
        )
        assert conf_res.status_code == 200
        assert conf_res.json()["status"] == "APPLIED"
        assert conf_res.json()["anime_id"] == s2_id

        # Next episode with same provider_series_id resolves automatically via saved mapping!
        next_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "netflix",
                "provider_series_id": f"nf-ao-{uid}",
                "raw_title": f"Completely Different Localized Name {uid}",
                "episode_number": 4,
                "progress_percent": 90.0,
                "watched_seconds": 1100,
                "duration_seconds": 1300,
                "idempotency_key": f"next-{uid}",
            },
            headers=headers_a,
        )
        assert next_res.status_code == 200
        assert next_res.json()["status"] == "APPLIED"
        assert next_res.json()["anime_id"] == s2_id
        assert next_res.json()["confidence"] == 1.0

        # Episode exceeding total episodes (13 > 12) triggers PENDING_CONFIRMATION safety gate
        overflow_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "netflix",
                "provider_series_id": f"nf-ao-{uid}",
                "raw_title": f"Arcane Odyssey {uid}",
                "episode_number": 13,
                "progress_percent": 90.0,
                "watched_seconds": 1100,
                "duration_seconds": 1300,
                "idempotency_key": f"over-{uid}",
            },
            headers=headers_a,
        )
        assert overflow_res.status_code == 200
        assert overflow_res.json()["status"] == "PENDING_CONFIRMATION"
        assert s1_id != s2_id


@pytest.mark.asyncio
async def test_signed_webhooks_security_and_rate_limit():
    uid = uuid.uuid4().hex[:6]
    unique_title = f"Webhook Chronicle {uid}"
    anime_id = await _seed_anime(title_romaji=unique_title, episodes=12)

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        user_a = await _register_user(client, "wh_a")
        headers_a = {"Authorization": f"Bearer {user_a['access_token']}"}

        # 1. Create Plex webhook integration
        wh_res = await client.post(
            "/api/v1/scrobble/webhooks",
            json={"provider": "plex", "label": "Home Plex Server"},
            headers=headers_a,
        )
        assert wh_res.status_code == 201
        wh_data = wh_res.json()
        webhook_path = wh_data["webhook_path"]
        secret = wh_data["secret"]

        plex_payload = {
            "event": "media.scrobble",
            "Metadata": {
                "type": "episode",
                "grandparentTitle": unique_title,
                "grandparentRatingKey": f"plex-{uid}",
                "parentIndex": 1,
                "index": 5,
            },
        }
        raw_bytes = json.dumps(plex_payload).encode("utf-8")

        # 2. Missing / tampered signature MUST fail with 401
        bad_sig = await client.post(
            webhook_path,
            content=raw_bytes,
            headers={"Content-Type": "application/json", "X-AniTrack-Signature": "sha256=deadbeef"},
        )
        assert bad_sig.status_code == 401

        # 3. Valid HMAC-SHA256 signature succeeds and updates watchlist
        sig = hmac.new(secret.encode("utf-8"), raw_bytes, hashlib.sha256).hexdigest()
        good_sig = await client.post(
            webhook_path,
            content=raw_bytes,
            headers={"Content-Type": "application/json", "X-AniTrack-Signature": f"sha256={sig}"},
        )
        assert good_sig.status_code == 200
        assert good_sig.json()["status"] == "APPLIED"
        assert good_sig.json()["anime_id"] == anime_id
        assert good_sig.json()["applied_episode"] == 5

        # 4. Oversized payload (> 256 KB) rejected with 413
        huge_bytes = b"{" + b'"pad":"' + (b"a" * (270 * 1024)) + b'"}'
        huge_sig = hmac.new(secret.encode("utf-8"), huge_bytes, hashlib.sha256).hexdigest()
        huge_res = await client.post(
            webhook_path,
            content=huge_bytes,
            headers={"Content-Type": "application/json", "X-AniTrack-Signature": f"sha256={huge_sig}"},
        )
        assert huge_res.status_code == 413

        # 5. XSS / SQLi string in raw_title via ingest validation does not crash or execute
        xss_res = await client.post(
            "/api/v1/scrobble/events",
            json={
                "provider": "youtube",
                "raw_title": "<script>alert(1)</script>'; DROP TABLE anime; --",
                "episode_number": 1,
                "progress_percent": 90.0,
                "watched_seconds": 700,
                "duration_seconds": 1200,
                "idempotency_key": f"xss-{uid}",
            },
            headers=headers_a,
        )
        assert xss_res.status_code == 200
        assert xss_res.json()["status"] == "PENDING_CONFIRMATION"

        # 6. Rate limiting triggers 429 on excessive bursts
        old_rl = settings.RATE_LIMIT_ENABLED
        settings.RATE_LIMIT_ENABLED = True
        try:
            got_429 = False
            for idx in range(65):
                r = await client.get("/api/v1/scrobble/status", headers=headers_a)
                if r.status_code == 429:
                    got_429 = True
                    break
            assert got_429 is True
        finally:
            settings.RATE_LIMIT_ENABLED = old_rl
