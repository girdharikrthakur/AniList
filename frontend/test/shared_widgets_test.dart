import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/genre_chip.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

void main() {
  const mockAnime = AnimeModel(
    id: 1,
    titleRomaji: 'Attack on Titan',
    titleEnglish: 'Attack on Titan',
    episodes: 25,
    avgScore: 8.8,
    genres: ['Action', 'Drama'],
  );

  testWidgets('ScoreBadge renders score formatted to 1 decimal place', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ScoreBadge(score: 8.8),
        ),
      ),
    );
    expect(find.text('8.8'), findsOneWidget);
  });

  testWidgets('GenreChip renders text and responds to tap', (tester) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GenreChip(
            label: 'Action',
            onTap: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.text('Action'), findsOneWidget);
    await tester.tap(find.text('Action'));
    expect(tapped, isTrue);
  });

  testWidgets('AnimeCardCompact displays progress and triggers increment callback', (tester) async {
    int watched = 10;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimeCardCompact(
            anime: mockAnime,
            progress: watched,
            onIncrementProgress: () => watched++,
          ),
        ),
      ),
    );

    expect(find.text('Attack on Titan'), findsOneWidget);
    expect(find.text('10 / 25'), findsOneWidget);

    // Tap +1 episode button
    await tester.tap(find.byIcon(Symbols.add));
    expect(watched, 11);
  });

  testWidgets('GlassContainer renders child with frosted glass effect', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GlassContainer(
            child: Text('Frosted Glass Item'),
          ),
        ),
      ),
    );
    expect(find.text('Frosted Glass Item'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('GlassCard responds to tap event', (tester) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassCard(
            onTap: () => tapped = true,
            child: const Text('Interactive Card'),
          ),
        ),
      ),
    );
    expect(find.text('Interactive Card'), findsOneWidget);
    await tester.tap(find.text('Interactive Card'));
    expect(tapped, isTrue);
  });

  testWidgets('AniButton responds to tap and displays label', (tester) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AniButton.primary(
            label: 'Add to Watchlist',
            onPressed: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.text('Add to Watchlist'), findsOneWidget);
    await tester.tap(find.text('Add to Watchlist'));
    expect(tapped, isTrue);
  });

  testWidgets('AniFilterChip renders active state and responds to tap', (tester) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AniFilterChip(
            label: 'Romance',
            isSelected: true,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.text('Romance'), findsOneWidget);
    await tester.tap(find.text('Romance'));
    expect(tapped, isTrue);
  });

  test('AppBreakpoints correctly differentiates scales', () {
    expect(AppBreakpoints.mobile, 600.0);
    expect(AppBreakpoints.tablet, 900.0);
    expect(AppBreakpoints.desktop, 1200.0);
    expect(AppBreakpoints.largeDesktop, 1600.0);
    expect(AppBreakpoints.maxContentWidth, 1400.0);
  });
}
