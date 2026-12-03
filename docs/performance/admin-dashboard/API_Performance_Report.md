# Admin Dashboard API & Network Performance Report

## 1. Executive Summary
This report presents empirical performance measurements for all 12 backend administrative endpoints supporting the AniTrack Admin Dashboard. Data was collected via automated asynchronous profiling (`httpx.AsyncClient`) testing both baseline single-client latency and multi-client concurrency stress tiers (1, 5, 10, 25, and 50 concurrent administrators).

---

## 2. Endpoint Baseline Performance (30 Requests, Concurrency = 5)

| Endpoint Path | Purpose | Payload Size | Avg Latency | Median (p50) | 90th %ile (p90) | 95th %ile (p95) | 99th %ile (p99) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `/api/v1/admin/dashboard` | KPI Summary & Health | 475 B | 28.9 ms | 20.8 ms | 74.3 ms | 77.7 ms | 105.9 ms |
| `/api/v1/admin/analytics/overview` | 14-Day Growth & KPIs | 1,851 B | 73.3 ms | 56.7 ms | 139.9 ms | 143.2 ms | 147.3 ms |
| `/api/v1/admin/analytics/behavior?days=30` | Behavior Learning & DAU | 2,243 B | 254.8 ms | 255.3 ms | 312.7 ms | 318.3 ms | 334.4 ms |
| `/api/v1/admin/analytics/creator-opportunities` | Creator BI & Predictions | 5,941 B | **1,862.5 ms** | **1,894.6 ms** | **2,063.6 ms** | **2,111.4 ms** | **2,126.3 ms** |
| `/api/v1/admin/anime?page=1&per_page=20` | Paginated Catalog List | 11,437 B | 161.2 ms | 155.7 ms | 250.3 ms | 254.7 ms | 265.2 ms |
| `/api/v1/admin/curations` | Editorial Pins | 1,279 B | 52.1 ms | 52.4 ms | 59.8 ms | 66.8 ms | 67.6 ms |
| `/api/v1/admin/hall-of-fame?era=all` | Hall of Fame Podiums | 5,140 B | 173.7 ms | 152.6 ms | 255.6 ms | 263.6 ms | 269.6 ms |
| `/api/v1/admin/permissions` | RBAC Matrix Catalog | 1,907 B | 5.0 ms | 4.8 ms | 5.9 ms | 6.2 ms | 7.1 ms |
| `/api/v1/admin/users?per_page=40` | User Administration List | 7,448 B | 67.0 ms | 65.1 ms | 85.0 ms | 86.6 ms | 88.9 ms |
| `/api/v1/admin/ratings?per_page=40` | Ratings Moderation Feed | 1,163 B | 112.2 ms | 101.1 ms | 169.7 ms | 196.6 ms | 227.6 ms |
| `/api/v1/admin/audit-logs?per_page=40` | Security & Admin Logs | 32,164 B | 52.1 ms | 51.4 ms | 64.4 ms | 64.7 ms | 73.5 ms |
| `/api/v1/admin/settings` | Runtime System Settings | 10,712 B | 42.4 ms | 42.2 ms | 51.0 ms | 51.1 ms | 56.1 ms |
| `/api/v1/admin/sync/logs?limit=20` | Sync Telemetry History | 3,677 B | 45.4 ms | 43.5 ms | 60.5 ms | 65.1 ms | 65.3 ms |

---

## 3. Concurrency Stress Profiling

### A. Core Control Plane Endpoint (`/api/v1/admin/dashboard`)
*Tested across increasing concurrent administrator sessions for 3 seconds per tier:*

| Concurrency Tier | Throughput (RPS) | Avg Latency (ms) | 95th %ile (ms) | Error Count | Error Rate (%) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1 User** | 32.4 req/s | 7.5 ms | 9.1 ms | 0 | 0.0% |
| **5 Users** | 153.0 req/s | 29.2 ms | 29.2 ms | 0 | 0.0% |
| **10 Users** | 139.2 req/s | 62.9 ms | 164.6 ms | 0 | 0.0% |
| **25 Users** | 126.2 req/s | 178.0 ms | 494.7 ms | 0 | 0.0% |
| **50 Users** | 116.2 req/s | 385.3 ms | 1,065.3 ms | 0 | 0.0% |

### B. Heavy Analytics Endpoint (`/api/v1/admin/analytics/creator-opportunities`)

| Concurrency Tier | Throughput (RPS) | Avg Latency (ms) | 95th %ile (ms) | Error Count | Error Rate (%) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1 User** | 3.1 req/s | 303.7 ms | 388.1 ms | 0 | 0.0% |
| **5 Users** | 2.6 req/s | 1,826.3 ms | 1,964.6 ms | 0 | 0.0% |
| **10 Users** | 2.8 req/s | 3,181.5 ms | 3,630.9 ms | 0 | 0.0% |
| **25 Users** | 2.8 req/s | 7,797.8 ms | 8,826.9 ms | 0 | 0.0% |

*Key Takeaway*: `/admin/analytics/creator-opportunities` throughput collapses to ~2.8 RPS, and at 25 concurrent administrators, P95 latency escalates to **8.8 seconds**. This endpoint severely blocks database worker connections and must be aggressively cached.

---

## 4. Redundant API Calls in Frontend Lifecycle
1. **Simultaneous Users & Ratings Query**:
   * In `_buildUsersRatingsTab`, opening the "Users" view triggers BOTH `/admin/users` and `/admin/ratings`. `/admin/ratings` consumes 112ms of network and processing time without being displayed until the user toggles the segment.
2. **Missing In-Memory TTL Cache on Admin FutureProviders**:
   * In `admin_provider.dart`, switching sections and returning causes queries to be dispatched repeatedly if Riverpod family parameters vary.
