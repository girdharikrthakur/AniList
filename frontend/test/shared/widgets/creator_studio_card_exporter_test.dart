import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/creator_studio_card_exporter.dart';

void main() {
  const animeA = AnimeModel(
    id: 1,
    titleRomaji: 'Alpha Anime',
    titleEnglish: 'Alpha Anime',
    format: 'TV',
    season: 'FALL',
    seasonYear: 2026,
    avgScore: 86,
  );
  const animeB = AnimeModel(
    id: 2,
    titleRomaji: 'Beta Backdrop',
    titleEnglish: 'Beta Backdrop',
    format: 'MOVIE',
    season: 'WINTER',
    seasonYear: 2027,
    avgScore: 91,
  );

  final bundle = DiscoverBundleData(
    featured: const [],
    trending: const [animeA, animeB],
    seasonal: const [],
    action: const [],
    romance: const [],
    sliceOfLife: const [],
    psychological: const [],
    sciFi: const [],
    topRated: const [],
  );

  testWidgets('Creator Studio uses dropdowns and supports independent cover & banner selection',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          discoverBundleProvider.overrideWith((_) async => bundle),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const CreatorStudioCardExporter(initialAnime: animeA),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('studio_aspect_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('studio_theme_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('studio_cover_anime_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('studio_banner_anime_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('studio_headline_preset_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('studio_badge_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('studio_banner_match_cover_btn')), findsNothing);

    // Pick a different anime for the Banner Backdrop
    await tester.tap(find.byKey(const Key('studio_banner_anime_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta Backdrop').last);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Using independent banner artwork from Beta Backdrop'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('studio_banner_match_cover_btn')), findsOneWidget);

    // Cover metadata stays on Alpha Anime while banner uses Beta Backdrop
    expect(find.text('Alpha Anime'), findsWidgets);

    // Match Cover resets banner back to cover anime
    await tester.tap(find.byKey(const Key('studio_banner_match_cover_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('studio_banner_match_cover_btn')), findsNothing);
    expect(find.textContaining('Synced with cover anime'), findsOneWidget);
  });

  testWidgets('Creator Studio mobile top preview pane keeps fixed height across aspect ratios',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          discoverBundleProvider.overrideWith((_) async => bundle),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const CreatorStudioCardExporter(initialAnime: animeA),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final previewFinder = find.byKey(const Key('studio_mobile_preview_pane'));
    expect(previewFinder, findsOneWidget);
    final h16x9 = tester.getSize(previewFinder).height;

    await tester.tap(find.byKey(const Key('studio_aspect_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1:1 Square').last);
    await tester.pumpAndSettle();
    final h1x1 = tester.getSize(previewFinder).height;

    await tester.tap(find.byKey(const Key('studio_aspect_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('9:16 Reel').last);
    await tester.pumpAndSettle();
    final h9x16 = tester.getSize(previewFinder).height;

    expect(h1x1, equals(h16x9));
    expect(h9x16, equals(h16x9));
  });
}
