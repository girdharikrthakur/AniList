# AniTrack Flutter Client — Complete Architecture Map

## 1. Executive Architecture Summary

AniTrack is an enterprise-grade multi-platform anime tracking, discovery, and community application built on **Flutter 3.44.6** and **Dart 3.12.2**. The client follows a domain-driven feature-first architecture, leveraging **Flutter Riverpod (v2.6.1)** for reactive dependency injection and state management, **GoRouter (v14.8.1)** for declarative deep-linked navigation, **Dio (v5.8.0)** for robust HTTP networking with automated JWT rotation, and **Hive (v2.2.3)** combined with **FlutterSecureStorage (v9.2.4)** for dual-tier encrypted and synchronized local persistence.

---

## 2. Directory & Module Organization

```
frontend/lib/
├── core/
│   ├── constants/              # Static app constants, storage keys, API paths
│   │   └── app_constants.dart
│   ├── network/                # Network errors & error formatters
│   │   └── error_formatter.dart
│   ├── providers/              # Core global providers (Dio, Storage, Sync, Activity)
│   │   ├── activity_provider.dart
│   │   ├── analytics_provider.dart
│   │   ├── data_sync_provider.dart
│   │   ├── dio_provider.dart
│   │   ├── feature_flags_provider.dart
│   │   ├── storage_provider.dart
│   │   └── user_preferences_provider.dart
│   ├── router/                 # GoRouter declarations, shells, route guards
│   │   ├── app_router.dart
│   │   └── routes.dart
│   ├── services/               # Background managers, sync engines, telemetry
│   │   ├── analytics_service.dart
│   │   ├── app_background_manager.dart
│   │   ├── app_logger.dart
│   │   ├── background_sync_service.dart
│   │   ├── data_cache_service.dart
│   │   └── notification_service.dart
│   ├── theme/                  # Design tokens, color presets, OLED mode, transitions
│   │   ├── app_theme.dart
│   │   ├── app_transitions.dart
│   │   └── theme_provider.dart
│   ├── utils/                  # Device fingerprinting, screen breakpoints, formatters
│   │   ├── device_fingerprint_util.dart
│   │   └── screen_context.dart
│   └── widgets/                # Shell widgets, navigation bars, desktop sidebar
│       └── main_shell.dart
├── features/
│   ├── admin/                  # Admin portal & catalog maintenance
│   │   └── screens/admin_dashboard_screen.dart
│   ├── anime/                  # Anime discovery, details, comparison, upcoming
│   │   ├── models/anime_model.dart
│   │   ├── providers/
│   │   │   ├── airing_schedule_provider.dart
│   │   │   ├── anime_detail_provider.dart
│   │   │   ├── discover_providers.dart
│   │   │   └── upcoming_provider.dart
│   │   ├── screens/
│   │   │   ├── anime_comparison_screen.dart
│   │   │   ├── anime_detail_screen.dart
│   │   │   ├── category_browse_screen.dart
│   │   │   ├── discover_screen.dart
│   │   │   ├── schedule_screen.dart
│   │   │   ├── search_screen.dart
│   │   │   ├── upcoming_screen.dart
│   │   │   └── voice_actor_detail_screen.dart
│   │   └── widgets/            # Hero carousel, anime cards, schedule list items
│   ├── auth/                   # Authentication, 2FA, session lifecycle
│   │   ├── models/auth_models.dart
│   │   ├── providers/auth_state_provider.dart
│   │   └── screens/
│   │       ├── forgot_password_screen.dart
│   │       ├── login_screen.dart
│   │       ├── register_screen.dart
│   │       └── verify_email_screen.dart
│   ├── community/              # Social posts, rich text editor, news feed
│   │   ├── models/community_models.dart
│   │   ├── providers/community_provider.dart
│   │   ├── screens/
│   │   │   ├── feed_screen.dart
│   │   │   ├── post_detail_screen.dart
│   │   │   ├── post_editor_screen.dart
│   │   │   └── social_feed_screen.dart
│   │   └── widgets/rich_block_renderer.dart
│   ├── power_features/         # Tournaments, Tier Lists, Watch Parties, Taste DNA
│   │   ├── models/power_features_models.dart
│   │   ├── providers/
│   │   │   ├── taste_dna_provider.dart
│   │   │   ├── tier_list_provider.dart
│   │   │   ├── tournament_provider.dart
│   │   │   └── watch_party_provider.dart
│   │   └── screens/
│   │       ├── taste_dna_screen.dart
│   │       ├── tier_list_screen.dart
│   │       ├── tournament_screen.dart
│   │       └── watch_party_screen.dart
│   ├── profile/                # User profile, cloud preferences, statistics
│   │   └── screens/profile_screen.dart
│   └── watchlist/              # User watchlist management, quick score & episode logging
│       ├── models/watchlist_models.dart
│       ├── providers/watchlist_provider.dart
│       └── screens/watchlist_screen.dart
└── shared/                     # Reusable design system, notifications, badges, modals
    ├── design_system/
    │   ├── ani_brand_mark.dart
    │   ├── app_shadows.dart
    │   ├── in_app_notification.dart
    │   └── score_badge.dart
    └── widgets/
        ├── activity_center_sheet.dart
        ├── episode_rating_modal.dart
        ├── error_state.dart
        ├── glass_container.dart
        ├── launch_ad_dialog.dart
        └── loading_shimmer.dart
```

