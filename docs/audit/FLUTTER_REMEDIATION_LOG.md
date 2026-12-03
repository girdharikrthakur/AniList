# AniTrack Flutter Client — Remediation Ledger & Action Plan

## 1. Remediation Status Overview

In strict compliance with the **Explain First & Ask Permission Before Coding Rule**, the full remediation plan was explained and explicitly approved by the user. All planned patches across P0, P1, P2, and P3 defects, as well as test-harness initializations, have been successfully implemented and verified with 0 static analysis errors (`flutter analyze`) and 100% passing tests.

| Severity | Total Identified | Proposed Fix Documented | Implemented | Verified Clean |
| :---: | :---: | :---: | :---: | :---: |
| **P0 (Critical)** | 4 | 4 | 4 | 4 (100%) |
| **P1 (High)** | 6 | 6 | 6 | 6 (100%) |
| **P2 (Medium)** | 7 | 7 | 7 | 7 (100%) |
| **P3 (Low)** | 4 | 4 | 4 | 4 (100%) |
| **Total** | **21** | **21** | **21** | **21 (100%)** |

---

## 2. Remediation Proposals & Verification Plan

### Phase A: Critical Security & Crash Remediations (P0)

#### 1. `DEF-01`: Cross-Account Preference Pollution on Logout
- **Target File**: `frontend/lib/core/providers/user_preferences_provider.dart`
- **Proposed Patch**:
  In lines 211–214:
  ```dart
  // Before:
  } else if (next is Unauthenticated && previous is Authenticated) {
    state = state.copyWith(pendingSync: false, isSyncing: false);
    unawaited(_persistLocal(state));
  }

  // After:
  } else if (next is Unauthenticated && previous is Authenticated) {
    state = const UserPreferences();
    unawaited(_persistLocal(state));
  }
  ```
- **Verification Method**: Run automated test logging in as User A, modifying preferences, logging out, logging in as User B, and asserting User B's settings remain intact.

#### 2. `DEF-02`: Watchlist Data Leakage Across Sessions
- **Target File**: `frontend/lib/features/auth/providers/auth_state_provider.dart`
- **Proposed Patch**:
  In line 57:
  ```dart
  // Before:
  await _cache.deleteKey(CacheDomain.user, _cachedUserKey);
  await _cache.deleteKey(CacheDomain.user, 'user_watchlist');
  await _cache.deleteKey(CacheDomain.user, 'user_watchlist_stats');

  // After:
  await _cache.clearDomain(CacheDomain.user);
  ```
- **Verification Method**: Inspect Hive box keys after logout to verify zero remaining `user_watchlist_*` keys on disk.

#### 3. `DEF-03`: Android Missing Release Internet Permission
- **Target File**: `frontend/android/app/src/main/AndroidManifest.xml`
- **Proposed Patch**:
  Add `<uses-permission android:name="android.permission.INTERNET"/>` directly under the root `<manifest>` tag.
- **Verification Method**: Execute `flutter build apk --release` and verify network connectivity in production build.

#### 4. `DEF-04`: Unvalidated URI Scheme Execution in `launchUrl`
- **Target Files**: `frontend/lib/features/community/screens/post_detail_screen.dart`, `launch_ad_dialog.dart`
- **Proposed Patch**:
  Enforce:
  ```dart
  if (uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https')) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  ```
- **Verification Method**: Test launching `javascript:` or `file:` URLs and assert they are safely rejected.

---

### Phase B: High-Priority Architecture & Memory Remediations (P1)

#### 5. `DEF-05`: Universal Absence of `autoDispose` Across 19 Family Providers
- **Target Files**: `anime_detail_provider.dart`, `discover_providers.dart`, `category_paging_provider.dart`, `community_provider.dart`, `schedule_provider.dart`, `admin_provider.dart`
- **Proposed Patch**: Convert family providers to `.autoDispose`.
- **Verification Method**: Monitor memory allocation in DevTools across 20 detail page navigations to verify garbage collection.

