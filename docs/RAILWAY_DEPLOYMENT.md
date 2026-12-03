# AniTrack Railway Backend Deployment Guide

This guide walks you through deploying the **AniTrack FastAPI Backend**, **PostgreSQL**, and **Redis** stack to [Railway](https://railway.app) in under 5 minutes with zero manual Docker build hassles.

---

## Architecture on Railway

A complete production deployment on Railway consists of:
1. **PostgreSQL** (Railway Managed Plugin)
2. **Redis** (Railway Managed Plugin for caching, sync versions & rate limiting)
3. **AniTrack API** (FastAPI service with automatic Alembic migrations)
4. *(Optional)* **AniTrack Worker** (Dedicated background sync scheduler)

---

## 1. Quick Step-by-Step Setup

### Step 1: Create a Railway Project & Add Databases
1. Go to your [Railway Dashboard](https://railway.app/dashboard) and click **+ New Project**.
2. Click **Provision PostgreSQL**. Railway will automatically create a managed PostgreSQL 16 database.
3. In the same project canvas, click **+ New** -> **Database** -> **Add Redis**. Railway will create a managed Redis instance.

---

### Step 2: Deploy the Backend API
1. In the project canvas, click **+ New** -> **GitHub Repo** and select your AniTrack repository.
2. Click on the newly created service card, then go to **Settings**:
   - **Service Name**: `anitrack-backend`
   - **Root Directory**: Leave blank (repository root) or set to `backend`. Both setups are automatically supported via root [Dockerfile](file:///i:/Antigravity%20Projects/AniList/Dockerfile) and [backend/Dockerfile](file:///i:/Antigravity%20Projects/AniList/backend/Dockerfile).
3. Railway automatically detects [railway.json](file:///i:/Antigravity%20Projects/AniList/railway.json) and builds using Docker.

---

### Step 3: Configure Environment Variables
Click on the **Variables** tab of the `anitrack-backend` service and add the following:

| Variable | Recommended Railway Value | Description |
| :--- | :--- | :--- |
| `DATABASE_URL` | `${{Postgres.DATABASE_URL}}` | References Railway's managed Postgres instance (auto-converted to `asyncpg`) |
| `REDIS_URL` | `${{Redis.REDIS_URL}}` | References Railway's managed Redis instance |
| `APP_ENV` | `production` | Production environment flag |
| `DEBUG` | `False` | Disables debug logs & reloaders |
| `SECRET_KEY` | *(Generate a 64-char random string)* | Used for JWT signing (see below) |
| `CORS_ORIGINS` | `https://your-admin.netlify.app, https://your-app.netlify.app` | Authorized frontend web domains (comma-separated or JSON list) |
| `ENABLE_IN_PROCESS_SCHEDULER` | `true` | Run sync scheduler inside API container *(set `false` if using dedicated worker)* |
| `RUN_SCHEMA_CHECK_ON_STARTUP` | `false` | Migrations are applied via Alembic at boot (`alembic upgrade head`) |
| `ANALYTICS_ASYNC_BUFFER` | `true` | In-memory queue for non-blocking telemetry writes |
| `MEDIA_CDN_BASE_URL` | *(Optional)* | Public CDN/R2 URL (if omitted, automatically resolves `https://$RAILWAY_PUBLIC_DOMAIN` for `/media/` paths) |
| `TRUST_PRIVATE_PROXIES` | `true` *(auto on Railway)* | Trusts Railway's internal reverse-proxy `X-Forwarded-For` headers for accurate client IP rate limiting |

#### Generate a Strong `SECRET_KEY`:
Run this in PowerShell or terminal:
```powershell
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

---

### Step 4: Create Your Initial Super-Admin Account
A fresh Railway PostgreSQL database starts with zero users. After the first deploy completes and migrations finish, create your administrator account using Railway CLI (or a one-off Railway shell):
```bash
railway run python -m scripts.create_admin \
  --email admin@yourdomain.com \
  --username admin \
  --password "ReplaceWithStrongPassword123!" \
  --role super_admin
```

---

### Step 5: Persistent Media Storage Strategy

Container filesystems on cloud platforms like Railway are ephemeral by default. AniTrack provides two strategies for cached media assets (`/media/cached`):

> [!TIP]
> **Recommended: Cloudflare R2 (Zero Egress Costs)**
> Configure Cloudflare R2 directly in the Admin Control Plane (**Audit & Settings** -> **Cloudflare R2 & Storage**). All cached covers, banners, screenshots, and character avatars are written directly to your R2 bucket and served via your custom domain or R2 public URL. No local volume required.

> [!NOTE]
> **Alternative: Railway Persistent Volume**
> If you prefer local disk hosting:
> 1. In the Railway dashboard for `anitrack-backend`, go to **Settings** -> **Volumes**.
> 2. Click **+ Add Volume**.
> 3. Set the Mount Path to `/app/media`.
> 4. All locally cached media will persist across redeploys.

---

### Step 6: Generate a Public Domain & Verify
1. Go to **Settings** -> **Networking** -> Click **Generate Domain**.
2. Railway will assign a public domain like `https://anitrack-backend-production.up.railway.app`.
3. Verify the deployment:
   ```bash
   curl https://anitrack-backend-production.up.railway.app/health
   ```
   **Expected Response**:
   ```json
   {
     "status": "healthy",
     "app": "AniTrack",
     "environment": "production",
     "version": "0.1.0",
     "components": {
       "database": "reachable",
       "cache": "operational"
     }
   }
   ```
4. Access Swagger API documentation: `https://anitrack-backend-production.up.railway.app/docs`.

---

## 2. (Optional) Deploy Dedicated Background Worker

If you wish to separate background synchronization tasks (AniList, Kitsu, Jikan, IMDb) from client API traffic:

1. On the `anitrack-backend` service, click `...` -> **Duplicate Service**.
2. Rename the new service to `anitrack-worker`.
3. Go to **Settings** -> **Deploy**:
   - **Custom Start Command**: `python worker.py`
4. Go to **Variables**:
   - Remove `PORT` (workers do not serve HTTP traffic).
5. On the main `anitrack-backend` service, set:
   - `ENABLE_IN_PROCESS_SCHEDULER=false`

---

## 3. Connect Netlify Frontend to Railway Backend

When deploying **Admin Web** or **Flutter Web** to Netlify:

1. Copy your Railway backend URL (e.g. `https://anitrack-backend-production.up.railway.app`).
2. Add the backend URL to your Netlify site environment variables:
   - For **Admin Web**: `VITE_API_BASE_URL=https://anitrack-backend-production.up.railway.app/api/v1`
   - For **Flutter Web**: `ANITRACK_API_BASE_URL=https://anitrack-backend-production.up.railway.app/api/v1` and `ANITRACK_WS_BASE_URL=wss://anitrack-backend-production.up.railway.app`
3. In Railway `anitrack-backend` -> **Variables**, add your Netlify domain(s) to `CORS_ORIGINS`:
   ```ini
   CORS_ORIGINS=https://your-admin.netlify.app,https://your-app.netlify.app
   ```
4. See [docs/NETLIFY_DEPLOYMENT.md](file:///i:/Antigravity%20Projects/AniList/docs/NETLIFY_DEPLOYMENT.md) for full details.

---

## 4. Railway Troubleshooting & Common Issues

### Issue 1: `NoSuchModuleError: Can't load plugin: sqlalchemy.dialects:postgres`
- **Cause**: Railway's PostgreSQL environment variable defaults to `postgresql://` or `postgres://`, whereas SQLAlchemy async engine requires `postgresql+asyncpg://`.
- **Status in AniTrack**: **Resolved**. [backend/app/config.py](file:///i:/Antigravity%20Projects/AniList/backend/app/config.py) automatically intercepts `postgres://` or `postgresql://` and converts it to `postgresql+asyncpg://` at runtime.

---

### Issue 2: `Port binding error / Container failed to respond on $PORT`
- **Cause**: Railway dynamically injects an environment variable `$PORT` and terminates containers that fail to bind to `0.0.0.0:$PORT`.
- **Status in AniTrack**: **Resolved**. Both [Dockerfile](file:///i:/Antigravity%20Projects/AniList/Dockerfile) and [railway.json](file:///i:/Antigravity%20Projects/AniList/railway.json) bind with `--port ${PORT:-8000}`.

---

### Issue 3: `CORS policy: No 'Access-Control-Allow-Origin' header`
- **Cause**: The frontend web domain is missing from `CORS_ORIGINS`.
- **Solution**:
  1. Open Railway dashboard -> `anitrack-backend` -> **Variables**.
  2. Set `CORS_ORIGINS` to include your exact Netlify domain (no trailing slash):
     ```ini
     CORS_ORIGINS=https://your-site.netlify.app, https://your-custom-domain.com
     ```
  3. Redeploy the service.

---

### Issue 4: Database Migrations on Every Deploy
- **Status in AniTrack**: **Automated**. The start command executes `alembic upgrade head` immediately before launching Uvicorn. New table columns, composite indexes, and data structures are applied automatically on every push without manual shell intervention.

---

### Issue 5: Healthcheck Probe Failures
- The deployment is configured with a healthcheck path at `/health` and a 300-second deployment window (`healthcheckTimeout: 300` in [railway.json](file:///i:/Antigravity%20Projects/AniList/railway.json)) to allow database connection pool warm-up and Alembic migration completion before Railway routes traffic to the container.
