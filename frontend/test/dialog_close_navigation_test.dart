import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/anime_detail/widgets/anitrack_rating_bar.dart';
import 'package:anitrack/features/anime_detail/widgets/smart_episode_guide.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/design_system/ani_dialog.dart';

class _EmptyHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = options.path.contains('/episodes')
        ? '[]'
        : jsonEncode({'anime_id': 1, 'avg_rating': null, 'total_votes': 0});
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _UnauthenticatedAuthNotifier extends AuthStateNotifier {
  _UnauthenticatedAuthNotifier()
    : super(
        Dio(),
        TokenStorage(const FlutterSecureStorage()),
        DataCacheService(),
      ) {
    state = const Unauthenticated();
  }

  @override
  Future<void> checkAuthStatus() async {}
}

GoRouter _buildShellTestRouter({required Widget detailChild}) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'testRoot');
  final shellKey = GlobalKey<NavigatorState>(debugLabel: 'testShell');

  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/discover',
    routes: [
      ShellRoute(
        navigatorKey: shellKey,
        builder: (context, state, child) => Scaffold(body: child),
        routes: [
          GoRoute(
            path: '/discover',
            builder: (context, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.push('/anime'),
                  child: const Text('Discover Home'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/anime',
            builder: (context, _) => Scaffold(
              appBar: AppBar(title: const Text('Anime Detail Page')),
              body: detailChild,
            ),
          ),
        ],
      ),
    ],
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Nested ShellRoute dialog close regressions', () {
    testWidgets(
      'SmartEpisodeGuide Episode Detail Close and header X pop only dialog and preserve Anime Detail route',
      (tester) async {
        const anime = AnimeDetailModel(
          id: 1,
          titleRomaji: 'Everything Hate',
          titleEnglish: 'Everything Hate',
          episodes: 12,
        );
        const episode6 = EpisodeItemModel(
          id: 6,
          number: 6,
          title: 'Everything Hate',
          airDate: '2026-10-20',
          synopsis: 'D becomes an anti-corporate vigilante.',
        );

        final router = _buildShellTestRouter(
          detailChild: const SingleChildScrollView(
            child: SmartEpisodeGuide(anime: anime),
          ),
        );
        addTearDown(router.dispose);

        final stubDio = Dio()
          ..httpClientAdapter = _EmptyHttpAdapter()
          ..transformer = SyncTransformer();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(stubDio),
              authStateProvider.overrideWith(
                (_) => _UnauthenticatedAuthNotifier(),
              ),
              animeEpisodesProvider(
                1,
              ).overrideWith((_) async => const [episode6]),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        // Push the nested detail route inside ShellRoute (just like Discover -> AnimeDetailScreen).
        await tester.tap(find.text('Discover Home'));
        await tester.pumpAndSettle();
        expect(find.text('Anime Detail Page'), findsOneWidget);
        expect(find.text('Everything Hate'), findsOneWidget);

        // Open Episode 6 detail modal.
        await tester.tap(find.text('Everything Hate'));
        await tester.pumpAndSettle();
        expect(find.text('Episode 6'), findsOneWidget);
        expect(find.text('Close'), findsOneWidget);

        // Click bottom Close button: must close dialog and keep Anime Detail Page mounted.
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Close'), findsNothing);
        expect(find.text('Anime Detail Page'), findsOneWidget);
        expect(find.text('Discover Home'), findsNothing);

        // Re-open Episode 6 and verify top-right X icon closes cleanly too.
        await tester.tap(find.text('Everything Hate'));
        await tester.pumpAndSettle();
        expect(find.text('Episode 6'), findsOneWidget);

        await tester.tap(find.byIcon(Symbols.close).last);
        await tester.pumpAndSettle();
        expect(find.text('Episode 6'), findsNothing);
        expect(find.text('Anime Detail Page'), findsOneWidget);
        expect(find.text('Discover Home'), findsNothing);
      },
    );

    testWidgets(
      'AniTrackRatingBar Sign In dialog Cancel pops only dialog in nested ShellRoute',
      (tester) async {
        final router = _buildShellTestRouter(
          detailChild: const SingleChildScrollView(
            child: AniTrackRatingBar(animeId: 1, animeTitle: 'Test Series'),
          ),
        );
        addTearDown(router.dispose);

        final stubDio = Dio()
          ..httpClientAdapter = _EmptyHttpAdapter()
          ..transformer = SyncTransformer();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(stubDio),
              authStateProvider.overrideWith(
                (_) => _UnauthenticatedAuthNotifier(),
              ),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Discover Home'));
        await tester.pumpAndSettle();
        expect(find.text('Anime Detail Page'), findsOneWidget);

        // Tap score button "8" when unauthenticated to open Sign In prompt.
        await tester.tap(find.text('8'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in to Rate'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in to Rate'), findsNothing);
        expect(find.text('Anime Detail Page'), findsOneWidget);
        expect(find.text('Discover Home'), findsNothing);
      },
    );

    testWidgets(
      'AniDialog.show actionsBuilder and AniDialog.pop return result cleanly from nested ShellRoute',
      (tester) async {
        String? returned;
        final router = _buildShellTestRouter(
          detailChild: Builder(
            builder: (innerContext) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  returned = await AniDialog.show<String>(
                    context: innerContext,
                    title: 'Action Builder Dialog',
                    child: const Text('Confirm action'),
                    actionsBuilder: (dialogCtx) => [
                      AniButton.ghost(
                        label: 'Close Dialog',
                        onPressed: () => AniDialog.pop(dialogCtx, 'closed_ok'),
                      ),
                    ],
                  );
                },
                child: const Text('Open Action Dialog'),
              ),
            ),
          ),
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Discover Home'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Action Dialog'));
        await tester.pumpAndSettle();
        expect(find.text('Action Builder Dialog'), findsOneWidget);

        await tester.tap(find.text('Close Dialog'));
        await tester.pumpAndSettle();
        expect(returned, 'closed_ok');
        expect(find.text('Action Builder Dialog'), findsNothing);
        expect(find.text('Anime Detail Page'), findsOneWidget);
      },
    );

    testWidgets(
      'showAniDialog dismisses on barrier tap under disableAnimations',
      (tester) async {
        final router = _buildShellTestRouter(
          detailChild: Builder(
            builder: (innerContext) => Center(
              child: ElevatedButton(
                onPressed: () => showAniDialog<void>(
                  context: innerContext,
                  barrierDismissible: true,
                  builder: (_) => const Dialog(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Reduced Motion Modal'),
                    ),
                  ),
                ),
                child: const Text('Open Reduced Motion'),
              ),
            ),
          ),
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Discover Home'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Reduced Motion'));
        await tester.pumpAndSettle();
        expect(find.text('Reduced Motion Modal'), findsOneWidget);

        // Tap outer barrier corner.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Reduced Motion Modal'), findsNothing);
        expect(find.text('Anime Detail Page'), findsOneWidget);
      },
    );
  });
}
