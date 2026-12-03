class AppConstants {
  static const String appName = 'AniTrack';
  static const String appVersion = '1.0.0';

  // Base API URLs (override via --dart-define=ANITRACK_API_BASE_URL=... / ANITRACK_WS_BASE_URL=...)
  static const String apiBaseUrl = String.fromEnvironment(
    'ANITRACK_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000/api/v1',
  );
  static const String wsBaseUrl = String.fromEnvironment(
    'ANITRACK_WS_BASE_URL',
    defaultValue: 'ws://127.0.0.1:8000',
  );

  // Local storage / Hive box names
  static const String animeBoxName = 'anime_cache_box';
  static const String communityBoxName = 'community_cache_box';
  static const String watchlistBoxName = 'watchlist_cache_box';
  static const String settingsBoxName = 'settings_cache_box';
  static const String authBoxName = 'auth_cache_box';
  static const String offlineQueueBoxName = 'offline_mutation_queue_box';

  // Secure storage keys
  static const String tokenKey = 'anitrack_jwt_token';
  static const String refreshTokenKey = 'anitrack_refresh_token';
}
