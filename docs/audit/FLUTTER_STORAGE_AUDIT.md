# AniTrack Flutter Client — Complete Local Storage & Caching Audit

## 1. Executive Summary

AniTrack implements a robust, two-tiered local persistence architecture designed for high responsiveness, offline operation, and secure session management:

1. **Hardware-Backed Encrypted Storage**: Encrypted via OS-level hardware security (`FlutterSecureStorage` using Android Keystore / iOS Keychain / Windows DPAPI).
2. **High-Throughput Key-Value Cache Engine**: Powered by `Hive` binary storage, utilizing typed envelopes with TTL timestamps, ETags, and delta-synchronization mechanics.

The storage architecture is well-isolated with proper dependency injection. However, a user-scoping defect was identified in notification persistence where read/dismissed state is stored globally rather than per user ID.

---

## 2. Storage Topology & Box Inventory

| Storage Container | Engine | Encryption | Scope | Primary Purpose | TTL / Eviction Policy |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `FlutterSecureStorage` | OS Keystore | Hardware AES | Global Device | JWT tokens & device fingerprint | Expired on logout or 401 failure |
| `settings_cache_v1` | Hive Box | Plaintext KV | User / Device | Theme, typography, 18+ toggle, prefs | Persistent until manual clear |
| `anime_cache_v1` | Hive Box | Plaintext KV | Cached Catalog| Discover bundles, upcoming, details | 10 min – 24 hr TTL envelopes |
| `community_cache_v1` | Hive Box | Plaintext KV | Social Feed | Feed posts, comments, news blocks | 5 min – 2 hr TTL envelopes |
| `watchlist_cache_v1` | Hive Box | Plaintext KV | User Library | Offline watchlist items & mutation log | Delta-synced on connectivity |

---

## 3. Secure Storage Assessment (`TokenStorage`)

**File**: `frontend/lib/core/providers/storage_provider.dart`

### Key Implementations:
- **Android Configuration**: Configured with `encryptedSharedPreferences: true`, enforcing Android Keystore backing (AES-256 GCM) instead of legacy XML storage.
- **macOS / iOS Configuration**: Configured with `KeychainAccessibility.first_unlock`, preventing keychain access when the device is locked.
- **Windows Desktop Configuration**: Uses DPAPI (Data Protection API) credentials storage provided by `flutter_secure_storage_windows`.

### Stored Keys:
- `jwt_access_token`: Short-lived bearer token for API authorization.
- `jwt_refresh_token`: Long-lived token used exclusively in `/auth/refresh` mutex.
- `device_fingerprint`: Anonymous SHA-256 hardware identifier for session validation and anomaly detection.

### Lifecycle & Clearing:
- Handled properly via `clearTokens()` on logout, explicit user sign-out, or terminal 401 refresh rejection.
- Concurrency protection: Protected by single-flight `Completer` in `AuthInterceptor` to prevent race conditions during simultaneous token refreshes.

---

## 4. Hive Binary Cache Assessment (`DataCacheService`)

**File**: `frontend/lib/core/services/data_cache_service.dart`

### Cache Envelope Structure:
```dart
{
  "payload": { ... },
  "cached_at": 1732310400000,
  "ttl_seconds": 600,
  "etag": "w/\"65a12f-89bc\"",
  "sync_timestamp": "2026-11-22T20:00:00Z"
}
```

### Stale-While-Revalidate Implementation:
- Reads return cached envelopes immediately if available, allowing the UI to render in `< 16ms` without blocking on network requests.
- If `cached_at + ttl_seconds < now`, an asynchronous background refresh is triggered via Dio.
- If the network is unreachable, expired cache data is served with a friendly offline indicator rather than an error screen.

### Cache Invalidation & Compaction:
- `DataCacheService.clearExpired()` systematically purges envelopes exceeding maximum age limits.
- `DataCacheService.compactAll()` triggers `box.compact()` to reclaim disk space from deleted entries.
- Settings screen provides a dedicated one-tap cache clear button that wipes `anime_cache_v1` and `community_cache_v1` while safely preserving user preferences in `settings_cache_v1`.

---

## 5. Storage Findings & Defects

### Defect `STO-01`: Global Key Collision in Notification Read/Dismissed State
- **Severity**: P2 (Medium)
- **Location**: `frontend/lib/core/providers/notifications_provider.dart` (Lines 178–205)
- **Root Cause**:
  In `NotificationsNotifier`, notification read IDs and dismissed IDs are saved to `settings_cache_v1` using static global keys:
  ```dart
  static const _readIdsKey = 'notif_read_ids_v1';
  static const _dismissedIdsKey = 'notif_dismissed_ids_v1';
  ```
  These keys do not incorporate the active user's ID.
- **Impact**:
  When User A logs out and User B logs in on the same device, User B inherits User A's read and dismissed notification history. Notifications dismissed by User A will never appear for User B.
- **Recommended Remediation**:
  Prefix notification state keys with the authenticated user ID (`'notif_read_ids_u${userId}_v1'`). Fall back to `'guest'` when unauthenticated.

### Defect `STO-02`: Missing Box Flush on Critical Watchlist Local Mutation
- **Severity**: P3 (Low)
- **Location**: `frontend/lib/features/watchlist/providers/watchlist_provider.dart`
- **Root Cause**:
  When performing rapid episode increments (`+1`), Hive box updates are written into memory, but `box.flush()` is deferred. If the app is force-closed or terminated immediately after an increment before the background sync completes, the offline increment could be lost.
- **Recommended Remediation**:
  Ensure `await box.flush()` is invoked on optimistic mutations before exiting the mutation handler.
