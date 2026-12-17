import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/offline_mutation_queue.dart';
import 'package:anitrack/core/utils/device_fingerprint_util.dart';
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

class TwoFactorChallenge {
  final String mfaToken;
  final List<String> allowedMethods;
  final String primaryMethod;
  final String? maskedEmail;
  final String? maskedPhone;

  const TwoFactorChallenge({
    required this.mfaToken,
    required this.allowedMethods,
    required this.primaryMethod,
    this.maskedEmail,
    this.maskedPhone,
  });
}

class LoginAttemptResult {
  final bool ok;
  final TwoFactorChallenge? challenge;
  final bool requiresEmailVerification;
  final String? error;
  final String? deliveryStatus;
  final String? deliveryChannel;
  final String? deliveryProvider;
  final String? deliveryMessage;

  const LoginAttemptResult({
    required this.ok,
    this.challenge,
    this.requiresEmailVerification = false,
    this.error,
    this.deliveryStatus,
    this.deliveryChannel,
    this.deliveryProvider,
    this.deliveryMessage,
  });

  bool get requires2fa => challenge != null;
}

class AuthProviderCapability {
  final bool enabled;
  final bool configured;
  final String healthState;
  final bool simulationMode;

  const AuthProviderCapability({
    this.enabled = false,
    this.configured = false,
    this.healthState = 'unconfigured',
    this.simulationMode = false,
  });

  factory AuthProviderCapability.fromJson(Map<String, dynamic> json) {
    return AuthProviderCapability(
      enabled: json['enabled'] as bool? ?? false,
      configured: json['configured'] as bool? ?? false,
      healthState: json['health_state'] as String? ?? 'unconfigured',
      simulationMode: json['simulation_mode'] as bool? ?? false,
    );
  }

  bool get isUsable => enabled && (configured || simulationMode);
}

class AuthProvidersCapabilities {
  final AuthProviderCapability emailOtp;
  final AuthProviderCapability smsOtp;
  final AuthProviderCapability google;
  final AuthProviderCapability github;
  final AuthProviderCapability discord;
  final AuthProviderCapability anilist;

  const AuthProvidersCapabilities({
    this.emailOtp = const AuthProviderCapability(enabled: true),
    this.smsOtp = const AuthProviderCapability(),
    this.google = const AuthProviderCapability(),
    this.github = const AuthProviderCapability(),
    this.discord = const AuthProviderCapability(),
    this.anilist = const AuthProviderCapability(),
  });

  factory AuthProvidersCapabilities.fromJson(Map<String, dynamic> json) {
    AuthProviderCapability parseCap(String key) {
      final raw = json[key];
      if (raw is Map) {
        return AuthProviderCapability.fromJson(Map<String, dynamic>.from(raw));
      }
      return const AuthProviderCapability();
    }

    return AuthProvidersCapabilities(
      emailOtp: parseCap('email_otp'),
      smsOtp: parseCap('sms_otp'),
      google: parseCap('google'),
      github: parseCap('github'),
      discord: parseCap('discord'),
      anilist: parseCap('anilist'),
    );
  }
}

class AniListLinkStatus {
  final bool linked;
  final int? anilistUserId;
  final String? anilistUsername;
  final String? avatarUrl;
  final DateTime? expiresAt;
  final bool isExpired;

  const AniListLinkStatus({
    this.linked = false,
    this.anilistUserId,
    this.anilistUsername,
    this.avatarUrl,
    this.expiresAt,
    this.isExpired = false,
  });

  factory AniListLinkStatus.fromJson(Map<String, dynamic> json) {
    final rawExp = json['expires_at'] as String?;
    return AniListLinkStatus(
      linked: json['linked'] as bool? ?? false,
      anilistUserId: (json['anilist_user_id'] as num?)?.toInt(),
      anilistUsername: json['anilist_username'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      expiresAt: rawExp != null ? DateTime.tryParse(rawExp) : null,
      isExpired: json['is_expired'] as bool? ?? false,
    );
  }
}

class AniListAuthorizeUrlResult {
  final String authorizeUrl;
  final String state;
  final String redirectUri;

  const AniListAuthorizeUrlResult({
    required this.authorizeUrl,
    required this.state,
    required this.redirectUri,
  });
}

class AuthStateNotifier extends StateNotifier<AuthState> {
  final Dio _dio;
  final TokenStorage _tokenStorage;
  final DataCacheService _cache;
  final OfflineMutationQueue _offlineQueue;

  static const _cachedUserKey = 'cached_current_user';

