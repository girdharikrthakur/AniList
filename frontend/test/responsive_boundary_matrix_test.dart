import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/widgets/watchlist_entry_editor_sheet.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const sampleAnime = AnimeModel(
    id: 101,
    titleRomaji: 'Re:ZERO -Starting Life in Another World- Season 4',
    titleEnglish: 'Re:ZERO -Starting Life in Another World- Season 4',
    format: 'TV',
    seasonYear: 2026,
    episodes: 24,
    avgScore: 9.0,
    genres: ['Drama', 'Fantasy', 'Thriller'],
    description:
        'Subaru faces an impossible chain of temporal loops in the Watchtower.',
  );

  final sampleEntry = WatchlistEntryModel(
    id: 10,
    userId: 1,
    animeId: 101,
    status: 'WATCHING',
    progress: 12,
    totalRewatches: 2,
    score: 9.0,
    startedAt: DateTime(2026, 4, 1),
    anime: sampleAnime,
  );

  final scenarios = <({String name, Size size, double textScale})>[
    (
      name: 'narrow-mobile-320-large-text',
      size: const Size(320, 640),
      textScale: 1.8
    ),
    (name: 'compact-mobile-375', size: const Size(375, 812), textScale: 1.0),
    (name: 'tablet-768', size: const Size(768, 1024), textScale: 1.2),
    (name: 'desktop-1440', size: const Size(1440, 900), textScale: 1.0),
  ];

  group('Responsive Boundary Matrix (320px/1.8x -> 1440px)', () {
    for (final s in scenarios) {
      testWidgets('renders cards & editor cleanly without overflow at ${s.name}',
          (tester) async {
        tester.view.physicalSize = s.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(fontId: 'system'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
              data: MediaQueryData(
                size: s.size,
                textScaler: TextScaler.linear(s.textScale),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ScoreBadge(score: 9.0, size: 26),
                          SizedBox(width: 8),
                          ScoreBadge(score: 7.2, size: 26),
                          SizedBox(width: 8),
                          ScoreBadge(score: 4.5, size: 26),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: 112,
                        height: AnimeCard.computeHeight(
                          cardWidth: 112,
                          textScale: s.textScale,
                        ),
                        child: AnimeCard(
                          anime: sampleAnime,
                          cardWidth: 112,
                          onTap: () {},
                        ),
                      ),
                      const SizedBox(height: 12),
                      AnimeCardCompact(
                        anime: sampleAnime,
                        progress: 12,
                        userScore: 9.0,
                        statusLabel: 'Watching',
                        summaryText: sampleAnime.description,
                        onTap: () {},
                        onEditEntry: () {},
                        onIncrementProgress: () {},
                      ),
                      const SizedBox(height: 12),
                      ProviderScope(
                        child: WatchlistEntryEditorSheet(entry: sampleEntry),
                      ),
                    ],
                  ),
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
