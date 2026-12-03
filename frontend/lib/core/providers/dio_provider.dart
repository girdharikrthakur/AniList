import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/core/utils/device_fingerprint_util.dart';

/// Incremented whenever a terminal 401 expires the user session.
final sessionExpiredSignalProvider = StateProvider<int>((ref) => 0);

/// Incremented when backend returns X-Bg-Sync: 1 so active lists refresh shortly after DB enrichment.
final bgSyncHintSignalProvider = StateProvider<int>((ref) => 0);

class AuthInterceptor extends Interceptor {
  final TokenStorage _tokenStorage;
  final VoidCallback? onSessionExpired;
  final VoidCallback? onBgSyncHint;
  final String Function()? acceptLanguageProvider;
  Completer<String?>? _refreshCompleter;
  Dio? _serviceDio;
  DateTime? _lastExpiryEmittedAt;

  AuthInterceptor(
    this._tokenStorage, {
    this.onSessionExpired,
    this.onBgSyncHint,
    this.acceptLanguageProvider,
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
      options.headers['User-Agent'] = 'AniTrack/2.0.0 ($platformName)';
    }

    return handler.next(options);
  }

  Future<String?> _tryRefreshToken(RequestOptions failedOptions) async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _tokenStorage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete('EXPIRED');
        return 'EXPIRED';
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
          completer.complete(newAccess);
          return newAccess;
        }
      }
      completer.complete(null);
      return null;
    } on DioException catch (dioErr) {
      if (dioErr.response?.statusCode == 401 || dioErr.response?.statusCode == 403) {
        // Refresh token definitively rejected by server
        completer.complete('EXPIRED');
        return 'EXPIRED';
      }
      // Socket timeouts, connection errors, or 5xx server issues should not destroy the session
      completer.complete(null);
      return null;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final isAuthEndpoint = err.requestOptions.path.contains('/auth/refresh') ||
        err.requestOptions.path.contains('/auth/login') ||
        err.requestOptions.path.contains('/auth/register') ||
        err.requestOptions.path.contains('/auth/2fa') ||
        err.requestOptions.path.contains('/auth/oauth') ||
        err.requestOptions.path.contains('/auth/password-reset');

    if (err.response?.statusCode == 401 &&
        !isAuthEndpoint &&
        err.requestOptions.extra['_retried_auth'] != true) {
      final newToken = await _tryRefreshToken(err.requestOptions);
      if (newToken != null && newToken != 'EXPIRED' && newToken.isNotEmpty) {
        final retryOptions = err.requestOptions;
        retryOptions.extra['_retried_auth'] = true;
        retryOptions.headers['Authorization'] = 'Bearer $newToken';
        try {
          final retryDio = _getServiceDio(retryOptions);
          final response = await retryDio.fetch(retryOptions);
          if (response.headers.value('x-bg-sync') == '1') {
            onBgSyncHint?.call();
          }
          return handler.resolve(response);
        } on DioException catch (retryErr) {
          if (retryErr.response?.statusCode == 401) {
            await _tokenStorage.clearTokens();
            _emitSessionExpired();
          }
          return handler.next(retryErr);
        }
      }

      if (newToken == 'EXPIRED') {
        await _tokenStorage.clearTokens();
        _emitSessionExpired();
      }
    } else if (err.response?.statusCode == 401 && !isAuthEndpoint) {
      await _tokenStorage.clearTokens();
      _emitSessionExpired();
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

final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConstants.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  // Use synchronous JSON transformer across all platforms.
  // Dart's native SIMD C++ parser decodes large JSON payloads in under 2ms without
  // isolate spawning overhead or SendPort serialization restrictions.
  dio.transformer = SyncTransformer();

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
