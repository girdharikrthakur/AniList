import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/services/single_instance_guard.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

void main() {
  group('Rendering Optimization & Single-Instance Guard', () {
    test('extractPaletteFromRgba computes vivid palette from pure-Dart HSL loop', () {
      // 16x16 saturated blue-cyan + secondary orange pixels
      final rgba = Uint8List(16 * 16 * 4);
      for (int i = 0; i < 16 * 16; i++) {
        final offset = i * 4;
        if (i < 200) {
          rgba[offset] = 30;
          rgba[offset + 1] = 144;
          rgba[offset + 2] = 255;
          rgba[offset + 3] = 255;
        } else {
          rgba[offset] = 245;
          rgba[offset + 1] = 130;
          rgba[offset + 2] = 32;
          rgba[offset + 3] = 255;
        }
      }

      final palette = AmbientImagePaletteCache.extractPaletteFromRgba(
        rgba,
        brightness: Brightness.dark,
      );
      expect(palette, isNotNull);
      expect(palette!.primary.toARGB32(), isNot(equals(0)));
      expect(palette.secondary.toARGB32(), isNot(equals(palette.primary.toARGB32())));
    });

    testWidgets('AniStaggeredItem preserves animation both in initial batch and scrolled batch', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AniStaggeredItem(
                  index: 0,
                  child: Text('Initial Card'),
                ),
                AniStaggeredItem(
                  index: 25,
                  child: Text('Scrolled Card'),
                ),
              ],
            ),
          ),
        ),
      );

      // Scrolled card starts immediately without waiting for maxStaggerIndex delay,
      // and both complete cleanly within AppMotion animation window.
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      expect(find.text('Initial Card'), findsOneWidget);
      expect(find.text('Scrolled Card'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AniStaggeredItem),
          matching: find.byType(FadeTransition),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: find.byType(AniStaggeredItem),
          matching: find.byType(SlideTransition),
        ),
        findsNWidgets(2),
      );
    });

    testWidgets('AnimeCard renders cleanly with precomputed cardWidth (no LayoutBuilder needed)', (tester) async {
      const anime = AnimeModel(
        id: 77,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        episodes: 28,
        seasonYear: 2023,
        genres: ['Adventure', 'Drama'],
        avgScore: 91.0,
      );

      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                child: AnimeCard(
                  anime: anime,
                  cardWidth: 150,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Frieren'), findsOneWidget);
      expect(find.byType(LayoutBuilder), findsNothing);
    });

    test('adaptiveScrollCacheExtent returns finite ScrollCacheExtent', () {
      final extent = adaptiveScrollCacheExtent(
        mobileViewportFactor: 0.75,
        desktopViewportFactor: 1.5,
      );
      expect(extent, isA<ScrollCacheExtent>());
    });

    test('SingleInstanceGuard acquire and release succeed on native test VM', () async {
      final acquired = await SingleInstanceGuard.instance.acquire();
      expect(acquired, isTrue);
      await SingleInstanceGuard.instance.release();
    });
  });
}
