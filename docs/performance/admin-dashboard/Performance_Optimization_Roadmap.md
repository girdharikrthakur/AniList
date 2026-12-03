# Admin Dashboard Performance Optimization Roadmap

## 1. Overview & Strategy
This roadmap outlines a prioritized, evidence-based engineering plan to optimize the AniTrack Admin Dashboard. Improvements are organized into three focused phases based on performance impact, risk of regression, and technical complexity.

---

## 2. Prioritized Optimization Phases

### Phase 1: High-Impact Frontend Ergonomics & Caching (Sprint 1)
*Focus: Eliminating tab-switching stalls, image memory waste, and expensive API calls.*

| ID | Component | File | Root Cause | Proposed Solution | Expected Gain | Risk |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **OPT-01** | Section Navigation | `frontend/.../admin_dashboard_screen.dart` | KeyedSubtree destroys unselected tabs | Implement lazy `IndexedStack` to preserve active tab subtrees | Tab switch latency drops from 380ms to <16ms | Low |
| **OPT-02** | Image Caching | `frontend/.../admin_dashboard_screen.dart` | Unbounded `CachedNetworkImage` raster decode | Add `memCacheWidth: 80`, `memCacheHeight: 120` | 99% image RAM reduction; zero scroll jank | Very Low |
| **OPT-03** | Heavy Analytics API | `backend/.../analytics_service.py` | Full 7-day table scan in `get_creator_opportunities` | Cache computed response in Redis/in-memory for 15 min | Endpoint latency drops from 1,862ms to <12ms | Low |
| **OPT-04** | Behavior Analytics API | `backend/.../analytics_service.py` | Full 30-day table scan in `get_platform_behavior_analytics` | Add SQL-level aggregation and 60s response cache | Latency drops from 254ms to <20ms | Low |

---

### Phase 2: State Decoupling & Widget Virtualization (Sprint 2)
*Focus: Eliminating whole-screen rebuild cascades and eager list allocations.*

| ID | Component | File | Root Cause | Proposed Solution | Expected Gain | Risk |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **OPT-05** | Monolithic State | `frontend/.../admin_dashboard_screen.dart` | Root `setState()` rebuilds entire screen on checkbox click | Decompose into modular section widgets with localized state | Rebuild ratio drops from 184:1 to 1:1 | Medium |
| **OPT-06** | Dual Endpoint Fetch | `frontend/.../admin_dashboard_screen.dart` | Both Users & Ratings providers watched simultaneously | Conditionally watch only active sub-tab provider | Halves network requests on Users tab | Low |
| **OPT-07** | Intrinsic Layout | `frontend/.../admin_dashboard_screen.dart` | `IntrinsicHeight` causes double speculative layout pass | Use fixed 104dp container heights on metric cards | Saves 6.8ms UI layout time on Overview | Low |
| **OPT-08** | List Virtualization | `frontend/.../admin_dashboard_screen.dart` | `SingleChildScrollView` with eager mapping in Curations | Replace with `ListView.separated` lazy construction | Eliminates off-screen card layout passes | Low |

---

### Phase 3: Database Optimization & Continuous Profiling (Sprint 3)
*Focus: Consolidating database queries and establishing automated performance guards.*

| ID | Component | File | Root Cause | Proposed Solution | Expected Gain | Risk |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **OPT-09** | Dashboard Stats DB | `backend/.../admin_service.py` | 9 sequential scalar count queries in `get_dashboard_stats` | Consolidate into single conditional SQL aggregation | Reduces DB execution time from 40ms to <8ms | Medium |
| **OPT-10** | Analytics Overview DB | `backend/.../admin_service.py` | 6 queries with full scalar scans on every request | Cache `AdminAnalyticsOverview` with 60s TTL | Overview latency drops from 73ms to <5ms | Low |

---

## 3. Verification & Governance Protocol
After implementing each optimization:
1. Run `flutter analyze frontend` to ensure 0 static analysis defects.
2. Run `flutter test` across all 129 automated tests.
3. Rerun the automated benchmark harness (`benchmark_admin_endpoints.py`) to confirm latency reductions.
4. Verify memory RSS and frame rendering in Flutter release mode.
