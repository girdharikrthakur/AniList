import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;
  _FakeAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

ResponseBody _jsonBody(Object data, int statusCode, {Map<String, List<String>> headers = const {}}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
      ...headers,
    },
  );
}

void main() {
  group('TokenStorage resilience', () {
    test('transient read failure preserves stored token instead of deleting it', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: AppConstants.refreshTokenKey))
          .thenThrow(Exception('Platform Keystore temporarily locked'));

      final storage = TokenStorage(secure);
      final token = await storage.getRefreshToken();

      expect(token, isNull);
      verifyNever(() => secure.delete(key: AppConstants.refreshTokenKey));
    });

    test('explicit AEAD/padding corruption deletes corrupted entry safely', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: AppConstants.tokenKey))
          .thenThrow(Exception('javax.crypto.AEADBadTagException: mac check failed'));
      when(() => secure.delete(key: AppConstants.tokenKey))
          .thenAnswer((_) async {});

      final storage = TokenStorage(secure);
      final token = await storage.getAccessToken();

      expect(token, isNull);
      verify(() => secure.delete(key: AppConstants.tokenKey)).called(1);
    });
  });

  group('AuthInterceptor session expiry isolation', () {
    test('external OAuth 401 never triggers refresh, token clear, or session expiry', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((inv) async {
        final k = inv.namedArguments[#key] as String;
        if (k == AppConstants.tokenKey) return 'access_valid';
        if (k == AppConstants.refreshTokenKey) return 'refresh_valid';
        return null;
      });
      when(() => secure.write(key: any(named: 'key'), value: any(named: 'value')))
          .thenAnswer((_) async {});

      var expiredCallbacks = 0;
      var refreshCalls = 0;
      const baseUrl = 'http://test.local/api/v1';

      final serviceDio = Dio(BaseOptions(baseUrl: baseUrl));
      serviceDio.httpClientAdapter = _FakeAdapter((opts) async {
        if (opts.path.contains('/auth/refresh')) refreshCalls++;
        return _jsonBody({'detail': 'unexpected'}, 500);
      });

      final mainDio = Dio(BaseOptions(baseUrl: baseUrl));
      mainDio.httpClientAdapter = _FakeAdapter((opts) async {
        return _jsonBody(
          {'detail': 'AniList OAuth token has expired.'},
          401,
          headers: {
            'x-auth-scope': ['external_oauth'],
          },
        );
      });

      final storage = TokenStorage(secure);
      mainDio.interceptors.add(
        AuthInterceptor(
          storage,
          serviceDio: serviceDio,
          onSessionExpired: () => expiredCallbacks++,
        ),
      );

      await expectLater(
        () => mainDio.post('/watchlist/sync/anilist'),
        throwsA(isA<DioException>()),
      );

      expect(refreshCalls, 0);
      expect(expiredCallbacks, 0);
      expect(await storage.getRefreshToken(), 'refresh_valid');
      verifyNever(() => secure.delete(key: any(named: 'key')));
    });

    test('transient 503 on /auth/refresh keeps tokens and tags _refresh_transient_error', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((inv) async {
        final k = inv.namedArguments[#key] as String;
        if (k == AppConstants.tokenKey) return 'access_old';
        if (k == AppConstants.refreshTokenKey) return 'refresh_keep';
        return null;
      });

      var expiredCallbacks = 0;
      const baseUrl = 'http://test.local/api/v1';
      final serviceDio = Dio(BaseOptions(baseUrl: baseUrl));
      serviceDio.httpClientAdapter = _FakeAdapter((opts) async {
        return _jsonBody({'detail': 'Service temporarily unavailable'}, 503);
      });

      final mainDio = Dio(BaseOptions(baseUrl: baseUrl));
      mainDio.httpClientAdapter = _FakeAdapter((opts) async {
        return _jsonBody({'detail': 'Token expired'}, 401);
      });

      final storage = TokenStorage(secure);
      mainDio.interceptors.add(
        AuthInterceptor(
          storage,
          serviceDio: serviceDio,
          onSessionExpired: () => expiredCallbacks++,
        ),
      );

      DioException? caught;
      try {
        await mainDio.get('/auth/me');
      } on DioException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.requestOptions.extra['_refresh_transient_error'], isTrue);
      expect(expiredCallbacks, 0);
      expect(await storage.getRefreshToken(), 'refresh_keep');
      verifyNever(() => secure.delete(key: any(named: 'key')));
    });

    test('401 rejection on /auth/refresh clears tokens and emits session expired', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((inv) async {
        final k = inv.namedArguments[#key] as String;
        if (k == AppConstants.tokenKey) return 'access_old';
        if (k == AppConstants.refreshTokenKey) return 'refresh_revoked';
        return null;
      });
      when(() => secure.delete(key: any(named: 'key'))).thenAnswer((_) async {});

      var expiredCallbacks = 0;
      const baseUrl = 'http://test.local/api/v1';
      final serviceDio = Dio(BaseOptions(baseUrl: baseUrl));
      serviceDio.httpClientAdapter = _FakeAdapter((opts) async {
        return _jsonBody({'detail': 'Invalid or expired refresh token.'}, 401);
      });

      final mainDio = Dio(BaseOptions(baseUrl: baseUrl));
      mainDio.httpClientAdapter = _FakeAdapter((opts) async {
        return _jsonBody({'detail': 'Could not validate credentials'}, 401);
      });

      final storage = TokenStorage(secure);
      mainDio.interceptors.add(
        AuthInterceptor(
          storage,
          serviceDio: serviceDio,
          onSessionExpired: () => expiredCallbacks++,
        ),
      );

      await expectLater(
        () => mainDio.get('/auth/me'),
        throwsA(isA<DioException>()),
      );

      expect(expiredCallbacks, 1);
      expect(await storage.getRefreshToken(), isNull);
      verify(() => secure.delete(key: AppConstants.tokenKey)).called(1);
      verify(() => secure.delete(key: AppConstants.refreshTokenKey)).called(1);
    });
  });
}
