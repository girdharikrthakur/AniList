# AniTrack Flutter Client — Master Defect Register

## 1. Defect Classification Summary

| Severity Level | Definition | Defect Count | Remediation SLA |
| :--- | :--- | :---: | :---: |
| **P0 (Critical)** | Data corruption, credential compromise, or build/crash blockers | **4** | Immediate / Pre-Release Gate |
| **P1 (High)** | Security vulnerabilities, persistent memory leaks, or race conditions | **6** | Pre-Release Gate |
| **P2 (Medium)** | API contract mismatches, scoping errors, UX flaws, or test failures | **7** | Current Sprint |
| **P3 (Low)** | Code hygiene, unused constants, or minor metadata improvements | **4** | Backlog Hardening |
| **Total Logged Defects** | | **21** | |

---

## 2. Master Defect Ledger

### 2.1 Critical Defects (P0)

#### `DEF-01`: Cross-Account Preference Overwriting on Authentication
- **Severity**: P0 (Critical)
- **Category**: Session Security & Data Integrity
- **File & Lines**: `frontend/lib/core/providers/user_preferences_provider.dart` (Lines 206–215, 421–445)
- **Steps to Reproduce**:
  1. User A signs in, enables adult content filter (`filter18Plus: false`), and sets custom theme preferences.
  2. User A logs out.
  3. User B (with default strict filters) signs in on the same device.
- **Expected Behavior**: User B's cloud preferences are pulled and applied without interference from User A.
- **Actual Behavior**: Because `userPreferencesProvider` preserves User A's `updatedAt` locally on logout, `syncWithServer()` evaluates the local timestamp as newer than User B's cloud snapshot and pushes User A's settings to User B's cloud account.
- **Root Cause**: `UserPreferencesNotifier` fails to reset `state = const UserPreferences()` when transitioning from `Authenticated` to `Unauthenticated`.
- **Recommended Fix**: Reset `state = const UserPreferences()` on unauthenticated transitions.

---

#### `DEF-02`: Watchlist Data Leakage Across Sessions via Unwiped Filtered Caches
- **Severity**: P0 (Critical)
- **Category**: Data Privacy & User Boundary Isolation
- **File & Lines**: `frontend/lib/features/auth/providers/auth_state_provider.dart` (Lines 56–61) & `watchlist_provider.dart` (Lines 55–69)
- **Steps to Reproduce**:
  1. User A logs in and populates their watchlist under various statuses (Watching, Completed, Dropped).
  2. User A logs out.
  3. An unauthenticated guest or User B opens the Watchlist tab.
- **Expected Behavior**: Watchlist presents an empty state or requests login.
- **Actual Behavior**: The filtered tab keys (`user_watchlist_WATCHING`, `user_watchlist_COMPLETED`, etc.) remain intact on disk and render User A's private titles.
- **Root Cause**: `_clearUserCaches()` deletes only the literal key `'user_watchlist'` instead of calling `_cache.clearDomain(CacheDomain.user)`.
- **Recommended Fix**: Update `_clearUserCaches()` to execute `await _cache.clearDomain(CacheDomain.user)`.

---

#### `DEF-03`: Missing Release `INTERNET` Permission in Android Manifest
- **Severity**: P0 (Critical)
- **Category**: Platform Configuration / Runtime Crash Blocker
- **File & Lines**: `frontend/android/app/src/main/AndroidManifest.xml` (Lines 1–46)
- **Steps to Reproduce**:
  1. Build an Android release binary: `flutter build apk --release`.
  2. Install and launch the APK on an Android device without a debugger attached.
  3. Attempt any network call.
- **Expected Behavior**: Application communicates with backend over HTTPS.
- **Actual Behavior**: Android OS blocks socket operations, crashing with `SocketException: Permission denied (errno = 13)`.
- **Root Cause**: `<uses-permission android:name="android.permission.INTERNET"/>` is declared in `src/debug/AndroidManifest.xml` but omitted from `src/main/AndroidManifest.xml`.
- **Recommended Fix**: Add `<uses-permission android:name="android.permission.INTERNET"/>` to `src/main/AndroidManifest.xml`.

---

