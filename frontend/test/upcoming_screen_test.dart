import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/features/upcoming/providers/upcoming_provider.dart';
import 'package:anitrack/features/upcoming/screens/upcoming_anime_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('AnimeModel.displayTitle and HeroSlideModel filter out literal Unknown titles', () {
    const nativeFallback = AnimeModel(
      id: 1,
      titleRomaji: 'Unknown',
      titleEnglish: '  ',
      titleNative: 'ダンダダン 第3期',
    );
    expect(nativeFallback.displayTitle, 'ダンダダン 第3期');

    const tbaFallback = AnimeModel(
      id: 2,
      titleRomaji: 'Unknown',
      titleEnglish: 'unknown',
    );
    expect(tbaFallback.displayTitle, 'TBA Release');

    final slide = HeroSlideModel.fromJson({
      'id': 3,
      'title': 'Unknown',
      'title_secondary': 'Dandadan Season 3',
      'category': 'Upcoming Spotlight',
      'badge_label': 'In Production',
    });
    expect(slide.title, 'Dandadan Season 3');
  });

  testWidgets(
      'UpcomingAnimeScreen renders toolbar, overview rails, filtered grid mode, and search filtering cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const a1 = AnimeModel(
      id: 101,
      titleRomaji: 'Frieren Season 3',
      titleEnglish: 'Frieren Season 3',
      status: 'NOT_YET_RELEASED',
      format: 'TV',
      season: 'FALL',
      seasonYear: 2027,
      popularity: 12000,
      genres: ['Adventure', 'Fantasy'],
      releaseTag: 'Fall 2027',
      releaseStatus: 'scheduled',
    );
    const a2 = AnimeModel(
      id: 102,
      titleRomaji: 'Unknown',
      titleNative: 'Dandadan 3',
      status: 'NOT_YET_RELEASED',
      format: 'TV',
      popularity: 9500,
      genres: ['Action', 'Sci-Fi'],
      releaseTag: 'In Production',
      releaseStatus: 'in_production',
    );
    const a3 = AnimeModel(
      id: 103,
      titleRomaji: 'Witch on the Holy Night Movie',
      titleEnglish: 'Witch on the Holy Night Movie',
      status: 'NOT_YET_RELEASED',
      format: 'MOVIE',
      episodes: 1,
      season: 'FALL',
      seasonYear: 2026,
      popularity: 8000,
      genres: ['Fantasy'],
      releaseTag: 'Fall 2026',
      releaseStatus: 'scheduled',
    );

    const fakeBundle = UpcomingBundleModel(
      totalUpcoming: 3,
      heroSlides: [
        HeroSlideModel(
          id: 102,
          title: 'Dandadan 3',
          category: 'Upcoming Spotlight',
          badgeLabel: 'In Production',
          format: 'TV',
        ),
      ],
      rails: [
        UpcomingRailModel(
          id: 'most_anticipated',
          title: 'Most Anticipated',
          subtitle: 'Top upcoming anime ranked by community bookmarks & hype',
          icon: 'trending_up',
          items: [a1, a2, a3],
        ),
        UpcomingRailModel(
          id: 'scheduled_premieres',
          title: 'Confirmed Premieres',
          subtitle: 'Anime with officially locked release years and seasons',
          icon: 'calendar_month',
          items: [a1, a3],
        ),
        UpcomingRailModel(
          id: 'upcoming_movies',
          title: 'Theatrical Movies',
          subtitle: 'Cinematic anime features heading to theaters',
          icon: 'theaters',
          items: [a3],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          upcomingBundleProvider.overrideWith((_) async => fakeBundle),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const UpcomingAnimeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Overview shows HeroSlideshow and rails with sanitized titles (zero "Unknown")
    expect(find.byType(HeroSlideshow), findsOneWidget);
    expect(find.text('Dandadan 3'), findsWidgets);
    expect(find.text('Unknown'), findsNothing);
    expect(find.text('Most Anticipated'), findsWidgets);
    expect(find.text('See Grid'), findsNothing);
    expect(find.text('View All'), findsNWidgets(3));
    expect(find.text('View All Upcoming'), findsOneWidget);

    // Filter & Window dropdowns sit inline on the same desktop search row
    final searchCenterY = tester.getCenter(find.byType(TextField)).dy;
    final filterCenterY =
        tester.getCenter(find.byKey(const Key('upcoming_filter_dropdown'))).dy;
    final windowCenterY =
        tester.getCenter(find.byKey(const Key('upcoming_window_dropdown'))).dy;
    final sortCenterY =
        tester.getCenter(find.byKey(const Key('upcoming_sort_dropdown'))).dy;
    expect((filterCenterY - searchCenterY).abs(), lessThan(8.0));
    expect((windowCenterY - searchCenterY).abs(), lessThan(8.0));
    expect((sortCenterY - searchCenterY).abs(), lessThan(8.0));

    // Selecting "Scheduled (2)" from the dropdown switches smoothly from rails to lazy SliverGrid
    await tester.tap(find.byKey(const Key('upcoming_filter_dropdown')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Scheduled (2)').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.byType(HeroSlideshow), findsNothing);
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byType(AnimeCard), findsNWidgets(2));
    expect(find.text('Frieren Season 3'), findsOneWidget);

    // Search box narrows grid immediately and Reset restores Overview
    await tester.enterText(find.byType(TextField), 'Witch');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AnimeCard), findsOneWidget);
    expect(find.text('Witch on the Holy Night Movie'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byType(HeroSlideshow), findsOneWidget);
    expect(find.text('Most Anticipated'), findsWidgets);
  });

  test('UpcomingReleaseWindowHelper classifies seasons and release years deterministically', () {
    final decNow = DateTime(2026, 12, 15);
    final nextSeason = UpcomingReleaseWindowHelper.nextSeasonInfo(now: decNow);
    expect(nextSeason.season, 'WINTER');
    expect(nextSeason.year, 2027);
    expect(nextSeason.label, 'Winter 2027');

    const winter2027 = AnimeModel(
      id: 1,
      titleRomaji: 'Next Season Show',
      season: 'WINTER',
      seasonYear: 2027,
    );
    const fall2026 = AnimeModel(
      id: 2,
      titleRomaji: 'This Year Show',
      season: 'FALL',
      seasonYear: 2026,
    );
    const futureShow = AnimeModel(
      id: 3,
      titleRomaji: 'Later Show',
      season: 'SPRING',
      seasonYear: 2028,
    );
    const tbaShow = AnimeModel(
      id: 4,
      titleRomaji: 'TBA Show',
    );

    expect(
      UpcomingReleaseWindowHelper.matchesWindow(
        winter2027,
        UpcomingReleaseWindow.nextSeason,
        now: decNow,
      ),
      isTrue,
    );
    expect(
      UpcomingReleaseWindowHelper.matchesWindow(
        fall2026,
        UpcomingReleaseWindow.thisYear,
        now: decNow,
      ),
      isTrue,
    );
    expect(
      UpcomingReleaseWindowHelper.matchesWindow(
        winter2027,
        UpcomingReleaseWindow.nextYear,
        now: decNow,
      ),
      isTrue,
    );
    expect(
      UpcomingReleaseWindowHelper.matchesWindow(
        futureShow,
        UpcomingReleaseWindow.later,
        now: decNow,
      ),
      isTrue,
    );
    expect(
      UpcomingReleaseWindowHelper.matchesWindow(
        tbaShow,
        UpcomingReleaseWindow.tba,
        now: decNow,
      ),
      isTrue,
    );
  });

  testWidgets(
      'Most Anticipated View All opens grid and AppBar Back + system Back return to Upcoming Home before exiting',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const a1 = AnimeModel(
      id: 401,
      titleRomaji: 'Frieren Season 3',
      status: 'NOT_YET_RELEASED',
      format: 'TV',
      season: 'FALL',
      seasonYear: 2027,
      popularity: 12000,
    );
    const a2 = AnimeModel(
      id: 402,
      titleRomaji: 'Dandadan Season 3',
      status: 'NOT_YET_RELEASED',
      format: 'TV',
      popularity: 9500,
    );

    const bundle = UpcomingBundleModel(
      totalUpcoming: 2,
      heroSlides: [
        HeroSlideModel(
          id: 401,
          title: 'Frieren Season 3',
          category: 'Upcoming Spotlight',
          badgeLabel: 'Fall 2027',
        ),
      ],
      rails: [
        UpcomingRailModel(
          id: 'most_anticipated',
          title: 'Most Anticipated',
          subtitle: 'Top hype',
          icon: 'trending_up',
          items: [a1, a2],
        ),
        UpcomingRailModel(
          id: 'scheduled_premieres',
          title: 'Confirmed Premieres',
          subtitle: 'Confirmed years',
          icon: 'calendar_month',
          items: [a1],
        ),
      ],
    );

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.push('/upcoming'),
                child: const Text('Open Upcoming'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/upcoming',
          builder: (_, _) => const UpcomingAnimeScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          upcomingBundleProvider.overrideWith((_) async => bundle),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.lightTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Navigate from Discover placeholder into Upcoming Home
    await tester.tap(find.text('Open Upcoming'));
    await tester.pumpAndSettle();

    expect(find.byType(HeroSlideshow), findsOneWidget);
    expect(find.text('Open Upcoming'), findsNothing);

    // 1. Tap View All on Most Anticipated rail -> enters full Grid View
    await tester.tap(find.text('View All').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.byType(HeroSlideshow), findsNothing);
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byType(AnimeCard), findsNWidgets(2));

    // 2. AppBar Back arrow in Grid View returns to Upcoming Home (does NOT exit to Discover)
    await tester.tap(find.byIcon(Symbols.arrow_back).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.byType(HeroSlideshow), findsOneWidget);
    expect(find.byType(SliverGrid), findsNothing);
    expect(find.text('Open Upcoming'), findsNothing);

    // 3. Scroll down to second rail View All, enter Grid View, trigger system/PopScope maybePop -> returns to Upcoming Home
    await tester.ensureVisible(find.text('View All').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('View All').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byType(AnimeCard), findsOneWidget);

    await Navigator.of(
      tester.element(find.byType(UpcomingAnimeScreen)),
    ).maybePop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.byType(HeroSlideshow), findsOneWidget);
    expect(find.byType(SliverGrid), findsNothing);
    expect(find.text('Open Upcoming'), findsNothing);

    // 4. Second Back from Upcoming Home exits /upcoming cleanly to caller
    await tester.tap(find.byIcon(Symbols.arrow_back).first);
    await tester.pumpAndSettle();

    expect(find.text('Open Upcoming'), findsOneWidget);
  });

  test('UpcomingBundleModel.fromJson excludes 18+ titles when filter18Plus is true', () {
    final json = {
      'total_upcoming': 2,
      'hero_slides': [
        {
          'id': 201,
          'title': 'Adult Slide',
          'category': 'Upcoming',
          'genres': ['Hentai'],
        },
        {
          'id': 202,
          'title': 'Safe Slide',
          'category': 'Upcoming',
          'genres': ['Action'],
        },
      ],
      'rails': [
        {
          'id': 'most_anticipated',
          'title': 'Most Anticipated',
          'subtitle': 'Top hype',
          'icon': 'trending_up',
          'items': [
            {
              'id': 201,
              'title_romaji': 'Adult Slide',
              'genres': ['Hentai'],
            },
            {
              'id': 202,
              'title_romaji': 'Safe Slide',
              'genres': ['Action'],
            },
          ],
        },
      ],
    };

    final filtered = UpcomingBundleModel.fromJson(json, filter18Plus: true);
    expect(filtered.heroSlides.map((s) => s.id), [202]);
    expect(filtered.rails.first.items.map((a) => a.id), [202]);

    final unfiltered = UpcomingBundleModel.fromJson(json, filter18Plus: false);
    expect(unfiltered.heroSlides.map((s) => s.id), [201, 202]);
    expect(unfiltered.rails.first.items.map((a) => a.id), [201, 202]);
  });

  testWidgets('UpcomingAnimeScreen narrow 360px layout avoids overflow and HeroSlideshow maps slide titles accurately', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const a1 = AnimeModel(
      id: 301,
      titleRomaji: 'Safe Upcoming',
      titleEnglish: 'Safe Upcoming',
      status: 'NOT_YET_RELEASED',
      format: 'TV',
      seasonYear: 2027,
      releaseTag: '2027',
      releaseStatus: 'scheduled',
    );
    const bundle = UpcomingBundleModel(
      totalUpcoming: 1,
      heroSlides: [
        HeroSlideModel(
          id: 301,
          title: 'English Headline',
          titleSecondary: 'Romaji Subtitle',
          category: 'Upcoming Spotlight',
          badgeLabel: 'Fall 2027',
        ),
      ],
      rails: [
        UpcomingRailModel(
          id: 'most_anticipated',
          title: 'Most Anticipated',
          subtitle: 'Top hype',
          icon: 'trending_up',
          items: [a1],
        ),
      ],
    );

    AnimeModel? tappedExtraAnime;
    final router = GoRouter(
      initialLocation: '/upcoming',
      routes: [
        GoRoute(
          path: '/upcoming',
          builder: (_, _) => const UpcomingAnimeScreen(),
        ),
        GoRoute(
          path: '/anime/:id',
          builder: (_, state) {
            final extra = state.extra as Map<String, dynamic>?;
            tappedExtraAnime = extra?['anime'] as AnimeModel?;
            return const Scaffold(body: Text('Detail Page'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          upcomingBundleProvider.overrideWith((_) async => bundle),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.lightTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(tester.takeException(), isNull);
    await tester.tap(find.text('English Headline').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.text('Detail Page'), findsOneWidget);
    expect(tappedExtraAnime, isNotNull);
    expect(tappedExtraAnime!.id, 301);
    expect(tappedExtraAnime!.anilistId, isNull);
    expect(tappedExtraAnime!.titleEnglish, 'English Headline');
    expect(tappedExtraAnime!.titleRomaji, 'Romaji Subtitle');
    expect(tappedExtraAnime!.releaseTag, 'Fall 2027');
  });
}
