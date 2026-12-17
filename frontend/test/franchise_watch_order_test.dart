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

  testWidgets(
      'FranchiseTimelineGraph excludes Manga/Novel print sources and hides when no anime relations exist',
      (tester) async {
    final dio = Dio();
    final adapter = _ResolveAdapter();
    dio.httpClientAdapter = adapter;

    const anime = AnimeDetailModel(
      id: 42,
      anilistId: 1000,
      titleRomaji: 'The Exiled Heavy Knight Knows How to Game the System',
      format: 'TV',
      seasonYear: 2026,
      episodes: 26,
      relations: [
        AnimeRelationModel(
          animeId: null,
          relation: 'Alternative',
          title: 'Tsuihou Sareta Tensei Juukishi wa Game Chishiki de Musou suru',
          anilistId: 149200,
          mediaType: 'MANGA',
          type: 'NOVEL',
          seasonYear: 2021,
          url: 'https://anilist.co/manga/149200',
          storyOrderWeight: 4,
          isCanon: false,
        ),
        AnimeRelationModel(
          animeId: null,
          relation: 'Adaptation',
          title: 'The Exiled Heavy Knight Knows How to Game the System (Manga)',
          anilistId: 149201,
          mediaType: 'MANGA',
          type: 'MANGA',
          seasonYear: 2022,
          url: 'https://anilist.co/manga/149201',
          storyOrderWeight: 4,
          isCanon: false,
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
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FranchiseTimelineGraph(anime: anime),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Franchise Watch Order'), findsNothing);
    expect(find.textContaining('SOURCE ('), findsNothing);
    expect(adapter.resolvedCalls, 0);
  });
}
