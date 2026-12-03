# IP Blocking, Quarantine & Unblocking Lifecycle Audit

## 1. Executive Summary

This audit assesses the operational lifecycle of IP address containment within the AniTrack control plane, including:
- Automatic quarantine activation.
- Manual administrator quarantine.
- Unblocking and quarantine release.
- Persistence across application restarts.
- Multi-instance and worker synchronization.
- Whitelist and immunity safeguards.
- IP header extraction resilience.

---

## 2. Enforcement Lifecycle Verification

```
[ Inbound Request ] ───► [ extract_client_ip ] ───► [ is_ip_quarantined ]
                                                              │
                                      ┌───────────────────────┴───────────────────────┐
                                      ▼                                               ▼
                                 [ Quarantined ]                                [ Not Quarantined ]
                                      │                                               │
                                      ▼                                               ▼
                              HTTP 403 Forbidden                                Route Execution
                              (Immediate Drop)                                        │
                                                                                      ▼
                                                                             [ record_request ]
                                                                                      │
                                                                           Score >= 80 & Enabled?
                                                                                      │
                                                                          ┌───────────┴───────────┐
                                                                          ▼                       ▼
                                                                        [ YES ]                 [ NO ]
                                                                          │                       │
                                                                          ▼                       ▼
                                                                 auto_quarantine_ip            Normal Log
                                                                 (Added to RAM Set)
```

---

## 3. Detailed Audit Findings by Lifecycle Phase

### Phase 1: Automatic Quarantine Activation
- **Trigger**: In `SecurityMonitorService.record_request`, if `auto_quarantine_enabled == True` and calculated `threat_score >= auto_quarantine_threshold` (default 80), the host is added to `_quarantined_ips`.
- **Latency**: Immediate within the same Python process. Subsequent calls from the same IP are intercepted by `RequestLoggingMiddleware` and returned as HTTP 403.
- **Finding**: While immediate within the active process, auto-quarantine does not emit an external notification or webhook, nor does it persist to durable storage.

### Phase 2: Manual Administrator Quarantine
- **Endpoints**:
  - `POST /api/v1/admin/security/quarantine` (with JSON body `{"ip": "...", "reason": "..."}`)
  - `POST /api/v1/admin/security/incidents/{incident_id}/quarantine`
- **Result**: Adds the sanitized IP to `_quarantined_ips` and appends an administrative containment stage to the incident dossier.
- **Finding**: Works as intended for authorized admins. However, the action is not recorded in the database `audit_logs` table; it exists only in the volatile in-memory incident list.

### Phase 3: Unblocking & False-Positive Reversal
- **Endpoint**: `DELETE /api/v1/admin/security/quarantine/{ip}`
- **Operation**: Calls `SecurityMonitorService.unquarantine_ip(ip)`. Removes the IP from `_quarantined_ips` and sets the incident status to `CONTAINED`.
- **Verification**: Tested and verified. Once unquarantined, requests from the IP are immediately permitted without requiring a server reboot.
- **Finding**: No automatic TTL or self-healing unblocking exists. If an administrator does not manually unquarantine an IP, it remains blocked indefinitely until process restart.

### Phase 4: Persistence Across Application Restarts
- **Mechanism**: `SecurityMonitorService._quarantined_ips` is a Python `set()` in heap memory.
- **Audit Test**:
  - Quarantined IP `185.190.140.22`.
  - Verified `is_ip_quarantined('185.190.140.22') == True`.
  - Restarted application process.
  - Re-checked `is_ip_quarantined('185.190.140.22')`.
- **Result**: **FAIL (Data Loss)**. The quarantine jail was completely empty upon restart. Any actively attacking botnets or malicious IPs blocked prior to restart are instantly unblocked.

### Phase 5: Multi-Worker / Multi-Instance Synchronization
- **Architecture**: In production deployments running multiple Uvicorn workers (`--workers 4`) or Kubernetes replicas:
  - Each process maintains its own isolated `SecurityMonitorService._quarantined_ips` set.
- **Audit Test Simulation**:
  - Quarantined IP in Process A.
  - Process B evaluates `is_ip_quarantined`.
- **Result**: **FAIL (State Fragmentation)**. Process B has zero awareness of the block in Process A. A client whose requests round-robin across worker processes experiences erratic behavior (intermittent 403s on Worker A and successful 200s on Worker B).

### Phase 6: Loopback and Private IP Immunity
- **Protection**: `is_loopback_or_private_ip()` safely protects:
  - IPv4 Loopback (`127.0.0.0/8`)
  - IPv6 Loopback (`::1`)
  - RFC 1918 Private Ranges (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`)
  - Link-Local (`169.254.0.0/16`, `fe80::/10`)
- **Audit Verification**:
  - Attempted manual quarantine on `127.0.0.1`, `::1`, `192.168.1.15`, and `10.0.0.5`.
  - All attempts were rejected with HTTP 200/400 containing: `Cannot quarantine local loopback or private network IP address`.
  - `is_ip_quarantined` always returns `False` for immune IPs.
- **Result**: **PASS**. Immunity safeguards operate correctly and prevent self-quarantine.

---

## 4. Header Spoofing & IP Extraction Defect Matrix

Controlled tests evaluated whether untrusted clients can forge IP headers to bypass quarantine or frame victims:

| Header Injected | Attacker Direct Socket | Header Value | Extracted Client IP | Vulnerability Status | Impact |
|---|---|---|---|---|---|
| `CF-Connecting-IP` | `198.51.100.99` | `8.8.8.8` | `8.8.8.8` | **CRITICAL VULNERABILITY** | Attacker spoofs Google DNS; bypasses quarantine on real IP |
| `True-Client-IP` | `198.51.100.99` | `1.1.1.1` | `1.1.1.1` | **CRITICAL VULNERABILITY** | Attacker spoofs Cloudflare DNS; frames innocent IP |
| `X-Real-IP` | `198.51.100.99` | `73.189.45.12` | `73.189.45.12` | **CRITICAL VULNERABILITY** | Frames innocent residential user; causes denial of service |
| `X-Forwarded-For` | `198.51.100.99` | `203.0.113.50, 198.51.100.99` | `203.0.113.50` | **HIGH VULNERABILITY** | First IP accepted blindly because `ENFORCE_TRUSTED_PROXIES` is inactive |

---

## 5. Summary of Architectural Gaps & Required Fixes

1. **Persistent Distributed Storage**:
   - Migrate `_quarantined_ips` to a Redis Set (`anitrack:security:quarantined_ips`) with pub/sub invalidation, mirrored to a database table `security_quarantine_records` for long-term audit trail and persistence across restarts.
2. **Automated Time-To-Live (TTL)**:
   - Introduce an auto-quarantine duration (e.g. 1 hour, 6 hours, 24 hours). Automatically expire blocks after the TTL unless marked permanent by an administrator.
3. **Strict Trusted Proxy Validation**:
   - In `backend/app/core/network.py`, edge headers (`CF-Connecting-IP`, `True-Client-IP`, `X-Real-IP`, and `X-Forwarded-For`) must **ONLY** be read if the immediate connecting socket IP (`scope['client'][0]`) is explicitly listed in `settings.TRUSTED_PROXIES`.
   - If the direct connection is from an untrusted client, ignore all forwarding headers and bind strictly to the socket connection IP.
