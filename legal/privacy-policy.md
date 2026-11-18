# AniTrack Privacy Policy

**Effective Date:** November 15, 2026  
**Last Updated:** November 15, 2026  

AniTrack ("we", "our", or "us") values your privacy and is committed to protecting your personal data. This Privacy Policy describes how we collect, use, process, store, and protect your information when you use the AniTrack application, backend API, admin portal, and associated services (collectively, the "Service").

---

## 1. Information We Collect

### A. Information You Provide Directly
- **Account Registration:** When creating an account, we collect your email address, username, and encrypted password hash (stored securely using bcrypt).
- **Profile Information:** Optional user profile data such as custom avatar URLs and profile biographies.
- **Watchlist & Activity Data:** Anime titles added to your watchlist, watching progress (episodes completed), scores, ratings, custom tags, and review text.
- **Social & Community Interactions:** Posts, comments, likes, and follows created within community feeds and seasonal tournaments.
- **Support & Feedback:** Communications submitted when reporting issues or contacting support.

### B. Information Collected Automatically
- **Technical & Device Information:** Client platform (Windows, Android, iOS, Web), application version, and operating system build.
- **Usage Metrics & Telemetry:** In-app search queries, genre navigation trends, and session duration to improve personalization algorithms (can be reset at any time in Profile Settings).
- **Server Logs:** IP addresses, HTTP request method/paths, timestamps, and error logs collected for system stability and abuse prevention.

---

## 2. Legal Basis for Processing (GDPR Article 6)
We process personal data under the following legal bases:
- **Performance of a Contract:** Providing core watchlist tracking, cross-device sync, and community services requested by you.
- **Legitimate Interests:** Securing our platform against malicious behavior, fixing bugs, and improving user experience.
- **Consent:** Where required by law (e.g., non-essential analytics and push notifications), which you may withdraw at any time.

---

## 3. How We Use Your Information
- To authenticate and maintain your active session across devices.
- To synchronize your anime watchlist, custom rails, and episode progress in real-time.
- To generate personalized recommendations based on viewing history (processed locally or on server with your consent).
- To detect, investigate, and prevent fraudulent activity, DDoS attacks, and abuse.
- To comply with applicable legal obligations.

---

## 4. Data Retention Policy
- **Active Accounts:** We retain your account data for as long as your account remains active.
- **Account Deletion:** When you request account deletion through the app or API (`DELETE /api/v1/auth/me`), your profile, watchlists, ratings, comments, and authentication tokens are immediately and irreversibly purged from our primary database within 24 hours.
- **Server Logs:** Rotated and permanently purged after 90 days.

---

## 5. User Rights Under GDPR & CCPA/CPRA
Regardless of your geographic location, AniTrack extends the following privacy rights to all users:
- **Right of Access (Article 15):** You have the right to request a copy of the personal data we hold about you.
- **Right to Rectification (Article 16):** You can update your username, avatar, and preferences at any time in Profile Settings.
- **Right to Erasure / "To Be Forgotten" (Article 17):** You can permanently delete your account and all associated personal data directly within the application.
- **Right to Data Portability (Article 20):** You can download a complete, machine-readable JSON archive of your personal data via the Data Export feature in the app.
- **Right to Object & Restrict Processing:** You can clear behavioral recommendation logs and opt out of analytics tracking in Profile Settings.

---

## 6. Security Measures
We implement rigorous technical and organizational measures to protect your data:
- TLS 1.3 / HTTPS encryption for all data in transit.
- Password hashing using bcrypt with adaptive work factor.
- Short-lived JWT access tokens with rotating refresh tokens.
- Strict database isolation and least-privilege role-based access control.

---

## 7. Third-Party Services & Subprocessors
We do not sell, rent, or trade your personal data. We interface with the following third-party data providers solely for public metadata:
- **AniList API (GraphQL):** Anime titles, studio data, and character information.
- **Jikan / MyAnimeList API:** Supplementary episode metadata and broadcast schedules.

---

## 8. Children's Privacy
AniTrack is not directed to individuals under the age of 13 (or under 16 in the European Union). We do not knowingly collect personal data from children. If you become aware that a child has provided us with personal data, please contact us immediately.

---

## 9. Contact Information & Privacy Requests
For any questions, concerns, or requests regarding this Privacy Policy or your personal data:
- **Email:** privacy@anitrack.local / security@anitrack.local  
- **Data Protection Officer:** AniTrack Compliance Team  