  AuthStateNotifier(
    this._dio,
    this._tokenStorage,
    this._cache, {
    OfflineMutationQueue? offlineQueue,
  })  : _offlineQueue = offlineQueue ?? OfflineMutationQueue(),
        super(const AuthInitial()) {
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

  Future<void> _clearUserCaches({
    bool clearOfflineQueue = false,
    int? userId,
  }) async {
    await _cache.clearDomain(CacheDomain.user);
    await _cache.clearDomain(CacheDomain.community);
    EtagCacheInterceptor.instance.clear();
    if (clearOfflineQueue) {
      if (userId != null) {
        await _offlineQueue.clearForUser(userId);
      } else {
        await _offlineQueue.clearAll();
      }
    }
  }

  Future<void> handleSessionExpired() async {
    await _tokenStorage.clearTokens();
    await _clearUserCaches(clearOfflineQueue: false);
    if (mounted) {
      state = const Unauthenticated(error: 'Your session has expired. Please sign in again.');
    }
  }

  /// Clears transient unauthenticated error banners when switching auth screens.
  void clearError() {
    if (state is Unauthenticated && (state as Unauthenticated).error != null) {
      state = const Unauthenticated();
    }
  }

  TwoFactorChallenge? _parseTwoFactorChallenge(Map<String, dynamic> data) {
    if (data['requires_2fa'] != true || data['mfa_token'] is! String) {
      return null;
    }
    final methods = (data['allowed_methods'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>['totp'];
    return TwoFactorChallenge(
      mfaToken: data['mfa_token'] as String,
      allowedMethods: methods.isEmpty ? const ['totp'] : methods,
      primaryMethod: (data['primary_method'] as String?) ??
          (methods.isNotEmpty ? methods.first : 'totp'),
      maskedEmail: data['masked_email'] as String?,
      maskedPhone: data['masked_phone'] as String?,
    );
  }

  Map<String, dynamic> _normalizeFetchedUserMap(
    Map<String, dynamic> raw, {
    UserModel? previous,
  }) {
    final normalized = Map<String, dynamic>.from(raw);
    final rawCompleted = normalized['profile_completed'] as bool? ?? false;
    final hasRegion =
        (normalized['country_code'] as String?)?.trim().isNotEmpty ?? false;
    final hasUsernameTimestamp = normalized['username_updated_at'] != null;
    final wasCompletedSameUser = previous != null &&
        previous.id == normalized['id'] &&
        previous.profileCompleted &&
        hasRegion;
    if (!rawCompleted && ((hasRegion && hasUsernameTimestamp) || wasCompletedSameUser)) {
      normalized['profile_completed'] = true;
    }
    return normalized;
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
        final raw = _normalizeFetchedUserMap(
          Map<String, dynamic>.from(res.data as Map),
          previous: cachedUser,
        );
        final user = UserModel.fromJson(raw);
        await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, raw);
        state = Authenticated(user: user, accessToken: token);
      } else {
        await _tokenStorage.clearTokens();
        await _clearUserCaches();
        state = const Unauthenticated();
      }
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final refreshTransient = e.requestOptions.extra['_refresh_transient_error'] == true;
      final isExternalOauth =
          e.response?.headers.value('x-auth-scope')?.toLowerCase().trim() == 'external_oauth';
      if (status == 401 && !refreshTransient && !isExternalOauth) {
        await _tokenStorage.clearTokens();
        await _clearUserCaches();
        state = const Unauthenticated();
      } else if (cachedUser != null) {
        // Offline / transient resilience: retain cached authenticated user and tokens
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
        final raw = _normalizeFetchedUserMap(
          Map<String, dynamic>.from(res.data as Map),
          previous: current.user,
        );
        final user = UserModel.fromJson(raw);
        await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, raw);
        if (mounted) {
          state = Authenticated(user: user, accessToken: current.accessToken);
        }
      }
    } catch (_) {}
  }

  Future<void> _completeAuthSession(Map<String, dynamic> data) async {
    final accessToken = data['access_token'] as String;
    final refreshToken = data['refresh_token'] as String?;
    Map<String, dynamic>? rawUser = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : null;

    await _tokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    final trustedDeviceToken = data['trusted_device_token'] as String?;
    if (trustedDeviceToken != null && trustedDeviceToken.isNotEmpty) {
      await _tokenStorage.saveTrustedDeviceToken(trustedDeviceToken);
    }

    if (rawUser == null) {
      final meRes = await _dio.get(
        '/auth/me',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      rawUser = Map<String, dynamic>.from(meRes.data as Map);
    }

    final user = UserModel.fromJson(rawUser);
    EtagCacheInterceptor.instance.clear();
    await _offlineQueue.clearForOtherUsers(user.id);
    await _cache.clearDomain(CacheDomain.community);
    await _cache.syncAfterLocalMutation(_dio);
    await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);

    state = Authenticated(user: user, accessToken: accessToken);
  }

