# AniTrack Scaling, Operations & Deployment Guide

This guide documents what has already been automated in the repository and the exact manual steps required for **local Windows development**, **Docker multi-worker deployment**, and **millions-of-users cloud scaling**.

---

## Architecture Implemented in Codebase

1. **Application & Concurrency (`backend/app/`)**
   - Non-blocking password hashing (`asyncio.to_thread`) via `hash_password_async` / `verify_password_async` in `backend/app/auth/password.py`.
   - Distributed caching, singleflight stampede locks, and sliding-window rate limiting in `backend/app/core/cache.py` & `backend/app/core/rate_limit.py` (uses Redis via `REDIS_URL`, with automatic process-local fallback for local dev).
   - Cached user auth projection in `backend/app/dependencies.py` with automatic eviction on user mutations.
   - Lock-free sync timestamps via `after_flush` / `after_commit` hooks in `backend/app/services/sync_version_service.py`.
   - Pure ASGI logging & correlation middleware (`backend/app/middleware/request_logging.py`), `GZipMiddleware`, and Prometheus `/metrics` (`backend/app/core/metrics.py`).
   - Pooled HTTP/2-capable upstream clients + circuit breakers (`backend/app/services/sync/http_pool.py`).
2. **Database & API Throughput**
   - Tuned PostgreSQL connection pooling (`DB_POOL_SIZE`, `DB_MAX_OVERFLOW`, `DB_POOL_RECYCLE`, `pool_pre_ping=True`), optional read-replica routing (`DATABASE_READ_URL` / `get_read_db`), and SQLite WAL mode pragmas (`backend/app/db/database.py`).
   - Aggregated `GET /api/v1/anime/discover-bundle`, `Cache-Control` + `ETag` headers, non-blocking IMDb enrichment, bounded pagination on `/watchlist` & `/community/posts/{post_id}`, and async telemetry buffering (`ANALYTICS_ASYNC_BUFFER`).
   - Composite B-tree indexes + PostgreSQL `pg_trgm` GIN indexes in Alembic migration `backend/alembic/versions/g1e7a2b9c4d1_add_scale_composite_and_search_indexes.py`.
3. **Multi-Service & Client Optimizations**
   - Standalone scheduler entrypoint `backend/worker.py` (isolates sync jobs from API workers).
   - Multi-worker stack (`postgres`, `redis`, 4-worker `backend`, `worker`, Nginx `gateway`) in `docker-compose.yml` & `infra/nginx.conf`.
   - Flutter optimizations: bundled Discover cold start (`discoverBundleProvider` + lazy `CustomScrollView` slivers), parallel Hive box startup, in-memory token caching in `TokenStorage`, shared refresh/retry `Dio` client, 180s foreground sync cadence, and optional blur toggle in `GlassContainer` / `GlassCard`.

---

## 1. Local Development (Windows / SQLite)

The local Python virtual environment (`backend/.venv`) and SQLite database work without Redis or Postgres.

### Manual Steps When Pulling Changes Locally
```powershell
# 1. Install/update backend dependencies
cd "i:\Antigravity Projects\AniList\backend"
.\.venv\Scripts\pip.exe install -r requirements.txt

# 2. Apply pending Alembic database migrations
.\.venv\Scripts\python.exe -m alembic upgrade head
```

### Optional Local `.env` Overrides (`backend/.env`)
Copy from `backend/.env.example` if you do not already have `backend/.env`:
```ini
APP_ENV=development
DEBUG=True
RATE_LIMIT_ENABLED=True
# Set to False only during intensive local manual login/OTP testing:
# AUTH_RATE_LIMIT_PER_MIN=12
```

### Launching Locally
Run `run_windows.bat` from the repository root, or start the backend manually:
```powershell
cd "i:\Antigravity Projects\AniList\backend"
.\.venv\Scripts\uvicorn.exe app.main:app --host 127.0.0.1 --port 8000 --reload
```
If rebuilding Flutter after code edits:
```powershell
cd "i:\Antigravity Projects\AniList\frontend"
flutter pub get
flutter run -d windows
```

---

## 2. Docker Production Stack (Multi-Worker + Redis + Nginx)

