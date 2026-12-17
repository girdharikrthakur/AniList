import pytest
from httpx import ASGITransport, AsyncClient
from app.core.network import is_dev_lan_origin
from app.main import app


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "origin",
    [
        "http://192.168.1.2:3000",
        "http://10.0.2.2:8080",
        "http://172.16.10.5:5173",
        "https://abc123-8000.inc1.devtunnels.ms",
        "https://demo.trycloudflare.com",
    ],
)
async def test_cors_allows_lan_and_tunnel_origins_in_debug(origin: str):
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        response = await client.options(
            "/api/v1/auth/login",
            headers={
                "Origin": origin,
                "Access-Control-Request-Method": "POST",
            },
        )
        assert response.status_code == 200
        assert response.headers.get("access-control-allow-origin") == origin


@pytest.mark.asyncio
async def test_cors_rejects_untrusted_public_origin():
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as client:
        response = await client.options(
            "/api/v1/auth/login",
            headers={
                "Origin": "https://evil.example.com",
                "Access-Control-Request-Method": "POST",
            },
        )
        assert response.status_code == 400
        assert "Disallowed CORS origin" in response.text


@pytest.mark.parametrize(
    ("origin", "expected"),
    [
        ("http://localhost:3000", True),
        ("http://127.0.0.1:8080", True),
        ("http://192.168.1.42:8080", True),
        ("http://10.0.0.12:3000", True),
        ("http://172.16.5.9:5173", True),
        ("http://192.168.999.1:3000", False),
        ("https://8.8.8.8:8000", False),
        ("https://evil.example.com", False),
    ],
)
def test_is_dev_lan_origin_helper(origin: str, expected: bool):
    assert is_dev_lan_origin(origin) is expected
