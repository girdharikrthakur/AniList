import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/utils/device_fingerprint_util.dart';

/// Incremented whenever a terminal 401 expires the user session.
final sessionExpiredSignalProvider = StateProvider<int>((ref) => 0);

/// Incremented when backend returns X-Bg-Sync: 1 so active lists refresh shortly after DB enrichment.
final bgSyncHintSignalProvider = StateProvider<int>((ref) => 0);

class BackendEndpointState {
  final String? customOrigin;
  final String effectiveOrigin;
  final String apiBaseUrl;
  final String wsBaseUrl;

  const BackendEndpointState({
    required this.customOrigin,
    required this.effectiveOrigin,
    required this.apiBaseUrl,
    required this.wsBaseUrl,
  });

  bool get isCustom => customOrigin != null;

  factory BackendEndpointState.fromConstants() => BackendEndpointState(
        customOrigin: AppConstants.customBackendOrigin,
        effectiveOrigin: AppConstants.effectiveOrigin,
        apiBaseUrl: AppConstants.effectiveApiBaseUrl,
        wsBaseUrl: AppConstants.effectiveWsBaseUrl,
      );
}

class BackendEndpointNotifier extends StateNotifier<BackendEndpointState> {
  final Ref _ref;

  BackendEndpointNotifier(this._ref) : super(BackendEndpointState.fromConstants());

  Future<void> _clearCachesForOriginSwitch() async {
    EtagCacheInterceptor.instance.clear();
    try {
      final cache = _ref.read(dataCacheServiceProvider);
      await cache.clearDomain(CacheDomain.catalog);
      await cache.clearDomain(CacheDomain.community);
      await cache.clearDomain(CacheDomain.user);
    } catch (_) {}
  }

  Future<bool> setCustomOrigin(
    String? rawOrigin, {
    bool enforceHttpsForRemote = kReleaseMode,
  }) async {
    if (rawOrigin != null && rawOrigin.trim().isNotEmpty) {
      final normalized = AppConstants.normalizeOriginInput(rawOrigin);
      if (normalized == null ||
          (enforceHttpsForRemote && AppConstants.isCleartextRemoteHttp(normalized))) {
        return false;
      }
      AppConstants.setCustomBackendOrigin(
        normalized,
        enforceHttpsForRemote: enforceHttpsForRemote,
      );
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        await Hive.box(AppConstants.settingsBoxName)
            .put(AppConstants.customBackendOriginKey, normalized);
      }
    } else {
      await resetToDefault();
      return true;
    }
    await _clearCachesForOriginSwitch();
    state = BackendEndpointState.fromConstants();
    return true;
  }

  Future<void> resetToDefault() async {
    AppConstants.setCustomBackendOrigin(null);
    if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
      await Hive.box(AppConstants.settingsBoxName)
          .delete(AppConstants.customBackendOriginKey);
    }
    await _clearCachesForOriginSwitch();
    state = BackendEndpointState.fromConstants();
  }

  Future<({bool ok, int? latencyMs, String message})> testConnection(
    String rawOrigin,
  ) async {
    final normalized = AppConstants.normalizeOriginInput(rawOrigin);
    if (normalized == null) {
      return (
        ok: false,
        latencyMs: null,
        message: 'Enter a valid host/IP and port (e.g. 192.168.1.50:8000).',
      );
    }
    final sw = Stopwatch()..start();
    final probeDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    try {
      final res = await probeDio.get('$normalized/api/v1/health');
      sw.stop();
      if (res.statusCode == 200) {
        return (
          ok: true,
          latencyMs: sw.elapsedMilliseconds,
          message: 'Backend reachable (${sw.elapsedMilliseconds}ms)',
        );
      }
      return (
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Server responded with HTTP ${res.statusCode}',
      );
    } catch (e) {
      sw.stop();
      return (
        ok: false,
        latencyMs: null,
        message: 'Could not reach $normalized. Check IP, port, and firewall.',
      );
    } finally {
      probeDio.close(force: true);
    }
  }
}

final backendEndpointProvider =
    StateNotifierProvider<BackendEndpointNotifier, BackendEndpointState>((ref) {
  return BackendEndpointNotifier(ref);
});

enum _RefreshOutcome { refreshed, expired, transient }

