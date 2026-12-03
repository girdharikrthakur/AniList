# AniTrack Flutter Client — Complete API Integration & Backend Contract Audit

## 1. Network Architecture Overview

AniTrack interfaces with a high-performance Python FastAPI backend (`/api/v1`) using **Dio 5.8.0**. Networking is centralized through `dioProvider` in `frontend/lib/core/providers/dio_provider.dart`.

### Global Transport Configuration:
- **Base URL**: Configured dynamically via `AppConstants.apiBaseUrl` with fallback to `http://localhost:8000/api/v1` in local dev and environment-provided host in staging/production.
- **Connect Timeout**: `12,000ms` (12 seconds)
- **Receive Timeout**: `20,000ms` (20 seconds)
- **Default Headers**:
  ```http
  Content-Type: application/json
  Accept: application/json
  ```
- **Error Pipeline**: Standardized through `AppErrorFormatter`, transforming low-level `DioException` (connection timeouts, SSL handshake failures, DNS resolution errors, 4xx/5xx HTTP codes) into strongly-typed `FriendlyError` objects with contextual retry suggestions.

---

## 2. Authentication Interceptor & Token Lifecycle

**File**: `frontend/lib/core/providers/dio_provider.dart` (`AuthInterceptor`)

```mermaid
sequenceDiagram
    autonumber
    actor User as Flutter Client
    participant Dio as Dio HTTP Client
    participant Interceptor as AuthInterceptor
    participant API as FastAPI Backend (/api/v1)
    participant Storage as FlutterSecureStorage

    User->>Dio: Dispatches Authenticated Request (e.g. GET /watchlist)
    Dio->>Interceptor: onRequest()
    Interceptor->>Storage: Read jwt_access_token
    Storage-->>Interceptor: Return Bearer Token
    Interceptor->>API: HTTP GET /watchlist with Authorization: Bearer <Token>
    
    alt Token Valid (200 OK)
        API-->>Dio: 200 OK + JSON Payload
        Dio-->>User: Emits Data State
    else Token Expired (401 Unauthorized)
        API-->>Interceptor: 401 Unauthorized
        Note over Interceptor: Single-Flight Mutex Lock Acquired
        Interceptor->>Storage: Read jwt_refresh_token
        Storage-->>Interceptor: Return Refresh Token
        Interceptor->>API: POST /auth/refresh { "refresh_token": "..." }
        
        alt Refresh Successful (200 OK)
            API-->>Interceptor: 200 OK { access_token, refresh_token }
            Interceptor->>Storage: saveTokens(access_token, refresh_token)
            Note over Interceptor: Mutex Lock Released & Requests Unblocked
            Interceptor->>API: Retry Original Request with New Bearer Token
            API-->>Dio: 200 OK + Payload
            Dio-->>User: Emits Data State
        else Refresh Failed (401 / Invalid Refresh Token)
            API-->>Interceptor: 401 Unauthorized
            Interceptor->>Storage: clearTokens()
            Interceptor->>User: Dispatch sessionExpiredSignalProvider
            Note over User: Redirects to /auth/login with expired prompt
        end
    end
```

### Key Security & Concurrency Strengths:
1. **Single-Flight Concurrency Guard (`_refreshCompleter`)**: If multiple HTTP requests fail simultaneously with 401 while an access token expires, only **one** `/auth/refresh` request is dispatched. All subsequent requests await the same in-flight `Completer`, preventing race condition token invalidation.
2. **Infinite Loop Prevention**: Re-issued requests carry `retryOptions.extra['_retried_auth'] = true`. If the retry itself returns 401, the interceptor terminates immediately and triggers session cleanup.
3. **Dedicated Service Dio**: Refresh requests utilize an independent Dio instance that bypasses the interceptor chain, preventing recursive deadlocks.

---

## 3. Comprehensive Endpoint Contract Mapping

### 3.1 Authentication & User Endpoints

