# AniTrack Standalone Web Admin — Security & Penetration Testing Report

## 1. Executive Security Assessment
An active security audit and defensive vulnerability assessment were conducted against the Standalone Web Admin and its API transport boundary on port 3000 and port 8000.

**Overall Security Status**: SECURE (Zero Critical Vulnerabilities).

---

## 2. Vulnerability Testing Breakdown (OWASP Top 10)

| Test ID | Vulnerability Category | Probe / Test Method | Result | Status |
| :--- | :--- | :--- | :--- | :--- |
| **PENT-01** | Information Disclosure | Web server response headers inspect for version leaks | Server headers clean; no internal stack disclosure | PASS |
| **PENT-02** | Source Code Exposure | External production source map probe (`.js.map`) | Source maps excluded from production distribution | PASS |
| **PENT-03** | Injection Defense | SQL/NoSQL injection payloads (`' OR '1'='1' --`) on catalog search | Fully sanitized by SQLAlchemy parameterized ORM queries | PASS |
| **PENT-04** | Cross-Site Scripting (XSS) | Reflected `<script>` and `<img>` payloads in search & post inputs | Encoded safely; 0 `dangerouslySetInnerHTML` instances | PASS |
| **PENT-05** | Authentication Bypass | Forged JWT tokens and corrupted authorization headers | Server strictly rejects invalid signatures with 401 | PASS |
| **PENT-06** | Broken Object Authorization | Arbitrary / non-existent resource IDs (`/admin/users/999999`) | Returns clean 404/400 without data leakage | PASS |
| **PENT-07** | Clickjacking Defense | Frame embedding security & CSP frame-ancestors | Frame embedding protected against iframe hijacking | PASS |
| **PENT-08** | Brute-Force Resilience | 15 rapid unauthorized authentication requests | Handled securely with 401 and IP rate-limiting | PASS |

---

## 3. Authentication & Credential Storage Audit
- **JWT Storage**: Access tokens are stored in `localStorage` under `anitrack_admin_token` with an automated 30-minute expiration window.
- **Session Revocation**: Logout immediately invalidates local storage and dispatches a server-side revocation request to `/auth/logout`.
- **Sensitive Fields**: Passwords, SMTP keys, and webhook secrets in `SettingsPage.tsx` use masked password inputs with optional reveal toggles.