#### `DEF-04`: Unvalidated URI Scheme Execution in External Link Launchers
- **Severity**: P0 (Critical)
- **Category**: Input Validation & Remote Code / Intent Execution
- **File & Lines**: `frontend/lib/features/community/screens/post_detail_screen.dart` (Lines 237–240), `launch_ad_dialog.dart` (Lines 173–177)
- **Steps to Reproduce**:
  1. Construct a community post or ad payload with `action_url` set to `javascript:...`, `file:///...`, or `intent://...`.
  2. Tap the link in the Flutter client.
- **Expected Behavior**: Client rejects non-HTTP(S) schemes.
- **Actual Behavior**: `launchUrl(uri, mode: LaunchMode.externalApplication)` executes arbitrary platform URI handlers.
- **Root Cause**: Missing scheme validation prior to calling `launchUrl`.
- **Recommended Fix**: Validate `uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https')`.

---

### 2.2 High Severity Defects (P1)

#### `DEF-05`: Universal Lack of `autoDispose` Across 19 Family Providers
- **Severity**: P1 (High)
- **Category**: Memory Leaks & Resource Management
- **File & Lines**: 19 family providers across `anime_detail_provider.dart`, `discover_providers.dart`, `category_paging_provider.dart`, `community_provider.dart`, `schedule_provider.dart`, `admin_provider.dart`
- **Impact**: Visiting 50 anime detail screens or category filters retains all 50 state trees permanently in RAM, leading to out-of-memory errors on mobile.
- **Recommended Fix**: Convert ephemeral family providers to `FutureProvider.autoDispose.family` and `StateNotifierProvider.autoDispose.family`.

---

#### `DEF-06`: Personal User Ratings Stored in Public Catalog Cache Domain
- **Severity**: P1 (High)
- **Category**: Privacy Leakage & State Contamination
- **File & Lines**: `frontend/lib/features/anime_detail/providers/anitrack_rating_provider.dart` (Lines 48–62) & `taste_dna_provider.dart` (Lines 235–270)
- **Impact**: User ratings are cached in `CacheDomain.catalog` (`anime_cache_box`). They do not clear on logout and contaminate the Taste DNA calculation of subsequent users.
- **Recommended Fix**: Change caching domain from `CacheDomain.catalog` to `CacheDomain.user`.

---

#### `DEF-07`: Missing Authentication Redirect Guard on Post Editor Routes
- **Severity**: P1 (High)
- **Category**: Route Guarding & Authorization
- **File & Lines**: `frontend/lib/core/router/app_router.dart` (Lines 244–278)
- **Impact**: Unauthenticated guests can open the full post editor UI.
- **Recommended Fix**: Add `redirect:` guard checking `ref.read(isAuthenticatedProvider)` and redirecting to `AppRoutes.login`.

---

#### `DEF-08`: Missing `refreshListenable` in `GoRouter`
- **Severity**: P1 (High)
- **Category**: Session Management & Authorization Invalidation
- **File & Lines**: `frontend/lib/core/router/app_router.dart` (Lines 44–50, 437–446)
- **Impact**: When an admin session expires or logs out, `GoRouter` does not re-evaluate active route guards.
- **Recommended Fix**: Attach a `refreshListenable` driven by `authStateProvider`.

---

#### `DEF-09`: Stale Closure Race Condition on Optimistic Rollback in `WatchlistNotifier`
- **Severity**: P1 (High)
- **Category**: State Management & Data Consistency
- **File & Lines**: `frontend/lib/features/watchlist/providers/watchlist_provider.dart` (Lines 166–207, 209–250)
- **Impact**: Rapid tapping on episode increment (+1) causes failed earlier requests to roll back and overwrite successful subsequent mutations.
- **Recommended Fix**: Implement granular item diffing rather than whole-state replacement, with mutation debouncing.

---

#### `DEF-10`: Orphaned Offline Report Queue
- **Severity**: P1 (High)
- **Category**: Offline Resilience & Data Recovery
- **File & Lines**: `frontend/lib/features/reports/providers/report_provider.dart` (Lines 158–202)
- **Impact**: Bug reports submitted while offline are queued in `settings_cache_box` but never replayed upon network reconnection.
- **Recommended Fix**: Trigger `syncQueuedReports()` within `dataSyncProvider.checkAndSync()`.

---

### 2.3 Medium Severity Defects (P2)

#### `DEF-11`: API Endpoint Mismatch in Hall of Fame Admin Anime Search
- **Severity**: P2 (Medium)
- **Category**: Backend Contract Alignment
- **File & Lines**: `frontend/lib/features/admin/widgets/hall_of_fame_panel.dart` (Line 723)
- **Impact**: Queries `GET /anime?q=...` instead of `GET /search?q=...`. The backend ignores `q` and returns unfiltered pagination.
- **Recommended Fix**: Update query path to `GET /search`.