`docker-compose.yml` runs 5 coordinated services:
- **`postgres`**: PostgreSQL 16 primary database
- **`redis`**: Redis 7 (distributed cache, sync versions, rate limiting)
- **`backend`**: FastAPI with 4 Uvicorn workers (`ENABLE_IN_PROCESS_SCHEDULER=false`, `ANALYTICS_ASYNC_BUFFER=true`)
- **`worker`**: Dedicated background sync worker running `python worker.py`
- **`gateway`**: Nginx (`infra/nginx.conf`) on port `8080` with gzip, micro-caching (`60s` on public catalog routes), media caching (`30d`), WebSocket upgrade, and internal-only `/metrics` restriction

### Required Pre-Launch Manual Configuration
Create a `.env` file alongside `docker-compose.yml` (never commit `.env` to Git):
```ini
POSTGRES_USER=anitrack
POSTGRES_PASSWORD=replace-with-strong-db-password
POSTGRES_DB=anitrack
SECRET_KEY=replace-with-random-64-char-production-secret
APP_ENV=production
DEBUG=False
# Optional CDN & Read Replica:
# DATABASE_READ_URL=postgresql+asyncpg://anitrack:password@pg-replica:5432/anitrack
# MEDIA_CDN_BASE_URL=https://cdn.yourdomain.com
```
Generate a secure `SECRET_KEY`:
```powershell
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

### Start / Upgrade Stack
```powershell
cd "i:\Antigravity Projects\AniList"
docker compose up -d --build
```
Verify services and health:
```powershell
docker compose ps
curl http://localhost:8080/health
```

---

## 3. Cloud Checklist for 100K → 1M+ Users

Perform these external infrastructure steps in your cloud environment as traffic grows:

1. **TLS / HTTPS & Edge CDN (Cloudflare / ALB / CloudFront)**
   - Terminate HTTPS at your load balancer or CDN edge in front of `gateway` (`infra/nginx.conf`).
   - Update `CORS_ORIGINS` and Flutter `AppConstants.apiBaseUrl` to your production HTTPS domain.
   - Public routes (`/api/v1/anime/discover-bundle`, `/trending`, `/seasonal`, `/featured`, `/schedule`, `/genres`, `/tags`, `/top-by-year`) emit `Cache-Control: public, max-age=60, stale-while-revalidate=300` and `ETag` for CDN edge offloading.
2. **PostgreSQL Read Replica + PgBouncer**
   - Provision at least one Postgres read replica and set `DATABASE_READ_URL` in environment config (`get_read_db` routes catalog, watchlist, community detail, and analytics reads automatically).
   - Place **PgBouncer** (transaction pooling) in front of Postgres when scaling past 20+ backend containers; keep SQLAlchemy `DB_POOL_SIZE` modest (`10–20` per pod).
   - Verify production Postgres extension/trigram indexes applied cleanly (`psql -c "\dx pg_trgm"`).
3. **Object Storage + CDN for Uploads**
   - Back `/app/media` with shared object storage (S3 / Cloudflare R2 / GCS + CDN) instead of local container disk so uploaded community images remain available across stateless replicas.
   - Set `MEDIA_CDN_BASE_URL=https://cdn.yourdomain.com` so `POST /api/v1/uploads/images` returns CDN URLs directly.
4. **Monitoring & Load Testing**
   - Scrape `http://backend:8000/metrics` from Prometheus inside your VPC (`infra/nginx.conf` blocks public `/metrics` requests).
   - Track `anitrack_http_requests_in_flight`, `anitrack_http_requests_total`, `anitrack_http_request_duration_ms_sum`, and `anitrack_cache_events_total` (Redis hit ratio).
   - Run k6 / Locust load tests against `GET /api/v1/anime/discover-bundle`, `GET /api/v1/search`, and `POST /api/v1/auth/login` before traffic spikes.

---

## 4. Verification Commands

```powershell
# Backend test suite
cd "i:\Antigravity Projects\AniList\backend"
.\.venv\Scripts\python.exe -m pytest -q

# Verify unified Alembic migration head
.\.venv\Scripts\python.exe -m alembic heads

# Frontend static analysis & full test suite
cd "i:\Antigravity Projects\AniList\frontend"
flutter analyze
flutter test
```