class AuthInterceptor extends Interceptor {
  final TokenStorage _tokenStorage;
  final VoidCallback? onSessionExpired;
  final VoidCallback? onBgSyncHint;
  final String Function()? acceptLanguageProvider;
  Completer<({ _RefreshOutcome status, String? accessToken })>? _refreshCompleter;
  Dio? _serviceDio;
  DateTime? _lastExpiryEmittedAt;

  AuthInterceptor(
    this._tokenStorage, {
    this.onSessionExpired,
    this.onBgSyncHint,
    this.acceptLanguageProvider,
    @visibleForTesting this._serviceDio,
  });

  void _emitSessionExpired() {
    final now = DateTime.now();
    if (_lastExpiryEmittedAt != null &&
        now.difference(_lastExpiryEmittedAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastExpiryEmittedAt = now;
    onSessionExpired?.call();
  }

  Dio _getServiceDio(RequestOptions originOptions) {
    final existing = _serviceDio;
    if (existing != null && existing.options.baseUrl == originOptions.baseUrl) {
      return existing;
    }
    final created = Dio(
      BaseOptions(
        baseUrl: originOptions.baseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    created.transformer = SyncTransformer(jsonDecodeCallback: decodeDioJsonAdaptive);
    created.interceptors.add(ObservabilityInterceptor());
    created.interceptors.add(EtagCacheInterceptor.instance);
    _serviceDio = created;
    return created;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final isInternal = !options.path.startsWith('http://') && !options.path.startsWith('https://') ||
        (options.baseUrl.isNotEmpty && options.path.startsWith(options.baseUrl));

    if (isInternal) {
      final token = await _tokenStorage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    if (options.data is! FormData) {
      options.headers['Content-Type'] = 'application/json';
    }
    options.headers['Accept'] = 'application/json';

    // Standardized Client Identification & Tracing Headers
    final platformName = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();
    options.headers['X-Client-Platform'] = platformName;
    options.headers['X-App-Version'] = AppConstants.appVersion;

    final cachedFp = DeviceFingerprintUtil.getCachedFingerprint();
    if (cachedFp != null && cachedFp.isNotEmpty) {
      options.headers['X-Device-ID'] = cachedFp;
    }

    if (!options.headers.containsKey('X-Request-ID')) {
      final rng = Random();
      final reqHex = List<int>.generate(6, (_) => rng.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      options.headers['X-Request-ID'] = 'req_$reqHex';
    }

    try {
      final resolvedTag = acceptLanguageProvider?.call();
      if (resolvedTag != null && resolvedTag.isNotEmpty) {
        options.headers['Accept-Language'] = resolvedTag;
      } else {
        final loc = WidgetsBinding.instance.platformDispatcher.locale;
        options.headers['Accept-Language'] = loc.toLanguageTag();
      }
    } catch (_) {}

    if (!kIsWeb && !options.headers.containsKey('User-Agent')) {
      options.headers['User-Agent'] = 'AniTrack/${AppConstants.appVersion} ($platformName)';
    }

    return handler.next(options);
  }

  static String? _extractBearerToken(RequestOptions options) {
    final raw = options.headers['Authorization']?.toString();
    if (raw == null || raw.isEmpty) return null;
    if (raw.toLowerCase().startsWith('bearer ')) {
      final token = raw.substring(7).trim();
      return token.isEmpty ? null : token;
    }
    return null;
  }

  Future<({ _RefreshOutcome status, String? accessToken })> _tryRefreshToken(
    RequestOptions failedOptions,
  ) async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<({ _RefreshOutcome status, String? accessToken })>();
    _refreshCompleter = completer;

    try {
      // If another tab or concurrent flow already rotated to a newer access token, reuse it immediately
      final sentToken = _extractBearerToken(failedOptions);
      final latestAccess = await _tokenStorage.getAccessToken();
      if (latestAccess != null &&
          latestAccess.isNotEmpty &&
          sentToken != null &&
          latestAccess != sentToken) {
        final reused = (status: _RefreshOutcome.refreshed, accessToken: latestAccess);
        completer.complete(reused);
        return reused;
      }

      final refreshToken = await _tokenStorage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        const res = (status: _RefreshOutcome.expired, accessToken: null);
        completer.complete(res);
        return res;
      }

      final refreshDio = _getServiceDio(failedOptions);
      final refreshHeaders = <String, dynamic>{
        if (failedOptions.headers['X-Client-Platform'] != null)
          'X-Client-Platform': failedOptions.headers['X-Client-Platform'],
        if (failedOptions.headers['X-App-Version'] != null)
          'X-App-Version': failedOptions.headers['X-App-Version'],
        if (failedOptions.headers['X-Device-ID'] != null)
          'X-Device-ID': failedOptions.headers['X-Device-ID'],
        if (failedOptions.headers['Accept-Language'] != null)
          'Accept-Language': failedOptions.headers['Accept-Language'],
      };
      final res = await refreshDio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
        options: Options(headers: refreshHeaders),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final data = res.data as Map;
        final newAccess = data['access_token'] as String?;
        final newRefresh = data['refresh_token'] as String?;
        if (newAccess != null && newAccess.isNotEmpty) {
          await _tokenStorage.saveTokens(
            accessToken: newAccess,
            refreshToken: newRefresh ?? refreshToken,
          );
          final ok = (status: _RefreshOutcome.refreshed, accessToken: newAccess);
          completer.complete(ok);
          return ok;
        }
      }
      const fallback = (status: _RefreshOutcome.transient, accessToken: null);
      completer.complete(fallback);
      return fallback;
    } on DioException catch (dioErr) {
      if (dioErr.response?.statusCode == 401) {
        // Refresh token definitively rejected by server
        const exp = (status: _RefreshOutcome.expired, accessToken: null);
        completer.complete(exp);
        return exp;
      }
      // 403 policy/WAF blocks, socket timeouts, 429 rate limits, or 5xx issues must not destroy the session
      const tr = (status: _RefreshOutcome.transient, accessToken: null);
      completer.complete(tr);
      return tr;
    } catch (_) {
      const tr = (status: _RefreshOutcome.transient, accessToken: null);
      completer.complete(tr);
      return tr;
    } finally {
      _refreshCompleter = null;
    }
  }

  static bool _isExternalOauthError(Response? response) {
    final scope = response?.headers.value('x-auth-scope')?.toLowerCase().trim();
    return scope == 'external_oauth';
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final isExternalOauth = _isExternalOauthError(err.response);
    final isAuthEndpoint = err.requestOptions.path.contains('/auth/refresh') ||
        err.requestOptions.path.contains('/auth/login') ||
        err.requestOptions.path.contains('/auth/register') ||
        err.requestOptions.path.contains('/auth/2fa') ||
        err.requestOptions.path.contains('/auth/oauth') ||
        err.requestOptions.path.contains('/auth/password-reset');

    if (err.response?.statusCode == 401 &&
        !isAuthEndpoint &&
        !isExternalOauth &&
        err.requestOptions.extra['_retried_auth'] != true) {
      final outcome = await _tryRefreshToken(err.requestOptions);
      if (outcome.status == _RefreshOutcome.refreshed &&
          outcome.accessToken != null &&
          outcome.accessToken!.isNotEmpty) {
        final retryOptions = err.requestOptions;
        retryOptions.extra['_retried_auth'] = true;
        retryOptions.headers['Authorization'] = 'Bearer ${outcome.accessToken}';
        if (retryOptions.data is FormData) {
          final originalForm = retryOptions.data as FormData;
          if (originalForm.isFinalized) {
            retryOptions.data = originalForm.clone();
          }
          retryOptions.headers.removeWhere(
            (k, _) => k.toLowerCase() == 'content-type',
          );
        }
        try {
          final retryDio = _getServiceDio(retryOptions);
          final response = await retryDio.fetch(retryOptions);
          if (response.headers.value('x-bg-sync') == '1') {
            onBgSyncHint?.call();
          }
          return handler.resolve(response);
        } on DioException catch (retryErr) {
          if (retryErr.response?.statusCode == 401 &&
              !_isExternalOauthError(retryErr.response)) {
            final latestAfterRetry = await _tokenStorage.getAccessToken();
            final retriedSent = _extractBearerToken(retryErr.requestOptions);
            final rotatedElsewhere = latestAfterRetry != null &&
                latestAfterRetry.isNotEmpty &&
                retriedSent != null &&
                latestAfterRetry != retriedSent;
            if (!rotatedElsewhere) {
              await _tokenStorage.clearTokens();
              _emitSessionExpired();
            }
          }
          return handler.next(retryErr);
        }
      }

      if (outcome.status == _RefreshOutcome.expired) {
        await _tokenStorage.clearTokens();
        _emitSessionExpired();
      } else if (outcome.status == _RefreshOutcome.transient) {
        err.requestOptions.extra['_refresh_transient_error'] = true;
      }
    } else if (err.response?.statusCode == 401 &&
        !isAuthEndpoint &&
        !isExternalOauth &&
        err.requestOptions.extra['_refresh_transient_error'] != true) {
      final latestToken = await _tokenStorage.getAccessToken();
      final sentToken = _extractBearerToken(err.requestOptions);
      final rotatedElsewhere = latestToken != null &&
          latestToken.isNotEmpty &&
          sentToken != null &&
          latestToken != sentToken;
      if (!rotatedElsewhere) {
        await _tokenStorage.clearTokens();
        _emitSessionExpired();
      }
    }

    // Attach human-readable error descriptions
    String friendlyMessage;
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        friendlyMessage = 'Connection timed out. Please check your internet connection.';
        break;
      case DioExceptionType.connectionError:
        friendlyMessage = 'Unable to connect to server. Please verify your network.';
        break;
      case DioExceptionType.badResponse:
        final detail = AppErrorFormatter.extractDetailMessage(err.response?.data);
        if (detail != null && detail.isNotEmpty) {
          friendlyMessage = detail;
        } else if (err.response?.statusCode == 404) {
          friendlyMessage = 'Requested anime or resource was not found.';
        } else if (err.response?.statusCode == 500) {
          friendlyMessage = 'Server error encountered. Please try again shortly.';
        } else {
          friendlyMessage = 'Request failed with status code ${err.response?.statusCode}.';
        }
        break;
      case DioExceptionType.cancel:
        friendlyMessage = 'Request was cancelled.';
        break;
      default:
        friendlyMessage = err.message ?? 'An unexpected network error occurred.';
    }

    final modifiedErr = err.copyWith(
      message: friendlyMessage,
    );
    return handler.next(modifiedErr);
  }
}

/// Top-level JSON decode worker used by [compute] for large HTTP payloads.
dynamic _decodeDioJsonWorker(String raw) => jsonDecode(raw);

/// Byte/character threshold above which HTTP JSON decoding is offloaded off the
/// UI isolate on native platforms to avoid frame drops on large catalog responses.
const int dioBackgroundDecodeThresholdChars = 32 * 1024;

/// Decodes small payloads synchronously (avoiding isolate spawn overhead) and
/// offloads large payloads (`>= 32 KB`) to a background isolate on native platforms.
FutureOr<dynamic> decodeDioJsonAdaptive(String raw) {
  if (!kIsWeb && raw.length >= dioBackgroundDecodeThresholdChars) {
    return compute(_decodeDioJsonWorker, raw);
  }
  return jsonDecode(raw);
}

final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  final endpoint = ref.watch(backendEndpointProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: endpoint.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  // Decode small JSON payloads synchronously and offload large payloads (>= 32 KB)
  // to a background isolate on native platforms so UI frames remain unblocked.
  dio.transformer = SyncTransformer(jsonDecodeCallback: decodeDioJsonAdaptive);

  // Order matters: AuthInterceptor sets Authorization + Accept-Language before
  // EtagCacheInterceptor computes its user/locale-scoped conditional cache key.
  dio.interceptors.add(
    ObservabilityInterceptor(
      onBgSyncHint: () {
        try {
          ref.read(bgSyncHintSignalProvider.notifier).state++;
        } catch (_) {}
      },
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage,
      onSessionExpired: () {
        try {
          ref.read(sessionExpiredSignalProvider.notifier).state++;
        } catch (_) {}
      },
      onBgSyncHint: () {
        try {
          ref.read(bgSyncHintSignalProvider.notifier).state++;
        } catch (_) {}
      },
      acceptLanguageProvider: () {
        final appLocale = ref.read(userPreferencesProvider).appLocale;
        final systemLocale = WidgetsBinding.instance.platformDispatcher.locale;
        return resolveAcceptLanguageTag(appLocale, systemLocale);
      },
    ),
  );
  dio.interceptors.add(EtagCacheInterceptor.instance);
  return dio;
});

class ObservabilityInterceptor extends Interceptor {
  final VoidCallback? onBgSyncHint;