---

#### `DEF-12`: Global Key Collision in Notification Read/Dismissed State
- **Severity**: P2 (Medium)
- **Category**: State Scoping & Multi-User Isolation
- **File & Lines**: `frontend/lib/core/providers/notifications_provider.dart` (Lines 178–205)
- **Impact**: Static keys `notif_read_ids_v1` and `notif_dismissed_ids_v1` share dismissed notifications across accounts on the same device.
- **Recommended Fix**: Prefix keys with user ID (`'notif_read_ids_u${userId}_v1'`).

---

#### `DEF-13`: Inoperative Double-Back Debounce in `main_shell.dart`
- **Severity**: P2 (Medium)
- **Category**: UI / UX Interaction Flow
- **File & Lines**: `frontend/lib/core/widgets/main_shell.dart` (Lines 74–87)
- **Impact**: First back button press immediately sends app to the background instead of waiting for a second confirmation press.
- **Recommended Fix**: Remove `AppBackgroundManager.moveToBackground()` from the initial press branch.

---

#### `DEF-14`: Unconstrained Bearer Token Attachment in `AuthInterceptor`
- **Severity**: P2 (Medium)
- **Category**: Network Security & Token Leakage
- **File & Lines**: `frontend/lib/core/providers/dio_provider.dart` (Lines 48–51)
- **Impact**: Bearer JWT tokens are attached to any HTTP request, even if dispatched to external third-party domains.
- **Recommended Fix**: Assert `options.uri.host == Uri.parse(AppConstants.apiBaseUrl).host` before setting `Authorization`.

---

#### `DEF-15`: Premature Session Erasure on Network Blips During Token Refresh
- **Severity**: P2 (Medium)
- **Category**: Session Resilience
- **File & Lines**: `frontend/lib/core/providers/dio_provider.dart` (Lines 122–127, 157–158)
- **Impact**: Network socket timeouts during token refresh immediately wipe stored tokens and log the user out.
- **Recommended Fix**: Only wipe tokens on HTTP 401/403 responses from `/auth/refresh`.

---

#### `DEF-16`: Missing `TestWidgetsFlutterBinding.ensureInitialized()` in `data_sync_cache_test.dart`
- **Severity**: P2 (Medium)
- **Category**: Test Harness Infrastructure
- **File & Lines**: `frontend/test/data_sync_cache_test.dart` (Lines 115–130)
- **Impact**: 3 tests fail due to uninitialized Flutter service bindings.
- **Recommended Fix**: Add `TestWidgetsFlutterBinding.ensureInitialized();` to `void main()`.

---

#### `DEF-17`: Missing Hive Initialization in `widget_test.dart`
- **Severity**: P2 (Medium)
- **Category**: Test Harness Infrastructure
- **File & Lines**: `frontend/test/widget_test.dart` (Lines 28–64)
- **Impact**: 1 test fails with `HiveError: You need to initialize Hive or provide a path to store the box`.
- **Recommended Fix**: Add `setUpAll` initializing Hive in a temporary directory and opening settings boxes.

---

### 2.4 Low Severity Defects (P3)

#### `DEF-18`: Redundant `authBoxName` Constant
- **Severity**: P3 (Low)
- **File**: `frontend/lib/core/constants/app_constants.dart` (Line 20)
- **Fix**: Remove unused constant.

#### `DEF-19`: Unbounded Airing Schedule Cache Accumulation in Hive Box
- **Severity**: P3 (Low)
- **File**: `frontend/lib/features/schedule/providers/schedule_provider.dart` (Lines 13–16)
- **Fix**: Transition to sliding offset keys.

#### `DEF-20`: Leaked `TextEditingController` in Admin Hall of Fame Panel
- **Severity**: P3 (Low)
- **File**: `frontend/lib/features/admin/widgets/hall_of_fame_panel.dart` (Line 43)
- **Fix**: Dispose controller on dialog completion.

#### `DEF-21`: Unhandled PlatformException in `TokenStorage`
- **Severity**: P3 (Low)
- **File**: `frontend/lib/core/providers/storage_provider.dart` (Lines 29–50)
- **Fix**: Wrap storage read/write in `try-catch`.
