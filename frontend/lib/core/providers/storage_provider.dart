import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:anitrack/core/constants/app_constants.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

class TokenStorage {
  final FlutterSecureStorage _storage;
  String? _cachedAccessToken;
  bool _accessTokenLoaded = false;
  String? _cachedRefreshToken;
  bool _refreshTokenLoaded = false;

  TokenStorage(this._storage);

  Future<void> saveTokens({required String accessToken, String? refreshToken}) async {
    _cachedAccessToken = accessToken;
    _accessTokenLoaded = true;
    await _storage.write(key: AppConstants.tokenKey, value: accessToken);
    if (refreshToken != null) {
      _cachedRefreshToken = refreshToken;
      _refreshTokenLoaded = true;
      await _storage.write(key: AppConstants.refreshTokenKey, value: refreshToken);
    }
  }

  Future<String?> getAccessToken() async {
    if (_accessTokenLoaded) return _cachedAccessToken;
    _cachedAccessToken = await _storage.read(key: AppConstants.tokenKey);
    _accessTokenLoaded = true;
    return _cachedAccessToken;
  }

  Future<String?> getRefreshToken() async {
    if (_refreshTokenLoaded) return _cachedRefreshToken;
    _cachedRefreshToken = await _storage.read(key: AppConstants.refreshTokenKey);
    _refreshTokenLoaded = true;
    return _cachedRefreshToken;
  }

  Future<void> clearTokens() async {
    _cachedAccessToken = null;
    _accessTokenLoaded = true;
    _cachedRefreshToken = null;
    _refreshTokenLoaded = true;
    await _storage.delete(key: AppConstants.tokenKey);
    await _storage.delete(key: AppConstants.refreshTokenKey);
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return TokenStorage(ref.watch(secureStorageProvider));
});
