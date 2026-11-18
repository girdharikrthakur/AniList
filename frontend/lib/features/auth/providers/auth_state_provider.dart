import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/models/user_model.dart';

sealed class AuthState {
  const AuthState();
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class Authenticated extends AuthState {
  final UserModel user;
  final String accessToken;

  const Authenticated({required this.user, required this.accessToken});
}

class Unauthenticated extends AuthState {
  final String? error;

  const Unauthenticated({this.error});
}

class AuthStateNotifier extends StateNotifier<AuthState> {
  final Dio _dio;
  final TokenStorage _tokenStorage;
  final DataCacheService _cache;

  static const _cachedUserKey = 'cached_current_user';

  AuthStateNotifier(this._dio, this._tokenStorage, this._cache)
      : super(const AuthInitial()) {
    checkAuthStatus();
  }

  UserModel? _readCachedUser() {
    final env = _cache.readEnvelope(CacheDomain.user, _cachedUserKey);
    if (env == null || env.data is! Map<String, dynamic>) return null;
    try {
      return UserModel.fromJson(env.data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _clearUserCaches() async {
    await _cache.deleteKey(CacheDomain.user, _cachedUserKey);
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist');
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist_stats');
    await _cache.clearDomain(CacheDomain.community);
  }

  Future<void> handleSessionExpired() async {
    await _tokenStorage.clearTokens();
    await _clearUserCaches();
    if (mounted) {
      state = const Unauthenticated(error: 'Your session has expired. Please sign in again.');
    }
  }

  Future<void> checkAuthStatus() async {
    final token = await _tokenStorage.getAccessToken();
    if (token == null || token.isEmpty) {
      state = const Unauthenticated();
      return;
    }

    // Show cached user profile immediately if available while validating token/timestamp
    final cachedEnv = _cache.readEnvelope(CacheDomain.user, _cachedUserKey);
    final cachedUser = _readCachedUser();
    if (cachedUser != null) {
      state = Authenticated(user: cachedUser, accessToken: token);
      if (cachedEnv != null && cachedEnv.isFresh) {
        return;
      }
    }

    try {
      final res = await _dio.get('/auth/me');
      if (res.statusCode == 200) {
        final raw = res.data as Map<String, dynamic>;
        final user = UserModel.fromJson(raw);
        await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, raw);
        state = Authenticated(user: user, accessToken: token);
      } else {
        await _tokenStorage.clearTokens();
        await _clearUserCaches();
        state = const Unauthenticated();
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await _tokenStorage.clearTokens();
        await _clearUserCaches();
        state = const Unauthenticated();
      } else if (cachedUser != null) {
        // Offline resilience: retain cached authenticated user
        state = Authenticated(user: cachedUser, accessToken: token);
      } else {
        state = const Unauthenticated(error: 'Offline mode: server unreachable');
      }
    } catch (_) {
      if (cachedUser == null) {
        state = const Unauthenticated();
      }
    }
  }

  Future<void> refreshUserIfNeeded() async {
    if (state is! Authenticated) return;
    final current = state as Authenticated;
    final env = _cache.readEnvelope(CacheDomain.user, _cachedUserKey);
    if (env != null && env.isFresh) return;

    try {
      final res = await _dio.get('/auth/me');
      if (res.statusCode == 200) {
        final raw = res.data as Map<String, dynamic>;
        final user = UserModel.fromJson(raw);
        await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, raw);
        if (mounted) {
          state = Authenticated(user: user, accessToken: current.accessToken);
        }
      }
    } catch (_) {}
  }

  Future<bool> login(String email, String password) async {
    state = const AuthLoading();
    try {
      final res = await _dio.post(
        '/auth/login',
        data: {'email': email.trim(), 'password': password},
      );

      final data = res.data;
      final accessToken = data['access_token'] as String;
      final refreshToken = data['refresh_token'] as String?;
      final rawUser = data['user'] as Map<String, dynamic>;
      final user = UserModel.fromJson(rawUser);

      await _tokenStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await _cache.syncAfterLocalMutation(_dio);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);

      state = Authenticated(user: user, accessToken: accessToken);
      return true;
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['detail'] ?? 'Login failed. Please check your credentials.';
      state = Unauthenticated(error: errorMsg.toString());
      return false;
    } catch (e) {
      state = Unauthenticated(error: e.toString());
      return false;
    }
  }

