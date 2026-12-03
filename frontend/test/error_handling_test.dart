import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/anime_detail/screens/anime_detail_screen.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

DioException _makeDioError({
  required DioExceptionType type,
  int? statusCode,
  dynamic data,
  String? message,
}) {
  final req = RequestOptions(path: '/anime/466');
  return DioException(
    requestOptions: req,
    type: type,
    message: message,
    response: statusCode != null
        ? Response(requestOptions: req, statusCode: statusCode, data: data)
        : null,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AppErrorFormatter', () {
    test('maps 404 anime DioException to clean Anime Unavailable message', () {
      final err = _makeDioError(
        type: DioExceptionType.badResponse,
        statusCode: 404,
        data: {'detail': 'Anime with ID 466 not found'},
        message: 'Anime with ID 466 not found',
      );

      final formatted = AppErrorFormatter.format(err, fallbackSubject: 'anime');
      expect(formatted.kind, AppErrorKind.notFound);
      expect(formatted.title, 'Anime Unavailable');
      expect(formatted.message, isNot(contains('DioException')));
      expect(formatted.message, isNot(contains('466')));
    });

    test('maps 404 voice actor DioException to clean Voice Actor Unavailable message', () {
      final err = _makeDioError(
        type: DioExceptionType.badResponse,
        statusCode: 404,
        data: {'detail': "Voice actor 'Hisako Kotobuki' not found in database or catalog"},
        message: "Voice actor 'Hisako Kotobuki' not found in database or catalog",
      );

      final formatted = AppErrorFormatter.format(err, fallbackSubject: 'voice actor');
      expect(formatted.kind, AppErrorKind.notFound);
      expect(formatted.title, 'Voice Actor Unavailable');
      expect(formatted.message, 'Voice actor data is not available.');
      expect(formatted.message, isNot(contains('DioException')));
      expect(formatted.message, isNot(contains('Hisako Kotobuki')));
    });

    test('maps timeout, network, auth, rate limit, and server DioExceptions cleanly', () {
      final timeout = AppErrorFormatter.format(
        _makeDioError(type: DioExceptionType.receiveTimeout),
      );
      expect(timeout.kind, AppErrorKind.timeout);
      expect(timeout.title, 'Connection Timed Out');

      final network = AppErrorFormatter.format(
        _makeDioError(type: DioExceptionType.connectionError),
      );
      expect(network.kind, AppErrorKind.network);
      expect(network.title, 'Connection Unavailable');

      final unauthorized = AppErrorFormatter.format(
        _makeDioError(type: DioExceptionType.badResponse, statusCode: 401),
      );
      expect(unauthorized.kind, AppErrorKind.unauthorized);

      final forbidden = AppErrorFormatter.format(
        _makeDioError(type: DioExceptionType.badResponse, statusCode: 403),
      );
      expect(forbidden.kind, AppErrorKind.forbidden);

      final rateLimited = AppErrorFormatter.format(
        _makeDioError(type: DioExceptionType.badResponse, statusCode: 429),
      );
      expect(rateLimited.kind, AppErrorKind.rateLimited);

      final server = AppErrorFormatter.format(
        _makeDioError(type: DioExceptionType.badResponse, statusCode: 503),
      );
      expect(server.kind, AppErrorKind.server);
    });

    test('strips raw exception prefixes and never leaks technical errors', () {
      final formatErr = AppErrorFormatter.format(const FormatException('Unexpected character'));
      expect(formatErr.kind, AppErrorKind.format);
      expect(formatErr.message, isNot(contains('FormatException')));

      final stateErr = AppErrorFormatter.format(StateError('Bad state'));
      expect(stateErr.message, isNot(contains('Bad state')));

      final stringErr = AppErrorFormatter.format(
        'Failed to load anime details: DioException [bad response]: Anime with ID 466 not found',
        fallbackSubject: 'anime',
      );
      expect(stringErr.kind, AppErrorKind.notFound);
      expect(stringErr.title, 'Anime Unavailable');
      expect(stringErr.message, isNot(contains('DioException')));
    });
  });

  group('Custom fallback page and guarded dialog navigation', () {
    testWidgets('ErrorStateWidget.fromError shows custom styled view without raw exceptions',
        (tester) async {
      final err = _makeDioError(
        type: DioExceptionType.badResponse,
        statusCode: 500,
        message: 'Internal error',
      );

      var retried = false;
      var wentBack = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ErrorStateWidget.fromError(
              error: err,
              subject: 'anime',
              onRetry: () => retried = true,
              secondaryLabel: 'Back to Discover',
              onSecondaryAction: () => wentBack = true,
            ),
          ),
        ),
      );

      expect(find.text('Server Temporarily Unavailable'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('Back to Discover'), findsOneWidget);

      await tester.tap(find.text('Try Again'));
      await tester.pump();
      expect(retried, isTrue);

      await tester.tap(find.text('Back to Discover'));
      await tester.pump();
      expect(wentBack, isTrue);
    });

    testWidgets('GuardedNavigation.openAnimeDetail opens page and shows full-screen error with Try Again',
        (tester) async {
      final err = _makeDioError(
        type: DioExceptionType.badResponse,
        statusCode: 404,
        data: {'detail': 'Anime with ID 466 not found'},
      );

      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, _) => Consumer(
              builder: (context, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => GuardedNavigation.openAnimeDetail(
                      context,
                      ref,
                      animeId: 466,
                    ),
                    child: const Text('Open Anime 466'),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/anime/:id',
            builder: (_, state) => AnimeDetailScreen(
              animeId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailProvider(466).overrideWith((ref) => Future.error(err)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      await tester.tap(find.text('Open Anime 466'));
      await tester.pumpAndSettle();

      // Successfully pushed to AnimeDetailScreen and shows full-screen error with Try Again
      expect(find.byType(AnimeDetailScreen), findsOneWidget);
      expect(find.text('Anime Unavailable'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('Back to Discover'), findsOneWidget);
    });

    testWidgets('Direct push to AnimeDetailScreen does not auto-pop; shows full-screen error with Try Again',
        (tester) async {
      final err = _makeDioError(
        type: DioExceptionType.badResponse,
        statusCode: 503,
        message: 'Server unreachable',
      );

      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.push('/anime/466'),
                  child: const Text('Direct Push'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/anime/:id',
            builder: (_, state) => AnimeDetailScreen(
              animeId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailProvider(466).overrideWith((ref) => Future.error(err)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      await tester.tap(find.text('Direct Push'));
      await tester.pumpAndSettle();

      // Does NOT auto-pop; renders full-screen error page with Try Again
      expect(find.byType(AnimeDetailScreen), findsOneWidget);
      expect(find.text('Server Temporarily Unavailable'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('Back to Discover'), findsOneWidget);
    });

    testWidgets('Standalone AnimeDetailScreen (!canPop) shows custom fallback page without exception',
        (tester) async {
      final err = _makeDioError(
        type: DioExceptionType.connectionError,
      );

      final router = GoRouter(
        initialLocation: '/anime/466',
        routes: [
          GoRoute(
            path: '/discover',
            builder: (_, _) => const Scaffold(body: Text('Discover Root')),
          ),
          GoRoute(
            path: '/anime/:id',
            builder: (_, state) => AnimeDetailScreen(
              animeId: int.parse(state.pathParameters['id']!),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailProvider(466).overrideWith((ref) => Future.error(err)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connection Unavailable'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.text('Back to Discover'), findsOneWidget);

      await tester.tap(find.text('Back to Discover'));
      await tester.pumpAndSettle();
      expect(find.text('Discover Root'), findsOneWidget);
    });
  });
}