  ObservabilityInterceptor({this.onBgSyncHint});

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra['_req_start_ms'] = DateTime.now().millisecondsSinceEpoch;
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.headers.value('x-bg-sync') == '1') {
      onBgSyncHint?.call();
    }
    final start = response.requestOptions.extra['_req_start_ms'];
    if (start is int && !response.requestOptions.path.contains('/analytics/events')) {
      final elapsed = DateTime.now().millisecondsSinceEpoch - start;
      final summary =
          '${response.requestOptions.method} ${response.requestOptions.path} -> ${response.statusCode} (${elapsed}ms)';
      if (elapsed >= 500) {
        AppLogger.instance.warning('HTTP', summary, detail: 'slow=true');
      } else {
        AppLogger.instance.debug('HTTP', summary);
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (!err.requestOptions.path.contains('/analytics/events') &&
        err.type != DioExceptionType.cancel) {
      final start = err.requestOptions.extra['_req_start_ms'];
      final elapsed = start is int ? DateTime.now().millisecondsSinceEpoch - start : null;
      AppLogger.instance.warning(
        'HTTP',
        '${err.requestOptions.method} ${err.requestOptions.path} failed (${err.response?.statusCode ?? err.type.name})',
        detail: elapsed != null ? 'elapsed=${elapsed}ms' : null,
      );
    }
    handler.next(err);
  }
}

/// Bounded HTTP conditional-request (`ETag` / `If-None-Match` -> `304`) interceptor
/// for public catalog & system endpoints, saving bandwidth across repeated fetches.
class EtagCacheInterceptor extends Interceptor {
  static const int maxEntries = 128;
  static final EtagCacheInterceptor instance = EtagCacheInterceptor._();

