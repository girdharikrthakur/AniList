# AniTrack Cookie & Local Storage Policy

**Effective Date:** November 15, 2026  
**Last Updated:** November 15, 2026  

This Cookie & Local Storage Policy explains how AniTrack uses cookies, local storage (Hive / IndexedDB), and similar tracking technologies when you use our web, desktop, and mobile applications.

---

## 1. What Technologies We Use
- **HTTP Cookies:** Used strictly for session identification and authentication state.
- **Client Local Storage / Hive Boxes:** Used to cache anime catalog metadata, user themes, and timestamp sync tokens locally on your device for high-performance offline viewing and 120 FPS fluid rendering.
- **Secure Storage (Keychain / Keystore / Windows Credential Manager):** Used to store your encrypted JWT refresh token securely.

---

## 2. Categories of Storage
| Category | Purpose | Required? |
|---|---|:---:|
| **Strictly Necessary** | Authentication tokens, session state, and CSRF protection. | Yes |
| **Functional & Cache** | Local Hive database for offline catalog access and timestamp caching. | Yes |
| **Preferences** | Theme selection (dark/light), custom rail orders, and volume levels. | Optional |
| **Analytics** | Anonymous viewing behavior used to tune recommendation weights (can be purged in Profile Settings). | Optional |

---

## 3. How to Manage Local Data
You have complete control over data stored on your device:
- Clear offline cache anytime via **Profile Settings -> Storage & Cache -> Clear Offline Cache**.
- Clear recommendation event logs via **Profile Settings -> Viewing Insights & Privacy -> Reset Learned Profile**.
- Browser users can clear cookies and local storage through standard browser privacy preferences.
