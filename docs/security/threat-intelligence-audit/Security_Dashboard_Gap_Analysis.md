# Security Dashboard & Threat Observability Gap Analysis

## 1. Executive Summary

This document performs an exhaustive gap analysis between the existing administrative observability dashboards:
- [admin-web/src/pages/SecurityIncidentsPage.tsx](file:///i:/Antigravity%20Projects/AniList/admin-web/src/pages/SecurityIncidentsPage.tsx)
- [admin-web/src/pages/ApiTelemetryPage.tsx](file:///i:/Antigravity%20Projects/AniList/admin-web/src/pages/ApiTelemetryPage.tsx)
- [backend/app/api/admin.py](file:///i:/Antigravity%20Projects/AniList/backend/app/api/admin.py)

and the enterprise-grade detection, accuracy, IP intelligence, and operational metrics required for high-assurance threat management.

---

## 2. Metric Coverage Gap Matrix

### 2.1 Detection Metrics

| Metric Name | Required Functionality | Current Implementation Status | Source / Location | Identified Gap |
|---|---|---|---|---|
| Total Requests Evaluated | Aggregate count of all incoming requests screened by security engine | **Available** | `ApiEndpointCatalogResponse.total_queries_24h` | Bounded to 2,500 ring buffer in memory |
| Total Suspicious Requests | Count of requests scoring $35 - 79$ | **Partially Available** | Derived from `_threat_actors` risk levels | No dedicated time-series counter |
| Total Malicious Requests | Count of confirmed exploit vectors | **Available** | `SecurityIncidentPagination.total` | Limited to regex matches in query strings |
| Total Blocked Requests | Count of requests terminated with HTTP 403 due to quarantine | **Missing** | Not tracked | System drops connections but does not maintain a counter |
| Total Challenged Requests | Requests subjected to CAPTCHA or 2FA step-up | **Missing** | Not implemented | Challenge system does not exist in API gateway |
| Total Rate-Limited Requests | Requests returned with HTTP 429 | **Partially Available** | Handled in `rate_limit.py` | Count not exposed on security dashboard |
| Total Allowed Requests | Clean legitimate requests | **Available** | Filterable in Query Telemetry | No dedicated high-level KPI card |
| Threat Score Distribution | Histogram of risk scores across all ingress traffic | **Missing** | Only shows average threat score | No bucketed histogram ($0-20, 21-40, 41-60, 61-80, 81-100$) |

---

### 2.2 Accuracy Metrics

| Metric Name | Required Functionality | Current Implementation Status | Source / Location | Identified Gap |
|---|---|---|---|---|
| Confirmed True Positives | Verified attack attempts intercepted | **Missing** | No labeling engine | System does not allow admins to verify incident outcomes |
| Confirmed False Positives | Benign requests incorrectly flagged/blocked | **Missing** | No feedback loop | When an admin unquarantines an IP, no false positive metric is recorded |
| Confirmed True Negatives | Clean traffic correctly allowed | **Missing** | Not tracked | No statistical sampling of clean traffic |
| Confirmed False Negatives | Undetected attacks (e.g. POST SQLi) | **Missing** | Not tracked | Requires external honeypot / WAF comparison |
| False Positive Rate (FPR) | $\text{FP} / (\text{FP} + \text{TN})$ | **Missing** | None | No accuracy telemetry |
| False Negative Rate (FNR) | $\text{FN} / (\text{FN} + \text{TP})$ | **Missing** | None | No accuracy telemetry |
| Precision & Recall | Mathematical balance of detection | **Missing** | None | No ground-truth verification |
| Detection Coverage | Percentage of API endpoints actively shielded | **Available** | `ApiEndpointCatalogResponse.total_endpoints` | High visibility across 34 catalog endpoints |

---

### 2.3 IP Intelligence Metrics

| Metric Name | Required Functionality | Current Implementation Status | Source / Location | Identified Gap |
|---|---|---|---|---|
| Unique IPs Evaluated | Cardinality of distinct client addresses | **Partially Available** | Implicit in ring buffer | No distinct IP hyperloglog counter |
| Unique IPs Blocked | Cardinality of currently quarantined IPs | **Available** | `ThreatIntelOverview.quarantined_ips_count` | Fully operational in real-time |
| Unique IPs Allowlisted | Count of immune local/private hosts | **Missing** | Handled in code | Not displayed on dashboard |
| IP Reputation Distribution | Breakdown of traffic by trust tier | **Partially Available** | Categorized into Datacenter, Tor, and Residential | Missing VPN vs Residential Proxy distinction |
| VPN / Proxy Classifications | Real-time counts of anonymized hosts | **Available** | `ThreatIntelOverview.tor_proxy_ips_count` | Based on static regexes, not live feeds |
| Shared-IP Incidents | Detection of multiple actors behind single NAT | **Missing** | Not tracked | System treats all requests from an IP as a single actor |
| Expired Intelligence Entries | Stale indicators purged from cache | **Missing** | None | Static list has no TTL or expiration |
| Intelligence Feed Freshness | Timestamp of last external feed sync | **Missing** | None | No external threat feed sync exists |

---

### 2.4 Operational Metrics

| Metric Name | Required Functionality | Current Implementation Status | Source / Location | Identified Gap |
|---|---|---|---|---|
| Threat Detection Latency | Processing time of `check_threat` and scoring | **Missing** | Telemetry logs request latency, not detection overhead | No dedicated APM span for security checks |
| Reputation Lookup Latency | Execution time of ASN / Geo resolution | **Missing** | Hardcoded regex runs in $<0.05$ ms | Will become relevant when external API feeds are added |
| Feed Sync Failures | Outages of third-party intelligence providers | **Missing** | None | No provider connections exist |
| Enforcement Failures | Failures applying blocks or rules | **Missing** | None | Not tracked |
| False-Positive Reversals | Count of IPs unquarantined by admins | **Missing** | Unquarantine works, but count is not tracked | Audit trail lacks reversal counter |
| Manual Override Count | Admin overrides of automatic policies | **Missing** | Not tracked | No audit log integration |
| Event Queue Backlog | Pending telemetry ingestion backlog | **Available** | In-flight request gauge in Prometheus metrics | Internal ring buffer is synchronous |

---

## 3. Recommended Security Dashboard Enhancements

To achieve enterprise-grade observability and minimize false positives, the following additions should be made to [admin-web/src/pages/SecurityIncidentsPage.tsx](file:///i:/Antigravity%20Projects/AniList/admin-web/src/pages/SecurityIncidentsPage.tsx):

1. **False-Positive Feedback Button**:
   - In the Incident Drawer and Threat Actor cards, alongside "Quarantine Host" and "Remove from Quarantine", add a **"Mark as False Positive"** action.
   - When clicked, prompt the admin for a reason (e.g. "Authorized User on VPN", "Legitimate Script", "Shared Office Wi-Fi").
   - Automatically unquarantine the IP, whitelist the user account, and increment the False Positive metric.

2. **Detection Accuracy KPI Card**:
   - Add a 4-metric strip at the top of the Security page:
     - **True Positives**: Verified attacks neutralized.
     - **False Positives**: Overturned classifications.
     - **Precision**: $\text{TP} / (\text{TP} + \text{FP})$.
     - **Quarantine Health**: Ratio of active blocks to total evaluated IPs.

3. **Shared IP Indicator**:
   - When multiple distinct user accounts (`actor`) or device IDs connect from the same IP address, show a **"Shared Network (NAT/Office)"** tag on the incident card.
   - Prevent one-click total IP quarantine on shared networks without an explicit confirmation modal.

4. **Threat Score Component Breakdown**:
   - In the Incident detail drawer, display a visual radar or bar chart showing the exact score breakdown (Infrastructure $+35$, Tool $+15$, Payload $+45$, Error $+10$) so admins can immediately see *why* an IP was scored high.