---

## 3. Core Framework & Engine Specifications

| Component | Upstream Specification | Project Implementation |
| :--- | :--- | :--- |
| **Flutter SDK** | `>=3.3.0 <4.0.0` | `3.44.6` (Channel stable, Windows x64) |
| **Dart SDK** | `>=3.3.0 <4.0.0` | `3.12.2` |
| **Target Platforms** | Multiplatform | Windows Desktop, Android, iOS, Web |
| **State Management** | Riverpod | `flutter_riverpod: ^2.6.1`, `riverpod_annotation: ^2.6.1` |
| **Navigation & Routing** | Declarative | `go_router: ^14.8.1` with `StatefulShellRoute.indexedStack` |
| **HTTP & Networking** | REST API Client | `dio: ^5.8.0` with custom AuthInterceptor & retry pipeline |
| **Local Cache Engine** | Key-Value Storage | `hive: ^2.2.3`, `hive_flutter: ^1.1.0` |
| **Secure Key Storage** | Hardware Keystore/Keychain | `flutter_secure_storage: ^9.2.4` |
| **Image Caching & Memory** | Disk & Decoded Cache | `cached_network_image: ^3.4.1` with custom cache key hashing |
| **Typography & Fonts** | Material 3 + Google Sans | System fallback with dynamically configured font families |
| **Iconography** | Vector Glyph Icons | `material_symbols_icons: ^4.2783.0` (Zero raw emoji standard) |

---

## 4. Routing & Navigation Hierarchy

The application routing is configured in `frontend/lib/core/router/app_router.dart` and `routes.dart` using a **StatefulShellRoute** with 6 persistent branches:

