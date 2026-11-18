import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/app_logger.dart';

/// Incremented whenever a terminal 401 expires the user session.
final sessionExpiredSignalProvider = StateProvider<int>((ref) => 0);

class AuthInterceptor extends Interceptor {
  final TokenStorage _tokenStorage;
  final VoidCallback? onSessionExpired;
  Completer<String?>? _refreshCompleter;
  Dio? _serviceDio;

  AuthInterceptor(this._tokenStorage, {this.onSessionExpired});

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
    final token = await _tokenStorage.getAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    if (options.data is! FormData) {
      options.headers['Content-Type'] = 'application/json';
    }
    options.headers['Accept'] = 'application/json';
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
        completer.complete(null);
        return null;
      }

      final refreshDio = _getServiceDio(failedOptions);
      final res = await refreshDio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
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
        err.requestOptions.path.contains('/auth/register');

    if (err.response?.statusCode == 401 &&
        !isAuthEndpoint &&
        err.requestOptions.extra['_retried_auth'] != true) {
      final newToken = await _tryRefreshToken(err.requestOptions);
      if (newToken != null && newToken.isNotEmpty) {
        final retryOptions = err.requestOptions;
        retryOptions.extra['_retried_auth'] = true;
        retryOptions.headers['Authorization'] = 'Bearer $newToken';
        try {
          final retryDio = _getServiceDio(retryOptions);
          final response = await retryDio.fetch(retryOptions);
          return handler.resolve(response);
        } on DioException catch (retryErr) {
          if (retryErr.response?.statusCode == 401) {
            await _tokenStorage.clearTokens();
            onSessionExpired?.call();
          }
          return handler.next(retryErr);
        }
      }

      await _tokenStorage.clearTokens();
      onSessionExpired?.call();
    } else if (err.response?.statusCode == 401 && !isAuthEndpoint) {
      await _tokenStorage.clearTokens();
      onSessionExpired?.call();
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
        final detail = err.response?.data is Map ? err.response?.data['detail'] : null;
        if (detail != null && detail is String && detail.isNotEmpty) {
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

  // Parse JSON responses in background isolate to keep UI thread silky smooth at 120fps
  dio.transformer = BackgroundTransformer();

  dio.interceptors.add(ObservabilityInterceptor());
  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage,
      onSessionExpired: () {
        try {
          ref.read(sessionExpiredSignalProvider.notifier).state++;
        } catch (_) {}
      },
    ),
  );
  return dio;
});

class ObservabilityInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra['_req_start_ms'] = DateTime.now().millisecondsSinceEpoch;
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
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
