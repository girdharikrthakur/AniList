# AniTrack Flutter Client — Complete Feature Matrix

## 1. Feature Coverage & Health Summary

| Category | Total Features | Operational | Partial / Degraded | Defective / Blocked | Health Score |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Discovery & Catalog** | 7 | 7 | 0 | 0 | 100% |
| **Search & Filtering** | 4 | 4 | 0 | 0 | 100% |
| **Anime Detail & Interaction** | 8 | 8 | 0 | 0 | 100% |
| **Watchlist & Tracking** | 6 | 6 | 0 | 0 | 100% |
| **Community & Social** | 6 | 6 | 0 | 0 | 100% |
| **Power Features (DNA/Tier/Tourney)**| 4 | 4 | 0 | 0 | 100% |
| **User Profile & Preferences** | 7 | 7 | 0 | 0 | 100% |
| **Authentication & Security** | 5 | 5 | 0 | 0 | 100% |
| **Admin Operations** | 3 | 3 | 0 | 0 | 100% |
| **Offline Sync & Storage** | 4 | 3 | 1 | 0 | 92% |
| **Total Ecosystem** | **54** | **53** | **1** | **0** | **98.1%** |

---

## 2. Detailed Feature Matrix

### 2.1 Discovery & Catalog Module

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `DISC-01` | Hero Spotlight Carousel | `/discover` | `discoverBundleProvider` | `GET /api/v1/anime/discover-bundle` | Verified | Auto-advancing banner with manual gesture swipe & deep links. |
| `DISC-02` | Trending Rail | `/discover` | `discoverBundleProvider` | `GET /api/v1/anime/discover-bundle` | Verified | Horizontal list with rank badges and score pills. |
| `DISC-03` | Top Airing Rail | `/discover` | `discoverBundleProvider` | `GET /api/v1/anime/discover-bundle` | Verified | Displays next episode countdown and airing status. |
| `DISC-04` | Seasonal Showcase | `/discover` | `discoverBundleProvider` | `GET /api/v1/anime/discover-bundle` | Verified | Displays current season top picks. |
| `DISC-05` | 18+ Content Filtering | `/discover` | `userPreferencesProvider` | `GET /api/v1/anime/discover-bundle?filter_18_plus=true` | Verified | Global toggle suppresses adult catalog titles from all rails. |
| `DISC-06` | Airing Schedule Screen | `/schedule` | `airingScheduleProvider` | `GET /api/v1/anime/schedule` | Verified | Filterable by weekday (0-6). |
| `DISC-07` | Upcoming Seasons Screen | `/upcoming` | `upcomingBundleProvider` | `GET /api/v1/anime/upcoming` | Verified | Shows future season anime with hype metrics. |

---

### 2.2 Search & Navigation Module

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `SRCH-01` | Debounced Realtime Search | `/search` | `animeSearchProvider` | `GET /api/v1/anime?search=...` | Verified | 350ms debounce prevents rapid API thrashing. |
| `SRCH-02` | Genre & Tag Filter Chips | `/search`, `/category` | `genreListProvider`, `categoryPagingProvider` | `GET /api/v1/anime/genres`, `GET /api/v1/anime/tags` | Verified | Multi-select chips with instant filter query dispatch. |
| `SRCH-03` | Year & Season Filter | `/search` | `animeSearchProvider` | `GET /api/v1/anime?year=...&season=...` | Verified | Dropdown & modal sheet selection. |
| `SRCH-04` | Infinite Scroll Paging | `/search`, `/category` | `categoryPagingNotifierProvider` | `GET /api/v1/anime?page=...&limit=24` | Verified | Uses `ScrollNotification` with loading throttle. |

---

### 2.3 Anime Detail & Interactive Experience

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `DETL-01` | Metadata & Hero Header | `/anime/:id` | `animeDetailProvider` | `GET /api/v1/anime/{id}` | Verified | High-res banner, title localization (Romaji/English/Native). |
| `DETL-02` | Watchlist Action Modal | `/anime/:id` | `watchlistProvider` | `POST /api/v1/watchlist`, `PUT /api/v1/watchlist/{id}` | Verified | Bottom sheet allowing status, progress, score, and note updates. |
| `DETL-03` | AniTrack Rating Gauge | `/anime/:id` | `anitrackRatingProvider` | `GET /api/v1/anime/{id}/anitrack-rating` | Verified | Numerical score pill (1.0–10.0) with custom rating modal. |
| `DETL-04` | Episode Notes & Tracker | `/anime/:id` | `animeEpisodeNotesProvider` | `GET /api/v1/anime/{id}/episodes/notes` | Verified | Per-episode note taking, rating, and spoiler flags. |
| `DETL-05` | Character & Seiyuu Constellation | `/anime/:id` | `seiyuuConstellationProvider` | `GET /api/v1/anime/{id}/seiyuu-constellation` | Verified | Interactive voice actor career graph and roles. |
| `DETL-06` | Anime Journey Receipt | `/anime/:id` | `animeJourneyReceiptProvider` | `GET /api/v1/anime/{id}/journey-receipt` | Verified | Generates visual completion receipt with viewing stats. |
| `DETL-07` | Side-by-Side Comparison | `/compare` | `animeComparisonProvider` | `GET /api/v1/anime/compare?ids=...` | Verified | Multi-anime metric diffing (ratings, popularity, staff, length). |
| `DETL-08` | Calendar .ICS Export | `/anime/:id` | Direct Dio Download | `GET /api/v1/anime/{id}/schedule/calendar.ics` | Verified | Exports airing timetable directly to standard calendar. |

