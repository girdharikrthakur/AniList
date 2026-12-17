import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/discover_screen.dart';
import 'package:anitrack/features/discover/screens/new_episodes_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

AnimeModel _sampleAnime({
  required int id,
  required String title,
  int? latestEpisode,
  int? latestEpisodeAiredAt,
  bool isNewEpisode = false,
}) {
  return AnimeModel(
    id: id,
    titleRomaji: title,
    titleEnglish: title,
    format: 'TV',
    episodes: 12,
    seasonYear: 2026,
    avgScore: 84,
    genres: const ['Action'],
    latestEpisode: latestEpisode,
    latestEpisodeAiredAt: latestEpisodeAiredAt,
    isNewEpisode: isNewEpisode,
  );
}

class _StaticFlagsNotifier extends FeatureFlagsNotifier {
  final Map<String, dynamic> _initial;

  _StaticFlagsNotifier(this._initial) : super(Dio()) {
    state = FeatureFlagsState(flags: _initial, isLoading: false);
  }

  @override
  Future<void> loadFlags() async {
    state = FeatureFlagsState(flags: _initial, isLoading: false);
  }
}

void main() {
  final recentTs =
      DateTime.now().toUtc().subtract(const Duration(hours: 3)).millisecondsSinceEpoch ~/
          1000;

  testWidgets('AnimeCard shows NEW badge and EP overlay when enabled',
      (tester) async {
    final fresh = _sampleAnime(
      id: 101,
      title: 'Fresh Drop',
      latestEpisode: 7,
      latestEpisodeAiredAt: recentTs,
      isNewEpisode: true,
    );
    final oldDrop = _sampleAnime(
      id: 102,
      title: 'Older Drop',
      latestEpisode: 6,
      latestEpisodeAiredAt: recentTs - 3600 * 100,
      isNewEpisode: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 150,
                child: AnimeCard(
                  anime: fresh,
                  showNewEpisodeOverlay: true,
                ),
              ),
              SizedBox(
                width: 150,
                child: AnimeCard(
                  anime: oldDrop,
                  showNewEpisodeOverlay: true,
                ),
              ),
              SizedBox(
                width: 150,
                child: AnimeCard(
                  anime: fresh,
                  showNewEpisodeOverlay: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('anime_new_badge_101')), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.textContaining('EP 7'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('anime_new_badge_102')), findsNothing);
    expect(find.textContaining('EP 6'), findsOneWidget);
  });

  testWidgets('NewEpisodesScreen infinite-scrolls pages, resets on timeframe chip switch',
      (tester) async {
    final requestedWindows = <int>[];
    final requestedPages = <int>[];
    final router = GoRouter(
      initialLocation: AppRoutes.newEpisodes,
      routes: [
        GoRoute(
          path: AppRoutes.newEpisodes,
          builder: (_, _) => const NewEpisodesScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          newEpisodesProvider.overrideWith((ref, query) async {
            requestedWindows.add(query.windowHours);
            requestedPages.add(query.page);
            if (query.windowHours == 24) {
              return NewEpisodesPageData(
                items: [
                  _sampleAnime(
                    id: 201,
                    title: 'Today Drop',
                    latestEpisode: 9,
                    latestEpisodeAiredAt: recentTs,
                    isNewEpisode: true,
                  ),
                ],
                page: 1,
                perPage: query.perPage,
                total: 1,
                hasNext: false,
              );
            }
            return NewEpisodesPageData(
              items: [
                _sampleAnime(
                  id: query.page == 1 ? 202 : 203,
                  title: query.page == 1 ? 'Week Drop P1' : 'Week Drop P2',
                  latestEpisode: query.page == 1 ? 9 : 10,
                  latestEpisodeAiredAt: recentTs,
                  isNewEpisode: true,
                ),
              ],
              page: query.page,
              perPage: query.perPage,
              total: 2,
              hasNext: query.page == 1,
            );
          }),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.darkTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('New Episodes Dropped'), findsOneWidget);
    expect(find.text('Week Drop P1'), findsOneWidget);
    // Short viewport auto-loads page 2 cleanly without pagination buttons
    expect(find.text('Week Drop P2'), findsOneWidget);
    expect(find.text('Previous'), findsNothing);
    expect(find.text('Next'), findsNothing);
    expect(find.byKey(const Key('new_ep_end_of_list')), findsOneWidget);
    expect(requestedWindows, contains(168));
    expect(requestedPages, containsAll([1, 2]));

    await tester.tap(find.byKey(const ValueKey<String>('new_ep_filter_24')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Today Drop'), findsOneWidget);
    expect(find.text('Week Drop P1'), findsNothing);
    expect(requestedWindows, contains(24));
  });

  testWidgets('DiscoverScreen places New Episodes rail right after Picked For You and before Trending Now',
      (tester) async {
    final fresh = _sampleAnime(
      id: 301,
      title: 'Rail Drop Show',
      latestEpisode: 11,
      latestEpisodeAiredAt: recentTs,
      isNewEpisode: true,
    );
    final bundle = DiscoverBundleData(
      featured: const [],
      trending: [_sampleAnime(id: 302, title: 'Trending Show')],
      newEpisodes: [fresh],
      seasonal: const [],
      action: const [],
      romance: const [],
      sliceOfLife: const [],
      psychological: const [],
      sciFi: const [],
      topRated: const [],
      railsConfig: const [
        DiscoverRailConfigItem(
          id: 'trending',
          title: 'Trending Now',
          type: 'trending',
          enabled: true,
          limit: 12,
          unlimited: false,
        ),
      ],
    );

    final router = GoRouter(
      initialLocation: AppRoutes.discover,
      routes: [
        GoRoute(
          path: AppRoutes.discover,
          builder: (_, _) => const DiscoverScreen(),
        ),
        GoRoute(
          path: AppRoutes.newEpisodes,
          builder: (_, _) => const Scaffold(body: Text('New Episodes Route')),
        ),
      ],
    );

    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          featureFlagsProvider.overrideWith(
            (_) => _StaticFlagsNotifier({
              'section_recommendations_rail_enabled': true,
              'section_new_episodes_rail_enabled': true,
              'section_trending_rail_enabled': true,
              'section_hall_of_fame_enabled': false,
              'section_hero_slideshow_enabled': false,
            }),
          ),
          discoverBundleProvider.overrideWith((ref) async => bundle),
          personalizedRecommendationsProvider.overrideWith(
            (ref) async => PersonalizedRecommendationsResult(
              items: [
                PersonalizedRecommendationModel(
                  anime: _sampleAnime(id: 300, title: 'Rec Show'),
                  matchPercent: 94,
                  reason: 'Matches Action taste',
                  primaryAxis: 'Action',
                ),
              ],
              learningSource: 'taste',
              analyzedSignals: 42,
            ),
          ),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.darkTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final recY = tester.getTopLeft(find.text('Rec Show')).dy;
    final newEpY = tester.getTopLeft(find.byKey(const Key('discover_new_episodes_rail'))).dy;
    final trendingY = tester.getTopLeft(find.text('Trending Now')).dy;

    expect(newEpY, greaterThan(recY));
    expect(trendingY, greaterThan(newEpY));
    expect(find.byKey(const ValueKey<String>('anime_new_badge_301')), findsOneWidget);

    await tester.tap(find.byKey(const Key('discover_new_episodes_see_all')));
    await tester.pumpAndSettle();
    expect(find.text('New Episodes Route'), findsOneWidget);
  });

  testWidgets('Desktop sidebar renders New Episodes shortcut and navigates',
      (tester) async {
    final shellNavKey = GlobalKey<NavigatorState>();
    String? pushedPath;
    final router = GoRouter(
      initialLocation: AppRoutes.discover,
      routes: [
        GoRoute(
          path: AppRoutes.discover,
          builder: (context, state) => MainShell(
            currentPath: state.uri.path,
            shellNavigatorKey: shellNavKey,
            shellChild: const Center(child: Text('Discover Body')),
          ),
        ),
        GoRoute(
          path: AppRoutes.newEpisodes,
          builder: (context, state) {
            pushedPath = state.uri.path;
            return MainShell(
              currentPath: state.uri.path,
              shellNavigatorKey: shellNavKey,
              shellChild: const Center(child: Text('New Episodes Body')),
            );
          },
        ),
      ],
    );

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          featureFlagsProvider.overrideWith(
            (_) => _StaticFlagsNotifier({
              'section_new_episodes_rail_enabled': true,
              'page_schedule_enabled': true,
              'page_upcoming_enabled': true,
            }),
          ),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.darkTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final shortcut = find.byKey(const Key('desktop_shortcut_new_episodes'));
    expect(shortcut, findsOneWidget);
    await tester.tap(shortcut);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(pushedPath, AppRoutes.newEpisodes);
    expect(find.text('New Episodes Body'), findsOneWidget);
  });
}
