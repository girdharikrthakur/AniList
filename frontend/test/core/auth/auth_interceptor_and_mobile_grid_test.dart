import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';

class _InMemoryTokenStorage extends TokenStorage {
  String? access;
  String? refresh;
  int clearCount = 0;

  _InMemoryTokenStorage({this.access, this.refresh})
      : super(const FlutterSecureStorage());

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<void> saveTokens({required String accessToken, String? refreshToken}) async {
    access = accessToken;
    if (refreshToken != null) refresh = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    clearCount++;
    access = null;
    refresh = null;
  }
}

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  test('AuthInterceptor does not clear tokens on 403 refresh response', () async {
    final storage = _InMemoryTokenStorage(access: 'old-access', refresh: 'ref-1');
    var expiredFired = false;

    final serviceDio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = _StubAdapter((_) async {
        return ResponseBody.fromString('{"detail":"blocked"}', 403, headers: {
          Headers.contentTypeHeader: ['application/json'],
        });
      });

    final interceptor = AuthInterceptor(
      storage,
      serviceDio: serviceDio,
      onSessionExpired: () => expiredFired = true,
    );

    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..interceptors.add(interceptor)
      ..httpClientAdapter = _StubAdapter((_) async {
        return ResponseBody.fromString('{"detail":"expired"}', 401, headers: {
          Headers.contentTypeHeader: ['application/json'],
        });
      });

    await expectLater(dio.get('/watchlist'), throwsA(isA<DioException>()));
    expect(storage.clearCount, 0);
    expect(storage.access, 'old-access');
    expect(expiredFired, isFalse);
  });

  test('AuthInterceptor reuses rotated token instead of wiping session on stale 401',
      () async {
    final storage = _InMemoryTokenStorage(access: 'new-access', refresh: 'ref-2');
    var expiredFired = false;
    var retriedWithHeader = '';

    final serviceDio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = _StubAdapter((opts) async {
        retriedWithHeader = opts.headers['Authorization']?.toString() ?? '';
        return ResponseBody.fromString('{"ok":true}', 200, headers: {
          Headers.contentTypeHeader: ['application/json'],
        });
      });

    final interceptor = AuthInterceptor(
      storage,
      serviceDio: serviceDio,
      onSessionExpired: () => expiredFired = true,
    );

    // Manually invoke onError simulating an in-flight request that had sent stale token 'old-access'
    final req = RequestOptions(
      path: '/watchlist',
      baseUrl: 'http://test/api/v1',
      headers: {'Authorization': 'Bearer old-access'},
    );
    final err = DioException(
      requestOptions: req,
      response: Response(requestOptions: req, statusCode: 401),
      type: DioExceptionType.badResponse,
    );

    final handler = _CaptureErrorHandler();
    interceptor.onError(err, handler);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(retriedWithHeader, 'Bearer new-access');
    expect(handler.resolved?.statusCode, 200);
    expect(storage.clearCount, 0);
    expect(expiredFired, isFalse);
  });

  test('AnimeGridDelegate enforces 3 larger cards across mobile widths', () {
    for (final width in [360.0, 390.0, 412.0, 430.0, 520.0]) {
      for (final sizeMode in ['compact', 'default', 'large']) {
        final layout = AnimeGridDelegate.computeLayout(
          maxWidth: width,
          gridCardSize: sizeMode,
        );
        expect(layout.crossAxisCount, 3,
            reason: 'Expected 3 columns at width=$width size=$sizeMode');
        final expectedCardWidth = (width - 16.0 - 16.0) / 3.0;
        expect(layout.cardWidth, closeTo(expectedCardWidth, 0.1));
      }
    }
  });

  testWidgets('ScreenContext.horizontalCardWidth matches larger 3-card mobile sizing',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    double? cardWidth;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            cardWidth = ScreenContext.of(context).horizontalCardWidth();
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(cardWidth, greaterThanOrEqualTo(116.0));
  });
}

class _CaptureErrorHandler extends ErrorInterceptorHandler {
  Response<dynamic>? resolved;

  @override
  void resolve(Response<dynamic> response) {
    resolved = response;
  }

  @override
  void next(DioException err) {}
}
