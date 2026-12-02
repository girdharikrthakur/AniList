import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:anitrack/core/constants/app_constants.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

/// Resilient wrapper around [FlutterSecureStorage] with in-memory caching and
/// safe recovery from platform KeyStore / Keychain read errors.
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

  Future<String?> _safeRead(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      developer.log(
        'SecureStorage read failed for $key, clearing corrupted entry: $e',
        name: 'AniTrack.Storage',
      );
      await _safeDelete(key);
      return null;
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
    if (_accessTokenLoaded) return _cachedAccessToken;
    _cachedAccessToken = await _safeRead(AppConstants.tokenKey);
    _accessTokenLoaded = true;
    return _cachedAccessToken;
  }

  Future<String?> getRefreshToken() async {
    if (_refreshTokenLoaded) return _cachedRefreshToken;
    _cachedRefreshToken = await _safeRead(AppConstants.refreshTokenKey);
    _refreshTokenLoaded = true;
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
    if (_trustedDeviceLoaded) return _cachedTrustedDeviceToken;
    _cachedTrustedDeviceToken = await _safeRead(_trustedDeviceKey);
    _trustedDeviceLoaded = true;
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
