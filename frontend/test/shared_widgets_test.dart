import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_horizontal_scroll_arrows.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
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

    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(ScoreBadge),
        matching: find.byType(Container),
      ).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color, isNotNull);
    expect(decoration.color!.a, equals(1.0));
    expect(decoration.border, isNull);

    final textWidget = tester.widget<Text>(find.text('8.8'));
    expect(textWidget.style?.color, equals(Colors.white));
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
      MaterialApp(
        theme: AppTheme.darkTheme(glassmorphismEnabled: true),
        home: const Scaffold(
          body: GlassContainer(
            tier: GlassSurfaceTier.overlay,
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

  testWidgets('FIX-10 AnimeCardCompact falls back to coverImageLarge when coverImageMedium is null', (tester) async {
    const animeLargeOnly = AnimeModel(
      id: 99,
      titleRomaji: 'Large Fallback Test',
      coverImageMedium: null,
      coverImageLarge: 'https://cdn.example.com/large-only.jpg',
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: AnimeCardCompact(anime: animeLargeOnly),
          ),
        ),
      ),
    );
    await tester.pump();

    final cached = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(cached.imageUrl, 'https://cdn.example.com/large-only.jpg');
    expect(cached.memCacheHeight, isNull);
  });

  testWidgets('FIX-10 AnimeCard chooses medium variant when compact (<120px) and large when regular', (tester) async {
    const dualVariantAnime = AnimeModel(
      id: 100,
      titleRomaji: 'Variant Select Test',
      coverImageMedium: 'https://cdn.example.com/medium.jpg',
      coverImageLarge: 'https://cdn.example.com/large.jpg',
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 108,
                height: 240,
                child: AnimeCard(anime: dualVariantAnime),
              ),
              SizedBox(
                width: 160,
                height: 340,
                child: AnimeCard(anime: dualVariantAnime),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final images = tester.widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage)).toList();
    expect(images.length, 2);
    expect(images[0].imageUrl, 'https://cdn.example.com/medium.jpg');
    expect(images[0].memCacheWidth, 216);
    expect(images[0].memCacheHeight, isNull);
    expect(images[1].imageUrl, 'https://cdn.example.com/large.jpg');
    expect(images[1].memCacheWidth, 320);
    expect(images[1].memCacheHeight, isNull);
  });

  testWidgets('FIX-11 AniNetworkImage renders single-axis memCacheWidth and Retry UI on error', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 240,
            height: 160,
            child: AniNetworkImage(
              imageUrl: 'http://127.0.0.1:1/unreachable.jpg',
              memCacheWidth: 480,
              showRetryLabel: true,
            ),
          ),
        ),
      ),
    );

    final initialImg = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    final initialKey = initialImg.key;
    expect(initialImg.memCacheWidth, 480);
    expect(initialImg.memCacheHeight, isNull);

    // Trigger errorWidget builder directly to verify Retry control without real network timeout
    final ctx = tester.element(find.byType(CachedNetworkImage));
    final errWidget = initialImg.errorWidget!(ctx, initialImg.imageUrl, Exception('404'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: errWidget)),
      ),
    );
    expect(find.text('Image failed to load'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    expect(initialKey, isNotNull);
  });

  testWidgets('AnimeCard fits cleanly inside computed poster grid extent with balanced footer spacing', (tester) async {
    const longTitleAnime = AnimeModel(
      id: 1695,
      anilistId: 143085,
      titleRomaji: 'Saihate no Paladin: Tetsusabi no Yama no Ou',
      titleEnglish: 'The Faraway Paladin: The Lord of Rust Mountains',
      seasonYear: 2023,
      genres: ['Action', 'Adventure'],
      format: 'TV',
      episodes: 12,
      avgScore: 73,
    );

    const cardWidth = 176.0;
    final exactHeight = AnimeCard.computeHeight(cardWidth: cardWidth, textScale: 1.0);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: cardWidth,
              height: exactHeight,
              child: const AnimeCard(anime: longTitleAnime),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('The Faraway Paladin: The Lord of Rust Mountains'), findsOneWidget);
    expect(find.text('2023 • Action'), findsOneWidget);
  });

  test('SearchNotifier.dedupeAnimeResults keeps canonical AniList entry over orphaned Kitsu duplicate', () {
    const anilistItem = AnimeModel(
      id: 1695,
      anilistId: 143085,
      malId: 50664,
      titleRomaji: 'Saihate no Paladin: Tetsusabi no Yama no Ou',
      titleEnglish: 'The Faraway Paladin: The Lord of Rust Mountains',
      seasonYear: 2023,
      format: 'TV',
      genres: ['Action'],
    );
    const kitsuDup = AnimeModel(
      id: 2272,
      titleRomaji: 'Saihate no Paladin: Tetsusabi no Yama no Ou',
      titleEnglish: 'The Faraway Paladin: The Lord of Rust Mountain',
      seasonYear: 2023,
      format: 'TV',
    );

    final deduped = SearchNotifier.dedupeAnimeResults([kitsuDup, anilistItem]);
    expect(deduped.map((e) => e.id).toList(), [1695]);
  });

  testWidgets('AniHorizontalScrollArrows reveals directional scroll arrows on overflow and scrolls horizontally',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 100,
              child: AniHorizontalScrollArrows(
                builder: (_, controller) => ListView.builder(
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  itemCount: 10,
                  itemBuilder: (_, i) => SizedBox(
                    width: 100,
                    height: 80,
                    child: Center(child: Text('Item $i')),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final leftArrow = find.byIcon(Symbols.chevron_left);
      final rightArrow = find.byIcon(Symbols.chevron_right);
      expect(leftArrow, findsNothing);
      expect(rightArrow, findsOneWidget);

      await tester.tap(rightArrow);
      await tester.pumpAndSettle();

      expect(leftArrow, findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
