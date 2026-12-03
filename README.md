# 🎌 AniTrack — Modern Cross-Platform Anime Watchlist Application

**AniTrack** is a production-grade, Material Design 3 cross-platform anime watchlist and discovery application. It features an offline-first **Flutter** frontend (supporting Android, iOS, Windows, macOS, Linux, and Web) paired with a high-performance asynchronous **FastAPI** backend, automated data sync pipelines (AniList GraphQL + Jikan REST), local caching, and a dedicated administrative dashboard.

---

## 🌟 Key Features

* **🎨 Material Design 3 Adaptive UI**:
  * Seamless responsive layout adapting to screen width: Bottom Navigation Bar (<600px mobile), Navigation Rail (600–1024px tablet/compact desktop), Navigation Drawer (>1024px expanded desktop).
  * High-contrast Dark & Light themes with custom anime-inspired color schemes.
  * Desktop mouse drag and smooth trackpad scrolling enabled across all carousels.

* **⚡ Offline-First Architecture**:
  * Local Hive caching for instant cold starts and offline browsing.
  * Optimistic UI updates with instant `+1 episode` watch progress increments.
  * Background cache write-through and synchronization.

* **📡 Dual-Source Anime Data Sync**:
  * Primary: **AniList GraphQL API** (metadata, cover/banner art, synopsis, studios, characters, voice actors, legal streaming platform links).
  * Secondary Fallback: **Jikan API (MyAnimeList)** (automatic episode filler & recap detection).
  * Built-in rate limiting (3 req/sec) and intelligent TTL caching (6 hours for airing anime, 7 days for completed series).

* **🔐 Authentication & User Sync**:
  * Native secure password hashing (`bcrypt`), JWT access/refresh token rotation.
  * OAuth2 account linking ready (Google, GitHub).
  * Multi-status watchlists (`WATCHING`, `COMPLETED`, `PLAN_TO_WATCH`, `ON_HOLD`, `DROPPED`).
  * Personal statistics (total anime watched, episodes watched, mean score, watch history).

* **🛠️ Admin Management Dashboard**:
  * System health analytics (total anime, custom anime count, user count, API status).
  * One-click AniList import by ID.
  * Manual custom anime creation with episode and streaming link management.
  * Manual sync trigger with live execution audit logs.

---

## 🏗️ System Architecture

```
┌────────────────────────────────────────────────────────────────────────┐
│                   Flutter Client (Mobile / Desktop / Web)               │
│                                                                        │
│   DiscoverScreen      SearchScreen      WatchlistScreen   AdminDashboard│
│   (Carousels)         (Debounced FTS)   (Optimistic +1)   (Metrics/Logs)│
│                                                                        │
│                    Riverpod 2.5 State Layer (Providers)                │
│                                                                        │
│        Dio HTTP Client (Auth Interceptor)    Hive Local Storage (Box)  │
└─────────────────────────────────┬──────────────────────────────────────┘
                                  │ JSON / REST API
┌─────────────────────────────────▼──────────────────────────────────────┐
│                     FastAPI Asynchronous Backend                       │
│                                                                        │
│   /api/v1/auth   /api/v1/anime   /api/v1/watchlist   /api/v1/admin     │
│                                                                        │
│                SQLAlchemy 2.0 Async ORM (14 Models)                   │
│                                                                        │
│   SQLite (Dev: anitrack.db)   ◄──── 1-line switch ───►  PostgreSQL 16 │
└──────────────┬───────────────────────────────────────────┬─────────────┘
               │                                           │
       AniList GraphQL                             Jikan REST v4
    (Metadata / Characters)                    (Episode Filler Markers)
```

---

## 🚀 Quick Start

### Prerequisites
* **Python 3.10+**
* **Flutter SDK 3.24+** (tested on Flutter 3.44.6 / Dart 3.12.2)
* *(Optional)* **Docker & Docker Compose** for containerized deployment

---

### 1. Backend Setup (FastAPI)