| Client Invocation | HTTP Method & Path | Backend Router & Function | Request Body / Params | Response Model | Contract Status |
| :--- | :--- | :--- | :--- | :--- | :---: |
| `AuthStateNotifier.login()` | `POST /auth/login` | `auth.py:login_user` | `UserLogin` (email, password) | `TokenResponse` | Verified |
| `AuthStateNotifier.register()`| `POST /auth/register` | `auth.py:register_user` | `UserRegister` (email, username, pwd) | `UserResponse` | Verified |
| `AuthStateNotifier.verifyOtp()`| `POST /auth/2fa/verify`| `auth.py:verify_2fa` | `Verify2FARequest` (code, session) | `TokenResponse` | Verified |
| `AuthInterceptor._tryRefreshToken()`| `POST /auth/refresh` | `auth.py:refresh_token` | `TokenRefresh` (refresh_token) | `TokenResponse` | Verified |
| `AuthStateNotifier.getCurrentUser()`| `GET /auth/me` | `auth.py:get_current_user_profile` | None | `UserResponse` | Verified |
| `UserPreferencesNotifier.syncWithServer()`| `GET /auth/preferences`| `auth.py:get_user_preferences` | None | `UserPreferencesResponse`| Verified |
| `UserPreferencesNotifier._pushToServer()`| `PATCH /auth/preferences`| `auth.py:update_user_preferences`| `UserPreferencesPatch` | `UserPreferencesResponse`| Verified |

---

### 3.2 Catalog & Anime Endpoints

| Client Invocation | HTTP Method & Path | Backend Router & Function | Request Body / Params | Response Model | Contract Status |
| :--- | :--- | :--- | :--- | :--- | :---: |
| `discoverBundleProvider` | `GET /anime/discover-bundle` | `anime.py:get_discover_bundle` | `filter_18_plus: bool` | `DiscoverBundleResponse` | Verified |
| `upcomingBundleProvider` | `GET /anime/upcoming` | `anime.py:get_upcoming_bundle` | `season: str, year: int` | `UpcomingBundleResponse` | Verified |
| `categoryPagingNotifierProvider`| `GET /anime` | `anime.py:list_anime` | `page, per_page, genre, tags, filter_18_plus` | `AnimePagination` | Verified |
| `trendingAnimeProvider` | `GET /anime/trending` | `anime.py:get_trending` | `limit: int` | `List[AnimeListItem]` | Verified |
| `seasonalAnimeProvider` | `GET /anime/seasonal` | `anime.py:get_seasonal` | `season: str, year: int` | `List[AnimeListItem]` | Verified |
| `featuredAnimeProvider` | `GET /anime/featured` | `anime.py:get_featured` | None | `List[HeroSlideItem]` | Verified |
| `airingScheduleProvider`| `GET /anime/schedule` | `anime.py:get_schedule` | `day_of_week: int` | `List[AiringScheduleItem]` | Verified |
| `availableGenresProvider`| `GET /anime/genres` | `anime.py:get_genres` | None | `List[GenreCountItem]` | Verified |
| `availableTagsProvider` | `GET /anime/tags` | `anime.py:get_tags` | `limit: int` | `List[TagCountItem]` | Verified |
| `topByYearProvider` | `GET /anime/top-by-year` | `anime.py:get_top_by_year` | None | `TopByYearGroup` | Verified |
| `animeDetailProvider` | `GET /anime/{id}` | `anime.py:get_anime_detail` | `id: int` | `AnimeDetailResponse` | Verified |
| `anitrackRatingProvider`| `GET /anime/{id}/anitrack-rating`| `anime.py:get_rating` | `id: int` | `AniTrackRatingResponse`| Verified |
| `anitrackRatingProvider`| `POST /anime/{id}/anitrack-rating`| `anime.py:submit_rating`| `AniTrackRatingSubmit(rating: 1..10)`| `AniTrackRatingResponse`| Verified |
| `animeEpisodeNotesProvider`| `GET /anime/{id}/episodes/notes`| `anime.py:get_notes` | `id: int` | `List[EpisodeNoteResponse]`| Verified |
| `EpisodeNotesNotifier.saveNote()`| `PUT /anime/{id}/episodes/{num}/note`| `anime.py:save_note`| `note_text, rating, is_spoiler`| `EpisodeNoteResponse` | Verified |
| `EpisodeNotesNotifier.rateEpisode()`| `PUT /anime/{id}/episodes/{num}/rating`| `anime.py:rate_episode`| `rating: double` | `EpisodeNoteResponse` | Verified |
| `animeJourneyReceiptProvider`| `GET /anime/{id}/journey-receipt`| `anime.py:get_receipt` | `id: int` | `AnimeJourneyReceipt` | Verified |
| `seiyuuConstellationProvider`| `GET /anime/{id}/seiyuu-constellation`| `anime.py:get_seiyuu` | `id: int` | `SeiyuuConstellationResponse`| Verified |
| `animeComparisonProvider`| `GET /anime/compare` | `anime.py:compare_anime` | `ids: List[int]` | `AnimeComparisonResponse`| Verified |