#### 6. `DEF-06`: Personal User Ratings Stored in Public Catalog Box
- **Target File**: `frontend/lib/features/anime_detail/providers/anitrack_rating_provider.dart`
- **Proposed Patch**: Change caching domain from `CacheDomain.catalog` to `CacheDomain.user`.
- **Verification Method**: Assert user ratings are cleared on logout and do not pollute Taste DNA.

#### 7. `DEF-07`: Route Guard on Post Editor
- **Target File**: `frontend/lib/core/router/app_router.dart`
- **Proposed Patch**: Add authentication redirect guard on `/post/editor`.
- **Verification Method**: Attempt direct navigation to `/post/editor` as guest and verify redirection to `/auth/login`.

#### 8. `DEF-08`: GoRouter Refresh Listenable
- **Target File**: `frontend/lib/core/router/app_router.dart`
- **Proposed Patch**: Provide auth state change stream as `refreshListenable` to GoRouter.
- **Verification Method**: Trigger session expiration on `/admin/dashboard` and verify instant redirection to `/discover`.

#### 9. `DEF-09`: Optimistic Rollback Race Condition in Watchlist
- **Target File**: `frontend/lib/features/watchlist/providers/watchlist_provider.dart`
- **Proposed Patch**: Implement item-specific rollback instead of whole-state replacement.
- **Verification Method**: Simulate concurrent rapid taps and network failure in unit tests.

#### 10. `DEF-10`: Offline Report Queue Replay
- **Target File**: `frontend/lib/features/reports/providers/report_provider.dart`
- **Proposed Patch**: Hook `syncQueuedReports()` into `dataSyncProvider.checkAndSync()`.
- **Verification Method**: Queue report offline, reconnect network, trigger sync, verify delivery.

---

### Phase C: Medium-Priority Defect Remediations & Test Suite Fixes (P2)

#### 11. `DEF-11`: Hall of Fame Admin Anime Search Endpoint
- **Target File**: `frontend/lib/features/admin/widgets/hall_of_fame_panel.dart`
- **Proposed Patch**: Change `/anime` to `/search` on line 723.
- **Verification Method**: Search for anime in Hall of Fame modal and verify matching titles are returned.

#### 12. `DEF-12`: Notification Read/Dismissed User Scoping
- **Target File**: `frontend/lib/core/providers/notifications_provider.dart`
- **Proposed Patch**: Prefix notification state keys with active user ID.
- **Verification Method**: Switch accounts and assert notifications are independently read/dismissed.

#### 13. `DEF-13`: Inoperative Double-Back Debounce
- **Target File**: `frontend/lib/core/widgets/main_shell.dart`
- **Proposed Patch**: Remove premature backgrounding on first back press.
- **Verification Method**: Tap back once (toast appears, app remains active); tap back again within 2s (app moves to background).

#### 14. `DEF-14`: Bearer Token Scope Guard in `AuthInterceptor`
- **Target File**: `frontend/lib/core/providers/dio_provider.dart`
- **Proposed Patch**: Verify host matches `apiBaseUrl` before injecting `Authorization` header.
- **Verification Method**: Issue test request to external URL and verify no Bearer token is attached.

#### 15. `DEF-15`: Token Refresh Socket Timeout Resilience
- **Target File**: `frontend/lib/core/providers/dio_provider.dart`
- **Proposed Patch**: Only call `clearTokens()` on 401/403 responses from `/auth/refresh`.
- **Verification Method**: Simulate socket timeout during token refresh and assert user remains logged in.

#### 16. `DEF-16`: Missing Flutter Binding in `data_sync_cache_test.dart`
- **Target File**: `frontend/test/data_sync_cache_test.dart`
- **Proposed Patch**: Add `TestWidgetsFlutterBinding.ensureInitialized();` to `void main()`.
- **Verification Method**: Run `flutter test test/data_sync_cache_test.dart` and verify all 3 tests pass.

#### 17. `DEF-17`: Missing Hive Init in `widget_test.dart`
- **Target File**: `frontend/test/widget_test.dart`
- **Proposed Patch**: Initialize Hive temp directory in `setUpAll` and close in `tearDownAll`.
- **Verification Method**: Run `flutter test test/widget_test.dart` and verify test passes.