```bash
cd backend

# Create & activate Python virtual environment (Windows PowerShell)
python -m venv .venv
.\.venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Run database migrations (creates SQLite tables automatically)
alembic upgrade head

# Start FastAPI server with live reload
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

* **Interactive OpenAPI Docs**: [http://localhost:8000/docs](http://localhost:8000/docs)
* **ReDoc Documentation**: [http://localhost:8000/redoc](http://localhost:8000/redoc)
* **API Health Check**: [http://localhost:8000/health](http://localhost:8000/health)

---

### 2. Frontend Setup (Flutter)

```bash
cd frontend

# Fetch dependencies
flutter pub get

# Run on your target platform
flutter run -d windows      # Windows Desktop
flutter run -d chrome       # Web Browser
flutter run -d android      # Android Device / Emulator
flutter run -d macos        # macOS Desktop
flutter run -d linux        # Linux Desktop
```

---

### 3. One-Click Windows Desktop App (with SQLite)

To launch the native Windows desktop application and local SQLite backend in one click:

```bash
# Double-click or run from terminal:
.\run_windows.bat
```

This script automatically:
1. Verifies the Python virtual environment.
2. Applies any pending SQLite database migrations (`alembic upgrade head`).
3. Starts the local FastAPI server in the background on port `8000`.
4. Launches the native release `anitrack.exe` (`frontend/build/windows/x64/runner/Release/anitrack.exe`).
5. Shuts down the background service cleanly when you exit.

---

### 4. Docker Deployment (Full Stack with PostgreSQL)

To launch the full production stack with PostgreSQL 16 and FastAPI:

```bash
# Launch PostgreSQL and FastAPI containers
docker compose up -d --build

# View container logs
docker compose logs -f backend
```

---

## 🗄️ Database: SQLite ⇄ PostgreSQL Switching

The database configuration in `backend/app/config.py` and `alembic/env.py` is **100% dialect-agnostic**.

To switch from SQLite to PostgreSQL:
1. Open `backend/.env` (or set the environment variable).
2. Change `DATABASE_URL`:
   ```env
   # Development (Default):
   DATABASE_URL=sqlite+aiosqlite:///./anitrack.db

   # Production (PostgreSQL):
   DATABASE_URL=postgresql+asyncpg://anitrack:anitrack_password@localhost:5432/anitrack
   ```
3. Run migrations:
   ```bash
   alembic upgrade head
   ```

No model code, queries, or application logic require modification.

---

## 📡 API Reference Overview

| Module | Method | Endpoint | Description | Auth Required |
|---|---|---|---|---|
| **Health** | `GET` | `/health` | Server and scheduler status | No |
| **Auth** | `POST` | `/api/v1/auth/register` | Register new user account | No |
| **Auth** | `POST` | `/api/v1/auth/login` | Login and obtain JWT tokens | No |
| **Auth** | `POST` | `/api/v1/auth/refresh` | Rotate refresh token | Yes (Refresh) |
| **Auth** | `GET` | `/api/v1/auth/me` | Current authenticated user profile | Yes (Bearer) |
| **Anime** | `GET` | `/api/v1/anime/trending` | Top 20 trending anime | No |
| **Anime** | `GET` | `/api/v1/anime/seasonal` | Current season popular anime | No |
| **Anime** | `GET` | `/api/v1/anime/search` | Search by query, genres, format, status | No |
| **Anime** | `GET` | `/api/v1/anime/{id}` | Full anime details with cast & episodes | No |
| **Watchlist** | `GET` | `/api/v1/watchlist` | User's watchlist with filter by status | Yes (Bearer) |
| **Watchlist** | `POST` | `/api/v1/watchlist` | Add or update anime in watchlist | Yes (Bearer) |
| **Watchlist** | `PATCH` | `/api/v1/watchlist/{id}/progress` | Quick increment episode count (+1) | Yes (Bearer) |
| **Watchlist** | `GET` | `/api/v1/watchlist/stats` | Aggregated user statistics | Yes (Bearer) |
| **Admin** | `GET` | `/api/v1/admin/dashboard` | System metrics & external API health | Yes (Admin) |
| **Admin** | `POST` | `/api/v1/admin/anime` | Create custom anime entry | Yes (Admin) |
| **Admin** | `POST` | `/api/v1/admin/anime/import` | Import anime by AniList ID | Yes (Admin) |
| **Admin** | `POST` | `/api/v1/admin/sync/trigger` | Trigger immediate background sync | Yes (Admin) |
| **Admin** | `GET` | `/api/v1/admin/sync/logs` | View recent sync audit logs | Yes (Admin) |

---

## Deployment Guides

AniTrack is preconfigured for one-click cloud deployment:

- **Railway Backend Deployment**: [docs/RAILWAY_DEPLOYMENT.md](file:///i:/Antigravity%20Projects/AniList/docs/RAILWAY_DEPLOYMENT.md) — FastAPI API, managed PostgreSQL 16, Redis, and Alembic migrations.
- **Netlify Frontend Deployment**: [docs/NETLIFY_DEPLOYMENT.md](file:///i:/Antigravity%20Projects/AniList/docs/NETLIFY_DEPLOYMENT.md) — Enterprise Admin Web (`admin-web/`) and Flutter Web Client (`frontend/`) with SPA routing.
- **Flutter Web Production**: [docs/FLUTTER_WEB_DEPLOYMENT.md](file:///i:/Antigravity%20Projects/AniList/docs/FLUTTER_WEB_DEPLOYMENT.md) — Web assembly, CanvasKit, and PWA options.
- **Scaling & Operations**: [docs/SCALING_AND_OPERATIONS.md](file:///i:/Antigravity%20Projects/AniList/docs/SCALING_AND_OPERATIONS.md) — Read replicas, Redis caching, and zero-egress R2 media storage.

---

## 🧪 Testing & Verification

Run the comprehensive test suites:

```bash
# Backend pytest test suite (8 tests)
cd backend
pytest tests

