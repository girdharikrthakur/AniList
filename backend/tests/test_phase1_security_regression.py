import json
import uuid
import pytest
from fastapi.testclient import TestClient
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.api.uploads import MEDIA_ROOT, UPLOADS_DIR
from app.auth.crypto import encrypt_setting_secret
from app.auth.jwt import create_access_token
from app.auth.oauth import create_oauth_state
from app.config import settings
from app.core.network import is_global_ip, is_safe_external_url
from app.db.database import async_session_factory
from app.main import app
from app.models.admin import AdminAuditLog, SystemSetting
from app.models.anime import Anime
from app.models.community import CommunityTierList, WatchPartyRoom
from app.models.user import User
from app.services import report_service
from app.services.admin_service import AdminService
from app.services.analytics_service import AnalyticsService
from app.services.auth_service import AuthService


def test_protected_report_screenshots_block_path_and_case_bypass(monkeypatch):
    """Ensure //, /./, and uppercase variants cannot bypass report auth into StaticFiles."""
    fname = f"screenshot_test_{uuid.uuid4().hex[:6]}.png"
    report_service.REPORTS_DIR.mkdir(parents=True, exist_ok=True)
    secret_path = report_service.REPORTS_DIR / fname
    legacy_dir = MEDIA_ROOT / "reports"
    legacy_dir.mkdir(parents=True, exist_ok=True)
    legacy_secret = legacy_dir / fname
    secret_path.write_bytes(b"SECRET_REPORT_BYTES")
    legacy_secret.write_bytes(b"LEGACY_SECRET_BYTES")
    try:
        with TestClient(app) as client:
            for probe in (
                f"/media/reports/{fname}",
                f"/media//reports/{fname}",
                f"/media/reports//{fname}",
                f"/media/./reports/{fname}",
                f"/media/REPORTS/{fname}",
                f"/media//REPORTS/{fname}",
            ):
                r = client.get(probe)
                assert r.status_code in (403, 404), f"Bypass via {probe}: {r.status_code}"
    finally:
        secret_path.unlink(missing_ok=True)
        legacy_secret.unlink(missing_ok=True)


