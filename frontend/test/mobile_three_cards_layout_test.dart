import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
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
                      padding: const EdgeInsets.symmetric(horizontal: 16),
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
        // At least 3 full cards fit within horizontal padding (32px) + 2 spacings
        expect(32.0 + (cardWidth * 3) + (spacing * 2), lessThanOrEqualTo(size.width));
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
        expect(find.text('Frieren'), findsOneWidget);
        expect(find.text('Dandadan'), findsOneWidget);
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
}