# Frontend static analysis (0 issues)
cd frontend
flutter analyze

# Frontend unit & widget test suite (4 tests)
cd frontend
flutter test
```

---

## 📁 Project Structure

```
AniList/
├── backend/
│   ├── alembic/              # Database schema migrations
│   ├── app/
│   │   ├── api/              # REST route handlers (auth, anime, watchlist, admin)
│   │   ├── auth/             # JWT security, bcrypt passwords, dependencies
│   │   ├── config.py         # Application settings & environment variables
│   │   ├── db/               # Async engine & session management
│   │   ├── models/           # 14 SQLAlchemy ORM models
│   │   ├── schemas/          # Pydantic v2 validation models
│   │   ├── services/         # Business logic (Anime, Search, Watchlist, Admin)
│   │   └── services/sync/    # AniList GraphQL & Jikan REST client adapters
│   ├── tests/                # Pytest test suite
│   ├── Dockerfile            # Container definition
│   └── requirements.txt      # Python dependencies
├── frontend/
│   ├── lib/
│   │   ├── core/             # Theme, router (GoRouter), constants, Dio provider
│   │   ├── features/
│   │   │   ├── admin/        # Admin dashboard, custom anime form, import UI
│   │   │   ├── anime_detail/ # Parallax banner, cast, episodes, streaming links
│   │   │   ├── auth/         # Login, register, token management
│   │   │   ├── discover/     # Trending & Seasonal carousels
│   │   │   ├── profile/      # User profile, statistics, admin entry point
│   │   │   ├── search/       # Debounced search & multi-category filter modal
│   │   │   └── watchlist/    # Watchlist tab view with quick +1 increment
│   │   ├── shared/           # Reusable widgets (cards, score badges, shimmer)
│   │   └── main.dart         # Hive init, desktop mouse scroll, app entry
│   └── test/                 # Flutter widget & unit test suite
├── docker-compose.yml        # PostgreSQL 16 + FastAPI orchestration
└── README.md                 # Complete project documentation
```

---

## License

**Proprietary Commercial Software — All Rights Reserved.**

Copyright (c) 2026 AniTrack. This project is **not** licensed under the MIT License or any open-source license. AniTrack is developed as a commercial application; unauthorized copying, modification, distribution, sublicensing, or commercial use of this codebase or its assets without express written permission from the copyright holder is strictly prohibited.

Third-party open-source package attributions remain listed in [LICENSES.md](LICENSES.md).
