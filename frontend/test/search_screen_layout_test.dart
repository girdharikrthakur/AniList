import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/features/search/screens/search_screen.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:material_symbols_icons/symbols.dart';

void main() {
  Future<void> pumpSearchScreen(WidgetTester tester, Size surfaceSize) async {
    tester.view.physicalSize = surfaceSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(Dio()),
          trendingAnimeProvider.overrideWith((ref) async => <AnimeModel>[]),
          searchDiscoveryProvider.overrideWith(
            (ref) async => const SearchDiscoveryMetadata(
              trendingTerms: ['Frieren', 'Steins;Gate'],
              genres: [
                'Action',
                'Romance',
                'Fantasy',
                'Sci-Fi',
                'Supernatural',
                'Comedy',
                'Mystery',
                'Sports',
                'Slice of Life',
                'Psychological',
                'Thriller',
                'Adventure',
              ],
              popularTags: ['Magic', 'Isekai'],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'Search bar aligns flush with content sections and renders 2 balanced 6-card genre rows on desktop',
      (tester) async {
    await pumpSearchScreen(tester, const Size(1400, 900));

    final searchFieldFinder = find.byType(TextField);
    final filtersFinder = find.text('Filters');
    final categoryIconFinder = find.byIcon(Symbols.category);
    final gridFinder = find.byType(GridView);

    expect(searchFieldFinder, findsOneWidget);
    expect(filtersFinder, findsOneWidget);
    expect(categoryIconFinder, findsOneWidget);
    expect(gridFinder, findsOneWidget);

    // Search header outer container aligns identically on both horizontal edges with the body GridView
    final searchHeaderFinder = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_SearchHeaderBar',
    );
    expect(searchHeaderFinder, findsOneWidget);
    expect(
      tester.getTopLeft(searchHeaderFinder).dx,
      equals(tester.getTopLeft(gridFinder).dx),
    );
    expect(
      tester.getTopRight(searchHeaderFinder).dx,
      equals(tester.getTopRight(gridFinder).dx),
    );
    expect(
      tester.getTopLeft(categoryIconFinder).dx,
      equals(tester.getTopLeft(gridFinder).dx),
    );

    // All 12 genres must appear in 2 balanced rows of 6 on desktop (>= 980px width)
    const row1Genres = [
      'Action',
      'Romance',
      'Fantasy',
      'Sci-Fi',
      'Supernatural',
      'Comedy',
    ];
    const row2Genres = [
      'Mystery',
      'Sports',
      'Slice of Life',
      'Psychological',
      'Thriller',
      'Adventure',
    ];

    Finder genreInGrid(String name) =>
        find.descendant(of: gridFinder, matching: find.text(name));

    final row1Y = tester.getTopLeft(genreInGrid(row1Genres.first)).dy;
    for (final name in row1Genres) {
      expect(tester.getTopLeft(genreInGrid(name)).dy, closeTo(row1Y, 0.5));
    }

    final row2Y = tester.getTopLeft(genreInGrid(row2Genres.first)).dy;
    expect(row2Y, greaterThan(row1Y));
    for (final name in row2Genres) {
      expect(tester.getTopLeft(genreInGrid(name)).dy, closeTo(row2Y, 0.5));
    }
  });

  testWidgets('Explore by Genre adapts to 4 columns x 3 rows on medium widths',
      (tester) async {
    await pumpSearchScreen(tester, const Size(760, 900));

    final gridFinder = find.byType(GridView);
    expect(gridFinder, findsOneWidget);

    Finder genreInGrid(String name) =>
        find.descendant(of: gridFinder, matching: find.text(name));

    // Row 1: Action, Romance, Fantasy, Sci-Fi
    // Row 2: Supernatural, Comedy, Mystery, Sports
    // Row 3: Slice of Life, Psychological, Thriller, Adventure
    final r1Y = tester.getTopLeft(genreInGrid('Action')).dy;
    final r2Y = tester.getTopLeft(genreInGrid('Supernatural')).dy;
    final r3Y = tester.getTopLeft(genreInGrid('Slice of Life')).dy;

    expect(r2Y, greaterThan(r1Y));
    expect(r3Y, greaterThan(r2Y));
    expect(tester.getTopLeft(genreInGrid('Sci-Fi')).dy, closeTo(r1Y, 0.5));
    expect(tester.getTopLeft(genreInGrid('Sports')).dy, closeTo(r2Y, 0.5));
    expect(tester.getTopLeft(genreInGrid('Adventure')).dy, closeTo(r3Y, 0.5));
  });
}
