import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/community/models/tournament_model.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/discover_screen.dart';
import 'package:anitrack/features/discover/widgets/top_three_podium.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/schedule/screens/airing_schedule_screen.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/features/search/screens/search_screen.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/streaming_platform_icon.dart';

void main() {
  const sampleAnime = [
    AnimeModel(
      id: 1,
      titleRomaji: 'Frieren',
      titleEnglish: 'Frieren',
      format: 'TV',
      seasonYear: 2024,
      episodes: 28,
      avgScore: 9.3,
      genres: ['Adventure', 'Fantasy'],
    ),
    AnimeModel(
      id: 2,
      titleRomaji: 'Apothecary',
      titleEnglish: 'Apothecary Diaries',
      format: 'TV',
      seasonYear: 2024,
      episodes: 24,
      avgScore: 8.9,
      genres: ['Drama', 'Mystery'],
    ),
    AnimeModel(
      id: 3,
      titleRomaji: 'Solo Leveling',
      titleEnglish: 'Solo Leveling',
      format: 'TV',
      seasonYear: 2024,
      episodes: 12,
      avgScore: 8.4,
      genres: ['Action', 'Fantasy'],
    ),
  ];

  void expectHorizontalRowOfThree(WidgetTester tester, List<Finder> finders) {
    expect(finders.length, 3);
    final offsets = finders.map(tester.getTopLeft).toList();
    // All 3 items sit in the same horizontal row (within 14px due to podium elevation)
    final minY = offsets.map((o) => o.dy).reduce((a, b) => a < b ? a : b);
    final maxY = offsets.map((o) => o.dy).reduce((a, b) => a > b ? a : b);
    expect(maxY - minY, lessThan(20.0));
    expect(offsets[0].dx, lessThan(offsets[1].dx));
    expect(offsets[1].dx, lessThan(offsets[2].dx));
  }

  void setMobileSurface(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  for (final size in [const Size(320, 640), const Size(360, 780)]) {
    testWidgets(
      'ScreenContext and horizontal rail fit >= 3 cards cleanly on ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        setMobileSurface(tester, size);

        late ScreenContext screen;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Builder(
              builder: (context) {
                screen = ScreenContext.of(context);
                final spacing = screen.horizontalCardSpacing;
                final cardWidth = screen.horizontalCardWidth(spacing: spacing);
                return Scaffold(
                  body: SizedBox(
                    height: (cardWidth * 1.5) + 70,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      scrollDirection: Axis.horizontal,
                      itemCount: sampleAnime.length,
                      separatorBuilder: (_, _) => SizedBox(width: spacing),
                      itemBuilder: (context, index) => SizedBox(
                        width: cardWidth,
                        child: AnimeCard(anime: sampleAnime[index]),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(screen.gridColumns(), greaterThanOrEqualTo(3));
        final spacing = screen.horizontalCardSpacing;
        final cardWidth = screen.horizontalCardWidth(spacing: spacing);
        // At least 3 full cards fit within mobile horizontal padding (16px total) + 2 spacings
        expect(16.0 + (cardWidth * 3) + (spacing * 2), lessThanOrEqualTo(size.width));
        expectHorizontalRowOfThree(tester, [
          find.text('Frieren'),
          find.text('Apothecary Diaries'),
          find.text('Solo Leveling'),
        ]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AnimeGridDelegate.posterGrid renders 3 cards in Row 1 on ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        setMobileSurface(tester, size);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: AnimeGridDelegate.posterGrid(
                  maxWidth: size.width,
                  textScale: 1.0,
                ),
                itemCount: sampleAnime.length,
                itemBuilder: (context, index) => AnimeCard(anime: sampleAnime[index]),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expectHorizontalRowOfThree(tester, [
          find.text('Frieren'),
          find.text('Apothecary Diaries'),
          find.text('Solo Leveling'),
        ]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TopThreePodium renders all 3 cards horizontally side-by-side on ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        setMobileSurface(tester, size);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              topByYearProvider.overrideWith((ref, era) async => sampleAnime),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme(),
              home: const Scaffold(
                body: SingleChildScrollView(child: TopThreePodium()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expectHorizontalRowOfThree(tester, [
          find.text('#2'),
          find.text('#1'),
          find.text('#3'),
        ]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SearchScreen Explore by Genre renders 3 cards per row on ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        setMobileSurface(tester, size);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(Dio()),
              trendingAnimeProvider.overrideWith((ref) async => <AnimeModel>[]),
              searchDiscoveryProvider.overrideWith(
                (ref) async => const SearchDiscoveryMetadata(
                  trendingTerms: ['Frieren'],
                  genres: ['Action', 'Romance', 'Fantasy', 'Sci-Fi', 'Comedy', 'Drama'],
                  popularTags: ['Magic'],
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme(),
              home: const SearchScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expectHorizontalRowOfThree(tester, [
          find.text('Action'),
          find.text('Romance'),
          find.text('Fantasy'),
        ]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AiringScheduleScreen renders spacious mobile 1-column cards and skeleton grids fit cleanly on ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        setMobileSurface(tester, size);

        final futureEpoch =
            DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000;
        final scheduleItems = [
          AiringScheduleItem(
            id: 101,
            episode: 1,
            airingAt: futureEpoch,
            timeUntilAiring: 7200,
            animeId: 1,
            titleRomaji: 'Frieren',
            titleEnglish: 'Frieren',
            format: 'TV',
            genres: ['Fantasy'],
            watchPlatforms: ['Crunchyroll', 'Muse Asia'],
            availableLanguages: ['Japanese', 'English', 'Hindi'],
            averageScore: 9.3,
          ),
          AiringScheduleItem(
            id: 102,
            episode: 4,
            airingAt: futureEpoch + 1800,
            timeUntilAiring: 9000,
            animeId: 2,
            titleRomaji: 'Dandadan',
            titleEnglish: 'Dandadan',
            format: 'TV',
            genres: ['Action'],
            averageScore: 8.7,
          ),
          AiringScheduleItem(
            id: 103,
            episode: 9,
            airingAt: futureEpoch + 3600,
            timeUntilAiring: 10800,
            animeId: 3,
            titleRomaji: 'Blue Box',
            titleEnglish: 'Blue Box',
            format: 'TV',
            genres: ['Romance'],
            averageScore: 8.5,
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              airingScheduleProvider.overrideWith((ref, offset) async => scheduleItems),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme(),
              home: const AiringScheduleScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final grid = tester.widget<GridView>(find.byType(GridView));
        final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, 1);
        expect(delegate.mainAxisExtent, lessThanOrEqualTo(160.0));
        expect(find.text('Frieren'), findsOneWidget);
        expect(find.text('Dandadan'), findsOneWidget);
        expect(find.text('Dubbed Only'), findsNothing);
        expect(find.text('Watching Only'), findsOneWidget);
        expect(find.text('Hindi'), findsOneWidget);
        expect(find.text('English'), findsOneWidget);
        expect(find.text('Dubs: All Languages'), findsOneWidget);
        expect(find.byType(StreamingPlatformIconStrip), findsOneWidget);
        expect(find.text('Crunchyroll'), findsOneWidget);
        expect(find.text('Muse'), findsOneWidget);
        expect(find.byTooltip('Crunchyroll'), findsOneWidget);
        expect(find.byTooltip('Muse Asia'), findsOneWidget);
        expect(find.textContaining('UTC'), findsWidgets);
        final filterWrap = tester.widget<Wrap>(
          find.ancestor(of: find.text('Hindi'), matching: find.byType(Wrap)),
        );
        expect(filterWrap.alignment, equals(WrapAlignment.spaceBetween));
        expect(tester.takeException(), isNull);

        // Also confirm ShimmerGrid, ShimmerCompactAnimeGrid, ShimmerScheduleGrid fit 320/360 without overflow
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    ShimmerGrid(count: 6),
                    SizedBox(height: 240, child: ShimmerCompactAnimeGrid(count: 6)),
                    SizedBox(height: 260, child: ShimmerScheduleGrid(count: 6)),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
      'DiscoverScreen shows Schedule next-airing + Upcoming stack side-by-side and responsive Quick Actions grid on mobile and desktop',
      (tester) async {
    final testDio = Dio();
    const upcomingSample = [
      AnimeModel(
        id: 11,
        titleRomaji: 'Dandadan 3',
        titleEnglish: 'Dandadan 3rd Season',
        coverImageLarge: 'https://example.com/u1.jpg',
        bannerImage: 'https://example.com/ub1.jpg',
      ),
      AnimeModel(
        id: 12,
        titleRomaji: 'Frieren S2',
        titleEnglish: 'Frieren Season 2',
        coverImageLarge: 'https://example.com/u2.jpg',
      ),
      AnimeModel(
        id: 13,
        titleRomaji: 'Witch Hat',
        titleEnglish: 'Witch Hat Atelier',
        coverImageLarge: 'https://example.com/u3.jpg',
      ),
    ];
    final nextSchedule = [
      AiringScheduleItem(
        id: 21,
        episode: 5,
        airingAt: 1796320000,
        timeUntilAiring: 5400,
        animeId: 21,
        titleRomaji: 'Solo Leveling S2',
        titleEnglish: 'Solo Leveling Arise',
        coverImage: 'https://example.com/s1.jpg',
        genres: ['Action'],
      ),
    ];

    const activeTournament = SeasonalTournamentModel(
      id: 't1',
      title: 'Best of Spring',
      season: 'SPRING',
      year: 2026,
      status: 'active',
      totalVotes: 120,
      matchups: [
        TournamentMatchupModel(
          id: 'm1',
          roundName: 'Semifinals',
          competitor1: TournamentCompetitorModel(animeId: 1, title: 'Frieren', seed: 1),
          competitor2: TournamentCompetitorModel(animeId: 2, title: 'Apothecary', seed: 2),
        ),
      ],
    );

    Future<void> pumpDiscoverAt(Size size) async {
      setMobileSurface(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(testDio),
            airingScheduleProvider.overrideWith((ref, offset) async => nextSchedule),
            communityTournamentsProvider.overrideWith((ref) async => const [activeTournament]),
            topByYearProvider.overrideWith((ref, era) async => const []),
            discoverBundleProvider.overrideWith(
              (ref) async => DiscoverBundleData(
                featured: const [],
                trending: sampleAnime,
                seasonal: sampleAnime,
                upcomingPreview: upcomingSample,
                action: const [],
                romance: const [],
                sliceOfLife: const [],
                psychological: const [],
                sciFi: const [],
                topRated: const [],
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: const DiscoverScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // 1. Mobile (360x780): Schedule + Upcoming side-by-side AND Quick Actions in equal 2x2 grid
    await pumpDiscoverAt(const Size(360, 780));
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.textContaining('Solo Leveling Arise'), findsOneWidget);
    expect(find.textContaining('Dandadan 3rd Season'), findsOneWidget);

    final scheduleRect = tester.getRect(find.text('Weekly Airing Schedule'));
    final upcomingRect = tester.getRect(find.text('Upcoming Anime'));
    expect((scheduleRect.top - upcomingRect.top).abs(), lessThan(6.0));
    expect(scheduleRect.left, lessThan(upcomingRect.left));

    final tilesMobile = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_DiscoverQuickActionTile',
    );
    expect(tilesMobile, findsNWidgets(5));
    expect(
      tester.getTopLeft(tilesMobile.at(0)).dy,
      closeTo(tester.getTopLeft(tilesMobile.at(1)).dy, 4.0),
    );
    expect(
      tester.getTopLeft(tilesMobile.at(2)).dy,
      closeTo(tester.getTopLeft(tilesMobile.at(3)).dy, 4.0),
    );
    expect(
      tester.getTopLeft(tilesMobile.at(2)).dy,
      greaterThan(tester.getBottomLeft(tilesMobile.at(0)).dy),
    );
    expect(
      tester.getSize(tilesMobile.at(0)).width,
      closeTo(tester.getSize(tilesMobile.at(1)).width, 1.0),
    );
    expect(
      tester.getSize(tilesMobile.at(2)).width,
      closeTo(tester.getSize(tilesMobile.at(3)).width, 1.0),
    );

    // 2. Desktop (1280x900): Left half shows Schedule + Upcoming, Right half shows Quick Actions 2-column grid
    await pumpDiscoverAt(const Size(1280, 900));
    expect(find.byType(ErrorWidget), findsNothing);
    final scheduleDesk = tester.getRect(find.text('Weekly Airing Schedule'));
    final upcomingDesk = tester.getRect(find.text('Upcoming Anime'));
    expect(scheduleDesk.right, lessThan(640.0));
    expect(upcomingDesk.right, lessThan(640.0));
    expect(scheduleDesk.left, lessThan(upcomingDesk.left));

    final tilesDesk = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_DiscoverQuickActionTile',
    );
    expect(tilesDesk, findsNWidgets(5));
    final firstWDesk = tester.getSize(tilesDesk.at(0)).width;
    expect(tester.getTopLeft(tilesDesk.at(0)).dx, greaterThan(640.0));
    expect(
      tester.getTopLeft(tilesDesk.at(0)).dy,
      closeTo(tester.getTopLeft(tilesDesk.at(1)).dy, 4.0),
    );
    expect(
      tester.getTopLeft(tilesDesk.at(2)).dy,
      closeTo(tester.getTopLeft(tilesDesk.at(3)).dy, 4.0),
    );
    expect(
      tester.getTopLeft(tilesDesk.at(2)).dy,
      greaterThan(tester.getBottomLeft(tilesDesk.at(0)).dy),
    );
    for (int i = 1; i < 5; i++) {
      expect(tester.getTopLeft(tilesDesk.at(i)).dx, greaterThan(640.0));
      expect(tester.getSize(tilesDesk.at(i)).width, closeTo(firstWDesk, 1.0));
    }

    testDio.close(force: true);
  });
}
