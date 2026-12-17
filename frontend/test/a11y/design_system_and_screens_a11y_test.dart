import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

void main() {
  group('AniTrack Design System & Screen Accessibility (a11y)', () {
    testWidgets('AniButton exposes label, tappable target height, and fires callback', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      bool pressed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Scaffold(
            body: Center(
              child: AniButton.primary(
                label: 'Save Watchlist Entry',
                size: AniButtonSize.large,
                onPressed: () => pressed = true,
              ),
            ),
          ),
        ),
      );

      final buttonFinder = find.byType(AniButton);
      expect(buttonFinder, findsOneWidget);
      final size = tester.getSize(buttonFinder);
      expect(size.height, greaterThanOrEqualTo(42.0));

      final node = tester.getSemantics(find.text('Save Watchlist Entry'));
      expect(node.label, contains('Save Watchlist Entry'));

      await tester.tap(buttonFinder);
      await tester.pump();
      expect(pressed, isTrue);
      semanticsHandle.dispose();
    });

    testWidgets('AniDropdown renders readable trigger label and opens accessible options', (tester) async {
      String selected = 'all';

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return AniDropdown<String>(
                    label: 'Filter',
                    value: selected,
                    items: const [
                      AniDropdownItem(value: 'all', label: 'All Seasons'),
                      AniDropdownItem(value: 'winter', label: 'Winter 2027'),
                      AniDropdownItem(value: 'tba', label: 'TBA Announcements'),
                    ],
                    onChanged: (v) => setState(() => selected = v),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('All Seasons'), findsOneWidget);
      await tester.tap(find.byType(AniDropdown<String>));
      await tester.pumpAndSettle();

      expect(find.text('Winter 2027'), findsOneWidget);
      await tester.tap(find.text('Winter 2027'));
      await tester.pumpAndSettle();

      expect(selected, equals('winter'));
      expect(find.text('Winter 2027'), findsOneWidget);
    });

    testWidgets('AnimeCard exposes title text and survives 200% text scale without exception', (tester) async {
      const anime = AnimeModel(
        id: 77,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey End',
        format: 'TV',
        seasonYear: 2024,
        episodes: 28,
        avgScore: 9.3,
        genres: ['Adventure', 'Fantasy'],
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2.0),
          ),
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: Center(
                child: SizedBox(
                  width: 140,
                  height: 360,
                  child: AnimeCard(anime: anime, cardWidth: 140),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Frieren'), findsWidgets);
    });

    testWidgets('ScoreBadge renders numeric values without star symbols across score tiers', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ScoreBadge(score: 9.2),
                ScoreBadge(score: 7.4),
                ScoreBadge(score: 4.1),
              ],
            ),
          ),
        ),
      );

      expect(find.text('9.2'), findsOneWidget);
      expect(find.text('7.4'), findsOneWidget);
      expect(find.text('4.1'), findsOneWidget);
      expect(find.textContaining('\u2605'), findsNothing);
      expect(find.textContaining('\u2606'), findsNothing);
    });

    testWidgets('EmptyStateWidget stays legible and overflow-free at 200% text scale', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 740),
            textScaler: TextScaler.linear(2.0),
          ),
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: EmptyStateWidget(
                icon: Icons.inbox_outlined,
                title: 'No Titles Found',
                message: 'Try adjusting your active filter selection to discover more anime.',
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('No Titles Found'), findsOneWidget);
    });
  });
}
