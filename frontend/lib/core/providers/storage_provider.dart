import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:anitrack/core/constants/app_constants.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

/// Resilient wrapper around [FlutterSecureStorage] with in-memory caching and
/// safe recovery from platform KeyStore / Keychain read errors without deleting
/// valid tokens on transient locks or non-HTTPS WebCrypto restrictions.
class TokenStorage {
  static const String _trustedDeviceKey = 'anitrack_trusted_device_token';
  final FlutterSecureStorage _storage;
  String? _cachedAccessToken;
  bool _accessTokenLoaded = false;
  String? _cachedRefreshToken;
  bool _refreshTokenLoaded = false;
  String? _cachedTrustedDeviceToken;
  bool _trustedDeviceLoaded = false;

  TokenStorage(this._storage);

  static bool _isCryptoCorruptionError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('badpadding') ||
        msg.contains('aeadbadtag') ||
        msg.contains('invalidciphertext') ||
        msg.contains('decryption failed') ||
        msg.contains('bad decrypt') ||
        msg.contains('mac check') ||
        msg.contains('corrupt');
  }

  Future<({String? value, bool readFailed})> _safeReadDetailed(String key) async {
    try {
      return (value: await _storage.read(key: key), readFailed: false);
    } catch (e) {
      if (_isCryptoCorruptionError(e)) {
        developer.log(
          'SecureStorage entry corrupted for $key, deleting unreadable key: $e',
          name: 'AniTrack.Storage',
        );
        await _safeDelete(key);
      } else {
        developer.log(
          'Transient SecureStorage read error for $key (preserving entry): $e',
          name: 'AniTrack.Storage',
        );
      }
      return (value: null, readFailed: true);
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (e) {
      developer.log(
        'SecureStorage write failed for $key: $e',
        name: 'AniTrack.Storage',
      );
    }
  }

  Future<void> _safeDelete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      developer.log(
        'SecureStorage delete failed for $key: $e',
        name: 'AniTrack.Storage',
      );
    }
  }

  Future<void> saveTokens({required String accessToken, String? refreshToken}) async {
    _cachedAccessToken = accessToken;
    _accessTokenLoaded = true;
    await _safeWrite(AppConstants.tokenKey, accessToken);
    if (refreshToken != null) {
      _cachedRefreshToken = refreshToken;
      _refreshTokenLoaded = true;
      await _safeWrite(AppConstants.refreshTokenKey, refreshToken);
    }
  }

  Future<String?> getAccessToken() async {
    if (_accessTokenLoaded && !kIsWeb) return _cachedAccessToken;
    final res = await _safeReadDetailed(AppConstants.tokenKey);
    if (res.readFailed && _accessTokenLoaded) {
      return _cachedAccessToken;
    }
    if (!res.readFailed || !_accessTokenLoaded) {
      _cachedAccessToken = res.value;
      _accessTokenLoaded = true;
    }
    return _cachedAccessToken;
  }

  Future<String?> getRefreshToken() async {
    if (_refreshTokenLoaded && !kIsWeb) return _cachedRefreshToken;
    final res = await _safeReadDetailed(AppConstants.refreshTokenKey);
    if (res.readFailed && _refreshTokenLoaded) {
      return _cachedRefreshToken;
    }
    if (!res.readFailed || !_refreshTokenLoaded) {
      _cachedRefreshToken = res.value;
      _refreshTokenLoaded = true;
    }
    return _cachedRefreshToken;
  }

  Future<void> clearTokens() async {
    _cachedAccessToken = null;
    _accessTokenLoaded = true;
    _cachedRefreshToken = null;
    _refreshTokenLoaded = true;
    await _safeDelete(AppConstants.tokenKey);
    await _safeDelete(AppConstants.refreshTokenKey);
  }

  Future<void> saveTrustedDeviceToken(String token) async {
    _cachedTrustedDeviceToken = token;
    _trustedDeviceLoaded = true;
    await _safeWrite(_trustedDeviceKey, token);
  }

  Future<String?> getTrustedDeviceToken() async {
    if (_trustedDeviceLoaded && !kIsWeb) return _cachedTrustedDeviceToken;
    final res = await _safeReadDetailed(_trustedDeviceKey);
    if (res.readFailed && _trustedDeviceLoaded) {
      return _cachedTrustedDeviceToken;
    }
    if (!res.readFailed || !_trustedDeviceLoaded) {
      _cachedTrustedDeviceToken = res.value;
      _trustedDeviceLoaded = true;
    }
    return _cachedTrustedDeviceToken;
  }

  Future<void> clearTrustedDeviceToken() async {
    _cachedTrustedDeviceToken = null;
    _trustedDeviceLoaded = true;
    await _safeDelete(_trustedDeviceKey);
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return TokenStorage(ref.watch(secureStorageProvider));
});
