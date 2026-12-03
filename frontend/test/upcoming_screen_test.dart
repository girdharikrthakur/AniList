import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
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
    expect(find.text('See Grid'), findsWidgets);

    // Selecting "Scheduled (2)" switches smoothly from rails to responsive GridView
    await tester.tap(find.text('Scheduled (2)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.byType(HeroSlideshow), findsNothing);
    expect(find.byType(GridView), findsOneWidget);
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
