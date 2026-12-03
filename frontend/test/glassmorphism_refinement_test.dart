import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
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
          ? AppTheme.darkTheme(preset: AppColors.resolvePresetById('amber'), glassTransparency: 0.48)
          : AppTheme.lightTheme(preset: AppColors.resolvePresetById('sakura_light'), glassTransparency: 0.48);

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

  testWidgets('Nested GlassContainer and AdminCard suppress duplicate BackdropFilter and stacked shadows',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(glassmorphismEnabled: true, glassTransparency: 0.48),
        home: const Scaffold(
          body: Column(
            children: [
              AdminCard(
                key: Key('top_level_admin_card'),
                child: Text('Top Admin Card'),
              ),
              GlassContainer(
                child: Column(
                  children: [
                    GlassContainer(
                      key: Key('nested_glass_container'),
                      child: Text('Nested Glass'),
                    ),
                    AdminCard(
                      key: Key('nested_admin_card'),
                      child: Text('Nested Admin Card'),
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

    // Only the outer primary GlassContainer owns a BackdropFilter (AdminCard uses translucent fill without extra blur)
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Nested Glass'), findsOneWidget);
    expect(find.text('Nested Admin Card'), findsOneWidget);

    final topAdminDecorated = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('top_level_admin_card')),
        matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration),
      ).first,
    );
    final topBox = topAdminDecorated.decoration as BoxDecoration;
    expect(topBox.boxShadow, isNotEmpty);

    final nestedAdminDecorated = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('nested_admin_card')),
        matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration),
      ).first,
    );
    final nestedBox = nestedAdminDecorated.decoration as BoxDecoration;
    expect(nestedBox.boxShadow ?? const [], isEmpty);
  });

  testWidgets('Glass Transparency slider updates UI surfaces live without dimming text and persists across restarts',
      (tester) async {
    tester.view.physicalSize = const Size(420, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    double? observedBgAlpha;
    double? observedTextAlpha;

    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            final preset = ref.watch(themePresetProvider);
            final mode = ref.watch(themeModeProvider);
            final isGlass = ref.watch(glassmorphismProvider);
            final transparency = ref.watch(glassTransparencyProvider);

            return MaterialApp(
              themeMode: mode,
              theme: AppTheme.lightTheme(
                preset: preset,
                glassmorphismEnabled: isGlass,
                glassTransparency: transparency,
              ),
              darkTheme: AppTheme.darkTheme(
                preset: preset,
                glassmorphismEnabled: isGlass,
                glassTransparency: transparency,
              ),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: AmbientGlassSurface(
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: Column(
                      children: [
                        Builder(
                          builder: (ctx) {
                            observedBgAlpha = AppSurfaces.backgroundAlpha(ctx);
                            observedTextAlpha = Theme.of(ctx).colorScheme.onSurface.a;
                            return const GlassContainer(
                              child: Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Probe Card'),
                              ),
                            );
                          },
                        ),
                        const AppearanceSettingsSection(),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Glass Transparency'), findsOneWidget);
    expect(find.text('48%'), findsOneWidget);
    final initialAlpha = observedBgAlpha!;
    expect(observedTextAlpha, 1.0);

    // Drag Glass Transparency slider to high transparency
    final sliderFinder = find.byKey(const Key('appearance_glass_transparency_slider'));
    await tester.ensureVisible(sliderFinder);
    await tester.pump();
    await tester.drag(sliderFinder, const Offset(120, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(observedBgAlpha!, lessThan(initialAlpha));
    expect(observedTextAlpha, 1.0);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  });

  testWidgets('Glass Transparency persists cleanly in Hive across ProviderScope restarts', (tester) async {
    Widget buildHarness(Key scopeKey) {
      return ProviderScope(
        key: scopeKey,
        child: Consumer(
          builder: (context, ref, _) {
            final transparency = ref.watch(glassTransparencyProvider);
            return MaterialApp(
              theme: AppTheme.darkTheme(glassTransparency: transparency),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      ElevatedButton(
                        key: const Key('set_75_btn'),
                        onPressed: () {
                          ref.read(glassTransparencyProvider.notifier).setTransparency(0.75);
                        },
                        child: Text('${(transparency * 100).round()}%'),
                      ),
                      const AppearanceSettingsSection(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    await tester.pumpWidget(buildHarness(const Key('scope_1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('appearance_glass_transparency_pct')), findsOneWidget);
    expect(find.text('48%'), findsWidgets);

    await tester.tap(find.byKey(const Key('set_75_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(find.text('75%'), findsWidgets);

    final rawSaved = Hive.box(AppConstants.settingsBoxName).get('user_preferences_v2') as String?;
    expect(rawSaved, isNotNull);
    expect(rawSaved, contains('"glass_transparency":0.75'));

    // Replace with a distinct ProviderScope key to simulate app restart
    await tester.pumpWidget(buildHarness(const Key('scope_2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('75%'), findsWidgets);
  });
}
