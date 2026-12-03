# Threat Scoring Algorithm & Risk Weight Analysis

## 1. Mathematical Breakdown of Existing Scoring Model

The threat scoring engine in [backend/app/services/threat_intel_service.py](file:///i:/Antigravity%20Projects/AniList/backend/app/services/threat_intel_service.py) computes an integer score $S \in [0, 100]$ using an additive heuristic formula:

$$S = \min\left(100, \sum_{i=1}^{5} W_i\right)$$

Where $W_i$ represents the following categorical penalty weights:

### Factor 1: Infrastructure Type ($W_1$)
- `TOR_VPN_PROXY`: $+35$ points
- `DATACENTER_VPS`: $+20$ points
- `RESIDENTIAL_ISP` / `LOCAL_NETWORK`: $+0$ points

### Factor 2: Client Tool & User-Agent ($W_2$)
- Security Scanners (`sqlmap`, `nikto`, `acunetix`, `nmap`, `dirbuster`): $+35$ points
- Scripting / CLI Engines (`python-requests`, `curl`, `wget`, `go-http-client`): $+15$ points
- Missing or empty User-Agent: $+15$ points
- Standard Desktop / Mobile Browser: $+0$ points

### Factor 3: Client Signature Anti-Spoofing ($W_3$)
- Flagged as `is_spoofed` (claims Chrome/Safari but lacks `Sec-CH-UA` and `Accept-Language`): $+25$ points
- Valid Signature: $+0$ points

### Factor 4: Detected Exploit Attack Vector ($W_4$)
- `SQL_INJECTION`: $+45$ points
- `PATH_TRAVERSAL`: $+35$ points
- `AUTH_BRUTE_FORCE`: $+35$ points
- `IDOR_ENUMERATION`: $+30$ points
- Generic Threat: $+20$ points
- No Threat Detected: $+0$ points

### Factor 5: Anomaly, Error Rates & Probing Frequency ($W_5$)
- HTTP Status Code:
  - `401 Unauthorized` or `403 Forbidden`: $+10$ points
  - `422 Unprocessable Entity`: $+5$ points
- 24-Hour Probe Frequency:
  - $> 10$ requests from IP: $+15$ points
  - $> 3$ requests from IP: $+8$ points
- Recent Error Count:
  - $> 5$ HTTP errors from IP: $+10$ points

---

## 2. Decision Thresholds & Enforcement Actions

| Score Range | System Action | Dashboard Risk Level | Directory Placement |
|---|---|---|---|
| $0 - 34$ | Allow Traffic | Low | Not Tracked |
| $35 - 49$ | Monitor & Log | Medium | Added to `_threat_actors` directory |
| $50 - 79$ | Monitor & Flag | High | `_threat_actors` High Risk |
| $80 - 100$ | **Automated Quarantine** (HTTP 403) | Critical | Quarantined in `_quarantined_ips` |

---

## 3. Vulnerability: Additive Compound Inflation on Benign Scenarios

Because the scoring model uses purely additive weights without evidence discounting or confidence gating, benign contextual attributes compound rapidly to trigger auto-quarantine or threat actor classification.

### Scenario 1: Privacy-Conscious User on Tor / Commercial VPN
- Base Infrastructure (`TOR_VPN_PROXY`): $+35$
- Privacy Browser (Brave or mobile webview stripping `Sec-CH-UA`): $+25$
- Standard catalog pagination ($>10$ page requests): $+15$
- Single session timeout or expired token ($401$): $+10$
- **Total Threat Score: $35 + 25 + 15 + 10 = 85$**
- **Outcome**: The user's score exceeds 80. The system automatically quarantines the IP address, terminating all access with HTTP 403 Forbidden.
- **Classification**: **False Positive Auto-Quarantine**.

### Scenario 2: Developer / Administrator on Cloud Workspace (AWS / DO)
- Base Infrastructure (`DATACENTER_VPS`): $+20$
- CLI Tool or Integration Script (`curl` / `python`): $+15$
- Request volume ($>10$ calls): $+15$
- Single validation error ($422$ due to invalid JSON field): $+5$
- Single auth failure ($401$ due to expired API key): $+10$
- **Total Threat Score: $20 + 15 + 15 + 5 + 10 = 65$**
- **Outcome**: Labeled as a "High Risk Threat Actor" on the dashboard, even though zero malicious exploit payloads were attempted.

### Scenario 3: University Campus NAT Shared IP
- 500 students share IP `128.197.26.10`.
- Probe count for IP rapidly exceeds 10 ($+15$).
- Errors across all campus users exceed 5 ($+10$).
- One user fails login 5 times ($+35$ brute force, $+10$ for 401).
- Script client ($+15$).
- **Total Threat Score: $15 + 10 + 35 + 10 + 15 = 85$**
- **Outcome**: IP `128.197.26.10` is automatically quarantined. Every innocent student and faculty member on campus is locked out of AniTrack.

---

## 4. Current vs. Calibrated Decision Matrix

### Current Enforcement Matrix (Flawed)

| Evidence Type | Signal Weight | Direct Enforcement Impact |
|---|---|---|
| Infrastructure (Tor/VPN) | $+35$ | Automatically puts host at Threat Actor threshold ($35$) |
| Python/Curl User-Agent | $+15$ | Directly adds 15 points regardless of endpoint |
| Missing `Sec-CH-UA` | $+25$ | Treats privacy headers as 25% malicious proof |
| 401 Auth Failure | $+10$ | Treats standard typo as a threat multiplier |
| Active SQL Injection | $+45$ | Requires additional points to reach auto-block threshold |

### Recommended Calibrated Enforcement Matrix

| Evidence Tier | Signal Category | Permitted Score Range | Proportional Defensive Action |
|---|---|---|---|
| Tier 1: Contextual | Datacenter IP, VPN, Tor, Missing Client Hints | $0 - 15$ | Contextual logging only; never triggers quarantine or blocking |
| Tier 2: Behavioral Anomaly | Rapid 404s, High Frequency, CLI Tools, Single 401 | $15 - 35$ | Sliding-window IP rate limiting (HTTP 429 with Retry-After) |
| Tier 3: Authentication Risk | Repeated Failed Logins ($>5$ in 60s) | $35 - 60$ | Account-level lockout, CAPTCHA challenge, or Step-Up 2FA; preserve IP access for other accounts |
| Tier 4: Confirmed Attack | Verified SQLi, Path Traversal, Known Exploit Tool | $85 - 100$ | Immediate request neutralization (HTTP 400/403) and targeted containment |

---

## 5. Architectural Recommendations for Scoring Engine

1. **Decouple Contextual Signals from Behavioral Enforcement**:
   - VPN and datacenter presence should act solely as a risk multiplier for *confirmed malicious actions*, not as standalone base score contributors.
   - If `is_threat == False`, total score from infrastructure and headers should be capped at $25$ maximum.
2. **Implement Confidence Scores**:
   - Combine threat scores with an explicit `confidence_score` ($0.0 - 1.0$).
   - Automated quarantine should require both $\text{threat\_score} \ge 80$ AND $\text{confidence} \ge 0.90$.
3. **Time-Decay Exponential Decay Function**:
   - Threat scores must decay over time: $S(t) = S_0 \cdot e^{-\lambda t}$.
   - Clean requests over time should reduce the accumulated error penalty.
