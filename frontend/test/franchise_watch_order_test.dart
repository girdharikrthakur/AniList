import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/widgets/franchise_timeline_graph.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';

class _EmptyWatchlistNotifier extends WatchlistNotifier {
  _EmptyWatchlistNotifier(super.dio, super.cache, super.ref);
}

class _ResolveAdapter implements HttpClientAdapter {
  bool shouldResolve = true;
  int resolvedCalls = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.contains('/anime/resolve')) {
      resolvedCalls += 1;
      if (shouldResolve) {
        return ResponseBody.fromString(
          '{"id": 777, "anilist_id": 1735, "mal_id": 1735}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString(
        '{"detail": "Not found"}',
        404,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString('{}', 404);
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Clicking franchise watch order card resolves in-app instead of opening external URL',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _ResolveAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'));
    dio.httpClientAdapter = adapter;

    const anime = AnimeDetailModel(
      id: 10,
      titleRomaji: 'Naruto',
      titleEnglish: 'Naruto',
      relations: [
        AnimeRelationModel(
          animeId: null,
          relation: 'Sequel',
          title: 'Naruto: Shippuden',
          malId: 1735,
          url: 'https://myanimelist.net/anime/1735',
          storyOrderWeight: 2,
          isCanon: true,
        ),
      ],
    );

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: SingleChildScrollView(
              child: FranchiseTimelineGraph(anime: anime),
            ),
          ),
        ),
        GoRoute(
          path: '/anime/:id',
          builder: (_, state) => Scaffold(
            body: Text('InAppAnimeDetail:${state.pathParameters['id']}'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          isAuthenticatedProvider.overrideWithValue(false),
          watchlistProvider.overrideWith(
            (ref) => _EmptyWatchlistNotifier(dio, DataCacheService(), ref),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Naruto: Shippuden'), findsWidgets);

    // 1. Tap the franchise relation card with null animeId and an external URL
    await tester.tap(find.text('Naruto: Shippuden').last);
    await tester.pumpAndSettle();

    expect(adapter.resolvedCalls, 1);
    expect(find.text('InAppAnimeDetail:777'), findsOneWidget);

    // Pop back and verify failed resolve shows in-app warning instead of external launch
    router.pop();
    await tester.pumpAndSettle();

    adapter.shouldResolve = false;
    await tester.tap(find.text('Naruto: Shippuden').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));

    expect(adapter.resolvedCalls, 2);
    expect(
      find.text('"Naruto: Shippuden" is not yet available in the catalog.'),
      findsOneWidget,
    );

    InAppNotification.dismiss();
    await tester.pump(const Duration(milliseconds: 250));
  });
}
