# AniTrack Standalone Web Admin — Quality & Functionality Audit

## 1. Executive Overview & Application Architecture
The Standalone Web Admin (`admin-web/`) is an enterprise-grade administrative single-page application built on:
- **Core Framework**: React 18.3.1 with TypeScript 5.6.3
- **Build & Bundling**: Vite 5.4.10 with manual Rollup chunk splitting
- **Styling**: Tailwind CSS 3.4.14 with PostCSS and custom dark theme design tokens
- **Data Layer**: TanStack Query 5.59 (`@tanstack/react-query`) for asynchronous server-state caching and synchronization
- **Table Data Grid**: TanStack Table 8.20 (`@tanstack/react-table`) for virtualized row rendering and headless table state
- **Visualization**: Recharts 2.13 and custom lightweight SVG sparklines/gauges
- **Iconography**: Custom HD minimalist SVG icons (`MinimalistIcons.tsx`) with dynamic `currentColor` and strict 1.5–2px stroke geometry

---

## 2. Page & Routing Architecture Review
The SPA router is centralized in `src/App.tsx` and defines 18 comprehensive administration pages:

| Route Path | View / Component | Purpose | Key Sub-Components |
| :--- | :--- | :--- | :--- |
| `/login` | `LoginPage` | Admin authentication, 2FA prompt | Form validation, password visibility toggle |
| `/overview` | `OverviewPage` | Real-time system KPIs, charts, quick actions | `Recharts` metrics, activity feed, stats cards |
| `/catalog` | `CatalogPage` | Master anime database grid, search & filters | TanStack Table, `AnimeInspectorDrawer`, modals |
| `/curations` | `CurationsPage` | Featured carousels, seasonal spotlight banners | Card ordering, curation persistence |
| `/users` | `UsersRatingsPage` | User account management & community reviews | Role assignment, rating moderation |
| `/user-analytics`| `UserAnalyticsPage` | Behavioral intelligence, cohort retention | Dynamic funnels, session explorer |
| `/analytics` | `AnalyticsPage` | Platform analytics & content health | `AnalyticsOverviewPanel`, `ContentHealthPanel` |
| `/content-studio`| `ContentStudioPage` | Creator intelligence & trend research | 7 sub-tabs, `ExplainabilityDrawer` |
| `/posts` | `PostsStudioPage` | Community post authoring & moderation | Block editor, rich content publishing |
| `/audit` | `AuditPage` | System audit logging & activity inspection | Audit log table, actor filtering |
| `/audit-settings`| `AuditSettingsPage` | Retention policies & compliance settings | Auto-purge rules, audit configuration |
| `/api-observability`| `ApiObservabilityPage` | Real-time endpoint health & tracing | Latency percentiles, error rate charts |
| `/api-telemetry` | `ApiTelemetryPage` | System API metrics & response distributions | Throughput metrics, endpoint health tables |
| `/sync-telemetry`| `SyncTelemetryPage` | Upstream scraper & sync logs | Source health indicators, sync history |
| `/reports` | `ReportsPage` | Business & operational reports generation | Scheduled reports, CSV export |
| `/security-incidents`| `SecurityIncidentsPage` | Security event auditing & threat detection | Failed logins, IP blocklist, alert rules |
| `/settings` | `SettingsPage` | Global platform configuration & storage | 2FA/MFA setup, SMTP, backup snapshots |
| `/discover` | `DiscoverCustomizerPage` | Mobile discover screen shelf layout editor | Shelf drag-and-drop, category layout |

---

## 3. Component & State Management Verification
- **Error Boundaries**: `AdminErrorBoundary` wraps the application tree, trapping unhandled component rendering exceptions and displaying actionable recovery actions without full white-screen crashes.
- **Connection Awareness**: `connectionStatus.ts` implements a resilient event-driven heartbeat monitor. If the backend drops offline, a persistent `ServerOfflineBanner` appears automatically and dismisses upon recovery.
- **Drawer State Lifting**: `AnimeInspectorDrawer` is mounted at the root overlay level in `App.tsx`, cleanly decoupled from the catalog grid while retaining full metadata, episode, streaming link, and image management capabilities.
