# AniTrack Security Policy & Vulnerability Disclosure

AniTrack takes the security of our application, API infrastructure, and user data seriously. We appreciate the responsible disclosure of vulnerabilities by the security community.

---

## 1. Supported Versions

| Component | Version / Branch | Supported |
|---|---|:---:|
| Backend API | `main` / Latest Release | Yes |
| Frontend Flutter Client | `main` / Latest Release | Yes |
| Admin WebUI | `main` / Latest Release | Yes |
| Prior Minor Versions | < Latest Release | Critical Fixes Only |

---

## 2. Reporting a Vulnerability

**Please DO NOT report security vulnerabilities through public GitHub issues or public forums.**

Instead, please report security issues privately:
- **Email:** security@anitrack.local
- **Subject:** `[SECURITY DISCLOSURE] Brief summary of finding`

### What to include in your report:
- Type of vulnerability (e.g., SQL Injection, CSRF, Authentication Bypass, XSS).
- Full steps to reproduce the issue, including requests, payloads, or proof-of-concept scripts.
- The component and version affected (e.g., Backend `/api/v1/auth`, Flutter Windows release).
- Any potential impact on user data or infrastructure.

---

## 3. Response Process & SLA
- **Acknowledgment:** We will acknowledge receipt of your vulnerability report within **48 hours**.
- **Assessment:** We will confirm the issue, evaluate severity, and formulate a remediation plan within **5 business days**.
- **Fix & Deployment:** Critical vulnerabilities are patched within **7 calendar days**; medium/low issues are scheduled for the next release cycle.
- **Disclosure:** We follow coordinated vulnerability disclosure and will publicly credit reporters in release notes upon deployment of the fix.

---

## 4. Responsible Disclosure Guidelines
We ask that researchers:
- Give us reasonable time to investigate and mitigate an issue before publicly disclosing it.
- Make a good faith effort to avoid privacy violations, data destruction, and interruption of service.
- Do not access or modify data belonging to other accounts without authorization.
