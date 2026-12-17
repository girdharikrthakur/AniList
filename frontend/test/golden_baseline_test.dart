import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

Widget _goldenSurface({
  required ThemeData theme,
  required Size size,
  required Widget child,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.noScaling),
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Center(child: child),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const sampleAnime = AnimeModel(
    id: 777,
    titleRomaji: 'Attack on Titan: The Final Season',
    titleEnglish: 'Attack on Titan: The Final Season',
    format: 'TV',
    seasonYear: 2023,
    episodes: 28,
    avgScore: 8.9,
    genres: ['Action', 'Drama'],
  );

  group('Golden Visual Regression Baselines', () {
    testWidgets('ScoreBadge WCAG AA tiers light baseline', (tester) async {
      const size = Size(220, 80);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _goldenSurface(
          theme: AppTheme.lightTheme(fontId: 'system'),
          size: size,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScoreBadge(score: 8.9, size: 32),
              SizedBox(width: 12),
              ScoreBadge(score: 6.7, size: 32),
              SizedBox(width: 12),
              ScoreBadge(score: 4.1, size: 32),
            ],
          ),
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/score_badge_tiers_light.png'),
      );
    });

    testWidgets('AnimeCard and AnimeCardCompact dark baseline', (tester) async {
      const size = Size(460, 520);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _goldenSurface(
          theme: AppTheme.darkTheme(fontId: 'system'),
          size: size,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 140,
                  height: AnimeCard.computeHeight(cardWidth: 140),
                  child: AnimeCard(anime: sampleAnime, cardWidth: 140, onTap: () {}),
                ),
                const SizedBox(height: 12),
                AnimeCardCompact(
                  anime: sampleAnime,
                  progress: 18,
                  userScore: 9.0,
                  statusLabel: 'Watching',
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/anime_cards_dark.png'),
      );
    });
  });
}
