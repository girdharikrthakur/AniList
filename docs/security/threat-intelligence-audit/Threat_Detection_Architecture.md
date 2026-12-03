# Security Architecture & Threat Detection Pipeline Audit

## 1. Executive Architecture Overview

The AniTrack backend implements a multi-tier API observability, threat intelligence, and defensive quarantine pipeline. The architecture is primarily orchestrated across four core modules:

- [backend/app/core/network.py](file:///i:/Antigravity%20Projects/AniList/backend/app/core/network.py): Client IP extraction, proxy header resolution, IPv6 loopback normalization, and private network segmentation.
- [backend/app/middleware/request_logging.py](file:///i:/Antigravity%20Projects/AniList/backend/app/middleware/request_logging.py): ASGI request interception, active quarantine enforcement, latency measurement, and telemetry dispatch.
- [backend/app/services/security_monitor_service.py](file:///i:/Antigravity%20Projects/AniList/backend/app/services/security_monitor_service.py): In-memory ring buffer (`deque` max 2,500), regex heuristic payload inspection (SQLi, path traversal, scanner UAs, auth brute force), 5-stage attack kill-chain generation, and defensive quarantine jail management.
- [backend/app/services/threat_intel_service.py](file:///i:/Antigravity%20Projects/AniList/backend/app/services/threat_intel_service.py): Static Autonomous System (ASN) prefix classifier, client-hints / User-Agent anti-spoofing engine, and dynamic multi-factor threat scoring algorithm (0 - 100).

```
                      INCOMING CLIENT REQUEST
                                 │
                                 ▼
                     ASGI Socket Connection Scope
                                 │
                                 ▼
       ┌───────────────────────────────────────────────────┐
       │   network.py: extract_client_ip(scope)            │
       │   - Checks CF-Connecting-IP                       │
       │   - Checks True-Client-IP                         │
       │   - Checks X-Real-IP                              │
       │   - Checks X-Forwarded-For                        │
       │   - Normalizes loopbacks & IPv4-mapped IPv6       │
       └───────────────────────────────────────────────────┘
                                 │
                                 ▼
       ┌───────────────────────────────────────────────────┐
       │   request_logging.py: Active Quarantine Check     │
       │   Is client_ip in _quarantined_ips?               │
       └───────────────────────────────────────────────────┘
                    │                             │
                   YES                            NO
                    │                             │
                    ▼                             ▼
       ┌─────────────────────────┐   ┌─────────────────────────┐
       │  HTTP 403 Forbidden     │   │  Route Execution        │
       │  Immediate Disconnect   │   │  - Rate Limiting        │
       └─────────────────────────┘   │  - JWT Verification     │
                                     │  - DB Transactions      │
                                     └─────────────────────────┘
                                                  │
                                                  ▼
                                     Response / Status Code (2xx, 4xx, 5xx)
                                                  │
                                                  ▼
       ┌───────────────────────────────────────────────────┐
       │   security_monitor_service.py: record_request     │
       │   1. Heuristic Payload Check (check_threat)       │
       │      - SQLi regexes on path?query_string          │
       │      - Path traversal regex                       │
       │      - Scanner tool user-agents                   │
       │      - Auth brute force (>=5 401s in 60s)         │
       │   2. ASN & Infra Classification (classify_ip)     │
       │   3. User-Agent Anti-Spoofing Check               │
       │   4. Threat Score Computation (0 - 100)           │
       │   5. Telemetry Ingestion (ring buffer)            │
       │   6. Threat Actor Directory Upsert (score >= 35)  │
       │   7. Auto-Quarantine Trigger (score >= 80)        │
       │   8. Kill-Chain Incident Synthesis                │
       └───────────────────────────────────────────────────┘
```

---

## 2. In-Depth Component Analysis

### 2.1 IP Extraction & Header Resolution (`network.py`)

The function `extract_client_ip` resolves client identities using the following precedence:
1. `CF-Connecting-IP`: Extracted directly if non-empty and syntactically valid.
2. `True-Client-IP`: Extracted directly if non-empty and syntactically valid.
3. `X-Real-IP`: Extracted directly if non-empty and syntactically valid.
4. `X-Forwarded-For`: Parses comma-delimited candidates from left to right.
5. Socket IP (`scope['client'][0]` / `request.client.host`).

#### Identified Architecture Flaw (CRITICAL):
- **Unverified Edge Header Trust**: `CF-Connecting-IP`, `True-Client-IP`, and `X-Real-IP` are evaluated **before** checking whether the immediate socket peer (`scope['client'][0]`) is in `TRUSTED_PROXIES`.
- An external attacker connecting directly to the server can send arbitrary values in `CF-Connecting-IP` (e.g., `8.8.8.8` or an innocent victim's IP).
- `ENFORCE_TRUSTED_PROXIES` is not defined in `settings`, causing `not getattr(settings, "ENFORCE_TRUSTED_PROXIES", False)` to evaluate to `True`. As a result, unauthenticated clients can spoof any IP address in `X-Forwarded-For`.

### 2.2 Active Quarantine Jail (`request_logging.py`)

- **Enforcement Layer**: Evaluated at line 72 of `RequestLoggingMiddleware` before request routing or authentication handlers run.
- **Response**: Returns HTTP 403 Forbidden with `{"detail": "Forbidden: Client IP has been quarantined by administrator due to security violations."}`.
- **State Storage**: Uses `SecurityMonitorService._quarantined_ips: Set[str]`.

#### Identified Architecture Flaw (HIGH):
- **In-Memory Ephemeral Storage**: `_quarantined_ips` resides exclusively in RAM.
  - Server restarts or process crashes immediately release all quarantined IP addresses.
  - In a multi-worker deployment (e.g. Uvicorn with `--workers 4`), quarantine state is not shared across processes. A host quarantined on Worker A remains unquarantined on Worker B, C, and D.
  - No database persistence or distributed cache (Redis) synchronization exists.

### 2.3 Heuristic Threat Detection (`SecurityMonitorService.check_threat`)

The heuristic engine scans incoming requests against four deterministic checks:
1. **SQL Injection (`SQLI_PATTERNS`)**:
   - `\bunion\s+(all\s+)?select\b`
   - `'\s*or\s*['"0-9]|\b(or|and)\b\s+['"0-9a-z]+\s*=\s*['"0-9a-z]+`
   - `\binformation_schema\b|;\s*(drop|alter|delete|update|insert)\b`
   - `\bpg_sleep\b|\bsleep\s*\(|\bwaitfor\s+delay\b|\bbenchmark\s*\(`
   - `\border\s+by\s+[0-9]+|\bexec\s*\(|\bxp_cmdshell\b`
   - `--\s*$|/\*.*?\*/|@@version|version\(\)`
2. **Path Traversal (`TRAVERSAL_PATTERN`)**:
   - `\.\./|\.\.\\|%2e%2e%2f|%252e%252e%252f`
3. **Automated Scanner User-Agents**:
   - Case-insensitive substring match for `sqlmap`, `nikto`, `acunetix`, `nmap`, `dirbuster`.
4. **Authentication Brute Force Anomaly**:
   - Path begins with `/api/v1/auth/login` and status code is `401` or `403`.
   - Maintains rolling timestamps in `_ip_failed_logins[client_ip]`.
   - Triggers when `>= 5` failed logins occur within a 60-second window.

#### Identified Architecture Flaw (HIGH):
- **POST Body Blind Spot**: The engine only inspects `path` and `query_string`. POST, PUT, and PATCH bodies (JSON payloads) are never inspected. An attacker injecting SQL payloads inside `POST /api/v1/auth/login` (e.g., `{"email": "admin' OR '1'='1"}`) completely bypasses `check_threat`.

### 2.4 Threat Intelligence & ASN Profiling (`ThreatIntelService`)

- **ASN Classification**: Matches IP prefixes against a static list (`DATACENTER_ASN_MAP`):
  - Linode (`45.33/56/79`)
  - DigitalOcean (`138.68`, `167.99`, `178.128`, `159.203`, `198.51.100`)
  - AWS (`54.`, `52.`, `3.`, `18.`, `34.`)
  - Hetzner (`88.198`, `144.76`, `148.251`, `78.46`)
  - Tor Exit Nodes (`185.220`, `192.42.116`, `198.98`)
  - Cloudflare Edge (`104.16-27`)
  - Bulletproof Hosting (`193.142`, `194.156`)
- **Default Fallback**: Classifies unmapped IPs as `RESIDENTIAL_ISP`, AS7922, Comcast/Public Commercial ISP.

#### Identified Architecture Flaw (MEDIUM):
- **Static Regex Mapping without Dynamic Feeds**: IP allocations fluctuate constantly. Classifying `198.51.100.` as DigitalOcean is incorrect (it is RFC 5737 documentation space). Matching `^54\.` as AWS captures non-AWS historical allocations. There is no dynamic feed integration (e.g. AbuseIPDB, MaxMind GeoLite2, Spamhaus).

---

## 3. Request-to-Decision Pipeline Summary Table

| Pipeline Stage | Module & Function | Primary Inputs | Decision Output | Failure Mode |
|---|---|---|---|---|
| 1. IP Ingress Extraction | `network.py:extract_client_ip` | ASGI Scope, HTTP Headers | Canonical Client IP string | Header spoofing from untrusted edge |
| 2. Quarantine Check | `request_logging.py:27` | Client IP | Allow or HTTP 403 Forbidden | Ephemeral memory loss on restart |
| 3. Route Throttling | `rate_limit.py:rate_limit_dependency` | Path, Client IP, Redis/Memory Cache | Allow or HTTP 429 Too Many Requests | Keyed by IP only (shared IP risk) |
| 4. Heuristic Threat Check | `security_monitor_service.py:check_threat` | Path, Query String, User-Agent, Status | `(is_threat, threat_type, payload)` | POST JSON body blind spot |
| 5. ASN & Infra Classification | `threat_intel_service.py:classify_ip` | Client IP | Infrastructure type, ASN, Country | Hardcoded regexes become stale |
| 6. Anti-Spoofing Detection | `threat_intel_service.py:detect_user_agent_spoofing` | User-Agent, Request Headers | `(is_spoofed, reason)` | False positive on privacy browsers |
| 7. Multi-Factor Threat Scoring | `threat_intel_service.py:calculate_threat_score` | Infra, UA, Spoofed, Threat, Status, Frequency | Dynamic score (0 - 100) | Score inflation on benign combined signals |
| 8. Automated Quarantine | `security_monitor_service.py:record_request` | Threat Score, Current Quarantine Set | Auto-block if score >= 80 | Shared NAT IP lockout |
| 9. Incident Synthesis | `security_monitor_service.py:record_request` | Threat Type, IP, Score, Exploit Evidence | 5-stage attack kill-chain dossier | Non-persistent incident memory |
