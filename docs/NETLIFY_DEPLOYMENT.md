# AniTrack Netlify Frontend Deployment Guide

This guide covers deploying the **AniTrack Enterprise Admin Web (`admin-web/`)** and **AniTrack Flutter Web Client (`frontend/`)** to [Netlify](https://www.netlify.com).

---

## Architecture Overview

AniTrack includes two frontend web applications:

| Application | Technology | Directory | Netlify Build Command | Netlify Publish Directory |
| :--- | :--- | :--- | :--- | :--- |
| **Enterprise Admin Web** | React 18 + Vite + Tailwind | `admin-web/` | `npm run build` | `dist` *(with `base = "admin-web"`)* |
| **Flutter Web Client** | Flutter 3.24+ (CanvasKit/Skwasm) | `frontend/` | `bash scripts/netlify_build.sh` | `build/web` *(with `base = "frontend"`)* |

Both frontends run as Single Page Applications (SPAs) and communicate with the AniTrack FastAPI backend running on Railway (or another cloud host).

---

## 1. Deploying Admin Web (`admin-web/`) to Netlify

### Step 1: Connect Repository to Netlify
1. Log into your [Netlify Dashboard](https://app.netlify.com).
2. Click **Add new site** -> **Import an existing project**.
3. Select your Git provider (GitHub / GitLab / Bitbucket) and choose your AniTrack repository.

---

### Step 2: Configure Build Settings
Under the **Build settings** section, specify:

| Setting | Value | Explanation |
| :--- | :--- | :--- |
| **Base directory** | `admin-web` | Tells Netlify to run inside the `admin-web` subfolder |
| **Build command** | `npm run build` | Executes TypeScript compile and Vite production bundling |
| **Publish directory** | `dist` *(or `admin-web/dist`)* | Location of the generated static HTML, JS, and CSS |

> [!NOTE]
> If you leave **Base directory** blank (repository root), Netlify will automatically detect the root [netlify.toml](file:///i:/Antigravity%20Projects/AniList/netlify.toml) which preconfigures `base = "admin-web"` and `publish = "dist"` (relative to `base`).

---

### Step 3: Configure Environment Variables
Go to **Site configuration** -> **Environment variables** and add:

| Variable | Example Value | Description |
| :--- | :--- | :--- |
| `VITE_API_BASE_URL` | `https://anitrack-backend-production.up.railway.app/api/v1` | Full public URL to your Railway backend API prefix |
| `VITE_BASE_PATH` | `/` | Base URL path (defaults to `/` for root domain hosting) |

> [!IMPORTANT]
> Do NOT include a trailing slash on `VITE_API_BASE_URL`. Ensure it ends with `/api/v1`.

---

### Step 4: Deploy and Verify
1. Click **Deploy site**.
2. Once the build completes (typically ~30-45 seconds), Netlify assigns a URL (e.g. `https://anitrack-admin.netlify.app`).
3. Open the URL in your browser:
   - The login page should render cleanly.
   - Sign in with the `super_admin` account created on Railway (`python -m scripts.create_admin ...`).
   - Verify that data grids, media previews, and statistics load from your Railway backend.

---

## 2. Deploying Flutter Web Client (`frontend/`) to Netlify

If you wish to deploy the public anime tracking web app on Netlify:

### Option A: Local Build and Direct Deployment
1. Build the Flutter web application targeting your Railway backend:
   ```powershell
   cd "frontend"
   flutter build web --release --no-wasm-dry-run `
     --dart-define=ANITRACK_API_BASE_URL=https://anitrack-backend-production.up.railway.app/api/v1 `
     --dart-define=ANITRACK_WS_BASE_URL=wss://anitrack-backend-production.up.railway.app
   ```
2. Deploy the generated folder to Netlify using the Netlify CLI:
   ```bash
   npx netlify-cli deploy --dir=frontend/build/web --prod
   ```

### Option B: Netlify Automated CI Build
1. Create a secondary site on Netlify pointing to the same repository.
2. In **Site configuration** -> **Build & deploy**:
   - **Base directory**: `frontend`
   - **Build command**: `bash scripts/netlify_build.sh` *(automatically detected from [frontend/netlify.toml](file:///i:/Antigravity%20Projects/AniList/frontend/netlify.toml))*
   - **Publish directory**: `build/web` *(relative to `frontend/`)*
3. Go to **Site configuration** -> **Environment variables** and add:
   - `ANITRACK_API_BASE_URL` = `https://anitrack-backend-production.up.railway.app/api/v1`
   - `ANITRACK_WS_BASE_URL` = `wss://anitrack-backend-production.up.railway.app`
4. [frontend/scripts/netlify_build.sh](file:///i:/Antigravity%20Projects/AniList/frontend/scripts/netlify_build.sh) automatically installs and caches the Flutter `stable` SDK inside the Netlify build container before running `flutter build web --release`.

---

## 3. Single Page Application (SPA) Routing & 404 Prevention

In Single Page Applications using client-side routing (React Router, GoRouter), refreshing a deep link like `/audit` or `/catalog` will result in a Netlify 404 error unless an explicit redirect rule is in place.

AniTrack includes preconfigured redirect rules for both web apps:

1. **[admin-web/public/_redirects](file:///i:/Antigravity%20Projects/AniList/admin-web/public/_redirects)** and **[frontend/web/_redirects](file:///i:/Antigravity%20Projects/AniList/frontend/web/_redirects)**:
   ```text
   /* /index.html 200
   ```
   *Vite and `flutter build web` automatically copy `_redirects` into `dist/` and `build/web/` on every build.*

2. **[admin-web/netlify.toml](file:///i:/Antigravity%20Projects/AniList/admin-web/netlify.toml)**, **[frontend/netlify.toml](file:///i:/Antigravity%20Projects/AniList/frontend/netlify.toml)**, and root **[netlify.toml](file:///i:/Antigravity%20Projects/AniList/netlify.toml)**:
   ```toml
   [[redirects]]
     from = "/*"
     to = "/index.html"
     status = 200
   ```

---

## 4. Security Headers Configuration

The included [admin-web/netlify.toml](file:///i:/Antigravity%20Projects/AniList/admin-web/netlify.toml) automatically sets enterprise-grade security headers on every response:

```toml
[[headers]]
  for = "/*"
  [headers.values]
    X-Frame-Options = "DENY"
    X-Content-Type-Options = "nosniff"
    Referrer-Policy = "strict-origin-when-cross-origin"
```

---

## 5. Troubleshooting & FAQ

### Issue 1: `Unable to connect to AniTrack server / Network Error`
- **Cause**: The frontend is attempting to call `http://localhost:8000` because `VITE_API_BASE_URL` was not set during build time.
- **Solution**:
  1. Open Netlify Dashboard -> Your Site -> **Site configuration** -> **Environment variables**.
  2. Verify that `VITE_API_BASE_URL` is set to `https://your-railway-domain.up.railway.app/api/v1`.
  3. Go to **Deploys** -> **Trigger deploy** -> **Clear cache and deploy site**. *(Vite inlines environment variables during build time, so a rebuild is required after setting the variable).*

---

### Issue 2: `CORS policy: No 'Access-Control-Allow-Origin' header`
- **Cause**: The Railway backend is rejecting requests from the Netlify domain.
- **Solution**:
  1. Open Railway Dashboard -> `anitrack-backend` -> **Variables**.
  2. Add your Netlify domain to `CORS_ORIGINS`:
     ```ini
     CORS_ORIGINS=https://your-site.netlify.app
     ```
  3. Railway will redeploy with the updated CORS policy within seconds.

---

### Issue 3: Page refresh displays 404 Not Found
- **Cause**: Missing SPA redirect rule.
- **Status in AniTrack**: **Resolved**. The project includes both `admin-web/public/_redirects` and `admin-web/netlify.toml` with `/* /index.html 200` rules to ensure all client routes load seamlessly.
