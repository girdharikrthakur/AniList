# Threat Detection & Defense Remediation Plan

## 1. Executive Summary & Defect Overview

During this comprehensive audit, controlled testing revealed four significant architectural defects across the detection, extraction, scoring, and containment pipelines:

1. **Defect 1 (CRITICAL - False Negative)**: Blind spot in `check_threat` for SQL injection and malicious payloads in POST/PUT/PATCH JSON bodies.
2. **Defect 2 (CRITICAL - Security Vulnerability)**: Unverified edge header trust in `extract_client_ip`, enabling client IP forgery, quarantine evasion, and victim framing via `CF-Connecting-IP`, `True-Client-IP`, and `X-Real-IP`.
3. **Defect 3 (HIGH - False Positive Risk)**: Additive threat scoring inflation on benign contextual signals (Tor, VPN, missing client hints, CLI tools) triggering auto-quarantine on innocent users.
4. **Defect 4 (HIGH - Resilience & Shared IP Risk)**: Ephemeral in-memory quarantine jail lacking database/Redis persistence, absence of automated TTL expiration, and lack of account/device-level tiering for shared NAT IP addresses.

---

## 2. Root Cause Analysis & Proposed Safe Remediations

### Defect 1: POST Body Payload Blind Spot (False Negative)

- **Affected Component**: [backend/app/services/security_monitor_service.py](file:///i:/Antigravity%20Projects/AniList/backend/app/services/security_monitor_service.py) -> `check_threat`
- **Root Cause**: `check_threat` only constructs `raw_target = f"{path}?{query_string}" if query_string else path`. Request body contents are never evaluated against `SQLI_PATTERNS` or `TRAVERSAL_PATTERN`.
- **Impact**: Attackers submitting SQL injection or command injection payloads inside `POST /api/v1/auth/login`, `POST /api/v1/search/advanced`, or `POST /api/v1/community/posts` pass through completely undetected by the threat monitoring system.
- **Proposed Minimal Safe Correction**:
  - In `RequestLoggingMiddleware`, when receiving JSON request bodies for mutating methods (`POST`, `PUT`, `PATCH`), inspect the decoded body string against `SQLI_PATTERNS` and `TRAVERSAL_PATTERN` without buffering full stream payloads into memory.
  - Or, pass the parsed Pydantic payload dictionary (which FastAPI already validates) into `record_request(body_payload=...)` for string value scanning.
- **Security Trade-Off**: Deep body inspection adds marginal CPU processing time ($<0.1$ ms per request). Large file uploads (`/media`, avatars) must be strictly excluded to avoid performance degradation.

---

### Defect 2: Unverified Edge Header Trust & IP Forgery (Extraction Vulnerability)

- **Affected Component**: [backend/app/core/network.py](file:///i:/Antigravity%20Projects/AniList/backend/app/core/network.py) -> `extract_client_ip`
- **Root Cause**: `extract_client_ip` accepts `CF-Connecting-IP`, `True-Client-IP`, and `X-Real-IP` directly from any socket client without validating whether `direct_ip` is in `settings.TRUSTED_PROXIES`. Additionally, `ENFORCE_TRUSTED_PROXIES` is not configured in settings.
- **Impact**: External attackers can spoof their client IP to evade rate limits, bypass quarantine blocks, or inject an innocent victim's IP to cause denial of service via auto-quarantine.
- **Proposed Minimal Safe Correction**:
  - Update `extract_client_ip` so that `CF-Connecting-IP`, `True-Client-IP`, `X-Real-IP`, and `X-Forwarded-For` are **only accepted** if `direct_ip in trusted_proxies`.
  - If the socket connection originates from an untrusted external IP, ignore all forwarding headers and bind strictly to the socket address `direct_ip`.
  - Add `ENFORCE_TRUSTED_PROXIES: bool = True` to `backend/app/config.py`.
- **Security Trade-Off**: In development environments without a reverse proxy, requests will correctly bind to `127.0.0.1` unless localhost is explicitly added to `TRUSTED_PROXIES` (which is already default in AniTrack).

---

### Defect 3: Additive Threat Scoring Compound Inflation (False Positive)

- **Affected Component**: [backend/app/services/threat_intel_service.py](file:///i:/Antigravity%20Projects/AniList/backend/app/services/threat_intel_service.py) -> `calculate_threat_score`
- **Root Cause**: Infrastructure type (`TOR_VPN_PROXY` $+35$), missing browser client hints (`is_spoofed` $+25$), and CLI tools ($+15$) are added as static constants. A completely benign user on Tor or Brave browser making 11 requests and encountering an expired session 401 reaches a score of 85, automatically triggering permanent quarantine.
- **Impact**: Innocent users on privacy browsers, mobile webviews, corporate VPNs, and university networks are incorrectly classified as malicious threat actors and locked out of the application.
- **Proposed Minimal Safe Correction**:
  - Decouple contextual infrastructure from active exploit scoring:
    - If `is_threat == False`, cap the maximum cumulative penalty from infrastructure and headers to 25 points maximum.
    - Set `is_spoofed` penalty to $+10$ points instead of $+25$, and never flag standard browser User-Agents as spoofed simply because `Sec-CH-UA` is absent (privacy browsers intentionally omit client hints).
  - Require an active attack vector (`is_threat == True`) or auth brute force ($>5$ failed logins) before any IP can cross the auto-quarantine threshold ($80$).
- **Security Trade-Off**: Allows clean browsing over Tor or VPNs without risk of false quarantine, while preserving immediate blocking if an actual SQL injection or brute-force attack is executed.

---

### Defect 4: Ephemeral State Loss, Lack of TTL & Shared IP Contamination

- **Affected Component**: [backend/app/services/security_monitor_service.py](file:///i:/Antigravity%20Projects/AniList/backend/app/services/security_monitor_service.py)
- **Root Cause**:
  - `_quarantined_ips` is stored in process RAM (`set()`). Server restarts wipe all blocks, and multiple workers cannot share state.
  - Quarantines are permanent until manual deletion; there is no automated expiration TTL.
  - Blocks operate strictly on `client_ip` with zero session-level, user-level, or device-level scoping.
- **Impact**: Restarting the backend unblocks active attackers. Conversely, quarantining a shared IP (e.g. University NAT) denies access to all unrelated users behind that IP indefinitely.
- **Proposed Minimal Safe Correction**:
  - Persist active quarantines in Redis using a key with a default 24-hour TTL (`EXPIRE anitrack:quarantine:{ip} 86400`), mirrored to a SQLite/PostgreSQL `security_quarantine_records` table.
  - Add an automated unquarantine worker or background task that clears expired blocks.
  - When evaluating requests on shared networks (detected by multiple distinct user accounts or device IDs), apply account-level authentication locks and rate limiting rather than full IP socket rejection.
- **Security Trade-Off**: Requires Redis reachability for distributed sync; falls back gracefully to local memory if Redis is temporarily unavailable.

---

## 3. Phased Implementation Roadmap & Governance

In compliance with the **Explain First & Ask Permission Before Coding Rule**, the proposed remediations are organized into structured phases awaiting explicit user authorization:

```
┌────────────────────────────────────────────────────────┐
│  Phase 1: Remediation Approval (Current Turn)          │
│  - Review complete audit report and findings           │
│  - User grants explicit permission to modify files     │
└────────────────────────────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────┐
│  Phase 2: Core Defensive Hardening                     │
│  - Fix IP extraction header trust in network.py        │
│  - Decouple contextual scoring in threat_intel_service │
│  - Extend check_threat to evaluate POST JSON payloads  │
└────────────────────────────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────┐
│  Phase 3: Persistence, TTL & Shared IP Resilience      │
│  - Add Redis/DB quarantine backing with 24-hour TTL    │
│  - Add account-level rate limiting on shared NAT IPs   │
└────────────────────────────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────┐
│  Phase 4: Verification & Regression Testing            │
│  - Re-run full 54-case controlled audit test suite     │
│  - Verify 0 False Positives and 0 False Negatives      │
│  - Confirm 100% test pass rate across all categories   │
└────────────────────────────────────────────────────────┘
```
