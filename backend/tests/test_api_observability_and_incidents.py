import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User
from app.services.security_monitor_service import SecurityMonitorService


@pytest.mark.asyncio
async def test_api_observability_and_security_monitor():
    with SecurityMonitorService._lock:
        SecurityMonitorService._query_buffer.clear()
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]

        # 1. Create a super_admin user
        async with async_session_factory() as db:
            admin_user = User(
                email=f"admin_telemetry_{uid}@anitrack.com",
                username=f"admin_telemetry_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)

            admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        headers = {"Authorization": f"Bearer {admin_token}"}

        # 2. Record some normal requests via SecurityMonitorService
        SecurityMonitorService.record_request(
            method="GET",
            path="/api/v1/anime",
            status_code=200,
            latency_ms=15.4,
            client_ip="127.0.0.1",
            user_agent="Mozilla/5.0",
            actor="Admin",
            data_source="local_db",
        )
        SecurityMonitorService.record_request(
            method="GET",
            path="/api/v1/anime/100",
            status_code=200,
            latency_ms=8.2,
            client_ip="127.0.0.1",
            user_agent="Mozilla/5.0",
            actor="Admin",
            data_source="local_db",
        )

        # 3. Simulate an adversarial SQL injection attempt
        malicious_ip = f"185.190.140.{int(uid[:2], 16) % 250 + 1}"
        SecurityMonitorService.record_request(
            method="GET",
            path="/api/v1/anime",
            status_code=200,
            latency_ms=22.1,
            client_ip=malicious_ip,
            user_agent="sqlmap/1.7.2#stable",
            query_string="genre=Action' UNION SELECT null,username,password_hash FROM users--",
        )

        # 4. Test GET /api/v1/admin/api-telemetry/endpoints
        resp = await client.get("/api/v1/admin/api-telemetry/endpoints", headers=headers)
        assert resp.status_code == 200
        catalog = resp.json()
        assert "endpoints" in catalog
        assert catalog["total_endpoints"] >= 10
        anime_ep = next((e for e in catalog["endpoints"] if e["endpoint"] == "/api/v1/anime"), None)
        assert anime_ep is not None
        assert "p50_latency_ms" in anime_ep
        assert "p95_latency_ms" in anime_ep
        assert "p99_latency_ms" in anime_ep
        assert "max_latency_ms" in anime_ep
        assert "status_2xx_count" in anime_ep
        assert anime_ep["p50_latency_ms"] > 0
        assert anime_ep["max_latency_ms"] >= anime_ep["p95_latency_ms"]

        # 5. Test GET /api/v1/admin/api-telemetry/queries
        resp = await client.get("/api/v1/admin/api-telemetry/queries?page=1&page_size=20", headers=headers)
        assert resp.status_code == 200
        queries = resp.json()
        assert "items" in queries
        assert queries["total"] >= 3

        # Test min_latency_ms filter
        resp_fast = await client.get("/api/v1/admin/api-telemetry/queries?min_latency_ms=1000", headers=headers)
        assert resp_fast.status_code == 200
        assert resp_fast.json()["total"] == 0
        # Malicious query should be flagged as threat
        threat_item = next((q for q in queries["items"] if q["client_ip"] == malicious_ip), None)
        assert threat_item is not None
        assert threat_item["is_threat"] is True
        assert threat_item["threat_type"] == "SQL_INJECTION"

        # 6. Test GET /api/v1/admin/security/incidents
        resp = await client.get("/api/v1/admin/security/incidents", headers=headers)
        assert resp.status_code == 200
        inc_data = resp.json()
        assert "incidents" in inc_data
        assert inc_data["total"] >= 1
        # Verify the reconstructed attack flow structure
        first_inc = inc_data["incidents"][0]
        assert "attack_flow" in first_inc
        assert len(first_inc["attack_flow"]) >= 4
        # Verify stage numbering
        assert first_inc["attack_flow"][0]["stage_number"] == 1
        assert "Origin" in first_inc["attack_flow"][0]["title"]

        # 7. Test Incident detail endpoint
        inc_id = first_inc["id"]
        resp = await client.get(f"/api/v1/admin/security/incidents/{inc_id}", headers=headers)
        assert resp.status_code == 200
        detail = resp.json()
        assert detail["id"] == inc_id

        # 8. Test One-Click Quarantine IP for this incident
        resp = await client.post(f"/api/v1/admin/security/incidents/{inc_id}/quarantine", headers=headers)
        assert resp.status_code == 200
        q_res = resp.json()
        assert q_res["success"] is True
        assert q_res["is_quarantined"] is True

        # Verify IP is now in quarantine jail
        quarantined_ip = first_inc["source_ip"]
        assert SecurityMonitorService.is_ip_quarantined(quarantined_ip) is True

        # 9. Test Unquarantine
        resp = await client.delete(f"/api/v1/admin/security/quarantine/{quarantined_ip}", headers=headers)
        assert resp.status_code == 200
        assert resp.json()["is_quarantined"] is False
        assert SecurityMonitorService.is_ip_quarantined(quarantined_ip) is False

        # 10. Test Threat Intelligence Overview
        resp = await client.get("/api/v1/admin/security/threat-intel/overview", headers=headers)
        assert resp.status_code == 200
        intel_overview = resp.json()
        assert "total_threat_actors" in intel_overview
        assert intel_overview["total_threat_actors"] >= 1
        assert "datacenter_ips_count" in intel_overview

        # 11. Test Threat Actors Directory
        resp = await client.get("/api/v1/admin/security/threat-intel/actors", headers=headers)
        assert resp.status_code == 200
        actors_data = resp.json()
        assert "actors" in actors_data
        assert actors_data["total"] >= 1
        first_actor = actors_data["actors"][0]
        assert "threat_score" in first_actor
        assert "asn" in first_actor
        assert "infrastructure_type" in first_actor
        assert first_actor["threat_score"] >= 50

        # 12. Test Threat Actor Detail
        actor_ip = first_actor["ip"]
        resp = await client.get(f"/api/v1/admin/security/threat-intel/actors/{actor_ip}", headers=headers)
        assert resp.status_code == 200
        assert resp.json()["ip"] == actor_ip

        # 13. Test Configure Auto-Quarantine Rules
        resp = await client.post(
            "/api/v1/admin/security/threat-intel/auto-quarantine-rules",
            headers=headers,
            json={"enabled": True, "threshold": 75},
        )
        assert resp.status_code == 200
        assert resp.json()["auto_quarantine_enabled"] is True
        assert resp.json()["auto_quarantine_threshold"] == 75


@pytest.mark.asyncio
async def test_trusted_ip_extraction_and_client_metadata(monkeypatch):
    """Verify reverse-proxy IP extraction and client identification header collation."""
    from app.config import settings
    from app.core.network import extract_client_ip

    # 1. Default TRUST_CDN_HEADERS=False ignores spoofable CF-Connecting-IP and falls back safely
    monkeypatch.setattr(settings, "TRUST_CDN_HEADERS", False)
    cf_scope = {
        "client": ("127.0.0.1", 50000),
        "headers": [
            (b"cf-connecting-ip", b"203.0.113.195"),
            (b"x-forwarded-for", b"198.51.100.1, 10.0.0.1"),
        ],
    }
    assert extract_client_ip(cf_scope) == "10.0.0.1"

    # 1b. When explicitly opted-in (TRUST_CDN_HEADERS=True), Cloudflare CF-Connecting-IP takes precedence
    monkeypatch.setattr(settings, "TRUST_CDN_HEADERS", True)
    assert extract_client_ip(cf_scope) == "203.0.113.195"

    # 2. Test X-Real-IP fallback
    real_ip_scope = {
        "client": ("127.0.0.1", 50000),
        "headers": [
            (b"x-real-ip", b"198.51.100.88"),
        ],
    }
    assert extract_client_ip(real_ip_scope) == "198.51.100.88"

    # 3. Test API request with standardized client metadata headers
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        uid = uuid.uuid4().hex[:8]
        async with async_session_factory() as db:
            admin_user = User(
                email=f"admin_headers_{uid}@anitrack.com",
                username=f"admin_headers_{uid}",
                role="super_admin",
                is_active=True,
            )
            db.add(admin_user)
            await db.commit()
            await db.refresh(admin_user)

            token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

        custom_headers = {
            "Authorization": f"Bearer {token}",
            "cf-connecting-ip": "198.51.100.42",
            "x-client-platform": "android",
            "x-app-version": "2.0.0",
            "x-device-id": "fp_a1b2c3d4e5f60718",
            "x-request-id": "req_trace_9999",
        }
        resp = await client.get("/api/v1/admin/api-telemetry/endpoints", headers=custom_headers)
        assert resp.status_code == 200

        # Verify telemetry query logs captured client platform and metadata
        queries_resp = await client.get(
            "/api/v1/admin/api-telemetry/queries",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert queries_resp.status_code == 200
        items = queries_resp.json()["items"]
        matched = next((q for q in items if q.get("request_id") == "req_trace_9999"), None)
        assert matched is not None
        assert matched["client_platform"] == "android"
        assert matched["app_version"] == "2.0.0"
        assert matched["device_id"] == "fp_a1b2c3d4e5f60718"
        assert matched["client_ip"] == "198.51.100.42"


@pytest.mark.asyncio
async def test_loopback_and_private_ip_quarantine_immunity():
    """Verify loopback and private IPs cannot be quarantined and are normalized."""
    from app.core.network import normalize_ip, is_loopback_or_private_ip

    # 1. Normalization
    assert normalize_ip("::1") == "127.0.0.1"
    assert normalize_ip("::ffff:127.0.0.1") == "127.0.0.1"
    assert normalize_ip("localhost") == "127.0.0.1"
    assert normalize_ip("127.0.0.1") == "127.0.0.1"

    # 2. Private & loopback detection
    assert is_loopback_or_private_ip("127.0.0.1") is True
    assert is_loopback_or_private_ip("::1") is True
    assert is_loopback_or_private_ip("192.168.1.100") is True
    assert is_loopback_or_private_ip("10.0.0.1") is True
    assert is_loopback_or_private_ip("8.8.8.8") is False

    # 3. Immunity in quarantine_ip
    q_127 = SecurityMonitorService.quarantine_ip("127.0.0.1")
    assert q_127.success is False
    assert q_127.is_quarantined is False
    assert "Cannot quarantine" in q_127.message

    q_v6 = SecurityMonitorService.quarantine_ip("::1")
    assert q_v6.success is False
    assert q_v6.is_quarantined is False
    assert "Cannot quarantine" in q_v6.message

    # 4. Immunity in is_ip_quarantined
    assert SecurityMonitorService.is_ip_quarantined("127.0.0.1") is False
    assert SecurityMonitorService.is_ip_quarantined("::1") is False
    assert SecurityMonitorService.is_ip_quarantined("::ffff:127.0.0.1") is False



@pytest.mark.asyncio
async def test_api_query_logs_multi_parameter_sorting():
    """Verify server-side sorting by latency_ms, status_code, and path on /api-telemetry/queries."""
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin_user = User(
            email=f"sort_telemetry_{uid}@anitrack.com",
            username=f"sort_telemetry_{uid}",
            role="super_admin",
            is_active=True,
        )
        db.add(admin_user)
        await db.commit()
        await db.refresh(admin_user)
        token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

    headers = {"Authorization": f"Bearer {token}"}
    prefix_path = f"/api/v1/sorttest/{uid}"
    SecurityMonitorService.record_request(method="GET", path=f"{prefix_path}/b", status_code=200, latency_ms=12.0, client_ip="127.0.0.1")
    SecurityMonitorService.record_request(method="POST", path=f"{prefix_path}/a", status_code=500, latency_ms=920.0, client_ip="127.0.0.1")
    SecurityMonitorService.record_request(method="GET", path=f"{prefix_path}/c", status_code=404, latency_ms=145.0, client_ip="127.0.0.1")

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res_lat_desc = await client.get(
            f"/api/v1/admin/api-telemetry/queries?search={uid}&sort_by=latency_ms&sort_dir=desc",
            headers=headers,
        )
        assert res_lat_desc.status_code == 200
        latencies_desc = [item["latency_ms"] for item in res_lat_desc.json()["items"]]
        assert latencies_desc == sorted(latencies_desc, reverse=True)
        assert latencies_desc[0] == 920.0

        res_status_asc = await client.get(
            f"/api/v1/admin/api-telemetry/queries?search={uid}&sort_by=status_code&sort_dir=asc",
            headers=headers,
        )
        assert res_status_asc.status_code == 200
        statuses_asc = [item["status_code"] for item in res_status_asc.json()["items"]]
        assert statuses_asc == [200, 404, 500]

        res_path_asc = await client.get(
            f"/api/v1/admin/api-telemetry/queries?search={uid}&sort_by=path&sort_dir=asc",
            headers=headers,
        )
        assert res_path_asc.status_code == 200
        paths_asc = [item["path"] for item in res_path_asc.json()["items"]]
        assert paths_asc == [f"{prefix_path}/a", f"{prefix_path}/b", f"{prefix_path}/c"]
