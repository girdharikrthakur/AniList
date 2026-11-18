import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/discover/widgets/top_three_podium.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  const samplePodium2024 = [
    AnimeModel(
      id: 1,
      titleRomaji: 'Sousou no Frieren',
      titleEnglish: 'Frieren: Beyond Journey\'s End',
      format: 'TV',
      seasonYear: 2024,
      episodes: 28,
      avgScore: 9.3,
      genres: ['Adventure', 'Drama', 'Fantasy'],
    ),
    AnimeModel(
      id: 2,
      titleRomaji: 'Kusuriya no Hitorigoto',
      titleEnglish: 'The Apothecary Diaries',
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

  const sampleClassics = [
    AnimeModel(
      id: 10,
      titleRomaji: 'Fullmetal Alchemist: Brotherhood',
      titleEnglish: 'Fullmetal Alchemist: Brotherhood',
      format: 'TV',
      seasonYear: 2009,
      episodes: 64,
      avgScore: 9.1,
      genres: ['Action', 'Adventure'],
    ),
    AnimeModel(
      id: 11,
      titleRomaji: 'ONE PIECE',
      titleEnglish: 'ONE PIECE',
      format: 'TV',
      seasonYear: 1999,
      avgScore: 8.7,
      genres: ['Action', 'Adventure'],
    ),
    AnimeModel(
      id: 12,
      titleRomaji: 'DEATH NOTE',
      titleEnglish: 'Death Note',
      format: 'TV',
      seasonYear: 2006,
      episodes: 37,
      avgScore: 8.5,
      genres: ['Mystery', 'Psychological'],
    ),
  ];

  Future<void> pumpPodium(
    WidgetTester tester, {
    required Size size,
    required ThemeData theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          topByYearProvider.overrideWith((ref, era) async {
            if (era == 'Classics') return sampleClassics;
            return samplePodium2024;
          }),
        ],
        child: MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: TopThreePodium(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('TopThreePodium renders desktop podium cleanly in Light Theme',
      (tester) async {
    await pumpPodium(
      tester,
      size: const Size(1280, 800),
      theme: AppTheme.lightTheme(),
    );

    expect(find.text('Hall of Fame'), findsOneWidget);
    expect(find.text('#1 CHAMPION'), findsOneWidget);
    expect(find.text('#2 SILVER'), findsOneWidget);
    expect(find.text('#3 BRONZE'), findsOneWidget);
    expect(find.text('Frieren: Beyond Journey\'s End'), findsOneWidget);
    expect(find.text('The Apothecary Diaries'), findsOneWidget);
    expect(find.text('Solo Leveling'), findsOneWidget);
    expect(find.text('TV • 2024 • 28 eps'), findsOneWidget);
    expect(find.text('9.3'), findsOneWidget);
  });

  testWidgets('TopThreePodium renders medium tablet layout cleanly',
      (tester) async {
    await pumpPodium(
      tester,
      size: const Size(660, 800),
      theme: AppTheme.darkTheme(),
    );

    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('#3'), findsOneWidget);
    expect(find.text('Frieren: Beyond Journey\'s End'), findsOneWidget);
    expect(find.text('The Apothecary Diaries'), findsOneWidget);
    expect(find.text('Solo Leveling'), findsOneWidget);
  });

  testWidgets('TopThreePodium renders mobile layout and switches era smoothly',
      (tester) async {
    await pumpPodium(
      tester,
      size: const Size(390, 844),
      theme: AppTheme.lightTheme(),
    );

    expect(find.text('Frieren: Beyond Journey\'s End'), findsOneWidget);
    expect(find.text('The Apothecary Diaries'), findsOneWidget);
    expect(find.text('Solo Leveling'), findsOneWidget);
    expect(tester.getTopLeft(find.text('#2')).dx,
        lessThan(tester.getTopLeft(find.text('#1')).dx));
    expect(tester.getTopLeft(find.text('#1')).dx,
        lessThan(tester.getTopLeft(find.text('#3')).dx));

    // Scroll horizontally if needed and switch era to Classics (<2010)
    final classicsFinder = find.text('Classics (<2010)');
    await tester.ensureVisible(classicsFinder);
    await tester.pumpAndSettle();
    await tester.tap(classicsFinder);
    await tester.pumpAndSettle();

    expect(find.text('Fullmetal Alchemist: Brotherhood'), findsOneWidget);
    expect(find.text('ONE PIECE'), findsOneWidget);
    expect(find.text('Death Note'), findsOneWidget);
    expect(find.text('2009'), findsOneWidget);
  });
}
