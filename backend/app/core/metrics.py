from collections import defaultdict
import hmac
import os
import threading
from typing import Dict, List, Optional, Tuple
from fastapi import APIRouter, HTTPException, Request, status
from fastapi.responses import PlainTextResponse
from starlette.types import Scope
from app.auth.jwt import decode_access_token
from app.config import settings
from app.core.cache import cache_service

try:
    from prometheus_client import (  # type: ignore
        CollectorRegistry,
        Counter as PromCounter,
        Gauge as PromGauge,
        Histogram as PromHistogram,
        generate_latest,
        multiprocess,
        values as prom_values,
    )

    _PROM_CLIENT_AVAILABLE = True
except ImportError:  # pragma: no cover - optional fallback
    _PROM_CLIENT_AVAILABLE = False

DURATION_BUCKETS_MS: Tuple[float, ...] = (
    5.0,
    10.0,
    25.0,
    50.0,
    100.0,
    250.0,
    500.0,
    1000.0,
    2500.0,
    5000.0,
)


def resolve_route_template(scope: Scope, raw_path: str, status_code: int) -> str:
    """Resolve bounded-cardinality Starlette/FastAPI route template instead of raw dynamic URLs."""
    route_obj = scope.get("route")
    route_path = getattr(route_obj, "path", None)
    if route_path:
        # Collapse static catch-all SPAs or mount paths so arbitrary suffixes never expand cardinality
        return str(route_path)
    if status_code in (404, 405):
        return "/{unmatched}"
    # Fallback defensive collapse for any dynamic segments if invoked outside matched router
    parts: List[str] = []
    for seg in raw_path.split("/"):
        if not seg:
            continue
        if seg.isdigit() or len(seg) > 20 or ("-" in seg and len(seg) >= 8):
            parts.append("{id}")
        else:
            parts.append(seg)
    return "/" + "/".join(parts) if parts else "/"


def _esc_label(value: str) -> str:
    return str(value).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ")