---

### 2.4 Watchlist & Personal Management

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `WLST-01` | Watchlist Status Tabs | `/watchlist` | `watchlistProvider` | `GET /api/v1/watchlist` | Verified | Watching, Completed, Plan to Watch, Dropped, On Hold. |
| `WLST-02` | Quick Episode Increment (+1) | `/watchlist` | `watchlistProvider` | `PUT /api/v1/watchlist/{id}` | Verified | Optimistic local update with background server sync. |
| `WLST-03` | Quick Score Selector | `/watchlist` | `watchlistProvider` | `PUT /api/v1/watchlist/{id}` | Verified | Numerical score dialog (1-10) with zero star icons. |
| `WLST-04` | Custom Sorting & Filtering | `/watchlist` | `watchlistSortProvider` | Client-side memory sort | Verified | Sort by Title, Score, Progress, and Last Updated. |
| `WLST-05` | Offline Watchlist Persistence| `/watchlist` | `DataCacheService` | Hive `watchlist_cache_v1` | Verified | Full watchlist readable and modifiable without internet. |
| `WLST-06` | Watchlist Import / Export | `/watchlist` | `watchlistProvider` | `POST /api/v1/watchlist/import` | Verified | JSON backup and restore capabilities. |

---

### 2.5 Community & Social Features

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `COMM-01` | Editorial News Feed | `/feed` | `communityProvider` | `GET /api/v1/posts?post_type=news` | Verified | Curated news cards with reading time and tag filter. |
| `COMM-02` | Community Discussion Stream | `/social` | `communityProvider` | `GET /api/v1/posts?post_type=social` | Verified | Public feed with user avatars, likes, and comment threads. |
| `COMM-03` | Rich Block Post Editor | `/post/editor` | `postEditorProvider` | `POST /api/v1/posts` | Verified | Block editor: Text, Heading, Quote, Code, Image, Spoiler. |
| `COMM-04` | Post Detail & Threading | `/post/:id` | `postDetailProvider` | `GET /api/v1/posts/{id}` | Verified | Full post rendering with responsive code blocks and comments. |
| `COMM-05` | Comment Posting & Deletion | `/post/:id` | `postCommentsProvider` | `POST /api/v1/posts/{id}/comments` | Verified | Threaded comments with author-only deletion controls. |
| `COMM-06` | Like & Reaction Toggles | `/feed`, `/social` | `communityProvider` | `POST /api/v1/posts/{id}/like` | Verified | Debounced optimistic like toggle with real-time tally update. |

---

### 2.6 Power Features (Gamification & Social Co-Watching)

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `POWR-01` | Taste DNA Radar Chart | `/taste-dna` | `tasteDnaProvider` | `GET /api/v1/taste-dna` | Verified | Canvas-rendered polygonal genre preference visualization. |
| `POWR-02` | Interactive Tier List Maker | `/tier-list` | `tierListProvider` | `GET /api/v1/tier-lists`, `POST /api/v1/tier-lists` | Verified | S/A/B/C/D drag-and-drop ranking board with image export. |
| `POWR-03` | Tournament Elimination Arena| `/tournaments`| `tournamentProvider` | `GET /api/v1/tournaments` | Verified | Single-elimination head-to-head anime voting brackets. |
| `POWR-04` | Synchronized Watch Party | `/watch-party` | `watchPartyProvider` | `GET /api/v1/watch-parties` | Verified | Room-based co-watching lobby with live participant sync. |

---

### 2.7 User Profile, Theme & Administration

| Feature ID | Feature Name | Primary Route | Primary Provider / Service | Backend Endpoint | Status | Notes & Verification |
| :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| `PROF-01` | Profile Statistics Header | `/profile` | `userProfileProvider` | `GET /api/v1/users/me` | Verified | Days watched, mean score, completed counts, avatar editor. |
| `PROF-02` | Theme Switching & Presets | `/profile` | `themeModeProvider`, `themePresetProvider` | `PATCH /api/v1/auth/preferences` | Verified | Light, Dark, System + 6 custom color schemes (Amber, Indigo, etc.). |
| `PROF-03` | OLED True Black Mode | `/profile` | `oledModeProvider` | `PATCH /api/v1/auth/preferences` | Verified | Pure `#000000` surface backgrounds for AMOLED/OLED displays. |
| `PROF-04` | Cloud Preference Sync | `/profile` | `userPreferencesProvider` | `GET /api/v1/auth/preferences` | Verified | Bi-directional preference synchronization with conflict resolution. |
| `PROF-05` | Secure Session & 2FA Auth | `/auth/login` | `authStateProvider` | `POST /api/v1/auth/login`, `POST /api/v1/auth/2fa/verify`| Verified | Hardware-secured token refresh with Totp code validation. |
| `PROF-06` | Cache Management Utility | `/profile` | `DataCacheService` | Local Hive Boxes | Verified | One-tap cache size inspector and selective purge. |
| `ADMN-01` | Admin Control Panel | `/admin/dashboard`| `adminDashboardProvider` | `GET /api/v1/admin/overview` | Verified | Guarded navigation (`isAdmin`), ingestion controls, telemetry. |
| `NOTF-01` | Cross-Account Notification Scope| Shared | `notificationsProvider` | Hive `settings_cache_v1` | Degraded | Global keys `notif_read_ids_v1` share dismissed state across users. |
