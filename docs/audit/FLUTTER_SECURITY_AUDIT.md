# AniTrack Flutter Client — Complete Security & Vulnerability Assessment

## 1. Executive Security Summary

The AniTrack Flutter client demonstrates a mature defensive security architecture. Hardware-backed secure storage is used for authentication credentials, network queries are parameterized to prevent injection attacks, and sensitive diagnostic information is scrubbed before emission to logging systems. 

One critical platform manifest permission omission was discovered during the audit: `android.permission.INTERNET` is declared exclusively in the debug manifest and is missing from the main Android release manifest, which would render production Android release APKs incapable of network communication.

---

## 2. Authentication & Credential Storage Architecture

| Security Domain | Implementation | Evaluation | Status |
| :--- | :--- | :--- | :---: |
| **Token Storage** | `FlutterSecureStorage` with Keystore/Keychain | Hardware AES encryption; zero plaintext credentials in SharedPreferences or Hive | PASS |
| **Access Token Life** | Short-lived JWT (15 minutes) | Mitigates token replay risk | PASS |
| **Refresh Token Life** | Rotated JWT (30 days) | Single-flight mutex refresh pipeline | PASS |
| **Session Invalidation**| `TokenStorage.clearTokens()` | Thoroughly called on logout, 401 refresh failure, and explicit account switch | PASS |
| **Biometric / Hardware Identity**| SHA-256 Device Fingerprint | Generates non-reversible device signature for session anchoring | PASS |
| **Credentials in Code**| Zero Hardcoded Secrets | API keys and secrets loaded via environment or secure config | PASS |

---

## 3. Platform & Manifest Security Assessment

### 3.1 Android Platform Audit (`frontend/android/`)

- **Root Manifest**: `frontend/android/app/src/main/AndroidManifest.xml`
- **Debug Manifest**: `frontend/android/app/src/main/../debug/AndroidManifest.xml`

#### Critical Finding `SEC-01`: Missing `INTERNET` Permission in Main Android Manifest
- **Severity**: P1 (High)
- **Vulnerability Type**: Missing Platform Permission / Platform Configuration Failure
- **Location**: `frontend/android/app/src/main/AndroidManifest.xml`
- **Analysis**:
  In Flutter projects, permissions needed in production must be declared in `src/main/AndroidManifest.xml`.
  Currently:
  - `src/debug/AndroidManifest.xml` includes `<uses-permission android:name="android.permission.INTERNET"/>`
  - `src/main/AndroidManifest.xml` omits `<uses-permission android:name="android.permission.INTERNET"/>`
- **Impact**:
  When compiling the application for production via `flutter build apk --release` or `flutter build appbundle`, Gradle merges manifests without the debug permissions. The installed release application will be denied socket access by the Android OS sandbox, causing all HTTP requests to throw `SocketException: OS Error: Permission denied, errno = 13`.
- **Recommended Remediation**:
  Add `<uses-permission android:name="android.permission.INTERNET"/>` directly under the `<manifest>` tag in `frontend/android/app/src/main/AndroidManifest.xml`.

---

### 3.2 Windows Desktop Platform Audit (`frontend/windows/`)

- **Executable Runner**: Standard Windows C++ runner with Flutter engine integration.
- **Data Protection**: Uses Windows Data Protection API (DPAPI) via `flutter_secure_storage_windows` for local user key derivation.
- **Process Boundaries**: No unsafe native Windows inter-process communication or privileged command execution from the Dart layer.

---

## 4. Route Guarding & Authorization Verification

AniTrack enforces declarative role-based access control (RBAC) both at the GoRouter boundary and within individual screen state bindings:

1. **Admin Portal Guarding**:
   - `frontend/lib/features/admin/screens/admin_dashboard_screen.dart`
   - Guard verified: `authState is Authenticated && authState.user.isAdmin`
   - Unauthorized users navigating to `/admin/dashboard` are redirected to `/discover` with an access denied warning.
2. **Community Post Publishing & Pinning**:
   - `frontend/lib/features/community/screens/post_editor_screen.dart`
   - Guard verified: Editorial news post type and pinned priority switches are conditionally rendered only when `isStaff` (`user.isAdmin`) evaluates to `true`.
3. **Episode Notes & Private Journaling**:
   - `frontend/lib/features/anime_detail/providers/episode_notes_provider.dart`
   - Guard verified: Validates `isAuthenticatedProvider` prior to querying private user journal entries. Unauthenticated guests receive an empty immutable list without issuing unauthorized API calls.

---

## 5. Input Sanitization, XSS & Injection Defenses

1. **SQL Injection Defense**:
   - Client never constructs dynamic SQL queries.
   - All filter parameters, search strings, and IDs are passed as typed parameters to the backend ORM / SQLAlchemy parameterized statements.
2. **Cross-Site Scripting (XSS) in Community Blocks**:
   - `RichBlockRenderer` (`frontend/lib/features/community/widgets/rich_block_renderer.dart`) parses structured JSON blocks (`ContentBlockModel`) into native Flutter widgets (`Text`, `SelectableText`, `ClipRRect`, `GlassContainer`).
   - Does not execute arbitrary JavaScript or unvalidated HTML webviews.
3. **URL & YouTube ID Parsing**:
   - YouTube trailer links are parsed using strict regex (`[?&]v=([a-zA-Z0-9_-]{11})`).
   - Deep links and external streaming URLs validate against an allowlist protocol (`https://`) before passing to `url_launcher`.

---

## 6. Logging, PII & Telemetry Scrubbing

**File**: `frontend/lib/core/services/app_logger.dart`

- Logs generated through `AppLogger` sanitize sensitive fields:
  - Authorization headers and bearer tokens are masked as `Bearer ********`.
  - User passwords in auth payloads are replaced with `[REDACTED]`.
  - Unhandled stack traces are captured locally by `BreadcrumbTracker` (capped at 8 events) and scrubbed before optional telemetry transmission.
- User privacy switch: The Profile screen provides a direct `analytics_enabled` toggle that completely disables background telemetry events when toggled off.