class MetricsRegistry:
    """Prometheus metrics collector with bounded route cardinality, histograms, and multiprocess mode."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self.in_flight: int = 0
        self.requests_total: Dict[Tuple[str, str, int], int] = defaultdict(int)
        self.duration_sum_ms: Dict[str, float] = defaultdict(float)
        self.duration_count: Dict[str, int] = defaultdict(int)
        self.duration_buckets: Dict[Tuple[str, float], int] = defaultdict(int)
        self._prom_initialized = False
        self._prom_reg = None
        self._prom_in_flight = None
        self._prom_requests_total = None
        self._prom_duration_hist = None

    def _multiproc_dir(self) -> Optional[str]:
        val = (
            os.environ.get("PROMETHEUS_MULTIPROC_DIR")
            or settings.PROMETHEUS_MULTIPROC_DIR
            or ""
        ).strip()
        if not val or not _PROM_CLIENT_AVAILABLE:
            return None
        try:
            os.makedirs(val, exist_ok=True)
            os.environ["PROMETHEUS_MULTIPROC_DIR"] = val
            return val
        except Exception:
            return None

    def _ensure_prom_multiproc(self) -> bool:
        mp_dir = self._multiproc_dir()
        if not mp_dir:
            return False
        if self._prom_initialized:
            return True
        with self._lock:
            if self._prom_initialized:
                return True
            # Ensure MultiProcessValue is active even if PROMETHEUS_MULTIPROC_DIR was set after module import
            prom_values.ValueClass = prom_values.MultiProcessValue()
            local_reg = CollectorRegistry()
            self._prom_reg = local_reg
            self._prom_in_flight = PromGauge(
                "anitrack_http_requests_in_flight",
                "Currently executing HTTP requests.",
                multiprocess_mode="livesum",
                registry=local_reg,
            )
            self._prom_requests_total = PromCounter(
                "anitrack_http_requests_total",
                "Total HTTP requests handled.",
                labelnames=("method", "route", "status"),
                registry=local_reg,
            )
            self._prom_duration_hist = PromHistogram(
                "anitrack_http_request_duration_ms",
                "HTTP request duration distribution in milliseconds.",
                labelnames=("route",),
                buckets=DURATION_BUCKETS_MS,
                registry=local_reg,
            )
            self._prom_initialized = True
        return True

    def inc_in_flight(self) -> None:
        with self._lock:
            self.in_flight += 1
        if self._ensure_prom_multiproc() and self._prom_in_flight is not None:
            self._prom_in_flight.inc()

    def dec_in_flight(self) -> None:
        with self._lock:
            self.in_flight = max(0, self.in_flight - 1)
        if self._ensure_prom_multiproc() and self._prom_in_flight is not None:
            self._prom_in_flight.dec()

    def record(self, method: str, path_group: str, status_code: int, duration_ms: float) -> None:
        with self._lock:
            self.requests_total[(method, path_group, status_code)] += 1
            self.duration_sum_ms[path_group] += float(duration_ms)
            self.duration_count[path_group] += 1
            for bound in DURATION_BUCKETS_MS:
                if duration_ms <= bound:
                    self.duration_buckets[(path_group, bound)] += 1
            self.duration_buckets[(path_group, float("inf"))] += 1

        if self._ensure_prom_multiproc():
            if self._prom_requests_total is not None:
                self._prom_requests_total.labels(
                    method=method, route=path_group, status=str(status_code)
                ).inc()
            if self._prom_duration_hist is not None:
                self._prom_duration_hist.labels(route=path_group).observe(duration_ms)

    def reset(self) -> None:
        with self._lock:
            self.in_flight = 0
            self.requests_total.clear()
            self.duration_sum_ms.clear()
            self.duration_count.clear()
            self.duration_buckets.clear()

    def render_prometheus(self) -> str:
        if self._ensure_prom_multiproc():
            try:
                reg = CollectorRegistry()
                multiprocess.MultiProcessCollector(reg)
                base_text = generate_latest(reg).decode("utf-8", errors="replace")
                extra_lines = self._render_runtime_gauges()
                return base_text.rstrip("\n") + "\n" + "\n".join(extra_lines) + "\n"
            except Exception:
                pass

        with self._lock:
            lines = [
                "# HELP anitrack_http_requests_in_flight Currently executing HTTP requests.",
                "# TYPE anitrack_http_requests_in_flight gauge",
                f"anitrack_http_requests_in_flight {self.in_flight}",
                "# HELP anitrack_http_requests_total Total HTTP requests handled.",
                "# TYPE anitrack_http_requests_total counter",
            ]
            for (method, path_group, code), count in sorted(self.requests_total.items()):
                lines.append(
                    f'anitrack_http_requests_total{{method="{_esc_label(method)}",route="{_esc_label(path_group)}",status="{code}"}} {count}'
                )
            lines.extend(
                [
                    "# HELP anitrack_http_request_duration_ms Request latency histogram in milliseconds.",
                    "# TYPE anitrack_http_request_duration_ms histogram",
                ]
            )
            for path_group in sorted(self.duration_count.keys()):
                esc_route = _esc_label(path_group)
                for bound in DURATION_BUCKETS_MS:
                    b_val = self.duration_buckets.get((path_group, bound), 0)
                    lines.append(
                        f'anitrack_http_request_duration_ms_bucket{{route="{esc_route}",le="{bound:g}"}} {b_val}'
                    )
                inf_val = self.duration_buckets.get((path_group, float("inf")), 0)
                lines.append(
                    f'anitrack_http_request_duration_ms_bucket{{route="{esc_route}",le="+Inf"}} {inf_val}'
                )
                lines.append(
                    f'anitrack_http_request_duration_ms_sum{{route="{esc_route}"}} {self.duration_sum_ms[path_group]:.2f}'
                )
                lines.append(
                    f'anitrack_http_request_duration_ms_count{{route="{esc_route}"}} {self.duration_count[path_group]}'
                )

        lines.extend(self._render_runtime_gauges())
        return "\n".join(lines) + "\n"

    @staticmethod
    def _render_runtime_gauges() -> List[str]:
        lines = [
            "# HELP anitrack_cache_events_total Distributed/local cache hits and misses.",
            "# TYPE anitrack_cache_events_total counter",
            f'anitrack_cache_events_total{{result="hit"}} {cache_service.hits}',
            f'anitrack_cache_events_total{{result="miss"}} {cache_service.misses}',
            "# HELP anitrack_circuit_breaker_state Upstream API circuit breaker status (0=CLOSED, 1=OPEN, 0.5=HALF_OPEN).",
            "# TYPE anitrack_circuit_breaker_state gauge",
        ]
        state_map = {"CLOSED": 0.0, "OPEN": 1.0, "HALF_OPEN": 0.5}
        try:
            from app.services.sync.http_pool import http_pool

            for name in ["anilist", "jikan", "kitsu"]:
                brk = http_pool.breaker(name)
                lines.append(
                    f'anitrack_circuit_breaker_state{{provider="{name}"}} {state_map.get(brk.state, 0.0)}'
                )
        except Exception:
            pass
        return lines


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
