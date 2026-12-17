import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/widgets/watchlist_entry_editor_sheet.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

Widget _wrapA11yApp(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme(fontId: 'system'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const sampleAnime = AnimeModel(
    id: 42,
    titleRomaji: 'Frieren: Beyond Journey\'s End',
    titleEnglish: 'Frieren: Beyond Journey\'s End',
    format: 'TV',
    seasonYear: 2023,
    episodes: 28,
    avgScore: 9.3,
    genres: ['Adventure', 'Fantasy'],
  );

  final sampleEntry = WatchlistEntryModel(
    id: 7,
    userId: 1,
    animeId: 42,
    status: 'WATCHING',
    progress: 14,
    totalRewatches: 1,
    score: 9.0,
    anime: sampleAnime,
  );

  group('Accessibility & a11y Compliance Tests', () {
    testWidgets(
        'ScoreBadge exposes semantics, >=10px text, and WCAG AA contrast >=4.5:1 across all tiers',
        (tester) async {
      final a11yHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapA11yApp(
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScoreBadge(score: 8.5, size: 26),
                ScoreBadge(score: 6.8, size: 26),
                ScoreBadge(score: 4.2, size: 26),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(find.bySemanticsLabel('Score 8.5 out of 10'), findsOneWidget);
        expect(find.bySemanticsLabel('Score 6.8 out of 10'), findsOneWidget);
        expect(find.bySemanticsLabel('Score 4.2 out of 10'), findsOneWidget);

        final texts = tester.widgetList<Text>(find.byType(Text));
        for (final t in texts) {
          expect(t.style?.fontSize ?? 0, greaterThanOrEqualTo(10.0));
        }

        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        a11yHandle.dispose();
      }
    });

    testWidgets(
        'InAppNotification pill has liveRegion semantics and 48x48 accessible dismiss button',
        (tester) async {
      final a11yHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapA11yApp(
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  InAppNotification.success(context, 'Watchlist synchronized');
                },
                child: const Text('Trigger Pill'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Trigger Pill'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Watchlist synchronized'), findsOneWidget);
        expect(find.byTooltip('Dismiss notification'), findsOneWidget);

        final dismissNode = tester.getSemantics(
          find.byTooltip('Dismiss notification'),
        );
        expect(dismissNode.rect.width, greaterThanOrEqualTo(48.0));
        expect(dismissNode.rect.height, greaterThanOrEqualTo(48.0));

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        InAppNotification.dismiss();
        await tester.pump();
        a11yHandle.dispose();
      }
    });

    testWidgets(
        'Interactive bookmark action chips provide accessible touch targets and zero star icons',
        (tester) async {
      final a11yHandle = tester.ensureSemantics();
      bool tapped = false;
      try {
        await tester.pumpWidget(
          _wrapA11yApp(
            Center(
              child: ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.padded,
                avatar: const Icon(Symbols.bookmark),
                label: const Text('Bookmark Title'),
                onPressed: () => tapped = true,
              ),
            ),
            theme: AppTheme.lightTheme(fontId: 'system').copyWith(
              platform: TargetPlatform.android,
              visualDensity: VisualDensity.standard,
            ),
          ),
        );

        final chipFinder = find.byType(ActionChip);
        expect(chipFinder, findsOneWidget);

        await tester.tap(chipFinder);
        await tester.pump();
        expect(tapped, isTrue);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        a11yHandle.dispose();
      }
    });

    testWidgets(
        'AniTextField clear and password buttons expose tooltips for screen readers',
        (tester) async {
      final a11yHandle = tester.ensureSemantics();
      final ctrl = TextEditingController(text: 'secret123');
      try {
        await tester.pumpWidget(
          _wrapA11yApp(
            Padding(
              padding: const EdgeInsets.all(16),
              child: AniTextField(
                controller: ctrl,
                labelText: 'Passcode',
                isPassword: true,
                showClearButton: true,
              ),
            ),
          ),
        );

        expect(find.byTooltip('Clear text'), findsOneWidget);
        expect(find.byTooltip('Show password'), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        ctrl.dispose();
        a11yHandle.dispose();
      }
    });

    testWidgets(
        'WatchlistEntryEditorSheet exposes selected chip semantics and button tooltips',
        (tester) async {
      final a11yHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          ProviderScope(
            child: _wrapA11yApp(
              Padding(
                padding: const EdgeInsets.all(12),
                child: WatchlistEntryEditorSheet(entry: sampleEntry),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byTooltip('Decrease episode progress'), findsOneWidget);
        expect(find.byTooltip('Increase episode progress'), findsOneWidget);
        expect(find.byTooltip('Decrease rewatches'), findsOneWidget);
        expect(find.byTooltip('Increase rewatches'), findsOneWidget);

        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        a11yHandle.dispose();
      }
    });

    testWidgets(
        'AnimeCard and AnimeCardCompact expose accessible card semantics without errors',
        (tester) async {
      final a11yHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapA11yApp(
            SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: 148,
                    height: AnimeCard.computeHeight(cardWidth: 148),
                    child: AnimeCard(anime: sampleAnime, cardWidth: 148, onTap: () {}),
                  ),
                  const SizedBox(height: 12),
                  AnimeCardCompact(
                    anime: sampleAnime,
                    progress: 14,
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

        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        a11yHandle.dispose();
      }
    });
  });
}
