import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

bool _isAchromaticColor(Color color) {
  return (color.r - color.g).abs() < 0.005 && (color.g - color.b).abs() < 0.005;
}

void main() {
  group('Curated 12 Theme Presets (6 Dark + 6 Light)', () {
    test('provides 6 distinct dark presets including achromatic black/gray and 6 distinct light presets', () {
      expect(AppColors.themePresets.length, 12);
      expect(AppColors.darkThemePresets.length, 6);
      expect(AppColors.lightThemePresets.length, 6);

      final mono = AppColors.resolvePresetById('mono_black');
      expect(mono.isMonochrome, isTrue);
      expect(mono.preferredMode, ThemeMode.dark);
      expect(_isAchromaticColor(mono.primary), isTrue);
      expect(_isAchromaticColor(mono.secondary), isTrue);
      expect(_isAchromaticColor(mono.canvasColor), isTrue);
      expect(_isAchromaticColor(mono.surfaceColor), isTrue);

      final primaryColors = AppColors.themePresets.map((p) => p.primary).toSet();
      expect(primaryColors.length, 12);
    });

    test('Monochrome Noir darkTheme produces strictly achromatic ColorScheme with zero color tint', () {
      final mono = AppColors.resolvePresetById('mono_black');
      final darkTheme = AppTheme.darkTheme(preset: mono, isOled: false);
      final oledTheme = AppTheme.darkTheme(preset: mono, isOled: true);
      final cs = darkTheme.colorScheme;

      for (final color in [
        cs.primary,
        cs.onPrimary,
        cs.primaryContainer,
        cs.onPrimaryContainer,
        cs.secondary,
        cs.onSecondary,
        cs.tertiary,
        cs.surface,
        cs.surfaceContainerLowest,
        cs.surfaceContainerLow,
        cs.surfaceContainer,
        cs.surfaceContainerHigh,
        cs.surfaceContainerHighest,
        cs.outline,
        cs.outlineVariant,
        cs.onSurface,
        cs.onSurfaceVariant,
      ]) {
        expect(_isAchromaticColor(color), isTrue, reason: 'Expected neutral gray/black, got $color');
      }
      expect(oledTheme.scaffoldBackgroundColor, const Color(0xFF000000));
    });

    test('resolvePresetById preserves valid ids and migrates legacy crimson cleanly', () {
      expect(AppColors.resolvePresetById('cyan').id, 'cyan');
      expect(AppColors.resolvePresetById('mono_black').id, 'mono_black');
      expect(AppColors.resolvePresetById('crimson').id, 'amber');
      expect(AppColors.resolvePresetById('unknown').id, 'amber');
    });

    testWidgets('GlassContainer and adaptAccent stay achromatic under Monochrome Noir and colorful under colored presets',
        (tester) async {
      final mono = AppColors.resolvePresetById('mono_black');
      final amber = AppColors.resolvePresetById('amber');

      Color? adaptedUnderMono;
      Color? adaptedUnderAmber;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(preset: mono),
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                adaptedUnderMono = AppColors.adaptAccent(ctx, Colors.green);
                return const GlassContainer(
                  child: ScoreBadge(score: 8.7),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(_isAchromaticColor(adaptedUnderMono!), isTrue);
      final monoContainerFinder = find.descendant(
        of: find.byType(GlassContainer),
        matching: find.byType(Container),
      );
      final monoDecoration =
          tester.widget<Container>(monoContainerFinder.last).decoration! as BoxDecoration;
      expect(_isAchromaticColor(monoDecoration.color!), isTrue);

      final scoreBadgeContainer = find.descendant(
        of: find.byType(ScoreBadge),
        matching: find.byType(Container),
      );
      final badgeDecoration =
          tester.widget<Container>(scoreBadgeContainer.first).decoration! as BoxDecoration;
      expect(_isAchromaticColor(badgeDecoration.color!), isTrue);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(preset: amber),
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                adaptedUnderAmber = AppColors.adaptAccent(ctx, Colors.green);
                return const GlassContainer(
                  child: ScoreBadge(score: 8.7),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(adaptedUnderAmber, Colors.green);
      expect(tester.takeException(), isNull);
    });
  });

  group('AppearanceSettingsSection Theme Preset Picker', () {
    late Directory tempDir;

    setUpAll(() async {
      GoogleFonts.config.allowRuntimeFetching = false;
      FlutterSecureStorage.setMockInitialValues({});
      tempDir = await Directory.systemTemp.createTemp('theme_presets_test_');
      Hive.init(tempDir.path);
      await Hive.openBox(AppConstants.settingsBoxName);
    });

    tearDownAll(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    testWidgets('selecting Monochrome Noir and Sakura Bloom switches both preset and paired ThemeMode',
        (tester) async {
      await tester.runAsync(() => Hive.box(AppConstants.settingsBoxName).clear());

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ThemeMode? activeMode;
      String? activePresetId;

      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              final preset = ref.watch(themePresetProvider);
              final mode = ref.watch(themeModeProvider);
              final isOled = ref.watch(oledModeProvider);
              activeMode = mode;
              activePresetId = preset.id;

              return MaterialApp(
                themeMode: mode,
                theme: AppTheme.lightTheme(preset: preset),
                darkTheme: AppTheme.darkTheme(preset: preset, isOled: isOled),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const AmbientGlassSurface(
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: AppearanceSettingsSection(),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final preset in AppColors.themePresets) {
        expect(find.text(preset.name), findsAtLeastNWidgets(1));
      }

      await tester.tap(find.text('Monochrome Noir'));
      await tester.pumpAndSettle();
      expect(activePresetId, 'mono_black');
      expect(activeMode, ThemeMode.dark);

      await tester.tap(find.text('Sakura Bloom'));
      await tester.pumpAndSettle();
      expect(activePresetId, 'sakura');
      expect(activeMode, ThemeMode.light);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'All 6 theme presets + OLED maintain high foreground contrast and unified card/panel surface opacity',
        (tester) async {
      final variants = <({ThemePreset preset, ThemeData theme, String label})>[
        for (final p in AppColors.darkThemePresets) ...[
          (preset: p, theme: AppTheme.darkTheme(preset: p, isOled: false), label: '${p.id}_dark'),
          (preset: p, theme: AppTheme.darkTheme(preset: p, isOled: true), label: '${p.id}_oled'),
        ],
        for (final p in AppColors.lightThemePresets)
          (preset: p, theme: AppTheme.lightTheme(preset: p), label: '${p.id}_light'),
      ];

      for (final v in variants) {
        final cs = v.theme.colorScheme;
        // IconTheme defaults to onSurface so icons never turn black on dark backgrounds
        expect(v.theme.iconTheme.color, cs.onSurface, reason: '${v.label} iconTheme.color');
        expect(v.theme.cardTheme.color, cs.surfaceContainer, reason: '${v.label} cardTheme.color');
        expect(v.theme.appBarTheme.foregroundColor, cs.onSurface, reason: '${v.label} appBar foreground');

        final surfaceLum = cs.surface.computeLuminance();
        final cardLum = cs.surfaceContainer.computeLuminance();
        final onSurfaceLum = cs.onSurface.computeLuminance();
        if (v.theme.brightness == Brightness.dark) {
          expect(onSurfaceLum, greaterThan(0.70), reason: '${v.label} dark onSurface luminance');
          expect(surfaceLum, lessThan(0.05), reason: '${v.label} dark surface luminance');
          expect(cardLum, greaterThan(surfaceLum), reason: '${v.label} dark card foreground lighter than canvas');
          expect(cardLum, lessThan(0.08), reason: '${v.label} dark card luminance');
        } else {
          expect(onSurfaceLum, lessThan(0.05), reason: '${v.label} light onSurface luminance');
          expect(surfaceLum, greaterThan(0.85), reason: '${v.label} light surface luminance');
          expect(cardLum, lessThan(surfaceLum), reason: '${v.label} light card foreground darker than canvas');
          expect(cardLum, greaterThan(0.70), reason: '${v.label} light card luminance');
        }

        late BoxDecoration cardDec;
        late BoxDecoration panelDec;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(v.label),
            theme: v.theme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) {
                  cardDec = AppSurfaces.cardDecoration(ctx);
                  panelDec = AppSurfaces.panelDecoration(ctx);
                  return GlassContainer(
                    enableBlur: false,
                    child: Card(
                      child: Text('Consistency Check', style: TextStyle(color: cs.onSurface)),
                    ),
                  );
                },
              ),
            ),
          ),
        );

        // Subtle hairline borders, restrained shadow, and smooth dark-to-light translucent gradient
        expect(cardDec.border, isNotNull, reason: '${v.label} cards should have subtle glass border');
        expect(panelDec.border, isNotNull, reason: '${v.label} panels should have subtle nested border');
        expect(cardDec.boxShadow, isNotEmpty, reason: '${v.label} cards should have restrained shadow');
        for (final shadow in cardDec.boxShadow!) {
          expect(shadow.color.a, lessThanOrEqualTo(0.25), reason: '${v.label} shadow opacity should be restrained');
          expect(shadow.blurRadius, lessThanOrEqualTo(16.0), reason: '${v.label} shadow blur should be restrained');
        }
        final cardColors = (cardDec.gradient as LinearGradient).colors;
        final panelColors = (panelDec.gradient as LinearGradient).colors;
        expect(cardColors.first.a, greaterThanOrEqualTo(0.95), reason: '${v.label} card uses solid non-glass surface');
        expect(panelColors.first.a, lessThanOrEqualTo(0.50), reason: '${v.label} nested panel stays lightweight');
        expect(
          cardColors.first.computeLuminance(),
          lessThanOrEqualTo(cardColors.last.computeLuminance() + 0.005),
          reason: '${v.label} gradient should progress from darker start to lighter end',
        );
        expect(tester.takeException(), isNull, reason: '${v.label} rendered with exception');
      }
    });

    testWidgets(
        'Glassmorphism defaults to OFF and BackdropFilter is disabled in AppearanceSettingsSection',
        (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        bool? observedGlass;
        await tester.pumpWidget(
          ProviderScope(
            child: Consumer(
              builder: (context, ref, _) {
                final preset = ref.watch(themePresetProvider);
                final mode = ref.watch(themeModeProvider);
                final isOled = ref.watch(oledModeProvider);
                final isGlass = ref.watch(glassmorphismProvider);
                observedGlass = isGlass;

                return MaterialApp(
                  themeMode: mode,
                  theme: AppTheme.lightTheme(
                    preset: preset,
                    glassmorphismEnabled: isGlass,
                  ),
                  darkTheme: AppTheme.darkTheme(
                    preset: preset,
                    isOled: isOled,
                    glassmorphismEnabled: isGlass,
                  ),
                  localizationsDelegates: AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: const AmbientGlassSurface(
                    child: Scaffold(
                      body: Column(
                        children: [
                          GlassContainer(
                            key: Key('static_glass_blur_probe'),
                            child: Text('Glass Preview'),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              child: AppearanceSettingsSection(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        expect(observedGlass, isFalse);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byKey(const Key('appearance_glassmorphism_switch')), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
