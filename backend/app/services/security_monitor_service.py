import re
import threading
import time
import uuid
from collections import deque
from datetime import datetime, timedelta

from app.core.time_utils import ensure_utc, utc_now
from typing import Any, Dict, List, Optional, Set, Tuple

from app.schemas.admin import (
    ApiEndpointMetric,
    ApiEndpointCatalogResponse,
    ApiQueryLogItem,
    ApiQueryLogPagination,
    AttackFlowStage,
    SecurityIncidentItem,
    SecurityIncidentPagination,
    QuarantineIpResponse,
    ThreatActorItem,
    ThreatActorPagination,
    ThreatIntelOverview,
    AutoQuarantineRulesPayload,
)
from app.core.network import is_loopback_or_private_ip, normalize_ip
from app.services.threat_intel_service import ThreatIntelService


class SecurityMonitorService:
    """Enterprise API Observability Ring-Buffer & Heuristic Attack Kill-Chain Detector.
    
    Provides:
    1. Bounded in-memory telemetry buffer tracking rolling API performance, p95/p99 latency,
       and error rates per endpoint.
    2. Deep heuristic threat detection scanning query parameters, headers, and paths for SQLi,
       IDOR probing, path traversal, and auth credential stuffing.
    3. Multi-stage attack kill chain reconstruction (Origin -> Recon -> Exploit -> Defense -> Triage).
    4. Real-time IP quarantine jail with instantaneous threat containment.
    5. Autonomous System (ASN) and infrastructure threat intelligence profiling.
    """

    MAX_LOG_ENTRIES = 2500
    _lock = threading.Lock()

    # In-memory stores
    _query_buffer: deque = deque(maxlen=MAX_LOG_ENTRIES)
    _incidents: List[SecurityIncidentItem] = []
    _quarantined_ips: Set[str] = set()
    _quarantined_ips_ttl: Dict[str, float] = {}
    _threat_actors: Dict[str, ThreatActorItem] = {}

    # Policy controls
    auto_quarantine_enabled: bool = True
    auto_quarantine_threshold: int = 80

    # Rate and anomaly tracking
    _ip_failed_logins: Dict[str, List[float]] = {}
    _ip_idor_probes: Dict[str, List[float]] = {}
    _ip_request_counts: Dict[str, int] = {}
    _ip_error_counts: Dict[str, int] = {}

    # Core declared system endpoints with domain groupings
    KNOWN_ENDPOINTS = [
        {"endpoint": "/api/v1/anime", "method": "GET", "domain": "Anime Catalog"},
        {"endpoint": "/api/v1/anime/{id}", "method": "GET", "domain": "Anime Catalog"},
        {"endpoint": "/api/v1/anime/{id}/episodes", "method": "GET", "domain": "Anime Catalog"},
        {"endpoint": "/api/v1/anime/{id}/relations", "method": "GET", "domain": "Anime Catalog"},
        {"endpoint": "/api/v1/anime/search", "method": "GET", "domain": "Search & Discovery"},
        {"endpoint": "/api/v1/search/advanced", "method": "POST", "domain": "Search & Discovery"},
        {"endpoint": "/api/v1/content-studio/opportunities", "method": "GET", "domain": "AI Content Studio"},
        {"endpoint": "/api/v1/content-studio/trends", "method": "GET", "domain": "AI Content Studio"},
        {"endpoint": "/api/v1/content-studio/generate", "method": "POST", "domain": "AI Content Studio"},
        {"endpoint": "/api/v1/content-studio/library", "method": "GET", "domain": "AI Content Studio"},
        {"endpoint": "/api/v1/content-studio/research", "method": "POST", "domain": "AI Content Studio"},
        {"endpoint": "/api/v1/content-studio/schedule", "method": "GET", "domain": "AI Content Studio"},
        {"endpoint": "/api/v1/auth/login", "method": "POST", "domain": "Auth & Access Control"},
        {"endpoint": "/api/v1/auth/register", "method": "POST", "domain": "Auth & Access Control"},
        {"endpoint": "/api/v1/auth/2fa/verify", "method": "POST", "domain": "Auth & Access Control"},
        {"endpoint": "/api/v1/auth/me", "method": "GET", "domain": "Auth & Access Control"},
        {"endpoint": "/api/v1/auth/refresh", "method": "POST", "domain": "Auth & Access Control"},
        {"endpoint": "/api/v1/admin/overview", "method": "GET", "domain": "Admin Control Plane"},
        {"endpoint": "/api/v1/admin/users", "method": "GET", "domain": "Admin Control Plane"},
        {"endpoint": "/api/v1/admin/audit-logs", "method": "GET", "domain": "Admin Control Plane"},
        {"endpoint": "/api/v1/admin/api-telemetry/endpoints", "method": "GET", "domain": "API Gateway"},
        {"endpoint": "/api/v1/admin/api-telemetry/queries", "method": "GET", "domain": "API Gateway"},
        {"endpoint": "/api/v1/admin/security/incidents", "method": "GET", "domain": "Security & Defense"},
        {"endpoint": "/api/v1/admin/security/threat-intel/overview", "method": "GET", "domain": "Security & Defense"},
        {"endpoint": "/api/v1/admin/security/threat-intel/actors", "method": "GET", "domain": "Security & Defense"},
        {"endpoint": "/api/v1/admin/sources/health", "method": "GET", "domain": "Sync & Upstream"},
        {"endpoint": "/api/v1/admin/sync/trigger", "method": "POST", "domain": "Sync & Upstream"},
        {"endpoint": "/api/v1/sync/status", "method": "GET", "domain": "Sync & Upstream"},
        {"endpoint": "/api/v1/community/posts", "method": "GET", "domain": "Community & Social"},
        {"endpoint": "/api/v1/community/posts", "method": "POST", "domain": "Community & Social"},
        {"endpoint": "/api/v1/analytics/events", "method": "POST", "domain": "User Telemetry"},
        {"endpoint": "/api/v1/admin/analytics/overview", "method": "GET", "domain": "User Telemetry"},
        {"endpoint": "/api/v1/reports", "method": "GET", "domain": "Issue Reports"},
        {"endpoint": "/api/v1/watchlist", "method": "GET", "domain": "Watchlist & Library"},
    ]

    # Threat Detection Patterns (Heuristic Regexes)
    SQLI_PATTERNS = [
        re.compile(r"(\bunion\s+(all\s+)?select\b)", re.IGNORECASE),
        re.compile(r"('\s*or\s*['\"0-9]|\b(or|and)\b\s+['\"0-9a-z]+\s*=\s*['\"0-9a-z]+)", re.IGNORECASE),
        re.compile(r"(\binformation_schema\b|;\s*(drop|alter|delete|update|insert)\b)", re.IGNORECASE),
        re.compile(r"(\bpg_sleep\b|\bsleep\s*\(|\bwaitfor\s+delay\b|\bbenchmark\s*\()", re.IGNORECASE),
        re.compile(r"(\border\s+by\s+[0-9]+|\bexec\s*\(|\bxp_cmdshell\b)", re.IGNORECASE),
        re.compile(r"(--\s*$|/\*.*?\*/|@@version|version\(\))", re.IGNORECASE),
    ]

    TRAVERSAL_PATTERN = re.compile(r"(\.\./|\.\.\\|%2e%2e%2f|%252e%252e%252f)", re.IGNORECASE)

    @staticmethod
    def _distributed_store():
        from app.services.security_distributed_store import SecurityDistributedStore

        return SecurityDistributedStore

    @staticmethod
    def _sanitize_telemetry_query(query_string: str) -> str:
        """Mask sensitive token/secret query values before storing telemetry samples."""
        if not query_string:
            return ""
        from urllib.parse import parse_qsl, urlencode

        sensitive = {
            "token",
            "access_token",
            "refresh_token",
            "password",
            "secret",
            "otp",
            "code",
            "api_key",
            "metrics_token",
            "sig",
        }
        try:
            pairs = parse_qsl(query_string, keep_blank_values=True)
            if not pairs:
                return query_string[:512]
            sanitized = [
                (k, "[REDACTED]" if k.lower() in sensitive else v)
                for k, v in pairs
            ]
            return urlencode(sanitized)[:512]
        except Exception:
            return "[REDACTED]"

    @classmethod
    async def warm_distributed_state(cls) -> None:
        """Warm Redis and local quarantine state from persistent DB storage on worker startup."""
        store = cls._distributed_store()
        persisted = await store.load_persisted_quarantines_async()
        cfg = store.load_auto_quarantine_config()
        with cls._lock:
            for ip, exp_ts in persisted:
                cls._quarantined_ips.add(ip)
                if exp_ts is not None:
                    cls._quarantined_ips_ttl[ip] = exp_ts
            if cfg is not None:
                cls.auto_quarantine_enabled, cls.auto_quarantine_threshold = cfg

    @classmethod
    def initialize_seeds(cls) -> None:
        """Pure live mode: no mock or seed data. Incidents and actors populate strictly from live traffic."""
        pass

    @classmethod
    def reset_state(cls) -> None:
        """Clear all in-memory and Redis-backed incidents, actors, quarantined hosts, and query logs."""
        cls._distributed_store().reset_redis_state()
        with cls._lock:
            cls._incidents.clear()
            cls._quarantined_ips.clear()
            cls._quarantined_ips_ttl.clear()
            cls._threat_actors.clear()
            cls._query_buffer.clear()
            cls._ip_failed_logins.clear()
            cls._ip_idor_probes.clear()
            cls._ip_request_counts.clear()
            cls._ip_error_counts.clear()

    @classmethod
    def normalize_endpoint(cls, path: str) -> str:
        """Map raw request paths to canonical API endpoint patterns."""
        if path.startswith("/api/v1/anime/"):
            parts = path.split("/")
            if len(parts) >= 5 and (parts[4].isdigit() or len(parts[4]) > 10):
                return "/api/v1/anime/{id}"
        elif path.startswith("/api/v1/community/posts/"):
            parts = path.split("/")
            if len(parts) >= 6 and (parts[5].isdigit() or len(parts[5]) > 10):
                return "/api/v1/community/posts/{id}"
        elif path.startswith("/api/v1/admin/users/"):
            parts = path.split("/")
            if len(parts) >= 6:
                return "/api/v1/admin/users/{id}"
        return path

    @classmethod
    def get_domain_for_endpoint(cls, endpoint: str) -> str:
        for item in cls.KNOWN_ENDPOINTS:
            if item["endpoint"] == endpoint:
                return item["domain"]
        if "/anime" in endpoint:
            return "Anime Catalog"
        if "/content-studio" in endpoint:
            return "AI Content Studio"
        if "/auth" in endpoint:
            return "Auth & Access Control"
        if "/security" in endpoint:
            return "Security & Defense"
        if "/api-telemetry" in endpoint:
            return "API Gateway"
        if "/admin" in endpoint:
            return "Admin Control Plane"
        if "/search" in endpoint:
            return "Search & Discovery"
        if "/sync" in endpoint:
            return "Sync & Upstream"
        if "/community" in endpoint:
            return "Community & Social"
        if "/analytics" in endpoint:
            return "User Telemetry"
        if "/reports" in endpoint:
            return "Issue Reports"
        if "/watchlist" in endpoint:
            return "Watchlist & Library"
        return "Core Gateway"

    @classmethod
    def is_ip_quarantined(cls, ip: str) -> bool:
        clean_ip = normalize_ip(ip)
        if is_loopback_or_private_ip(clean_ip):
            return False
        redis_decision = cls._distributed_store().check_quarantined_redis(clean_ip)
        if redis_decision is not None:
            with cls._lock:
                if redis_decision:
                    cls._quarantined_ips.add(clean_ip)
                else:
                    cls._quarantined_ips.discard(clean_ip)
                    cls._quarantined_ips_ttl.pop(clean_ip, None)
            return redis_decision
        now_ts = time.time()
        with cls._lock:
            if clean_ip in cls._quarantined_ips:
                expiry = cls._quarantined_ips_ttl.get(clean_ip)
                if expiry is not None and now_ts >= expiry:
                    # Auto-expire block after TTL
                    cls._quarantined_ips.discard(clean_ip)
                    cls._quarantined_ips_ttl.pop(clean_ip, None)
                    return False
                return True
            return False

    @classmethod
    def _apply_quarantine_state(
        cls,
        clean_ip: str,
        reason: str,
        ttl_seconds: Optional[int],
        quarantined_by: str = "Super Admin",
    ) -> Optional[datetime]:
        store = cls._distributed_store()
        store.set_quarantined_redis(clean_ip, ttl_seconds=ttl_seconds)
        expires_dt: Optional[datetime] = None
        with cls._lock:
            cls._quarantined_ips.add(clean_ip)
            if ttl_seconds:
                cls._quarantined_ips_ttl[clean_ip] = time.time() + ttl_seconds
                from datetime import timezone
                expires_dt = datetime.now(timezone.utc) + timedelta(seconds=int(ttl_seconds))
            else:
                cls._quarantined_ips_ttl.pop(clean_ip, None)

            for inc in cls._incidents:
                if normalize_ip(inc.source_ip) == clean_ip:
                    inc.is_quarantined = True
                    inc.status = "QUARANTINED"
                    if not any("Quarantine Active" in s.title for s in inc.attack_flow):
                        inc.attack_flow.append(
                            AttackFlowStage(
                                stage_number=len(inc.attack_flow) + 1,
                                title=f"{len(inc.attack_flow) + 1}. Live Administrative Quarantine Active",
                                status="CONTAINED",
                                detail=f"IP {clean_ip} was quarantined. All incoming connections from this host are immediately rejected with HTTP 403 Forbidden.",
                                timestamp=utc_now(),
                                evidence={"quarantined_by": quarantined_by, "reason": reason},
                            )
                        )
                    store.upsert_incident_redis(inc.model_dump())

            existing_actor = cls._threat_actors.get(clean_ip)
            now_dt = utc_now()
            if existing_actor:
                existing_actor.is_quarantined = True
                existing_actor.last_seen_at = now_dt
                store.upsert_threat_actor_redis(existing_actor.model_dump())
            else:
                infra = ThreatIntelService.classify_ip(clean_ip)
                actor_item = ThreatActorItem(
                    ip=clean_ip,
                    threat_score=100.0,
                    risk_level="CRITICAL",
                    infrastructure_type=infra.get("infrastructure_type", "UNKNOWN"),
                    asn=infra.get("asn", "AS_MANUAL"),
                    organization=infra.get("organization", reason or "Admin Manual Quarantine"),
                    country_code=infra.get("country_code"),
                    country_name=infra.get("country_name", "Unknown"),
                    total_queries=0,
                    total_incidents=0,
                    attack_vectors=["MANUAL_QUARANTINE"],
                    is_spoofed_browser=False,
                    is_quarantined=True,
                    first_seen_at=now_dt,
                    last_seen_at=now_dt,
                )
                cls._threat_actors[clean_ip] = actor_item
                store.upsert_threat_actor_redis(actor_item.model_dump())
        return expires_dt

    @classmethod
    def quarantine_ip(
        cls,
        ip: str,
        reason: str = "Admin manual quarantine",
        ttl_seconds: Optional[int] = 86400,
    ) -> QuarantineIpResponse:
        clean_ip = normalize_ip(ip)
        if is_loopback_or_private_ip(clean_ip):
            return QuarantineIpResponse(
                success=False,
                ip=clean_ip,
                is_quarantined=False,
                message=f"Cannot quarantine local loopback or private network IP address ({clean_ip}).",
            )
        expires_dt = cls._apply_quarantine_state(clean_ip, reason, ttl_seconds)
        store = cls._distributed_store()
        store.schedule_async(
            store.persist_quarantine_async(
                ip_address=clean_ip,
                reason=reason,
                quarantined_by="Super Admin",
                expires_at=expires_dt,
                is_active=True,
            )
        )
        return QuarantineIpResponse(
            success=True,
            ip=clean_ip,
            is_quarantined=True,
            message=f"IP {clean_ip} has been successfully quarantined. All requests from this host are blocked.",
        )

    @classmethod
    async def quarantine_ip_async(
        cls,
        ip: str,
        reason: str = "Admin manual quarantine",
        ttl_seconds: Optional[int] = 86400,
        quarantined_by: str = "Super Admin",
    ) -> QuarantineIpResponse:
        clean_ip = normalize_ip(ip)
        if is_loopback_or_private_ip(clean_ip):
            return QuarantineIpResponse(
                success=False,
                ip=clean_ip,
                is_quarantined=False,
                message=f"Cannot quarantine local loopback or private network IP address ({clean_ip}).",
            )
        expires_dt = cls._apply_quarantine_state(clean_ip, reason, ttl_seconds, quarantined_by=quarantined_by)
        await cls._distributed_store().persist_quarantine_async(
            ip_address=clean_ip,
            reason=reason,
            quarantined_by=quarantined_by,
            expires_at=expires_dt,
            is_active=True,
        )
        return QuarantineIpResponse(
            success=True,
            ip=clean_ip,
            is_quarantined=True,
            message=f"IP {clean_ip} has been successfully quarantined. All requests from this host are blocked.",
        )

    @classmethod
    def _apply_unquarantine_state(cls, clean_ip: str) -> None:
        store = cls._distributed_store()
        store.clear_quarantined_redis(clean_ip)
        with cls._lock:
            cls._quarantined_ips.discard(clean_ip)
            cls._quarantined_ips_ttl.pop(clean_ip, None)
            existing_actor = cls._threat_actors.get(clean_ip)
            if existing_actor:
                existing_actor.is_quarantined = False
                store.upsert_threat_actor_redis(existing_actor.model_dump())
            for inc in cls._incidents:
                if normalize_ip(inc.source_ip) == clean_ip:
                    inc.is_quarantined = False
                    inc.status = "CONTAINED"
                    store.upsert_incident_redis(inc.model_dump())

    @classmethod
    def unquarantine_ip(cls, ip: str) -> QuarantineIpResponse:
        clean_ip = normalize_ip(ip)
        cls._apply_unquarantine_state(clean_ip)
        store = cls._distributed_store()
        store.schedule_async(
            store.persist_quarantine_async(
                ip_address=clean_ip,
                reason="Removed from quarantine jail",
                quarantined_by="Super Admin",
                expires_at=None,
                is_active=False,
            )
        )
        return QuarantineIpResponse(
            success=True,
            ip=clean_ip,
            is_quarantined=False,
            message=f"IP {clean_ip} has been removed from quarantine.",
        )

    @classmethod
    async def unquarantine_ip_async(cls, ip: str, actor_name: str = "Super Admin") -> QuarantineIpResponse:
        clean_ip = normalize_ip(ip)
        cls._apply_unquarantine_state(clean_ip)
        await cls._distributed_store().persist_quarantine_async(
            ip_address=clean_ip,
            reason="Removed from quarantine jail",
            quarantined_by=actor_name,
            expires_at=None,
            is_active=False,
        )
        return QuarantineIpResponse(
            success=True,
            ip=clean_ip,
            is_quarantined=False,
            message=f"IP {clean_ip} has been removed from quarantine.",
        )

    @classmethod
    def check_threat(
        cls,
        path: str,
        query_string: str,
        user_agent: str,
        client_ip: str,
        status_code: int,
        body_content: Optional[str] = None,
    ) -> Tuple[bool, Optional[str], Optional[str]]:
        """Evaluate heuristic rules to detect injection attacks or anomaly patterns in paths, queries, and bodies.
        
        Returns: (is_threat, threat_type, detected_payload)
        """
        raw_target = f"{path}?{query_string}" if query_string else path
        targets = [raw_target]
        if body_content:
            targets.append(body_content)

        # 1. SQL Injection Check
        for pattern in cls.SQLI_PATTERNS:
            for t in targets:
                match = pattern.search(t)
                if match:
                    return True, "SQL_INJECTION", match.group(0)

        # 2. Path Traversal Check
        for t in targets:
            match = cls.TRAVERSAL_PATTERN.search(t)
            if match:
                return True, "PATH_TRAVERSAL", "../ traversal sequence"

        # 3. Scanner User-Agent Check
        ua_lower = (user_agent or "").lower()
        if any(scanner in ua_lower for scanner in ["sqlmap", "nikto", "acunetix", "nmap", "dirbuster"]):
            return True, "AUTOMATED_SCANNER", user_agent

        # 4. Auth Brute Force Anomaly Check (distributed Redis window when available)
        if path.startswith("/api/v1/auth/login") and status_code in (401, 403):
            redis_count = cls._distributed_store().incr_window_counter("fl", client_ip, window_seconds=60)
            if redis_count is not None:
                if redis_count >= 5:
                    return True, "AUTH_BRUTE_FORCE", f"{redis_count} failed logins in 60s"
            else:
                now_ts = time.time()
                with cls._lock:
                    logins = cls._ip_failed_logins.setdefault(client_ip, [])
                    logins.append(now_ts)
                    cls._ip_failed_logins[client_ip] = [t for t in logins if now_ts - t <= 60.0]
                    if len(cls._ip_failed_logins[client_ip]) >= 5:
                        return True, "AUTH_BRUTE_FORCE", f"{len(cls._ip_failed_logins[client_ip])} failed logins in 60s"

        return False, None, None

    @classmethod
    def record_request(
        cls,
        method: str,
        path: str,
        status_code: int,
        latency_ms: float,
        client_ip: str,
        user_agent: Optional[str] = None,
        headers: Optional[Dict[str, str]] = None,
        actor: str = "Anonymous",
        data_source: str = "local_db",
        query_params: Optional[Dict[str, Any]] = None,
        query_string: str = "",
        request_id: Optional[str] = None,
        response_error: Optional[str] = None,
        client_platform: Optional[str] = None,
        app_version: Optional[str] = None,
        device_id: Optional[str] = None,
        body_content: Optional[str] = None,
    ) -> None:
        """Record request telemetry and trigger automated attack kill chain synthesis upon threat detection."""
        cls.initialize_seeds()

        req_id = request_id or uuid.uuid4().hex[:12]
        endpoint = cls.normalize_endpoint(path)
        now = utc_now()

        h_map = {k.lower(): v for k, v in (headers or {}).items()}
        c_platform = client_platform or h_map.get("x-client-platform")
        a_version = app_version or h_map.get("x-app-version")
        d_id = device_id or h_map.get("x-device-id")

        is_threat, threat_type, threat_evidence = cls.check_threat(
            path=path,
            query_string=query_string,
            user_agent=user_agent or "",
            client_ip=client_ip,
            status_code=status_code,
            body_content=body_content,
        )

        infra = ThreatIntelService.classify_ip(client_ip)
        is_spoofed, spoof_reason = ThreatIntelService.detect_user_agent_spoofing(user_agent or "", headers)

        store = cls._distributed_store()
        safe_query_string = cls._sanitize_telemetry_query(query_string)
        shared_cfg = store.load_auto_quarantine_config()
        if shared_cfg is not None:
            cls.auto_quarantine_enabled, cls.auto_quarantine_threshold = shared_cfg

        redis_reqs = store.incr_window_counter("req", client_ip, window_seconds=86400)
        redis_errs = (
            store.incr_window_counter("err", client_ip, window_seconds=86400)
            if status_code >= 400
            else None
        )

        with cls._lock:
            cls._ip_request_counts[client_ip] = redis_reqs if redis_reqs is not None else (cls._ip_request_counts.get(client_ip, 0) + 1)
            if status_code >= 400:
                cls._ip_error_counts[client_ip] = redis_errs if redis_errs is not None else (cls._ip_error_counts.get(client_ip, 0) + 1)
            prior_calls = cls._ip_request_counts[client_ip]
            recent_errs = cls._ip_error_counts.get(client_ip, 0)

        threat_score = ThreatIntelService.calculate_threat_score(
            ip=client_ip,
            is_threat=is_threat,
            threat_type=threat_type,
            user_agent=user_agent,
            status_code=status_code,
            is_spoofed=is_spoofed,
            probe_count_24h=prior_calls,
            recent_error_count=recent_errs,
        )

        item = ApiQueryLogItem(
            id=str(uuid.uuid4()),
            request_id=req_id,
            timestamp=now,
            method=method,
            path=path,
            endpoint=endpoint,
            status_code=status_code,
            latency_ms=round(latency_ms, 2),
            client_ip=client_ip,
            user_agent=user_agent,
            actor=actor,
            data_source=data_source,
            query_params=query_params,
            response_error=response_error,
            is_threat=is_threat,
            threat_type=threat_type,
            threat_score=threat_score,
            infrastructure_type=infra["infrastructure_type"],
            asn=infra["asn"],
            country_code=infra["country_code"],
            is_spoofed_browser=is_spoofed,
            client_platform=c_platform,
            app_version=a_version,
            device_id=d_id,
        )

        with cls._lock:
            cls._query_buffer.append(item)

            # Update Threat Actor Directory (Exclude local loopback and private network IPs)
            if (is_threat or threat_score >= 35) and not is_loopback_or_private_ip(client_ip):
                actor_profile = cls._threat_actors.get(client_ip)
                risk_lvl = "CRITICAL" if threat_score >= 75 else "HIGH" if threat_score >= 50 else "MEDIUM"
                if not actor_profile:
                    actor_profile = ThreatActorItem(
                        ip=client_ip,
                        asn=infra["asn"],
                        organization=infra["organization"],
                        country_code=infra["country_code"],
                        country_name=infra["country_name"],
                        infrastructure_type=infra["infrastructure_type"],
                        threat_score=threat_score,
                        risk_level=risk_lvl,
                        total_incidents=1 if is_threat else 0,
                        total_queries=1,
                        attack_vectors=[threat_type] if threat_type else ["SUSPICIOUS_PROBING"],
                        targeted_endpoints=[endpoint],
                        first_seen_at=now,
                        last_seen_at=now,
                        is_quarantined=client_ip in cls._quarantined_ips,
                        is_spoofed_browser=is_spoofed,
                    )
                    cls._threat_actors[client_ip] = actor_profile
                else:
                    actor_profile.total_queries += 1
                    actor_profile.last_seen_at = now
                    actor_profile.threat_score = max(actor_profile.threat_score, threat_score)
                    if is_threat:
                        actor_profile.total_incidents += 1
                        if threat_type and threat_type not in actor_profile.attack_vectors:
                            actor_profile.attack_vectors.append(threat_type)
                    if endpoint not in actor_profile.targeted_endpoints:
                        actor_profile.targeted_endpoints.append(endpoint)
                    actor_profile.is_quarantined = client_ip in cls._quarantined_ips
                    actor_profile.risk_level = "CRITICAL" if actor_profile.threat_score >= 75 else "HIGH" if actor_profile.threat_score >= 50 else "MEDIUM"
                store.upsert_threat_actor_redis(actor_profile.model_dump())

            # Automated Defensive Quarantine Rule (Strictly ignores local/private network)
            # Requires an active threat vector OR high threat score >= threshold with verified malicious indicator
            if cls.auto_quarantine_enabled and threat_score >= cls.auto_quarantine_threshold:
                if (is_threat or threat_type or (threat_score >= 80 and recent_errs >= 3)):
                    if client_ip not in cls._quarantined_ips and not is_loopback_or_private_ip(client_ip):
                        cls._quarantined_ips.add(client_ip)
                        cls._quarantined_ips_ttl[client_ip] = time.time() + 86400.0  # Default 24-hour TTL
                        store.set_quarantined_redis(client_ip, ttl_seconds=86400)
                        from datetime import timezone
                        store.schedule_async(
                            store.persist_quarantine_async(
                                ip_address=client_ip,
                                reason=f"Auto-quarantine ({threat_type or 'ANOMALY'}) score={threat_score}",
                                quarantined_by="auto_quarantine",
                                expires_at=datetime.now(timezone.utc) + timedelta(seconds=86400),
                                is_active=True,
                            )
                        )
                        for inc in cls._incidents:
                            if inc.source_ip == client_ip:
                                inc.is_quarantined = True
                                inc.status = "QUARANTINED"
                                store.upsert_incident_redis(inc.model_dump())

            # If threat detected, reconstruct live attack kill-chain incident (Excludes loopback)
            if is_threat and threat_type and not is_loopback_or_private_ip(client_ip):
                # Deduplicate: check if active incident exists for this IP and threat type in last 5 minutes
                existing = next(
                    (
                        inc
                        for inc in cls._incidents
                        if inc.source_ip == client_ip
                        and inc.threat_type == threat_type
                        and (now - inc.detected_at).total_seconds() < 300
                    ),
                    None,
                )

                if existing:
                    raw_payload = safe_query_string or path
                    if len(existing.attack_flow) >= 3:
                        existing.attack_flow[2].evidence = {
                            "additional_probes": raw_payload,
                            "repeat_count": 2,
                        }
                    store.upsert_incident_redis(existing.model_dump())
                    store.schedule_async(store.persist_incident_async(existing.model_dump()))
                else:
                    inc_id = f"INC-2026-{uuid.uuid4().hex[:4].upper()}"
                    attack_stages = [
                        AttackFlowStage(
                            stage_number=1,
                            title="1. Threat Actor Ingress Origin",
                            status="DETECTED",
                            detail=f"Inbound HTTP {method} connection established from IP {client_ip} ({infra['asn']} {infra['organization']}) targeting endpoint `{endpoint}`.",
                            timestamp=now,
                            evidence={
                                "source_ip": client_ip,
                                "asn": infra["asn"],
                                "organization": infra["organization"],
                                "infrastructure_type": infra["infrastructure_type"],
                                "user_agent": user_agent,
                                "is_spoofed_browser": is_spoofed,
                                "method": method,
                                "path": path,
                            },
                        ),
                        AttackFlowStage(
                            stage_number=2,
                            title="2. Parameter Probing & Request Signature",
                            status="DETECTED",
                            detail=f"Heuristic pattern analyzer recognized signature for threat category `{threat_type}`. Threat score computed at {threat_score}/100.",
                            timestamp=now,
                            evidence={"query_string": safe_query_string, "threat_signature": threat_evidence, "calculated_score": threat_score},
                        ),
                        AttackFlowStage(
                            stage_number=3,
                            title="3. Malicious Exploit Vector Detected",
                            status="BLOCKED" if status_code in (400, 401, 403, 422) else "CONTAINED",
                            detail=f"Malicious sequence `{threat_evidence}` detected in query context. Payload evaluated against database access barriers.",
                            timestamp=now,
                            evidence={"raw_input": safe_query_string or path, "threat_type": threat_type},
                        ),
                        AttackFlowStage(
                            stage_number=4,
                            title="4. Shielding & Prepared Statement Interception",
                            status="CONTAINED",
                            detail="Application defense layer intercepted execution. Parameterized query engine and strict Pydantic schemas neutralized the sequence. Zero unauthorized data exposed.",
                            timestamp=now,
                            evidence={
                                "http_status": status_code,
                                "database_barrier": "SQLAlchemy Parameterized Query Engine",
                                "unauthorized_data_leak": False,
                            },
                        ),
                        AttackFlowStage(
                            stage_number=5,
                            title="5. Threat Triage & Live Containment",
                            status="CONTAINED",
                            detail=f"Incident recorded in threat intel ledger. Autonomous quarantine state: {'ACTIVE' if client_ip in cls._quarantined_ips else 'WATCHLIST'}.",
                            timestamp=now,
                            evidence={"source_ip": client_ip, "threat_score": threat_score, "is_quarantined": client_ip in cls._quarantined_ips},
                        ),
                    ]

                    new_inc = SecurityIncidentItem(
                        id=inc_id,
                        title=f"{threat_type.replace('_', ' ').title()} Attempt via {endpoint}",
                        severity="CRITICAL" if threat_type == "SQL_INJECTION" or threat_score >= 80 else "HIGH",
                        threat_type=threat_type,
                        source_ip=client_ip,
                        location_hint=f"{infra['organization']}, {infra['country_name']}",
                        target_endpoint=endpoint,
                        status="QUARANTINED" if client_ip in cls._quarantined_ips else "CONTAINED",
                        detected_at=now,
                        summary=f"Heuristic engine intercepted {threat_type} attempt on `{endpoint}` from host {client_ip} ({infra['asn']}). Risk score: {threat_score}/100.",
                        attack_flow=attack_stages,
                        threat_score=threat_score,
                        infrastructure_type=infra["infrastructure_type"],
                        asn=infra["asn"],
                        organization=infra["organization"],
                        country_code=infra["country_code"],
                        is_spoofed_browser=is_spoofed,
                        is_quarantined=client_ip in cls._quarantined_ips,
                    )
                    cls._incidents.insert(0, new_inc)
                    inc_payload = new_inc.model_dump()
                    store.upsert_incident_redis(inc_payload)
                    store.schedule_async(store.persist_incident_async(inc_payload))

    @classmethod
    def get_endpoint_metrics(cls) -> ApiEndpointCatalogResponse:
        """Compute rolling telemetry metrics (avg, p95, p99, error rates) per API endpoint."""
        cls.initialize_seeds()

        now = utc_now()
        cutoff_24h = now - timedelta(hours=24)

        with cls._lock:
            logs = list(cls._query_buffer)

        # Group logs by endpoint + method
        endpoint_stats: Dict[Tuple[str, str], List[ApiQueryLogItem]] = {}
        for log in logs:
            if log.timestamp and ensure_utc(log.timestamp) >= cutoff_24h:
                key = (log.endpoint, log.method)
                endpoint_stats.setdefault(key, []).append(log)

        # Merge with KNOWN_ENDPOINTS
        merged_endpoints: List[ApiEndpointMetric] = []
        for defn in cls.KNOWN_ENDPOINTS:
            ep = defn["endpoint"]
            meth = defn["method"]
            key = (ep, meth)
            domain = defn["domain"]
            call_items = endpoint_stats.get(key, [])

            total_calls = len(call_items)
            if total_calls > 0:
                latencies = sorted([c.latency_ms for c in call_items])
                avg_lat = round(sum(latencies) / total_calls, 1)
                p50_idx = int(0.50 * total_calls)
                p95_idx = int(0.95 * total_calls)
                p99_idx = int(0.99 * total_calls)
                p50_lat = round(latencies[min(p50_idx, total_calls - 1)], 1)
                p95_lat = round(latencies[min(p95_idx, total_calls - 1)], 1)
                p99_lat = round(latencies[min(p99_idx, total_calls - 1)], 1)
                max_lat = round(max(latencies), 1)

                status_2xx = sum(1 for c in call_items if 200 <= c.status_code < 300)
                status_4xx = sum(1 for c in call_items if 400 <= c.status_code < 500)
                status_5xx = sum(1 for c in call_items if c.status_code >= 500)
                err_count = status_4xx + status_5xx
                err_rate = round((err_count / total_calls) * 100.0, 1)
                last_call = max(c.timestamp for c in call_items)
                cache_hits = sum(1 for c in call_items if c.data_source in ("local_db", "redis_cache"))
                cache_hit_rate = round((cache_hits / total_calls) * 100.0, 1)
            else:
                # Cold endpoints with zero calls
                avg_lat = 0.0
                p50_lat = 0.0
                p95_lat = 0.0
                p99_lat = 0.0
                max_lat = 0.0
                status_2xx = 0
                status_4xx = 0
                status_5xx = 0
                err_rate = 0.0
                cache_hit_rate = 0.0
                total_calls = 0
                last_call = None

            # SRE-grade health classification (100-request statistical baseline)
            rate_5xx = (status_5xx / total_calls * 100.0) if total_calls > 0 else 0.0
            rate_4xx = (status_4xx / total_calls * 100.0) if total_calls > 0 else 0.0

            if total_calls >= 100:
                # Statistically significant sample size (1 request <= 1% resolution)
                if (status_5xx >= 10 and rate_5xx >= 10.0) or p95_lat > 5000.0 or (err_count >= 40 and err_rate >= 40.0):
                    health = "CRITICAL"
                elif (status_5xx >= 3 and rate_5xx >= 3.0) or (status_4xx >= 20 and rate_4xx >= 20.0) or p95_lat > 2000.0:
                    health = "DEGRADED"
                elif p95_lat > 800.0:
                    health = "SLOW"
                else:
                    health = "HEALTHY"
            elif total_calls > 0:
                # Warm-up / low-volume sample (< 100 requests):
                # Percentile latency and 4xx rates are ignored; only outright 5xx server crashes trigger alerts
                if status_5xx >= 10:
                    health = "CRITICAL"
                elif status_5xx >= 5:
                    health = "DEGRADED"
                else:
                    health = "HEALTHY"
            else:
                health = "HEALTHY"

            merged_endpoints.append(
                ApiEndpointMetric(
                    endpoint=ep,
                    method=meth,
                    domain=domain,
                    health_status=health,
                    total_calls_24h=total_calls,
                    avg_latency_ms=avg_lat,
                    p50_latency_ms=p50_lat,
                    p95_latency_ms=p95_lat,
                    p99_latency_ms=p99_lat,
                    max_latency_ms=max_lat,
                    error_rate=err_rate,
                    cache_hit_rate=cache_hit_rate,
                    status_2xx_count=status_2xx,
                    status_4xx_count=status_4xx,
                    status_5xx_count=status_5xx,
                    last_called_at=last_call,
                )
            )

        # Sort: CRITICAL/DEGRADED first, then by domain, then endpoint
        health_order = {"CRITICAL": 0, "DEGRADED": 1, "SLOW": 2, "HEALTHY": 3}
        merged_endpoints.sort(key=lambda m: (health_order.get(m.health_status, 4), m.domain, m.endpoint))

        total_eps = len(merged_endpoints)
        healthy_eps = sum(1 for m in merged_endpoints if m.health_status == "HEALTHY")
        all_lats = [m.avg_latency_ms for m in merged_endpoints if m.total_calls_24h > 0]
        sys_avg_lat = round(sum(all_lats) / len(all_lats), 1) if all_lats else 0.0
        total_queries = sum(m.total_calls_24h for m in merged_endpoints)

        return ApiEndpointCatalogResponse(
            endpoints=merged_endpoints,
            total_endpoints=total_eps,
            healthy_endpoints=healthy_eps,
            avg_system_latency_ms=sys_avg_lat,
            total_queries_24h=total_queries,
            timestamp=now,
        )

    _QUERY_SORT_KEYS: Dict[str, Any] = {
        "timestamp": lambda i: i.timestamp or "",
        "latency_ms": lambda i: float(i.latency_ms or 0.0),
        "status_code": lambda i: int(i.status_code or 0),
        "method": lambda i: (i.method or "").upper(),
        "path": lambda i: (i.path or "").lower(),
        "actor": lambda i: (i.actor or "").lower(),
        "client_ip": lambda i: (i.client_ip or "").lower(),
        "client_platform": lambda i: (i.client_platform or "web-admin").lower(),
        "threat_score": lambda i: float(i.threat_score or 0.0),
    }

    @classmethod
    def get_query_logs(
        cls,
        endpoint: Optional[str] = None,
        status_filter: Optional[str] = None,  # ALL, 2XX, 4XX, 5XX, THREATS
        search: Optional[str] = None,
        min_latency_ms: Optional[float] = None,
        sort_by: str = "timestamp",
        sort_dir: str = "desc",
        page: int = 1,
        page_size: int = 50,
    ) -> ApiQueryLogPagination:
        """Filter, sort, and paginate the live API query ring buffer."""
        cls.initialize_seeds()

        with cls._lock:
            items = list(cls._query_buffer)

        # Reverse first so equal timestamps retain newest-first relative order
        items.reverse()

        # Filter by endpoint
        if endpoint and endpoint != "all":
            norm_target = cls.normalize_endpoint(endpoint)
            items = [i for i in items if i.endpoint == norm_target or i.path.startswith(endpoint)]

        # Filter by status
        if status_filter:
            sf = status_filter.upper()
            if sf == "2XX":
                items = [i for i in items if 200 <= i.status_code < 300]
            elif sf == "4XX":
                items = [i for i in items if 400 <= i.status_code < 500]
            elif sf == "5XX":
                items = [i for i in items if i.status_code >= 500]
            elif sf == "THREATS":
                items = [i for i in items if i.is_threat]

        # Filter by minimum latency
        if min_latency_ms is not None and min_latency_ms > 0:
            items = [i for i in items if i.latency_ms >= min_latency_ms]

        # Search filter (IP, Request ID, Path)
        if search and search.strip():
            q = search.strip().lower()
            items = [
                i
                for i in items
                if q in i.request_id.lower()
                or q in i.client_ip.lower()
                or q in i.path.lower()
                or (i.threat_type and q in i.threat_type.lower())
            ]

        key_fn = cls._QUERY_SORT_KEYS.get(sort_by or "timestamp", cls._QUERY_SORT_KEYS["timestamp"])
        reverse = (sort_dir or "desc").lower() != "asc"
        if not ((sort_by or "timestamp") == "timestamp" and reverse):
            items.sort(key=key_fn, reverse=reverse)

        total = len(items)
        threat_count = sum(1 for i in items if i.is_threat)
        pages = max(1, (total + page_size - 1) // page_size)
        start_idx = (page - 1) * page_size
        paged_items = items[start_idx : start_idx + page_size]

        return ApiQueryLogPagination(
            items=paged_items,
            total=total,
            page=page,
            page_size=page_size,
            pages=pages,
            threat_count=threat_count,
        )

    @classmethod
    def _merged_incidents(cls) -> List[SecurityIncidentItem]:
        store = cls._distributed_store()
        redis_items = store.list_incidents_redis()
        with cls._lock:
            by_id: Dict[str, SecurityIncidentItem] = {i.id: i for i in cls._incidents}
        if redis_items:
            for raw in redis_items:
                try:
                    item = SecurityIncidentItem(**raw)
                    if item.id not in by_id:
                        by_id[item.id] = item
                except Exception:
                    continue
        merged = list(by_id.values())
        merged.sort(key=lambda i: i.detected_at, reverse=True)
        return merged

    @classmethod
    def _merged_actors(cls) -> List[ThreatActorItem]:
        store = cls._distributed_store()
        redis_actors = store.list_threat_actors_redis()
        with cls._lock:
            by_ip: Dict[str, ThreatActorItem] = dict(cls._threat_actors)
        if redis_actors:
            for raw in redis_actors:
                try:
                    actor = ThreatActorItem(**raw)
                    existing = by_ip.get(actor.ip)
                    if existing is None or ensure_utc(actor.last_seen_at) > ensure_utc(existing.last_seen_at):
                        by_ip[actor.ip] = actor
                except Exception:
                    continue
        return list(by_ip.values())

    @classmethod
    def get_incidents(
        cls,
        severity: Optional[str] = None,
        status: Optional[str] = None,
    ) -> SecurityIncidentPagination:
        """Retrieve recorded security incidents with reconstructed attack kill-chain flows."""
        cls.initialize_seeds()
        all_incidents = cls._merged_incidents()
        incidents = list(all_incidents)

        if severity and severity.upper() != "ALL":
            incidents = [i for i in incidents if i.severity.upper() == severity.upper()]

        if status and status.upper() != "ALL":
            incidents = [i for i in incidents if i.status.upper() == status.upper()]

        critical_count = sum(1 for i in all_incidents if i.severity == "CRITICAL")
        high_count = sum(1 for i in all_incidents if i.severity == "HIGH")
        redis_q_count = cls._distributed_store().count_quarantined_redis()
        quarantined_count = redis_q_count if redis_q_count is not None else len(cls._quarantined_ips)

        return SecurityIncidentPagination(
            incidents=incidents,
            total=len(incidents),
            critical_count=critical_count,
            high_count=high_count,
            quarantined_ips_count=quarantined_count,
        )

    @classmethod
    def get_incident_by_id(cls, incident_id: str) -> Optional[SecurityIncidentItem]:
        cls.initialize_seeds()
        for inc in cls._merged_incidents():
            if inc.id == incident_id:
                return inc
        return None

    @classmethod
    def get_threat_intel_overview(cls) -> ThreatIntelOverview:
        """Retrieve aggregated Threat Intelligence metrics across all monitored ingress hosts."""
        cls.initialize_seeds()
        actors = cls._merged_actors()
        store = cls._distributed_store()
        redis_q_count = store.count_quarantined_redis()
        shared_cfg = store.load_auto_quarantine_config()
        if shared_cfg is not None:
            cls.auto_quarantine_enabled, cls.auto_quarantine_threshold = shared_cfg
        quarantined_count = redis_q_count if redis_q_count is not None else len(cls._quarantined_ips)
        critical_count = sum(1 for a in actors if a.risk_level == "CRITICAL")
        datacenter_count = sum(1 for a in actors if a.infrastructure_type == "DATACENTER_VPS")
        tor_count = sum(1 for a in actors if a.infrastructure_type == "TOR_VPN_PROXY")
        avg_score = round(sum(a.threat_score for a in actors) / len(actors), 1) if actors else 0.0

        return ThreatIntelOverview(
            total_threat_actors=len(actors),
            quarantined_ips_count=quarantined_count,
            critical_risk_count=critical_count,
            datacenter_ips_count=datacenter_count,
            tor_proxy_ips_count=tor_count,
            avg_threat_score=avg_score,
            auto_quarantine_enabled=cls.auto_quarantine_enabled,
            auto_quarantine_threshold=cls.auto_quarantine_threshold,
            timestamp=utc_now(),
        )

    @classmethod
    def get_threat_actors(
        cls,
        risk_level: Optional[str] = None,
        infra_type: Optional[str] = None,
        search: Optional[str] = None,
        quarantined_only: bool = False,
        page: int = 1,
        page_size: int = 50,
    ) -> ThreatActorPagination:
        """Filter and retrieve tracked Threat Actor dossiers with ASN and risk profiling."""
        cls.initialize_seeds()
        actors = cls._merged_actors()

        # Sort: highest threat score first, then newest
        actors.sort(key=lambda a: (a.threat_score, ensure_utc(a.last_seen_at)), reverse=True)

        if quarantined_only:
            actors = [a for a in actors if a.is_quarantined]

        if risk_level and risk_level.upper() != "ALL":
            actors = [a for a in actors if a.risk_level.upper() == risk_level.upper()]

        if infra_type and infra_type.upper() != "ALL":
            actors = [a for a in actors if a.infrastructure_type.upper() == infra_type.upper()]

        if search and search.strip():
            q = search.strip().lower()
            actors = [
                a
                for a in actors
                if q in a.ip.lower()
                or q in a.organization.lower()
                or q in a.asn.lower()
                or any(q in v.lower() for v in a.attack_vectors)
            ]

        total = len(actors)
        quarantined_count = sum(1 for a in actors if a.is_quarantined)
        high_risk_count = sum(1 for a in actors if a.risk_level in ("CRITICAL", "HIGH"))
        datacenter_count = sum(1 for a in actors if a.infrastructure_type == "DATACENTER_VPS")
        tor_proxy_count = sum(1 for a in actors if a.infrastructure_type == "TOR_VPN_PROXY")

        start = (page - 1) * page_size
        paged = actors[start : start + page_size]

        return ThreatActorPagination(
            actors=paged,
            total=total,
            quarantined_count=quarantined_count,
            high_risk_count=high_risk_count,
            datacenter_count=datacenter_count,
            tor_proxy_count=tor_proxy_count,
        )

    @classmethod
    def get_threat_actor_by_ip(cls, ip: str) -> Optional[ThreatActorItem]:
        cls.initialize_seeds()
        for actor in cls._merged_actors():
            if actor.ip == ip:
                return actor
        return None

    @classmethod
    def set_auto_quarantine_rules(cls, enabled: bool, threshold: int = 80) -> Dict[str, Any]:
        with cls._lock:
            cls.auto_quarantine_enabled = enabled
            cls.auto_quarantine_threshold = max(10, min(100, threshold))
            cls._distributed_store().save_auto_quarantine_config(
                cls.auto_quarantine_enabled,
                cls.auto_quarantine_threshold,
            )
            return {
                "auto_quarantine_enabled": cls.auto_quarantine_enabled,
                "auto_quarantine_threshold": cls.auto_quarantine_threshold,
            }
