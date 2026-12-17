import 'package:flutter/foundation.dart';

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

  // Runtime Local Network / Custom Backend Override (persisted in settings_cache_box)
  static const String customBackendOriginKey = 'custom_backend_origin';
  static String? _runtimeBackendOrigin;

  static String? get customBackendOrigin => _runtimeBackendOrigin;

  static bool _isLoopbackHost(String host) {
    final lower = host.trim().toLowerCase();
    return lower == '127.0.0.1' || lower == 'localhost' || lower == '::1';
  }

  /// Resolves the default HTTP origin; on Web with a loopback default, binds to the active LAN/localhost host.
  static String resolveDefaultOrigin({
    bool isWeb = kIsWeb,
    Uri? browserUriOverride,
    String configuredApiBaseUrl = apiBaseUrl,
  }) {
    final fallbackOrigin = configuredApiBaseUrl
        .replaceFirst(RegExp(r'/api/v1/?$'), '')
        .replaceFirst(RegExp(r'/+$'), '');
    if (!isWeb) return fallbackOrigin;

    final configuredUri = Uri.tryParse(fallbackOrigin);
    if (configuredUri == null ||
        configuredUri.host.isEmpty ||
        !_isLoopbackHost(configuredUri.host)) {
      return fallbackOrigin;
    }

    final browserUri = browserUriOverride ?? Uri.base;
    final browserScheme = browserUri.scheme.toLowerCase();
    if ((browserScheme != 'http' && browserScheme != 'https') ||
        browserUri.host.isEmpty ||
        !isLoopbackOrPrivateHost(browserUri.host)) {
      return fallbackOrigin;
    }

    final browserHost = browserUri.host.trim();
    final portPart = configuredUri.hasPort ? ':${configuredUri.port}' : '';
    final formattedHost =
        browserHost.contains(':') ? '[$browserHost]' : browserHost;
    return '$browserScheme://$formattedHost$portPart';
  }

  static String _formatWsOrigin(Uri uri, {int? portOverride}) {
    final wsScheme = uri.scheme.toLowerCase() == 'https' ? 'wss' : 'ws';
    final effectivePort =
        portOverride ?? (uri.hasPort ? uri.port : null);
    final portPart = effectivePort != null ? ':$effectivePort' : '';
    final formattedHost = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    return '$wsScheme://$formattedHost$portPart';
  }

  /// Resolves the default WebSocket origin matching [resolveDefaultOrigin] on Web LAN sessions.
  static String resolveDefaultWsOrigin({
    bool isWeb = kIsWeb,
    Uri? browserUriOverride,
    String configuredApiBaseUrl = apiBaseUrl,
    String configuredWsBaseUrl = wsBaseUrl,
  }) {
    if (!isWeb) return configuredWsBaseUrl;
    final wsUri = Uri.tryParse(configuredWsBaseUrl);
    if (wsUri == null ||
        wsUri.host.isEmpty ||
        !_isLoopbackHost(wsUri.host)) {
      return configuredWsBaseUrl;
    }

    final resolvedHttp = resolveDefaultOrigin(
      isWeb: true,
      browserUriOverride: browserUriOverride,
      configuredApiBaseUrl: configuredApiBaseUrl,
    );
    final httpUri = Uri.tryParse(resolvedHttp);
    if (httpUri == null || httpUri.host.isEmpty) return configuredWsBaseUrl;

    return _formatWsOrigin(
      httpUri,
      portOverride: wsUri.hasPort ? wsUri.port : null,
    );
  }

  static String get defaultOrigin => resolveDefaultOrigin();

  static String get effectiveOrigin => _runtimeBackendOrigin ?? defaultOrigin;

  static String get effectiveApiBaseUrl => '$effectiveOrigin/api/v1';

  static String get effectiveWsBaseUrl {
    if (_runtimeBackendOrigin == null) return resolveDefaultWsOrigin();
    final uri = Uri.tryParse(_runtimeBackendOrigin!);
    if (uri == null || uri.host.isEmpty) return resolveDefaultWsOrigin();
    return _formatWsOrigin(uri);
  }

  /// Validates and normalizes an origin like `http://192.168.1.50:8000`.
  static String? normalizeOriginInput(String? rawOrigin) {
    if (rawOrigin == null) return null;
    final trimmed = rawOrigin.trim().replaceFirst(RegExp(r'/api/v1/?$'), '').replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    if (uri.host.isEmpty) return null;
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '$scheme://${uri.host}$portPart';
  }

  /// Returns true when [host] is loopback or a private RFC1918 / link-local / mDNS LAN host.
  static bool isLoopbackOrPrivateHost(String host) {
    final lower = host.trim().toLowerCase();
    if (lower.isEmpty) return false;
    if (lower == 'localhost' ||
        lower == '127.0.0.1' ||
        lower == '::1' ||
        lower == '10.0.2.2' ||
        lower.endsWith('.local') ||
        lower.endsWith('.lan') ||
        !lower.contains('.')) {
      return true;
    }
    final ipv4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(lower);
    if (ipv4 != null) {
      final a = int.tryParse(ipv4.group(1)!) ?? -1;
      final b = int.tryParse(ipv4.group(2)!) ?? -1;
      final c = int.tryParse(ipv4.group(3)!) ?? -1;
      final d = int.tryParse(ipv4.group(4)!) ?? -1;
      if ([a, b, c, d].any((v) => v < 0 || v > 255)) return false;
      if (a == 127 || a == 10) return true;
      if (a == 172 && b >= 16 && b <= 31) return true;
      if (a == 192 && b == 168) return true;
      if (a == 169 && b == 254) return true;
      return false;
    }
    return false;
  }

  /// Returns true when [rawOrigin] uses cleartext `http://` against a non-LAN remote host.
  static bool isCleartextRemoteHttp(String? rawOrigin) {
    final normalized = normalizeOriginInput(rawOrigin);
    if (normalized == null) return false;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'http' && !isLoopbackOrPrivateHost(uri.host);
  }

  /// Validates format and transport safety; returns `null` when valid, or an actionable error.
  static String? validateCustomBackendOrigin(
    String? rawOrigin, {
    bool enforceHttpsForRemote = kReleaseMode,
  }) {
    final normalized = normalizeOriginInput(rawOrigin);
    if (normalized == null) {
      return 'Enter a valid http(s) host/IP and port between 1 and 65535.';
    }
    if (enforceHttpsForRemote && isCleartextRemoteHttp(normalized)) {
      return 'Remote servers must use https:// in release builds. Cleartext http:// is allowed only for localhost or private LAN hosts.';
    }
    return null;
  }

  static void setCustomBackendOrigin(
    String? rawOrigin, {
    bool enforceHttpsForRemote = kReleaseMode,
  }) {
    final normalized = normalizeOriginInput(rawOrigin);
    if (normalized == null) {
      _runtimeBackendOrigin = null;
      return;
    }
    if (enforceHttpsForRemote && isCleartextRemoteHttp(normalized)) {
      _runtimeBackendOrigin = null;
      return;
    }
    _runtimeBackendOrigin = normalized;
  }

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
