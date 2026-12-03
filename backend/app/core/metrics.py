from collections import defaultdict
import hmac
from typing import Dict, Optional, Tuple
from fastapi import APIRouter, HTTPException, Request, status
from fastapi.responses import PlainTextResponse
from app.auth.jwt import decode_access_token
from app.config import settings
from app.core.cache import cache_service


class MetricsRegistry:
    """Zero-dependency in-process Prometheus text metrics collector."""

    def __init__(self) -> None:
        self.in_flight: int = 0
        self.requests_total: Dict[Tuple[str, str, int], int] = defaultdict(int)
        self.duration_sum_ms: Dict[str, float] = defaultdict(float)
        self.duration_count: Dict[str, int] = defaultdict(int)

    def record(self, method: str, path_group: str, status_code: int, duration_ms: float) -> None:
        self.requests_total[(method, path_group, status_code)] += 1
        self.duration_sum_ms[path_group] += duration_ms
        self.duration_count[path_group] += 1

    def render_prometheus(self) -> str:
        lines = [
            "# HELP anitrack_http_requests_in_flight Currently executing HTTP requests.",
            "# TYPE anitrack_http_requests_in_flight gauge",
            f"anitrack_http_requests_in_flight {self.in_flight}",
            "# HELP anitrack_http_requests_total Total HTTP requests handled.",
            "# TYPE anitrack_http_requests_total counter",
        ]
        for (method, path_group, code), count in sorted(self.requests_total.items()):
            lines.append(
                f'anitrack_http_requests_total{{method="{method}",route="{path_group}",status="{code}"}} {count}'
            )
        lines.extend([
            "# HELP anitrack_http_request_duration_ms_sum Cumulative request latency in milliseconds.",
            "# TYPE anitrack_http_request_duration_ms_sum counter",
        ])
        for path_group, total_ms in sorted(self.duration_sum_ms.items()):
            lines.append(f'anitrack_http_request_duration_ms_sum{{route="{path_group}"}} {total_ms:.2f}')
        lines.extend([
            "# HELP anitrack_cache_events_total Distributed/local cache hits and misses.",
            "# TYPE anitrack_cache_events_total counter",
            f'anitrack_cache_events_total{{result="hit"}} {cache_service.hits}',
            f'anitrack_cache_events_total{{result="miss"}} {cache_service.misses}',
            "# HELP anitrack_circuit_breaker_state Upstream API circuit breaker status (0=CLOSED, 1=OPEN, 0.5=HALF_OPEN).",
            "# TYPE anitrack_circuit_breaker_state gauge",
        ])
        state_map = {"CLOSED": 0.0, "OPEN": 1.0, "HALF_OPEN": 0.5}
        try:
            from app.services.sync.http_pool import http_pool
            for name in ["anilist", "jikan", "kitsu"]:
                brk = http_pool.breaker(name)
                lines.append(f'anitrack_circuit_breaker_state{{provider="{name}"}} {state_map.get(brk.state, 0.0)}')
        except Exception:
            pass
        return "\n".join(lines) + "\n"


metrics_registry = MetricsRegistry()
metrics_router = APIRouter(tags=["Observability"])


@metrics_router.get("/metrics", include_in_schema=False)
async def prometheus_metrics(request: Request) -> PlainTextResponse:
    """Expose Prometheus-compatible runtime performance & cache counters (protected outside local dev/test)."""
    env_name = settings.APP_ENV.lower()
    if env_name not in {"development", "dev", "test", "local"}:
        auth_header = request.headers.get("Authorization", "")
        bearer = auth_header[7:].strip() if auth_header.lower().startswith("bearer ") else ""
        authorized = False
        if settings.METRICS_TOKEN and bearer and hmac.compare_digest(bearer, settings.METRICS_TOKEN):
            authorized = True
        elif bearer:
            payload = decode_access_token(bearer)
            if payload and payload.get("role") in {"super_admin", "admin", "analyst"}:
                authorized = True
        if not authorized:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Metrics endpoint requires authentication in non-development environments.",
            )
    return PlainTextResponse(
        content=metrics_registry.render_prometheus(),
        media_type="text/plain; version=0.0.4; charset=utf-8",
    )