  Future<LoginAttemptResult> loginWithChallenge(
    String email,
    String password,
  ) async {
    state = const AuthLoading();
    try {
      final trustedToken = await _tokenStorage.getTrustedDeviceToken();
      final fingerprint = await DeviceFingerprintUtil.getOrComputeFingerprint();
      final res = await _dio.post(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
          if (trustedToken != null && trustedToken.isNotEmpty)
            'trusted_device_token': trustedToken,
          'device_fingerprint': fingerprint,
        },
      );

      final rawData = res.data;
      if (rawData is! Map) {
        const msg = 'Unexpected authentication response.';
        state = const Unauthenticated(error: msg);
        return const LoginAttemptResult(ok: false, error: msg);
      }
      final data = Map<String, dynamic>.from(rawData);

      final challenge = _parseTwoFactorChallenge(data);
      if (challenge != null) {
        state = const Unauthenticated();
        return LoginAttemptResult(ok: false, challenge: challenge);
      }

      await _completeAuthSession(data);
      return const LoginAttemptResult(ok: true);
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Login failed. Please check your credentials.';
      final needsVerification = e.response?.statusCode == 403 &&
          msg.toLowerCase().contains('verification is required');
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(
        ok: false,
        requiresEmailVerification: needsVerification,
        error: msg,
      );
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'sign in');
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg);
    }
  }

  /// Sends a fresh verification OTP for an account whose login is blocked
  /// until email verification succeeds.
  Future<
      ({
        bool ok,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
        String? message,
      })> resendUnverifiedEmailOtp({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _dio.post(
        '/auth/email/resend-unverified',
        data: {'email': email.trim(), 'password': password},
      );
      final data = res.data as Map<String, dynamic>?;
      final cooldown = (data?['cooldown_seconds'] as num?)?.toInt();
      return (
        ok: true,
        error: null,
        cooldownSeconds: cooldown ?? 60,
        deliveryStatus: data?['delivery_status']?.toString() ?? 'sent',
        deliveryProvider: data?['delivery_provider']?.toString(),
        message: data?['message']?.toString(),
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        error: detail ?? 'Unable to send verification code.',
        cooldownSeconds: retryAfter,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'verification code'),
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    }
  }

  /// Verifies email OTP with credentials before signing the user in when login
  /// requires prior email verification.
  Future<LoginAttemptResult> verifyUnverifiedEmailOtp({
    required String email,
    required String password,
    required String code,
  }) async {
    try {
      final res = await _dio.post(
        '/auth/email/verify-unverified',
        data: {
          'email': email.trim(),
          'password': password,
          'code': code.trim(),
        },
      );
      final rawData = res.data;
      if (rawData is! Map) {
        return const LoginAttemptResult(
          ok: false,
          error: 'Unexpected verification response.',
        );
      }
      final data = Map<String, dynamic>.from(rawData);
      final challenge = _parseTwoFactorChallenge(data);
      if (challenge != null) {
        state = const Unauthenticated();
        return LoginAttemptResult(ok: false, challenge: challenge);
      }
      await _completeAuthSession(data);
      return const LoginAttemptResult(ok: true);
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Verification failed. Please check the code and try again.';
      return LoginAttemptResult(ok: false, error: msg);
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'email verification');
      return LoginAttemptResult(ok: false, error: msg);
    }
  }

  Future<
      ({
        bool ok,
        String? message,
        String? error,
        String? deliveryStatus,
        String? deliveryProvider,
      })> sendTwoFactorOtp({
    required String mfaToken,
    required String factor,
  }) async {
    try {
      final res = await _dio.post(
        '/auth/2fa/send-otp',
        data: {
          'mfa_token': mfaToken,
          'factor': factor,
        },
      );
      final data = res.data;
      final msg = data is Map ? data['message']?.toString() : null;
      final dStatus = data is Map ? data['delivery_status']?.toString() : null;
      final dProvider = data is Map ? data['delivery_provider']?.toString() : null;
      return (
        ok: true,
        message: msg,
        error: null,
        deliveryStatus: dStatus ?? 'sent',
        deliveryProvider: dProvider,
      );
    } on DioException catch (e) {
      final errorMsg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to send verification code.';
      return (
        ok: false,
        message: null,
        error: errorMsg,
        deliveryStatus: 'failed',
        deliveryProvider: null,
      );
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(
          e,
          fallbackSubject: 'send verification code',
        ),
        deliveryStatus: 'failed',
        deliveryProvider: null,
      );
    }
  }

  Future<LoginAttemptResult> loginWithOAuth({
    required String provider,
    required String idTokenOrCode,
  }) async {
    state = const AuthLoading();
    try {
      final trustedToken = await _tokenStorage.getTrustedDeviceToken();
      final fingerprint = await DeviceFingerprintUtil.getOrComputeFingerprint();
      final res = await _dio.post(
        '/auth/oauth',
        data: {
          'provider': provider.trim().toLowerCase(),
          'id_token_or_code': idTokenOrCode.trim(),
          if (trustedToken != null && trustedToken.isNotEmpty)
            'trusted_device_token': trustedToken,
          'device_fingerprint': fingerprint,
        },
      );
      final rawData = res.data;
      if (rawData is! Map) {
        const msg = 'Unexpected OAuth response.';
        state = const Unauthenticated(error: msg);
        return const LoginAttemptResult(ok: false, error: msg);
      }
      final data = Map<String, dynamic>.from(rawData);
      final challenge = _parseTwoFactorChallenge(data);
      if (challenge != null) {
        state = const Unauthenticated();
        return LoginAttemptResult(ok: false, challenge: challenge);
      }

      await _completeAuthSession(data);
      return const LoginAttemptResult(
        ok: true,
        deliveryStatus: 'verified',
        deliveryChannel: 'oauth',
      );
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'OAuth sign-in verification failed.';
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg, deliveryStatus: 'failed');
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'OAuth sign in');
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg, deliveryStatus: 'failed');
    }
  }

  Future<({bool ok, String? error})> verifyTwoFactorLogin({
    required String mfaToken,
    required String factor,
    required String code,
    bool rememberDevice = false,
  }) async {
    state = const AuthLoading();
    try {
      final fingerprint = await DeviceFingerprintUtil.getOrComputeFingerprint();
      final res = await _dio.post(
        '/auth/2fa/verify',
        data: {
          'mfa_token': mfaToken,
          'factor': factor,
          'code': code.trim(),
          'remember_device': rememberDevice,
          'device_fingerprint': fingerprint,
        },
      );
      final rawData = res.data;
      if (rawData is! Map) {
        const msg = 'Unexpected verification response.';
        state = const Unauthenticated();
        return (ok: false, error: msg);
      }
      await _completeAuthSession(Map<String, dynamic>.from(rawData));
      return (ok: true, error: null);
    } on DioException catch (e) {
      final errorMsg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Invalid or expired verification code.';
      state = const Unauthenticated();
      return (ok: false, error: errorMsg);
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(
        e,
        fallbackSubject: 'two-factor verification',
      );
      state = const Unauthenticated();
      return (ok: false, error: msg);
    }
  }

  Future<bool> login(String email, String password) async {
    final result = await loginWithChallenge(email, password);
    if (result.requires2fa) {
      state = const Unauthenticated(
        error: 'Two-Factor Authentication verification is required to complete sign in.',
      );
      return false;
    }
    return result.ok;
  }

  Future<LoginAttemptResult> registerWithDelivery(
    String email,
    String username,
    String password,
  ) async {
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

      final data = Map<String, dynamic>.from(res.data as Map);
      if (data['requires_2fa'] == true) {
        const msg = 'Two-Factor Authentication verification is required.';
        state = const Unauthenticated(error: msg);
        return const LoginAttemptResult(ok: false, error: msg);
      }

      await _completeAuthSession(data);
      return LoginAttemptResult(
        ok: true,
        deliveryStatus: data['delivery_status']?.toString(),
        deliveryChannel: data['delivery_channel']?.toString(),
        deliveryProvider: data['delivery_provider']?.toString(),
        deliveryMessage: data['delivery_message']?.toString(),
      );
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Registration failed. Email or username may already be in use.';
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg);
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'account registration');
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg);
    }
  }

  Future<bool> register(String email, String username, String password) async {
    final result = await registerWithDelivery(email, username, password);
    return result.ok;
  }

  Future<
      ({
        bool ok,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
        String? message,
      })> sendEmailOtp() async {
    if (state is! Authenticated) {
      return (
        ok: false,
        error: 'Please sign in first.',
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    }
    try {
      final res = await _dio.post('/auth/email/send-otp');
      final data = res.data as Map<String, dynamic>?;
      final cooldown = (data?['cooldown_seconds'] as num?)?.toInt();
      return (
        ok: true,
        error: null,
        cooldownSeconds: cooldown ?? 60,
        deliveryStatus: data?['delivery_status']?.toString() ?? 'sent',
        deliveryProvider: data?['delivery_provider']?.toString(),
        message: data?['message']?.toString(),
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        error: detail ?? 'Unable to send verification code.',
        cooldownSeconds: retryAfter,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'verification code'),
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    }
  }

  Future<
      ({
        bool ok,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
        String? message,
      })> sendPhoneOtp(String phoneNumber) async {
    if (state is! Authenticated) {
      return (
        ok: false,
        error: 'Please sign in first.',
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    }
    try {
      final res = await _dio.post(
        '/auth/phone/send-otp',
        data: {'phone_number': phoneNumber.trim()},
      );
      final data = res.data as Map<String, dynamic>?;
      final cooldown = (data?['cooldown_seconds'] as num?)?.toInt();
      return (
        ok: true,
        error: null,
        cooldownSeconds: cooldown ?? 60,
        deliveryStatus: data?['delivery_status']?.toString() ?? 'sent',
        deliveryProvider: data?['delivery_provider']?.toString(),
        message: data?['message']?.toString(),
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        error: detail ?? 'Unable to send SMS verification code.',
        cooldownSeconds: retryAfter,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'SMS verification'),
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    }
  }

  Future<({bool ok, String? error})> verifyPhoneOtp(
    String phoneNumber,
    String code,
  ) async {
    if (state is! Authenticated) {
      return (ok: false, error: 'Please sign in first.');
    }
    final current = state as Authenticated;
    try {
      final res = await _dio.post(
        '/auth/phone/verify-otp',
        data: {
          'phone_number': phoneNumber.trim(),
          'code': code.trim(),
        },
      );
      final rawUser = res.data as Map<String, dynamic>;
      final updatedUser = UserModel.fromJson(rawUser);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);
      if (mounted) {
        state = Authenticated(user: updatedUser, accessToken: current.accessToken);
      }
      return (ok: true, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        ok: false,
        error: detail ?? 'SMS verification failed. Please check the code and try again.',
      );
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'phone verification'),
      );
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
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        ok: false,
        error: detail ?? 'Verification failed. Please check the code and try again.',
      );
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'verification'),
      );
    }
  }

  Future<
      ({
        bool ok,
        String? message,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
      })> requestPasswordReset(String email) async {
    try {
      final res = await _dio.post(
        '/auth/password-reset/request',
        data: {'email': email.trim()},
      );
      final data = res.data as Map<String, dynamic>?;
      final msg = data?['message']?.toString() ??
          'If an account exists with this email, a reset code has been sent.';
      final cooldown = (data?['cooldown_seconds'] as num?)?.toInt() ?? 60;
      return (
        ok: true,
        message: msg,
        error: null,
        cooldownSeconds: cooldown,
        deliveryStatus: data?['delivery_status']?.toString(),
        deliveryProvider: data?['delivery_provider']?.toString(),
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        message: null,
        error: detail ?? 'Unable to send password reset code. Please try again.',
        cooldownSeconds: retryAfter,
        deliveryStatus: 'failed',
        deliveryProvider: null,
      );
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'password reset'),
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
      );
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
      if (state is Authenticated) {
        await _tokenStorage.clearTokens();
        await _clearUserCaches();
        if (mounted) {
          state = const Unauthenticated();
        }
      }
      return (ok: true, message: msg, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        ok: false,
        message: null,
        error: detail ?? 'Password reset failed. Please check the code and try again.',
      );
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'password reset'),
      );
    }
  }

  Future<({bool ok, String? message, String? error})> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (state is! Authenticated) {
      return (ok: false, message: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.post(
        '/auth/change-password',
        data: {
          'current_password': currentPassword,
          'new_password': newPassword,
        },
      );
      final data = res.data as Map<String, dynamic>?;
      final msg =
          data?['message']?.toString() ?? 'Password updated successfully.';
      // Backend revokes all active tokens on password change.
      await _tokenStorage.clearTokens();
      await _clearUserCaches();
      if (mounted) {
        state = const Unauthenticated();
      }
      return (ok: true, message: msg, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        ok: false,
        message: null,
        error: detail ?? 'Failed to update password. Please verify your current password.',
      );
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'password change'),
      );
    }
  }

  Future<({bool ok, String? error})> updateProfile({
    String? username,
    String? avatarUrl,
    String? countryCode,
    bool? profileCompleted,
  }) async {
    if (state is! Authenticated) {
      return (ok: false, error: 'Please sign in first.');
    }
    final current = state as Authenticated;
    final payload = <String, dynamic>{};
    if (username != null) payload['username'] = username.trim();
    if (avatarUrl != null) payload['avatar_url'] = avatarUrl.trim();
    if (countryCode != null && countryCode.trim().isNotEmpty) {
      payload['country_code'] = countryCode.trim().toUpperCase();
    }
    if (profileCompleted != null) {
      payload['profile_completed'] = profileCompleted;
    }
    try {
      final res = await _dio.patch('/auth/me', data: payload);
      final rawUser = Map<String, dynamic>.from(res.data as Map);
      final updatedUser = UserModel.fromJson(rawUser);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);
      if (mounted) {
        state = Authenticated(user: updatedUser, accessToken: current.accessToken);
      }
      return (ok: true, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, error: detail ?? 'Failed to update profile.');
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'profile update'),
      );
    }
  }

  Future<({bool ok, UserModel? user, String? error})> uploadAvatar({
    required Uint8List bytes,
    required String filename,
  }) async {
    if (state is! Authenticated) {
      return (ok: false, user: null, error: 'Please sign in first.');
    }
    final current = state as Authenticated;
    try {
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post('/auth/me/avatar', data: formData);
      final rawUser = Map<String, dynamic>.from(res.data as Map);
      final updatedUser = UserModel.fromJson(rawUser);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);
      if (mounted) {
        state = Authenticated(user: updatedUser, accessToken: current.accessToken);
      }
      return (ok: true, user: updatedUser, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, user: null, error: detail ?? 'Failed to upload profile image.');
    } catch (e) {
      return (
        ok: false,
        user: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'avatar upload'),
      );
    }
  }

  Future<({bool ok, UserModel? user, String? error})> deleteSavedAvatar(
    String avatarUrl,
  ) async {
    if (state is! Authenticated) {
      return (ok: false, user: null, error: 'Please sign in first.');
    }
    final current = state as Authenticated;
    try {
      final res = await _dio.delete(
        '/auth/me/avatars',
        queryParameters: {'url': avatarUrl},
      );
      final rawUser = Map<String, dynamic>.from(res.data as Map);
      final updatedUser = UserModel.fromJson(rawUser);
      await _cache.writeEnvelope(CacheDomain.user, _cachedUserKey, rawUser);
      if (mounted) {
        state = Authenticated(user: updatedUser, accessToken: current.accessToken);
      }
      return (ok: true, user: updatedUser, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, user: null, error: detail ?? 'Failed to remove saved avatar.');
    } catch (e) {
      return (
        ok: false,
        user: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'avatar removal'),
      );
    }
  }

  Future<
      ({
        bool ok,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
        String? message,
      })> sendPhoneLoginOtp(String phoneNumber) async {
    try {
      final res = await _dio.post(
        '/auth/phone-login/send-otp',
        data: {'phone_number': phoneNumber.trim()},
      );
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      return (
        ok: true,
        error: null,
        cooldownSeconds: (data?['cooldown_seconds'] as num?)?.toInt() ?? 60,
        deliveryStatus: data?['delivery_status']?.toString() ?? 'sent',
        deliveryProvider: data?['delivery_provider']?.toString(),
        message: data?['message']?.toString(),
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return (
        ok: false,
        error: detail ?? 'Unable to send SMS login code.',
        cooldownSeconds: retryAfter,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'SMS verification'),
        cooldownSeconds: null,
        deliveryStatus: 'failed',
        deliveryProvider: null,
        message: null,
      );
    }
  }

  Future<LoginAttemptResult> verifyPhoneLoginOtp({
    required String phoneNumber,
    required String code,
  }) async {
    state = const AuthLoading();
    try {
      final trustedToken = await _tokenStorage.getTrustedDeviceToken();
      final fingerprint = await DeviceFingerprintUtil.getOrComputeFingerprint();
      final res = await _dio.post(
        '/auth/phone-login/verify-otp',
        data: {
          'phone_number': phoneNumber.trim(),
          'code': code.trim(),
          if (trustedToken != null && trustedToken.isNotEmpty)
            'trusted_device_token': trustedToken,
          'device_fingerprint': fingerprint,
        },
      );
      final rawData = res.data;
      if (rawData is! Map) {
        const msg = 'Unexpected SMS sign-in response.';
        state = const Unauthenticated(error: msg);
        return const LoginAttemptResult(ok: false, error: msg);
      }
      final data = Map<String, dynamic>.from(rawData);
      final challenge = _parseTwoFactorChallenge(data);
      if (challenge != null) {
        state = const Unauthenticated();
        return LoginAttemptResult(ok: false, challenge: challenge);
      }

      await _completeAuthSession(data);
      return const LoginAttemptResult(
        ok: true,
        deliveryStatus: 'verified',
        deliveryChannel: 'sms',
      );
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Invalid SMS verification code.';
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg, deliveryStatus: 'failed');
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'SMS sign-in');
      state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg, deliveryStatus: 'failed');
    }
  }

  Future<({bool ok, Map<String, dynamic>? data, String? error})> getTwoFactorStatus() async {
    if (state is! Authenticated) {
      return (ok: false, data: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.get('/auth/2fa/status');
      return (ok: true, data: Map<String, dynamic>.from(res.data as Map), error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, data: null, error: detail ?? 'Failed to load 2FA status.');
    } catch (e) {
      return (
        ok: false,
        data: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'two-factor status'),
      );
    }
  }

  Future<({bool ok, Map<String, dynamic>? data, String? error})> setupTwoFactor() async {
    if (state is! Authenticated) {
      return (ok: false, data: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.post('/auth/2fa/setup');
      return (ok: true, data: Map<String, dynamic>.from(res.data as Map), error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, data: null, error: detail ?? 'Failed to initialize 2FA setup.');
    } catch (e) {
      return (
        ok: false,
        data: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'two-factor setup'),
      );
    }
  }

  Future<({bool ok, List<String> recoveryCodes, String? message, String? error})> confirmTwoFactor(
    String code,
  ) async {
    if (state is! Authenticated) {
      return (ok: false, recoveryCodes: const <String>[], message: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.post('/auth/2fa/confirm', data: {'code': code.trim()});
      final data = Map<String, dynamic>.from(res.data as Map);
      final rawCodes = data['recovery_codes'] as List<dynamic>? ?? const [];
      return (
        ok: true,
        recoveryCodes: rawCodes.map((e) => e.toString()).toList(),
        message: data['message']?.toString(),
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        ok: false,
        recoveryCodes: const <String>[],
        message: null,
        error: detail ?? 'Invalid 6-digit verification code.',
      );
    } catch (e) {
      return (
        ok: false,
        recoveryCodes: const <String>[],
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'two-factor confirmation'),
      );
    }
  }

  Future<({bool ok, String? message, String? error})> disableTwoFactor({
    required String password,
    required String code,
  }) async {
    if (state is! Authenticated) {
      return (ok: false, message: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.post(
        '/auth/2fa/disable',
        data: {'password': password, 'code': code.trim()},
      );
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : const <String, dynamic>{};
      return (ok: true, message: data['message']?.toString() ?? 'Two-factor authentication disabled.', error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, message: null, error: detail ?? 'Failed to disable 2FA.');
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'two-factor disable'),
      );
    }
  }

  Future<({bool ok, List<String> recoveryCodes, String? error})> regenerateRecoveryCodes() async {
    if (state is! Authenticated) {
      return (ok: false, recoveryCodes: const <String>[], error: 'Please sign in first.');
    }
    try {
      final res = await _dio.post('/auth/2fa/recovery-codes/regenerate');
      final data = Map<String, dynamic>.from(res.data as Map);
      final rawCodes = data['recovery_codes'] as List<dynamic>? ?? const [];
      return (
        ok: true,
        recoveryCodes: rawCodes.map((e) => e.toString()).toList(),
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, recoveryCodes: const <String>[], error: detail ?? 'Failed to regenerate backup codes.');
    } catch (e) {
      return (
        ok: false,
        recoveryCodes: const <String>[],
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'recovery codes'),
      );
    }
  }

  Future<({bool ok, List<Map<String, dynamic>> devices, String? error})> listTrustedDevices() async {
    if (state is! Authenticated) {
      return (ok: false, devices: const <Map<String, dynamic>>[], error: 'Please sign in first.');
    }
    try {
      final token = await _tokenStorage.getTrustedDeviceToken();
      final res = await _dio.get(
        '/auth/trusted-devices',
        options: (token != null && token.isNotEmpty)
            ? Options(headers: {'X-Device-Token': token})
            : null,
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final rawList = data['devices'] as List<dynamic>? ?? const [];
      return (
        ok: true,
        devices: rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, devices: const <Map<String, dynamic>>[], error: detail ?? 'Failed to load trusted devices.');
    } catch (e) {
      return (
        ok: false,
        devices: const <Map<String, dynamic>>[],
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'trusted devices'),
      );
    }
  }

  Future<({bool ok, String? error})> revokeTrustedDevice(int deviceId) async {
    if (state is! Authenticated) {
      return (ok: false, error: 'Please sign in first.');
    }
    try {
      await _dio.delete('/auth/trusted-devices/$deviceId');
      return (ok: true, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, error: detail ?? 'Failed to revoke trusted device.');
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'revoke device'),
      );
    }
  }

  Future<({bool ok, String? message, String? error})> revokeAllTrustedDevices() async {
    if (state is! Authenticated) {
      return (ok: false, message: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.delete('/auth/trusted-devices');
      await _tokenStorage.clearTrustedDeviceToken();
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : const <String, dynamic>{};
      return (
        ok: true,
        message: data['message']?.toString() ?? 'All trusted devices revoked.',
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, message: null, error: detail ?? 'Failed to revoke trusted devices.');
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'revoke devices'),
      );
    }
  }

  Future<({
    bool ok,
    List<Map<String, dynamic>> sessions,
    bool isStaffCapped,
    int? maxSessions,
    String? error,
  })> listActiveSessions() async {
    if (state is! Authenticated) {
      return (
        ok: false,
        sessions: const <Map<String, dynamic>>[],
        isStaffCapped: false,
        maxSessions: null,
        error: 'Please sign in first.',
      );
    }
    try {
      final res = await _dio.get('/auth/sessions');
      final data = Map<String, dynamic>.from(res.data as Map);
      final rawList = data['sessions'] as List<dynamic>? ?? const [];
      return (
        ok: true,
        sessions: rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        isStaffCapped: data['is_staff_capped'] as bool? ?? false,
        maxSessions: (data['max_concurrent_sessions'] as num?)?.toInt(),
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        ok: false,
        sessions: const <Map<String, dynamic>>[],
        isStaffCapped: false,
        maxSessions: null,
        error: detail ?? 'Failed to load active sessions.',
      );
    } catch (e) {
      return (
        ok: false,
        sessions: const <Map<String, dynamic>>[],
        isStaffCapped: false,
        maxSessions: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'active sessions'),
      );
    }
  }

  Future<({bool ok, String? error})> revokeActiveSession(int sessionId) async {
    if (state is! Authenticated) {
      return (ok: false, error: 'Please sign in first.');
    }
    try {
      await _dio.delete('/auth/sessions/$sessionId');
      return (ok: true, error: null);
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, error: detail ?? 'Failed to revoke session.');
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'revoke session'),
      );
    }
  }

  Future<({bool ok, String? message, String? error})> revokeOtherSessions() async {
    if (state is! Authenticated) {
      return (ok: false, message: null, error: 'Please sign in first.');
    }
    try {
      final res = await _dio.delete('/auth/sessions');
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : const <String, dynamic>{};
      return (
        ok: true,
        message: data['message']?.toString() ?? 'Signed out other devices.',
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, message: null, error: detail ?? 'Failed to sign out other devices.');
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'sign out devices'),
      );
    }
  }

  Future<({bool ok, List<Map<String, dynamic>> events, String? error})> listSecurityEvents({
    int limit = 40,
  }) async {
    if (state is! Authenticated) {
      return (ok: false, events: const <Map<String, dynamic>>[], error: 'Please sign in first.');
    }
    try {
      final res = await _dio.get('/auth/security-events', queryParameters: {'limit': limit});
      final data = Map<String, dynamic>.from(res.data as Map);
      final rawList = data['events'] as List<dynamic>? ?? const [];
      return (
        ok: true,
        events: rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        error: null,
      );
    } on DioException catch (e) {
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (ok: false, events: const <Map<String, dynamic>>[], error: detail ?? 'Failed to load security log.');
    } catch (e) {
      return (
        ok: false,
        events: const <Map<String, dynamic>>[],
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'security log'),
      );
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
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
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
      final detail = AppErrorFormatter.extractDetailMessage(e.response?.data);
      return (
        available: false,
        message: detail ?? 'Unable to verify email.',
      );
    } catch (_) {
      return (available: false, message: 'Network error verifying email.');
    }
  }

  Future<void> logout() async {
    final activeUserId =
        state is Authenticated ? (state as Authenticated).user.id : null;
    final refreshToken = await _tokenStorage.getRefreshToken();
    if (refreshToken != null) {
      try {
        await _dio.post('/auth/logout', data: {'refresh_token': refreshToken});
      } catch (_) {}
    }
    await _tokenStorage.clearTokens();
    await _clearUserCaches(clearOfflineQueue: true, userId: activeUserId);
    state = const Unauthenticated();
  }

  /// Clears all local session credentials, trusted device token, user caches,
  /// ETag cache, and pending offline mutations after `DELETE /auth/me` without
  /// issuing a failing post-delete `/auth/logout` request.
  Future<void> clearLocalAfterAccountDeletion({int? deletedUserId}) async {
    final effectiveUserId = deletedUserId ??
        (state is Authenticated ? (state as Authenticated).user.id : null);
    await _tokenStorage.clearTokens();
    await _tokenStorage.clearTrustedDeviceToken();
    await _clearUserCaches(clearOfflineQueue: true, userId: effectiveUserId);
    if (mounted) {
      state = const Unauthenticated();
    }
  }

  /// Extracts `(code, state)` from either an OAuth callback URI (`anitrack://oauth/anilist/callback?code=...&state=...`)
  /// or a raw authorization code paired with the original CSRF [fallbackState].
  static ({String code, String? state}) parseAniListCallbackInput(
    String rawInput, {
    String? fallbackState,
  }) {
    final clean = rawInput.trim();
    final parsed = Uri.tryParse(clean);
    if (parsed != null &&
        parsed.hasQuery &&
        (parsed.queryParameters.containsKey('code') ||
            parsed.queryParameters.containsKey('error'))) {
      return (
        code: (parsed.queryParameters['code'] ?? '').trim(),
        state: parsed.queryParameters['state']?.trim() ?? fallbackState,
      );
    }
    return (code: clean, state: fallbackState);
  }

  Future<({bool ok, AniListAuthorizeUrlResult? data, String? error})>
      fetchAniListAuthorizeUrl({
    String purpose = 'login',
    String? redirectUri,
  }) async {
    try {
      final path = purpose == 'login'
          ? '/auth/anilist/login-url'
          : '/auth/anilist/authorize-url';
      final res = await _dio.get(
        path,
        queryParameters: {
          if (purpose != 'login') 'purpose': purpose,
          if (redirectUri != null && redirectUri.trim().isNotEmpty)
            'redirect_uri': redirectUri.trim(),
        },
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      return (
        ok: true,
        data: AniListAuthorizeUrlResult(
          authorizeUrl: data['authorize_url'] as String,
          state: data['state'] as String,
          redirectUri: data['redirect_uri'] as String,
        ),
        error: null,
      );
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Unable to start AniList OAuth authorization.';
      return (ok: false, data: null, error: msg);
    } catch (e) {
      return (
        ok: false,
        data: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'AniList sign in'),
      );
    }
  }

  Future<LoginAttemptResult> completeAniListOAuthCallback({
    required String code,
    required String state,
    String? redirectUri,
  }) async {
    this.state = const AuthLoading();
    try {
      final trustedToken = await _tokenStorage.getTrustedDeviceToken();
      final fingerprint = await DeviceFingerprintUtil.getOrComputeFingerprint();
      final res = await _dio.post(
        '/auth/anilist/callback',
        data: {
          'code': code.trim(),
          'state': state.trim(),
          if (redirectUri != null && redirectUri.trim().isNotEmpty)
            'redirect_uri': redirectUri.trim(),
          if (trustedToken != null && trustedToken.isNotEmpty)
            'trusted_device_token': trustedToken,
          'device_fingerprint': fingerprint,
        },
      );
      final rawData = res.data;
      if (rawData is! Map) {
        const msg = 'Unexpected AniList OAuth response.';
        this.state = const Unauthenticated(error: msg);
        return const LoginAttemptResult(ok: false, error: msg);
      }
      final data = Map<String, dynamic>.from(rawData);
      final challenge = _parseTwoFactorChallenge(data);
      if (challenge != null) {
        this.state = const Unauthenticated();
        return LoginAttemptResult(ok: false, challenge: challenge);
      }

      await _completeAuthSession(data);
      return const LoginAttemptResult(
        ok: true,
        deliveryStatus: 'verified',
        deliveryChannel: 'anilist_oauth',
      );
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'AniList sign-in verification failed.';
      this.state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg, deliveryStatus: 'failed');
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'AniList sign in');
      this.state = Unauthenticated(error: msg);
      return LoginAttemptResult(ok: false, error: msg, deliveryStatus: 'failed');
    }
  }

  Future<({bool ok, AniListLinkStatus? status, String? error})>
      linkAniListAccount({
    required String code,
    required String state,
    String? redirectUri,
  }) async {
    try {
      final res = await _dio.post(
        '/auth/anilist/link',
        data: {
          'code': code.trim(),
          'state': state.trim(),
          if (redirectUri != null && redirectUri.trim().isNotEmpty)
            'redirect_uri': redirectUri.trim(),
        },
      );
      final parsed = AniListLinkStatus.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
      return (ok: true, status: parsed, error: null);
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Unable to link AniList account.';
      return (ok: false, status: null, error: msg);
    } catch (e) {
      return (
        ok: false,
        status: null,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'link AniList'),
      );
    }
  }

  Future<({bool ok, String? error})> unlinkAniListAccount() async {
    try {
      await _dio.delete('/auth/anilist/unlink');
      return (ok: true, error: null);
    } on DioException catch (e) {
      final msg = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Unable to disconnect AniList account.';
      return (ok: false, error: msg);
    } catch (e) {
      return (
        ok: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'unlink AniList'),
      );
    }
  }
}

final authStateProvider = StateNotifierProvider<AuthStateNotifier, AuthState>((ref) {
  final notifier = AuthStateNotifier(
    ref.watch(dioProvider),
    ref.watch(tokenStorageProvider),
    ref.watch(dataCacheServiceProvider),
    offlineQueue: ref.watch(offlineMutationQueueProvider),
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

final authProvidersCapabilitiesProvider =
    FutureProvider<AuthProvidersCapabilities>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/auth/providers');
  if (res.data is Map) {
    return AuthProvidersCapabilities.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }
  return const AuthProvidersCapabilities();
});

final anilistLinkStatusProvider =
    FutureProvider<AniListLinkStatus>((ref) async {
  final isAuthed = ref.watch(isAuthenticatedProvider);
  if (!isAuthed) return const AniListLinkStatus(linked: false);
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/auth/anilist/status');
  if (res.data is Map) {
    return AniListLinkStatus.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }
  return const AniListLinkStatus(linked: false);
});