---

### 3.3 Search & Discovery Endpoints

| Client Invocation | HTTP Method & Path | Backend Router & Function | Request Body / Params | Response Model | Contract Status |
| :--- | :--- | :--- | :--- | :--- | :---: |
| `searchProvider` | `GET /search` | `search.py:search_anime` | `q, genres, tags, format, season, year, sort` | `SearchResponse` | Verified |
| `suggestionsProvider` | `GET /search/suggestions` | `search.py:search_suggestions` | `q: str, limit: int` | `List[SearchSuggestion]` | Verified |
| `searchDiscoveryProvider`| `GET /search/discovery` | `search.py:search_discovery` | None | `SearchDiscoveryResponse`| Verified |
| `quickIndexProvider` | `GET /search/quick-index` | `search.py:get_quick_index` | `limit: 1200` | `QuickIndexResponse` | Verified |
| `vibeSearchProvider` | `POST /search/vibe` | `search.py:search_by_vibe` | `VibeSearchRequest(vibe_prompt)` | `VibeSearchResponse` | Verified |

---

### 3.4 Watchlist Endpoints

| Client Invocation | HTTP Method & Path | Backend Router & Function | Request Body / Params | Response Model | Contract Status |
| :--- | :--- | :--- | :--- | :--- | :---: |
| `watchlistProvider` | `GET /watchlist` | `watchlist.py:get_watchlist` | `status: Optional[str]` | `List[WatchlistItemResponse]` | Verified |
| `watchlistProvider.addItem()`| `POST /watchlist` | `watchlist.py:add_item` | `WatchlistCreateItem` | `WatchlistItemResponse` | Verified |
| `watchlistProvider.updateItem()`| `PUT /watchlist/{id}` | `watchlist.py:update_item` | `WatchlistUpdateItem` | `WatchlistItemResponse` | Verified |
| `watchlistProvider.deleteItem()`| `DELETE /watchlist/{id}` | `watchlist.py:delete_item` | `id: int` | `200 OK` | Verified |
| `watchlistStatsProvider` | `GET /watchlist/stats` | `watchlist.py:get_stats` | None | `WatchlistStatsResponse` | Verified |

---

### 3.5 Community & Social Endpoints

| Client Invocation | HTTP Method & Path | Backend Router & Function | Request Body / Params | Response Model | Contract Status |
| :--- | :--- | :--- | :--- | :--- | :---: |
| `feedPostsProvider` | `GET /posts` | `community.py:list_posts` | `post_type: news\|social, page, per_page` | `PostPagination` | Verified |
| `postDetailProvider` | `GET /posts/{id}` | `community.py:get_post` | `id: int` | `PostDetailResponse` | Verified |
| `postEditorProvider.submit()`| `POST /posts` | `community.py:create_post` | `PostCreate(title, blocks, post_type)` | `PostDetailResponse` | Verified |
| `postCommentsProvider` | `GET /posts/{id}/comments` | `community.py:list_comments` | `post_id: int` | `List[CommentResponse]` | Verified |
| `postCommentsProvider.addComment()`| `POST /posts/{id}/comments`| `community.py:add_comment` | `CommentCreate(body)` | `CommentResponse` | Verified |
| `communityProvider.toggleLike()`| `POST /posts/{id}/like` | `community.py:toggle_like` | None | `PostLikeResponse` | Verified |

---

## 4. API Contract Findings & Defects

### Defect `API-01`: Endpoint Mismatch in Hall of Fame Admin Anime Search
- **Severity**: P2 (Medium)
- **Location**: `frontend/lib/features/admin/widgets/hall_of_fame_panel.dart` (Line 723)
- **Observed Behavior**:
  ```dart
  final res = await dio.get('/anime', queryParameters: {'q': query, 'per_page': 8});
  ```
- **Backend Signature**:
  `GET /api/v1/anime` does **not** declare a `q` parameter. It only accepts `genre`, `tags`, `status`, `format`, `season`, `season_year`, `sort`, and `filter_18_plus`.
- **Actual Effect**:
  The backend ignores the `q` parameter and returns the first 8 default anime titles in the database. The admin is unable to search for specific anime titles to assign into Hall of Fame slots.
- **Recommended Remediation**:
  Update line 723 to query the dedicated search endpoint:
  ```dart
  final res = await dio.get('/search', queryParameters: {'q': query, 'per_page': 8});
  ```
  The returned `SearchResponse.items` matches `AnimeListItem` / `AnimeModel` schema cleanly.
