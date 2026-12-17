import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

void main() {
  late Directory tempHiveDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
    tempHiveDir = await Directory.systemTemp.createTemp('anitrack_glass_test_');
    Hive.init(tempHiveDir.path);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
    await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (tempHiveDir.existsSync()) {
        tempHiveDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() async {
    await Hive.box(AppConstants.settingsBoxName).clear();
  });

  testWidgets('Glass gradients transition dark-to-light with restrained shadows in both dark and light themes',
      (tester) async {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      final theme = brightness == Brightness.dark
          ? AppTheme.darkTheme(preset: AppColors.resolvePresetById('amber'), glassmorphismEnabled: true, glassTransparency: 0.48)
          : AppTheme.lightTheme(preset: AppColors.resolvePresetById('sakura_light'), glassmorphismEnabled: true, glassTransparency: 0.48);

      late BoxDecoration cardDec;
      late List<BoxShadow> shadow1;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                cardDec = AppSurfaces.cardDecoration(ctx);
                shadow1 = AppShadows.elevation1(ctx);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      final colors = (cardDec.gradient as LinearGradient).colors;
      expect(
        colors.first.computeLuminance(),
        lessThanOrEqualTo(colors.last.computeLuminance() + 0.005),
        reason: '$brightness glass gradient should move dark -> light',
      );
      expect(colors.first.a, lessThan(0.70), reason: '$brightness glass is more transparent');
      for (final s in shadow1) {
        expect(s.color.a, lessThanOrEqualTo(0.25));
        expect(s.blurRadius, lessThanOrEqualTo(16.0));
      }
    }
  });

  testWidgets('Nested GlassContainer suppresses duplicate BackdropFilter and stacked shadows',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(glassmorphismEnabled: true, glassTransparency: 0.48),
        home: const Scaffold(
          body: Column(
            children: [
              GlassContainer(
                key: Key('top_level_glass_container'),
                child: Text('Top Glass'),
              ),
              GlassContainer(
                child: Column(
                  children: [
                    GlassContainer(
                      key: Key('nested_glass_container'),
                      child: Text('Nested Glass'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Only the outer primary GlassContainers own a BackdropFilter
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    expect(find.text('Top Glass'), findsOneWidget);
    expect(find.text('Nested Glass'), findsOneWidget);

    final nestedGlassDecorated = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('nested_glass_container')),
        matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration),
      ).first,
    );
    final nestedBox = nestedGlassDecorated.decoration as BoxDecoration;
    expect(nestedBox.boxShadow ?? const [], isEmpty);
  });

  testWidgets('Overlay surfaces keep firm minimum opacity in dark and light themes even at max transparency', (tester) async {
    double? darkOverlayAlpha;
    double? lightOverlayAlpha;

    await tester.pumpWidget(
      Column(
        children: [
          MaterialApp(
            theme: AppTheme.darkTheme(
              glassmorphismEnabled: true,
              glassTransparency: 0.85,
            ),
            home: Builder(
              builder: (ctx) {
                darkOverlayAlpha = AppSurfaces.backgroundAlpha(
                  ctx,
                  tier: GlassSurfaceTier.overlay,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
          MaterialApp(
            theme: AppTheme.lightTheme(
              glassmorphismEnabled: true,
              glassTransparency: 0.85,
            ),
            home: Builder(
              builder: (ctx) {
                lightOverlayAlpha = AppSurfaces.backgroundAlpha(
                  ctx,
                  tier: GlassSurfaceTier.overlay,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ],
      ),
    );

    expect(darkOverlayAlpha, greaterThanOrEqualTo(0.86));
    expect(lightOverlayAlpha, greaterThanOrEqualTo(0.89));
  });
}