  Future<bool> register(String email, String username, String password) async {
    state = const AuthLoading();
    try {
      final res = await _dio.post(
        '/auth/register',
        data: {
          'email': email.trim(),
          'username': username.trim(),
          'password': password,
        },
      );

      final data = res.data;
      final accessToken = data['access_token'] as String;
      final refreshToken = data['refresh_token'] as String?;
      final rawUser = data['user'] as Map<String, dynamic>;
      final user = UserModel.fromJson(rawUser);

      await _tokenStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await _cache.syncAfterLocalMutation(_dio);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);

      state = Authenticated(user: user, accessToken: accessToken);
      return true;
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['detail'] ?? 'Registration failed. Email or username may already be in use.';
      state = Unauthenticated(error: errorMsg.toString());
      return false;
    } catch (e) {
      state = Unauthenticated(error: e.toString());
      return false;
    }
  }

  Future<({bool ok, String? error, int? cooldownSeconds})> sendEmailOtp() async {
    if (state is! Authenticated) {
      return (ok: false, error: 'Please sign in first.', cooldownSeconds: null);
    }
    try {
      final res = await _dio.post('/auth/email/send-otp');
      final data = res.data as Map<String, dynamic>?;
      final cooldown = (data?['cooldown_seconds'] as num?)?.toInt();
      return (ok: true, error: null, cooldownSeconds: cooldown ?? 60);
    } on DioException catch (e) {
      final detail = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['detail']?.toString())
          : null;
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        error: detail ?? 'Unable to send verification code.',
        cooldownSeconds: retryAfter,
      );
    } catch (e) {
      return (ok: false, error: e.toString(), cooldownSeconds: null);
    }
  }

  Future<({bool ok, String? error})> verifyEmailOtp(String code) async {
    if (state is! Authenticated) {
      return (ok: false, error: 'Please sign in first.');
    }
    final current = state as Authenticated;
    try {
      final res = await _dio.post(
        '/auth/email/verify-otp',
        data: {'code': code.trim()},
      );
      final rawUser = res.data as Map<String, dynamic>;
      final updatedUser = UserModel.fromJson(rawUser);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);
      if (mounted) {
        state = Authenticated(user: updatedUser, accessToken: current.accessToken);
      }
      return (ok: true, error: null);
    } on DioException catch (e) {
      final detail = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['detail']?.toString())
          : null;
      return (
        ok: false,
        error: detail ?? 'Verification failed. Please check the code and try again.',
      );
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  Future<({bool ok, String? message, String? error, int? cooldownSeconds})> requestPasswordReset(String email) async {
    try {
      final res = await _dio.post(
        '/auth/password-reset/request',
        data: {'email': email.trim()},
      );
      final data = res.data as Map<String, dynamic>?;
      final msg = data?['message']?.toString() ??
          'If an account exists with this email, a reset code has been sent.';
      final cooldown = (data?['cooldown_seconds'] as num?)?.toInt() ?? 60;
      return (ok: true, message: msg, error: null, cooldownSeconds: cooldown);
    } on DioException catch (e) {
      final detail = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['detail']?.toString())
          : null;
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        message: null,
        error: detail ?? 'Unable to send password reset code. Please try again.',
        cooldownSeconds: retryAfter,
      );
    } catch (e) {
      return (ok: false, message: null, error: e.toString(), cooldownSeconds: null);
    }
  }

  Future<({bool ok, String? message, String? error})> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      final res = await _dio.post(
        '/auth/password-reset/confirm',
        data: {
          'email': email.trim(),
          'code': code.trim(),
          'new_password': newPassword,
        },
      );
      final data = res.data as Map<String, dynamic>?;
      final msg = data?['message']?.toString() ?? 'Password has been reset successfully.';
      return (ok: true, message: msg, error: null);
    } on DioException catch (e) {
      final detail = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['detail']?.toString())
          : null;
      return (
        ok: false,
        message: null,
        error: detail ?? 'Password reset failed. Please check the code and try again.',
      );
    } catch (e) {
      return (ok: false, message: null, error: e.toString());
    }
  }

  Future<({bool available, String message})> checkUsernameAvailability(
    String username, {
    CancelToken? cancelToken,
  }) async {
    final clean = username.trim();
    if (clean.length < 3) {
      return (available: false, message: 'Username must be at least 3 characters.');
    }
    try {
      final res = await _dio.get(
        '/auth/check-username',
        queryParameters: {'username': clean},
        cancelToken: cancelToken,
      );
      final data = res.data as Map<String, dynamic>;
      return (
        available: data['available'] as bool? ?? false,
        message: data['message'] as String? ?? '',
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return (available: false, message: '');
      }
      if (e.response?.statusCode == 429) {
        return (available: false, message: 'Too many requests. Please wait a moment.');
      }
      final detail = e.response?.data is Map<String, dynamic>
          ? e.response?.data['detail']?.toString()
          : null;
      return (
        available: false,
        message: detail ?? 'Unable to verify username.',
      );
    } catch (_) {
      return (available: false, message: 'Network error verifying username.');
    }
  }

  Future<({bool available, String message})> checkEmailAvailability(
    String email, {
    CancelToken? cancelToken,
  }) async {
    final clean = email.trim();
    if (!clean.contains('@') || clean.length < 5) {
      return (available: false, message: 'Enter a valid email address.');
    }
    try {
      final res = await _dio.get(
        '/auth/check-email',
        queryParameters: {'email': clean},
        cancelToken: cancelToken,
      );
      final data = res.data as Map<String, dynamic>;
      return (
        available: data['available'] as bool? ?? false,
        message: data['message'] as String? ?? '',
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return (available: false, message: '');
      }
      if (e.response?.statusCode == 429) {
        return (available: false, message: 'Too many requests. Please wait a moment.');
      }
      final detail = e.response?.data is Map<String, dynamic>
          ? e.response?.data['detail']?.toString()
          : null;
      return (
        available: false,
        message: detail ?? 'Unable to verify email.',
      );
    } catch (_) {
      return (available: false, message: 'Network error verifying email.');
    }
  }

  Future<void> logout() async {
    final refreshToken = await _tokenStorage.getRefreshToken();
    if (refreshToken != null) {
      try {
        await _dio.post('/auth/logout', data: {'refresh_token': refreshToken});
      } catch (_) {}
    }
    await _tokenStorage.clearTokens();
    await _clearUserCaches();
    state = const Unauthenticated();
  }
}

final authStateProvider = StateNotifierProvider<AuthStateNotifier, AuthState>((ref) {
  final notifier = AuthStateNotifier(
    ref.watch(dioProvider),
    ref.watch(tokenStorageProvider),
    ref.watch(dataCacheServiceProvider),
  );
  ref.listen<int>(sessionExpiredSignalProvider, (prev, next) {
    if (prev != null && next > prev) {
      notifier.handleSessionExpired();
    }
  });
  return notifier;
});

final currentUserProvider = Provider<UserModel?>((ref) {
  final authState = ref.watch(authStateProvider);
  if (authState is Authenticated) {
    return authState.user;
  }
  return null;
});

final isAuthenticatedProvider = Provider<bool>((ref) {
  return ref.watch(authStateProvider) is Authenticated;
});