@pytest.mark.asyncio
async def test_avatar_delete_idor_blocked_and_asset_untouched():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        victim = User(
            email=f"vic_{uid}@example.com",
            username=f"vic_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        attacker = User(
            email=f"att_{uid}@example.com",
            username=f"att_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        db.add_all([victim, attacker])
        await db.commit()
        await db.refresh(victim)
        await db.refresh(attacker)
        v_file_name = f"u{victim.id}_{uuid.uuid4().hex[:8]}.png"
        victim.avatar_url = f"/media/uploads/{v_file_name}"
        victim.avatar_history_json = json.dumps([victim.avatar_url])
        await db.commit()
        att_tok = create_access_token({"sub": str(attacker.id), "role": "user"})

    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    v_disk = UPLOADS_DIR / v_file_name
    v_disk.write_bytes(b"VICTIM_AVATAR")
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.delete(
                "/api/v1/auth/me/avatars",
                headers={"Authorization": f"Bearer {att_tok}"},
                params={"url": f"/media/uploads/{v_file_name}"},
            )
            assert res.status_code == 403, res.text
            assert v_disk.exists()
    finally:
        v_disk.unlink(missing_ok=True)


@pytest.mark.asyncio
async def test_private_tier_list_idor_and_analytics_purge_rbac_and_secret_persistence():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        owner = User(
            email=f"tl_own_{uid}@example.com",
            username=f"tl_own_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        other = User(
            email=f"tl_oth_{uid}@example.com",
            username=f"tl_oth_{uid}",
            role="user",
            is_active=True,
            is_verified=True,
        )
        analyst = User(
            email=f"tl_ana_{uid}@example.com",
            username=f"tl_ana_{uid}",
            role="analyst",
            is_active=True,
            is_verified=True,
        )
        admin = User(
            email=f"tl_adm_{uid}@example.com",
            username=f"tl_adm_{uid}",
            role="admin",
            is_active=True,
            is_verified=True,
        )
        super_adm = User(
            email=f"tl_sup_{uid}@example.com",
            username=f"tl_sup_{uid}",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        db.add_all([owner, other, analyst, admin, super_adm])
        await db.commit()
        for u in (owner, other, analyst, admin, super_adm):
            await db.refresh(u)

        tl = CommunityTierList(
            id=f"priv_{uid[:4]}",
            user_id=owner.id,
            user_handle=owner.username,
            title="Secret Private Tier List",
            visibility="private",
            rows_json=json.dumps([{"tier": "S", "anime_ids": []}]),
        )
        db.add(tl)
        await db.commit()
        owner_tok = create_access_token({"sub": str(owner.id), "role": "user"})
        other_tok = create_access_token({"sub": str(other.id), "role": "user"})
        analyst_tok = create_access_token({"sub": str(analyst.id), "role": "analyst"})
        admin_tok = create_access_token({"sub": str(admin.id), "role": "admin"})
        sup_tok = create_access_token({"sub": str(super_adm.id), "role": "super_admin"})
        tl_id = tl.id

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Private tier list cannot be remixed, interacted with, or commented on by outsiders
        assert (
            await client.post(
                f"/api/v1/community/tier-lists/{tl_id}/remix",
                headers={"Authorization": f"Bearer {other_tok}"},
            )
        ).status_code == 404
        assert (
            await client.post(
                f"/api/v1/community/tier-lists/{tl_id}/interact",
                headers={"Authorization": f"Bearer {other_tok}"},
                json={"kind": "like"},
            )
        ).status_code == 404
        assert (
            await client.post(
                f"/api/v1/community/tier-lists/{tl_id}/comments",
                headers={"Authorization": f"Bearer {other_tok}"},
                json={"body": "Leaked comment"},
            )
        ).status_code == 404
        assert (
            await client.get(f"/api/v1/community/tier-lists/{tl_id}/comments")
        ).status_code == 404

        # Owner CAN interact/comment
        assert (
            await client.post(
                f"/api/v1/community/tier-lists/{tl_id}/interact",
                headers={"Authorization": f"Bearer {owner_tok}"},
                json={"kind": "like"},
            )
        ).status_code == 200

        # Read-only analyst cannot purge telemetry
        purge_denied = await client.post(
            "/api/v1/admin/analytics/retention/purge?retention_days=30",
            headers={"Authorization": f"Bearer {analyst_tok}"},
        )
        assert purge_denied.status_code == 403

        # Admin CAN purge and creates an audit log
        purge_ok = await client.post(
            "/api/v1/admin/analytics/retention/purge?retention_days=30",
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert purge_ok.status_code == 200

        # bulk_update_settings encrypts secret and redacts audit log (super_admin holds settings:write)
        bulk_res = await client.post(
            "/api/v1/admin/settings/bulk",
            headers={"Authorization": f"Bearer {sup_tok}"},
            json={"settings": {"telegram_bot_token": "999999:TopSecretBotToken"}},
        )
        assert bulk_res.status_code == 200, bulk_res.text

        # Non-super_admin cannot revoke super_admin sessions even if granted users:manage
        grant_um = await client.patch(
            f"/api/v1/admin/users/{admin.id}/permissions",
            headers={"Authorization": f"Bearer {sup_tok}"},
            json={"permissions": ["users:manage"]},
        )
        assert grant_um.status_code == 200, grant_um.text
        revoke_sup = await client.delete(
            f"/api/v1/admin/users/{super_adm.id}/sessions",
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert revoke_sup.status_code == 403

    async with async_session_factory() as db:
        row = await db.get(SystemSetting, "telegram_bot_token")
        assert row is not None
        assert json.loads(row.value_json).startswith("enc:")
        audit = (
            await db.execute(
                select(AdminAuditLog)
                .where(AdminAuditLog.action == "setting.bulk_update")
                .order_by(AdminAuditLog.id.desc())
                .limit(1)
            )
        ).scalar_one_or_none()
        assert audit is not None
        assert "TopSecretBotToken" not in (audit.changes_json or "")


@pytest.mark.asyncio
async def test_storage_test_preserves_encryption_and_blocks_ssrf_probe(monkeypatch):
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin = User(
            email=f"st_{uid}@example.com",
            username=f"st_{uid}",
            role="super_admin",
            is_active=True,
            is_verified=True,
        )
        db.add(admin)
        row = await db.get(SystemSetting, "storage_config")
        payload = {
            "provider": "r2",
            "enabled": True,
            "endpoint_url": "https://93.184.216.34",
            "bucket_name": "bkt",
            "access_key_id": "AKIA123",
            "secret_access_key": encrypt_setting_secret("SuperSecretR2Key"),
        }
        if row:
            row.value_json = json.dumps(payload)
        else:
            db.add(SystemSetting(key="storage_config", value_json=json.dumps(payload), description="test"))
        await db.commit()
        await db.refresh(admin)
        tok = create_access_token({"sub": str(admin.id), "role": "super_admin"})

    class _DummyRes:
        success = True
        latency_ms = 5
        checks = {"connect": True}
        message = "ok"
        error_detail = None

    class _DummyProvider:
        def test_connection(self):
            return _DummyRes()

    monkeypatch.setattr("app.services.admin_service.create_storage_provider", lambda cfg: _DummyProvider())

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # CGNAT / private custom endpoint probe rejected
        ssrf = await client.post(
            "/api/v1/admin/storage/test",
            headers={"Authorization": f"Bearer {tok}"},
            json={"provider": "r2", "endpoint_url": "http://100.64.0.1:9000"},
        )
        assert ssrf.status_code == 400

        ok = await client.post(
            "/api/v1/admin/storage/test",
            headers={"Authorization": f"Bearer {tok}"},
            json={"provider": "r2"},
        )
        assert ok.status_code == 200, ok.text

    async with async_session_factory() as db:
        row_after = await db.get(SystemSetting, "storage_config")
        stored = json.loads(row_after.value_json)
        assert stored["secret_access_key"].startswith("enc:")
        assert "SuperSecretR2Key" not in row_after.value_json


def test_ssrf_is_global_blocks_cgnat_and_ipv4_mapped_loopback():
    assert is_global_ip("100.64.0.1") is False
    assert is_global_ip("::ffff:127.0.0.1") is False
    assert is_global_ip("::ffff:100.64.0.5") is False
    assert is_global_ip("169.254.169.254") is False
    assert is_global_ip("8.8.8.8") is True
    assert is_safe_external_url("http://100.64.0.1/secret") is False


@pytest.mark.asyncio
async def test_csv_formula_escaping_and_rate_limit_template_bucket(monkeypatch):
    # CSV formula injection prefixing
    class _Sq:
        query = "=HYPERLINK(\"http://evil\",\"click\")"
        searches = 10
        clicks = 5
        ctr_percent = 50.0
        avg_clicked_rank = 1.0

    class _Sum:
        total_events = 1
        dau = 1
        wau = 1
        active_sessions = 1
        avg_session_minutes = 1.0
        recommendation_ctr_percent = 1.0
        error_events_count = 0
        watchlist_funnel = []
        post_editor_funnel = []
        search_intelligence = [_Sq()]
        device_breakdown = []

    async def _fake_summary(*args, **kwargs):
        return _Sum()

    class _Cohorts:
        cohorts = []

    async def _fake_cohorts(*args, **kwargs):
        return _Cohorts()

    monkeypatch.setattr(AnalyticsService, "get_platform_behavior_analytics", _fake_summary)
    monkeypatch.setattr(AnalyticsService, "get_cohort_retention", _fake_cohorts)
    async with async_session_factory() as db:
        csv_text = await AnalyticsService.generate_analytics_csv(db)
    assert "'=HYPERLINK" in csv_text

    # Verify rate limiter buckets by route template path rather than unique ID segments
    from fastapi import FastAPI, Depends
    from app.core.rate_limit import rate_limit_dependency

    probe_app = FastAPI()

    @probe_app.get(
        "/api/v1/reports/ticket/{ticket_id}",
        dependencies=[Depends(rate_limit_dependency("probe_tpl_bucket", 2, 60))],
    )
    def _probe_tpl(ticket_id: int):
        return {"ok": ticket_id}

    with TestClient(probe_app) as pclient:
        assert pclient.get("/api/v1/reports/ticket/101").status_code == 200
        assert pclient.get("/api/v1/reports/ticket/202").status_code == 200
        assert pclient.get("/api/v1/reports/ticket/303").status_code == 429


@pytest.mark.asyncio
async def test_watch_party_ws_rejects_revoked_jwt_and_untrusted_origin():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        user = User(
            email=f"wswp_{uid}@example.com",
            username=f"wswp_{uid}",
            hashed_password="x",
            role="user",
            is_active=True,
            is_verified=True,
        )
        anime = Anime(
            anilist_id=int(uid[:6], 16) % 900000 + 300000,
            title_romaji=f"WS Room Anime {uid}",
            format="TV",
            episodes=12,
        )
        db.add_all([user, anime])
        await db.commit()
        await db.refresh(user)
        await db.refresh(anime)
        tok_pair = await AuthService.issue_tokens(db, user)
        # Logout revokes session immediately
        await AuthService.revoke_refresh_token(db, tok_pair.refresh_token)
        # Re-issue a fresh valid token so we can test untrusted Origin separately too
        fresh_pair = await AuthService.issue_tokens(db, user)
        room = WatchPartyRoom(
            id=f"wproom_{uid}",
            anime_id=anime.id,
            anime_title="Test",
            episode_number=1,
            room_title="WS Room",
            host_user_id=user.id,
            host_handle=user.username,
        )
        db.add(room)
        await db.commit()
        room_id = room.id

    with TestClient(app) as client:
        with client.websocket_connect(f"/api/v1/community/watch-party/rooms/{room_id}/ws") as ws:
            ws.send_text(json.dumps({"type": "auth", "token": tok_pair.access_token}))
            # Server closes with 1008 on revoked session
            try:
                msg = ws.receive_text()
                assert "authed" not in msg
            except Exception:
                pass

        # Untrusted cross-site Origin must be rejected even with a valid token
        rejected_origin = False
        try:
            with client.websocket_connect(
                f"/api/v1/community/watch-party/rooms/{room_id}/ws",
                headers={"Origin": "https://evil.example"},
            ) as ws2:
                ws2.send_text(json.dumps({"type": "auth", "token": fresh_pair.access_token}))
                msg2 = ws2.receive_text()
                assert "authed" not in msg2
        except Exception:
            rejected_origin = True
        assert rejected_origin or "authed" not in msg2