```mermaid
flowchart TD
    Root[AppRouter /] --> Shell[StatefulShellRoute.indexedStack]
    
    Shell --> Tab0[Branch 0: /discover - DiscoverScreen]
    Shell --> Tab1[Branch 1: /feed - FeedScreen News]
    Shell --> Tab2[Branch 2: /social - SocialFeedScreen]
    Shell --> Tab3[Branch 3: /search - SearchScreen]
    Shell --> Tab4[Branch 4: /watchlist - WatchlistScreen]
    Shell --> Tab5[Branch 5: /profile - ProfileScreen]
    
    Root --> AuthRoutes[Authentication Flow]
    AuthRoutes --> R_Login["/auth/login - LoginScreen"]
    AuthRoutes --> R_Reg["/register - RegisterScreen"]
    AuthRoutes --> R_Verify["/verify-email - VerifyEmailScreen"]
    AuthRoutes --> R_Forgot["/forgot-password - ForgotPasswordScreen"]
    
    Root --> DetailRoutes[Feature & Detail Screens]
    DetailRoutes --> R_AnimeDetail["/anime/:id - AnimeDetailScreen"]
    DetailRoutes --> R_VoiceActor["/voice-actor/:id - VoiceActorDetailScreen"]
    DetailRoutes --> R_Category["/category - CategoryBrowseScreen"]
    DetailRoutes --> R_Schedule["/schedule - ScheduleScreen"]
    DetailRoutes --> R_Upcoming["/upcoming - UpcomingScreen"]
    DetailRoutes --> R_Compare["/compare - AnimeComparisonScreen"]
    DetailRoutes --> R_TasteDNA["/taste-dna - TasteDnaScreen"]
    DetailRoutes --> R_TierList["/tier-list - TierListScreen"]
    DetailRoutes --> R_Tournaments["/tournaments - TournamentScreen"]
    DetailRoutes --> R_WatchParty["/watch-party - WatchPartyScreen"]
    
    Root --> PostRoutes[Community Post Management]
    PostRoutes --> R_PostEditor["/post/editor - PostEditorScreen"]
    PostRoutes --> R_PostDetail["/post/:id - PostDetailScreen"]
    PostRoutes --> R_PostEdit["/post/:id/edit - PostEditorScreen (edit)"]
    
    Root --> AdminRoutes[Protected Admin Operations]
    AdminRoutes --> R_Admin["/admin/dashboard - AdminDashboardScreen (Role: Admin)"]
```

---

## 5. State Management Topology

AniTrack uses Riverpod with strict unidirectional data flow:

```mermaid
flowchart LR
    subgraph UI_Layer [Presentation Layer]
        Widgets[Screens & ConsumerWidgets]
    end

    subgraph State_Layer [Riverpod State Notifiers]
        AuthState[authStateProvider]
        UserPrefs[userPreferencesProvider]
        WatchlistState[watchlistProvider]
        DiscoverState[discoverBundleProvider]
        CommunityState[communityFeedProvider]
        SyncState[dataSyncProvider]
        ActivityState[activityProvider]
    end

    subgraph Data_Layer [Data & Service Layer]
        DioClient[dioProvider / AuthInterceptor]
        CacheService[dataCacheServiceProvider / Hive]
        TokenStore[tokenStorageProvider / SecureStorage]
        Telemetry[analyticsServiceProvider]
    end

    subgraph Remote_Layer [Backend Gateway]
        FastAPI[FastAPI Server - /api/v1]
    end

    Widgets -->|ref.watch / ref.read| State_Layer
    State_Layer -->|reads tokens / invokes| Data_Layer
    Data_Layer -->|HTTPS REST| Remote_Layer
    Remote_Layer -->|JSON Response| Data_Layer
    Data_Layer -->|Cached Payload & TTL| CacheService
    Data_Layer -->|Notifies Mutex/Signal| State_Layer
    State_Layer -->|Emits Immutable State| Widgets
```

---

## 6. Local Storage & Cache Topology

AniTrack maintains a dual-tier persistence system:

1. **Hardware-Backed Secure Storage (`FlutterSecureStorage`)**:
   - `jwt_access_token`: Ephemeral bearer token (15-minute validity).
   - `jwt_refresh_token`: Long-lived rotation token (30-day validity).
   - `device_fingerprint`: Cryptographic SHA-256 hardware identity token.

2. **High-Performance Key-Value Storage (`Hive`)**:
   - `AppConstants.settingsBoxName` (`settings_cache_v1`): Stores user theme preferences, OLED toggle, font family, 18+ content filtering toggle, and client telemetry opt-in.
   - `AppConstants.animeCacheBoxName` (`anime_cache_v1`): Stores `/discover-bundle`, `/upcoming`, trending rails, and individual anime details with 10-minute to 24-hour TTL envelopes.
   - `AppConstants.communityCacheBoxName` (`community_cache_v1`): Stores feed posts, rich block articles, and interaction counts.
   - `AppConstants.watchlistCacheBoxName` (`watchlist_cache_v1`): Stores offline-available watchlist entries and optimistic mutation logs pending remote synchronization.
