import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';

Uint8List _buildSyntheticPosterRgba() {
  const width = 16;
  const height = 16;
  final bytes = Uint8List(width * height * 4);

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final offset = (y * width + x) * 4;
      if (x < 2 || x >= width - 2 || y < 2 || y >= height - 2) {
        // Dark letterbox border that should be ignored
        bytes[offset] = 6;
        bytes[offset + 1] = 8;
        bytes[offset + 2] = 12;
        bytes[offset + 3] = 255;
      } else if (y < 11) {
        // Dominant cyan region (~60% of inner pixels)
        bytes[offset] = 12;
        bytes[offset + 1] = 190;
        bytes[offset + 2] = 230;
        bytes[offset + 3] = 255;
      } else {
        // Secondary magenta/pink accent (~40% of inner pixels)
        bytes[offset] = 236;
        bytes[offset + 1] = 72;
        bytes[offset + 2] = 153;
        bytes[offset + 3] = 255;
      }
    }
  }
  return bytes;
}

void main() {
  group('AmbientImagePaletteCache', () {
    test('extracts vibrant primary and distinct secondary accent while ignoring dark borders', () {
      final rgba = _buildSyntheticPosterRgba();
      final palette = AmbientImagePaletteCache.extractPaletteFromRgba(
        rgba,
        brightness: Brightness.dark,
      );

      expect(palette, isNotNull);
      final primaryHsl = HSLColor.fromColor(palette!.primary);
      final secondaryHsl = HSLColor.fromColor(palette.secondary);

      // Cyan hue lies around 185-205 deg; magenta lies around 320-345 deg
      expect(primaryHsl.hue, inInclusiveRange(175.0, 215.0));
      expect(secondaryHsl.hue, greaterThan(300.0));
    });

    test('returns null on empty buffer cleanly', () {
      expect(
        AmbientImagePaletteCache.extractPaletteFromRgba(
          Uint8List(0),
          brightness: Brightness.dark,
        ),
        isNull,
      );
    });
  });

  group('AmbientGlassSurface widget behavior', () {
    testWidgets('makes wrapped Scaffold background transparent across dark, light, and OLED themes',
        (tester) async {
      Color? observedScaffoldBg;

      Future<void> pumpWithTheme(ThemeData theme, {Color? primaryAccent}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: AmbientGlassSurface(
              primaryAccent: primaryAccent,
              child: Builder(
                builder: (ctx) {
                  observedScaffoldBg = Theme.of(ctx).scaffoldBackgroundColor;
                  return const Scaffold(
                    body: Center(child: Text('Glass Content')),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }

      await pumpWithTheme(
        AppTheme.darkTheme(primaryColor: AppColors.themePresets[1].primary),
      );
      expect(observedScaffoldBg, Colors.transparent);
      expect(find.text('Glass Content'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpWithTheme(
        AppTheme.darkTheme(
          primaryColor: AppColors.themePresets[2].primary,
          isOled: true,
        ),
        primaryAccent: AppColors.watching,
      );
      expect(observedScaffoldBg, Colors.transparent);
      expect(find.text('Glass Content'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpWithTheme(
        AppTheme.lightTheme(primaryColor: AppColors.themePresets.first.primary),
      );
      expect(observedScaffoldBg, Colors.transparent);
      expect(find.text('Glass Content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HeroSlideshow notifies active slide changes for ambient backdrop extraction',
        (tester) async {
      final reportedIds = <int>[];
      const slides = [
        HeroSlideModel(
          id: 10,
          category: 'TRENDING_NOW',
          badgeLabel: 'Trending',
          title: 'Slide One',
          coverImage: null,
        ),
        HeroSlideModel(
          id: 20,
          category: 'CLASSIC_POPULAR',
          badgeLabel: 'Popular',
          title: 'Slide Two',
          coverImage: null,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Scaffold(
            body: HeroSlideshow(
              slides: slides,
              onActiveSlideChanged: (slide) => reportedIds.add(slide.id),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(reportedIds, contains(10));
    });
  });
}