  EtagCacheInterceptor._();

  @visibleForTesting
  EtagCacheInterceptor.isolated();

  final LinkedHashMap<String, ({String etag, dynamic data})> _entries =
      LinkedHashMap<String, ({String etag, dynamic data})>();

  int get entryCount => _entries.length;

  void clear() => _entries.clear();

  static bool _isCacheableRequest(RequestOptions options) {
    if (options.method.toUpperCase() != 'GET') return false;
    if (options.extra['skip_etag_cache'] == true) return false;
    final p = options.path;
    return p.startsWith('/anime') || p.startsWith('/system/');
  }

  static String _userScope(RequestOptions options) {
    final auth = (options.headers['Authorization'] ?? '').toString().trim();
    if (auth.isEmpty) return 'anon';
    return sha256.convert(utf8.encode(auth)).toString().substring(0, 16);
  }

  static String _cacheKey(RequestOptions options) {
    final lang = (options.headers['Accept-Language'] ?? '').toString().trim();
    return '${_userScope(options)}|$lang|${options.uri}';
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_isCacheableRequest(options)) {
      final key = _cacheKey(options);
      final cached = _entries.remove(key);
      if (cached != null) {
        _entries[key] = cached; // refresh LRU order
        options.headers.putIfAbsent('If-None-Match', () => cached.etag);
        final prevValidate = options.validateStatus;
        options.validateStatus = (code) => code == 304 || prevValidate(code);
        options.extra['_etag_cache_key'] = key;
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final opts = response.requestOptions;
    if (_isCacheableRequest(opts)) {
      final key = (opts.extra['_etag_cache_key'] as String?) ?? _cacheKey(opts);
      if (response.statusCode == 304) {
        final cached = _entries[key];
        if (cached != null) {
          response.data = cached.data;
          response.statusCode = 200;
          response.headers.set('x-client-etag-hit', '1');
        }
      } else if (response.statusCode == 200 && response.data != null) {
        final etag = response.headers.value('etag');
        if (etag != null && etag.isNotEmpty) {
          _entries.remove(key);
          _entries[key] = (etag: etag, data: response.data);
          while (_entries.length > maxEntries) {
            _entries.remove(_entries.keys.first);
          }
        }
      }
    }
    handler.next(response);
  }
}
