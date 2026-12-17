import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';

void main() {
  const sampleAnime = [
    AnimeModel(
      id: 101,
      titleRomaji: 'Normal Title Alpha',
      titleEnglish: 'Normal Title Alpha',
      format: 'TV',
      seasonYear: 2026,
      episodes: 12,
      avgScore: 8.6,
      genres: ['Action', 'Drama'],
    ),
    AnimeModel(
      id: 102,
      titleRomaji: 'Title Beta',
      titleEnglish: 'Title Beta',
      format: 'ONA',
      seasonYear: 2026,
      episodes: 24,
      avgScore: 7.5,
      genres: ['Fantasy'],
    ),
    AnimeModel(
      id: 103,
      titleRomaji: 'Title Gamma',
      titleEnglish: 'Title Gamma',
      format: 'MOVIE',
      seasonYear: 2026,
      episodes: 1,
      avgScore: null,
      genres: [],
    ),
  ];

  group('Visual & Boundary Multi-Breakpoint Matrix', () {
    for (final width in [320.0, 375.0, 428.0, 600.0, 900.0, 1200.0, 1920.0]) {
      testWidgets('AnimeGridDelegate and AnimeCard render cleanly without overflow at ${width.toInt()}px', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late ({
          int crossAxisCount,
          double cardWidth,
          double crossAxisSpacing,
          double mainAxisSpacing,
        }) layout;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  layout = AnimeGridDelegate.computeLayout(
                    context: context,
                    maxWidth: width,
                  );
                  final padH = width < AppBreakpoints.mobile ? 8.0 : 16.0;
                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: padH),
                    child: GridView.builder(
                      itemCount: sampleAnime.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: layout.crossAxisCount,
                        crossAxisSpacing: layout.crossAxisSpacing,
                        mainAxisSpacing: layout.mainAxisSpacing,
                        mainAxisExtent: AnimeCard.computeHeight(
                          cardWidth: layout.cardWidth,
                        ),
                      ),
                      itemBuilder: (context, index) => AnimeCard(
                        anime: sampleAnime[index],
                        cardWidth: layout.cardWidth,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        if (width < AppBreakpoints.mobile) {
          expect(layout.crossAxisCount, equals(3));
        } else {
          expect(layout.crossAxisCount, greaterThanOrEqualTo(3));
        }
      });
    }

    testWidgets('Extreme boundary 200-char title and null cover/score do not overflow card', (tester) async {
      final longTitle = List.filled(20, 'LegendHero').join(' ');
      final boundaryAnime = AnimeModel(
        id: 999,
        titleRomaji: longTitle,
        titleEnglish: longTitle,
        format: 'TV',
        seasonYear: null,
        episodes: null,
        avgScore: null,
        genres: const [],
        coverImageLarge: null,
        coverImageMedium: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 112,
                height: AnimeCard.computeHeight(cardWidth: 112),
                child: AnimeCard(anime: boundaryAnime, cardWidth: 112),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('EmptyStateWidget renders cleanly on narrow 320px viewport', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const Scaffold(
            body: EmptyStateWidget(
              icon: Icons.search_off,
              title: 'Nothing Matches',
              message: 'No anime titles matched your current query.',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Nothing Matches'), findsOneWidget);
    });

    for (final density in ['compact', 'comfortable', 'spacious']) {
      testWidgets('Density $density renders single-line action row without wrapping overflow at 360px', (tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme(densityMode: density),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(
                      child: AniDropdown<String>(
                        value: 'all',
                        items: const [
                          AniDropdownItem(value: 'all', label: 'All Titles'),
                        ],
                        onChanged: (_) {},
                      ),
                    ),
                    const SizedBox(width: 6),
                    AniButton.primary(
                      label: 'Apply',
                      size: AniButtonSize.small,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    }
  });
}
