# AniTrack Flutter Web Deployment & Operations Guide

This guide provides end-to-end instructions for building, deploying, and maintaining the **AniTrack** Flutter Web application in production, accompanied by an exhaustive troubleshooting manual for handling common runtime, network, and hosting errors.

---

## 1. Prerequisites & Build Configuration

### Prerequisites
- **Flutter SDK**: 3.22.0 or newer with Web enabled (`flutter config --enable-web`).
- **Target Backend**: A deployed AniTrack FastAPI backend instance (with HTTPS/TLS).

### Environment Injection (`--dart-define`)
The Flutter web frontend dynamically reads its endpoints at compile time via `String.fromEnvironment` in [`frontend/lib/core/constants/app_constants.dart`](file:///i:/Antigravity%20Projects/AniList/frontend/lib/core/constants/app_constants.dart#L6-L13):

| Variable | Description | Example Production Value |
| :--- | :--- | :--- |
| `ANITRACK_API_BASE_URL` | Base REST API URL | `https://api.yourdomain.com/api/v1` |
| `ANITRACK_WS_BASE_URL` | Base WebSocket URL | `wss://api.yourdomain.com` |

---

## 2. Production Build Commands

Run the following commands inside `frontend/`:

```powershell
cd "i:\Antigravity Projects\AniList\frontend"

# 1. Clean workspace to prevent stale service worker hashes
flutter clean
flutter pub get

# 2. Compile optimized production Web bundle
flutter build web --release --no-wasm-dry-run `
  --dart-define=ANITRACK_API_BASE_URL=https://api.yourdomain.com/api/v1 `
  --dart-define=ANITRACK_WS_BASE_URL=wss://api.yourdomain.com
```

### Build Flags Explained:
- **CanvasKit (default in Flutter 3.29+)**: Flutter Web automatically compiles with CanvasKit (and optional `--wasm` Skwasm support) for high-performance rendering of glassmorphism backdrops, backdrop blur (`BackdropFilter`), and dynamic pill notification spring animations. *(Note: `--web-renderer` was removed in Flutter 3.29+ and should not be passed).*
- `--base-href "/"`: Sets the root URL. If deploying under a subpath (such as `https://domain.com/app/`), append `--base-href "/app/"`.
- **Output Artifacts**: Stored in `frontend/build/web/` (`index.html`, `main.dart.js`, `flutter.js`, `flutter_service_worker.js`, `assets/`, `canvaskit/`).

---

## 3. Platform Deployment Options

### Option A: Cloudflare Pages (Recommended Free Edge CDN)

1. In the **Cloudflare Dashboard**, navigate to **Workers & Pages** → **Create Application** → **Pages** → **Connect to Git**.
2. Configure build settings:
   - **Framework Preset**: `None`
   - **Build command**: `cd frontend && flutter build web --release --no-wasm-dry-run`
   - **Build output directory**: `frontend/build/web`
3. **Single Page Application (SPA) Routing**:
   [frontend/web/_redirects](file:///i:/Antigravity%20Projects/AniList/frontend/web/_redirects) is already included in the repository (and copies to `build/web/_redirects` automatically):
   ```text
   /*    /index.html   200
   ```
   *This ensures refreshing on routes like `/anime/1234` or `/profile` routes to Flutter instead of throwing 404.*

---

### Option B: Vercel

1. Create a `frontend/vercel.json` file:
   ```json
   {
     "outputDirectory": "build/web",
     "cleanUrls": true,
     "rewrites": [
       { "source": "/(.*)", "destination": "/index.html" }
     ],
     "headers": [
       {
         "source": "/flutter_service_worker.js",
         "headers": [
           { "key": "Cache-Control", "value": "no-cache, no-store, must-revalidate" }
         ]
       },
       {
         "source": "/index.html",
         "headers": [
           { "key": "Cache-Control", "value": "no-cache, no-store, must-revalidate" }
         ]
       },
       {
         "source": "/assets/(.*)",
         "headers": [
           { "key": "Cache-Control", "value": "public, max-age=31536000, immutable" }
         ]
       }
     ]
   }
   ```
2. Deploy via CLI or Git:
   ```powershell
   cd "i:\Antigravity Projects\AniList\frontend"
   vercel --prod
   ```

---

### Option C: Firebase Hosting

1. Install Firebase CLI and initialize inside `frontend/`:
   ```powershell
   npm install -g firebase-tools
   firebase login
   firebase init hosting
   ```
2. Select:
   - Public directory: `build/web`
   - Configure as single-page app: `Yes` (automatically creates `firebase.json` rewrite to `/index.html`)
   - Set up automatic builds: `No` (or `Yes` if using GitHub Actions)
3. Deploy:
   ```powershell
   flutter build web --release --no-wasm-dry-run
   firebase deploy --only hosting
   ```

---

### Option D: Docker & Self-Hosted Nginx (Unified Full-Stack)

To host the web app in your existing Docker stack alongside the FastAPI backend:

#### 1. Create `frontend/Dockerfile.web`:
```dockerfile
# Stage 1: Build Web App
FROM ghcr.io/cirruslabs/flutter:stable AS builder
WORKDIR /app
COPY pubspec.* ./
RUN flutter pub get
COPY . .
ARG API_URL=https://api.yourdomain.com/api/v1
ARG WS_URL=wss://api.yourdomain.com
RUN flutter build web --release --no-wasm-dry-run \
    --dart-define=ANITRACK_API_BASE_URL=${API_URL} \
    --dart-define=ANITRACK_WS_BASE_URL=${WS_URL}

# Stage 2: Serve via Nginx
FROM nginx:1.27-alpine
COPY --from=builder /app/build/web /usr/share/nginx/html
COPY nginx.web.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
```

#### 2. Create `frontend/nginx.web.conf`:
```nginx
server {
    listen 80;
    server_name _;
    root /usr/share/nginx/html;
    index index.html;

    # Gzip Compression
    gzip on;
    gzip_vary on;
    gzip_min_length 512;
    gzip_types application/javascript text/css application/wasm text/plain application/json image/svg+xml;

    # Static assets cache (30 days)
    location ~* \.(?:wasm|js|css|png|jpg|jpeg|gif|ico|svg|woff2)$ {
        expires 30d;
        add_header Cache-Control "public, immutable";
    }

    # Disable caching for index and service worker
    location ~* (?:index\.html|flutter_service_worker\.js)$ {
        expires -1;
        add_header Cache-Control "no-cache, no-store, must-revalidate";
    }

    # Single Page App rewrite: send all routes to index.html
    location / {
        try_files $uri $uri/ /index.html;
    }
}
```

---

## 4. Comprehensive Troubleshooting & Error Handling

### 🔴 Error 1: 404 Not Found on Page Refresh / Deep Linking
- **Symptoms**: Loading `https://app.yourdomain.com/` works fine, but refreshing on `https://app.yourdomain.com/anime/1535` or sharing a direct link returns `404 Not Found` or Nginx default error page.
- **Root Cause**: The static web server looks for a physical directory named `/anime/1535/index.html` on disk. In a Flutter Single Page Application, client routes exist only in JavaScript / `go_router`.
- **Resolution**:
  - **Nginx**: Add `try_files $uri $uri/ /index.html;` in the `location /` block.
  - **Cloudflare / Netlify**: Add `/* /index.html 200` to `_redirects`.
  - **Vercel**: Add rewrite `{ "source": "/(.*)", "destination": "/index.html" }` in `vercel.json`.
  - **Firebase**: Ensure `"rewrites": [ { "source": "**", "destination": "/index.html" } ]` is in `firebase.json`.

---

### 🔴 Error 2: CORS Blocked (`XMLHttpRequest cannot load...`)
- **Symptoms**: Browser console shows:
  ```text
  Access to XMLHttpRequest at 'https://api.yourdomain.com/api/v1/anime/trending' from origin
  'https://app.yourdomain.com' has been blocked by CORS policy: No 'Access-Control-Allow-Origin' header is present.
  ```
- **Root Cause**: The FastAPI backend rejects cross-origin requests from the web frontend's domain.
- **Resolution**:
  1. Open `backend/.env` (or Docker environment).
  2. Add the exact web frontend domain (protocol + domain, **no trailing slash**) to `CORS_ORIGINS`:
     ```ini
     CORS_ORIGINS=["https://app.yourdomain.com", "http://localhost:3000"]
     ```
  3. Restart the FastAPI backend service:
     ```powershell
     docker compose restart backend
     ```
  > [!TIP]
  > When serving both Frontend and Backend on the same domain (e.g. `domain.com` for web and `domain.com/api/v1` for backend) via Nginx, CORS is completely bypassed because requests are same-origin.

---

### 🔴 Error 3: Mixed Content Security Error (`Blocked loading mixed active content`)
- **Symptoms**: The web app loads over HTTPS, but all API calls immediately fail:
  ```text
  Mixed Content: The page at 'https://app.yourdomain.com' was loaded over HTTPS, but requested an
  insecure XMLHttpRequest endpoint 'http://api.yourdomain.com/api/v1/...'. This request has been blocked.
  ```
- **Root Cause**: Modern browsers forbid HTTPS pages from initiating non-HTTPS (`http://` or `ws://`) network requests.
- **Resolution**:
  1. Terminate SSL/TLS on your backend domain with Let's Encrypt or Cloudflare.
  2. Rebuild the Flutter web app ensuring `https://` and `wss://` are explicitly provided:
     ```powershell
     flutter build web --release --no-wasm-dry-run `
       --dart-define=ANITRACK_API_BASE_URL=https://api.yourdomain.com/api/v1 `
       --dart-define=ANITRACK_WS_BASE_URL=wss://api.yourdomain.com
     ```

---

### 🔴 Error 4: Blank Screen / CanvasKit WASM Load Failure
- **Symptoms**: The screen stays grey/blank or shows a loading spinner forever. Browser console logs:
  ```text
  Failed to fetch https://unpkg.com/canvaskit-wasm@.../canvaskit.wasm
  Uncaught (in promise) Error: Failed to load CanvasKit
  ```
- **Root Cause**: Corporate firewalls, strict Content Security Policies (CSP), or CDN blocks preventing downloads from third-party CanvasKit CDN URLs.
- **Resolution**:
  - Flutter builds include CanvasKit assets under `build/web/canvaskit/`. You can bundle and serve CanvasKit locally using `--no-web-resources-cdn` (or ensure your CSP allows `https://www.gstatic.com/flutter-canvaskit/`):
    ```powershell
    flutter build web --release --no-web-resources-cdn
    ```
  - Ensure your web server includes correct MIME type for WASM in `nginx.conf`:
    ```nginx
    types {
        application/wasm wasm;
    }
    ```

---

### 🔴 Error 5: Stale Code After Deployment (Service Worker Caching)
- **Symptoms**: You deploy an update, but users continue seeing the old version unless they perform a hard refresh (`Ctrl + F5`) or clear browser site data.
- **Root Cause**: `flutter_service_worker.js` caches `main.dart.js` aggressively in CacheStorage.
- **Resolution**:
  1. Configure `Cache-Control: no-cache, no-store, must-revalidate` for `flutter_service_worker.js` and `index.html` on your web server / CDN.
  2. Alternatively, bypass the service worker altogether if you want instant deploys:
     ```powershell
     flutter build web --release --pwa-strategy=none
     ```

---

### 🔴 Error 6: Base Href Mismatch (Subpath Deployment)
- **Symptoms**: Blank white screen. Browser console logs:
  ```text
  GET https://domain.com/main.dart.js net::ERR_ABORTED 404
  ```
- **Root Cause**: The app is hosted at `https://domain.com/anitrack/`, but `<base href="/">` expects scripts at the server root.
- **Resolution**:
  Build with the subpath specified in `--base-href`:
  ```powershell
  flutter build web --release --base-href "/anitrack/"
  ```

---

### 🔴 Error 7: WebSocket Connection Fails / Immediate Disconnect (`1006`)
- **Symptoms**: Live notifications, airing sync, or chat features fail to connect; console shows `WebSocket connection to 'wss://...' failed`.
- **Root Cause**: Reverse proxy (Nginx / Cloudflare) did not forward HTTP Upgrade headers or timed out idle connections.
- **Resolution**:
  In your Nginx config proxying the backend:
  ```nginx
  location /ws {
      proxy_pass http://backend_api;
      proxy_http_version 1.1;
      proxy_set_header Upgrade $http_upgrade;
      proxy_set_header Connection "upgrade";
      proxy_read_timeout 86400s;
      proxy_send_timeout 86400s;
  }
  ```

---

## 5. Post-Deployment Verification Checklist

Once deployed, run this quick 5-point verification in your browser:
- [ ] **Initial Load**: Open `https://app.yourdomain.com` in Incognito. Discover bundle and trending cards should load immediately without CORS errors.
- [ ] **SPA Route Refresh**: Navigate to `/watchlist` or any anime detail page, then press **F5**. The page must reload smoothly without returning 404.
- [ ] **Dynamic Pill Notifications**: Trigger a refresh or action; verify the glassmorphic dynamic pill animates smoothly at the top of the viewport.
- [ ] **Authentication Persistence**: Sign in, close the tab, reopen `https://app.yourdomain.com`; user session should remain active (stored in browser local storage / Hive).
- [ ] **Console Cleanliness**: Press `F12` to open Developer Tools; verify zero unhandled exceptions, zero mixed content warnings, and zero font fetch failures.
