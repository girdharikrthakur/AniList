import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/features/settings/widgets/workspace_theme_studio_sheet.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

class _TestAuthNotifier extends StateNotifier<AuthState> implements AuthStateNotifier {
  _TestAuthNotifier() : super(const Unauthenticated());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Workspace & Theme Studio models and tokens', () {
    test('AppColors.normalizeHexColor validates and normalizes #RRGGBB values', () {
      expect(AppColors.normalizeHexColor('06b6d4'), '#06B6D4');
      expect(AppColors.normalizeHexColor(' #f59e0b '), '#F59E0B');
      expect(AppColors.normalizeHexColor('invalid'), isNull);
      expect(AppColors.normalizeHexColor('#123'), isNull);
      expect(AppColors.normalizeHexColor(''), isNull);
      expect(AppColors.tryParseHexColor('#06B6D4'), const Color(0xFF06B6D4));
    });

    test('UserPreferences.fromMap sanitizes studio fields and falls back safely', () {
      final prefs = UserPreferences.fromMap({
        'theme_mode': 'light',
        'custom_accent_hex': ' #10b981 ',
        'high_contrast_mode': true,
        'density_mode': 'compact',
        'corner_style': 'sharp',
        'content_width_mode': 'full',
        'default_launch_route': '/watchlist',
        'tabular_numerals': true,
        'reduced_motion': true,
      });

      expect(prefs.themeMode, 'light');
      expect(prefs.customAccentHex, '#10B981');
      expect(prefs.resolvedCustomAccentColor, const Color(0xFF10B981));
      expect(prefs.highContrastMode, isTrue);
      expect(prefs.densityMode, 'compact');
      expect(prefs.cornerStyle, 'sharp');
      expect(prefs.contentWidthMode, 'full');
      expect(prefs.defaultLaunchRoute, '/watchlist');
      expect(prefs.tabularNumerals, isTrue);
      expect(prefs.reducedMotion, isTrue);

      final fallback = UserPreferences.fromMap({
        'density_mode': 'ultra',
        'corner_style': 'oval',
        'content_width_mode': 'massive',
        'default_launch_route': '/evil-route',
        'custom_accent_hex': 'xyz',
      });
      expect(fallback.densityMode, 'comfortable');
      expect(fallback.cornerStyle, 'standard');
      expect(fallback.contentWidthMode, 'contained');
      expect(fallback.defaultLaunchRoute, '/discover');
      expect(fallback.customAccentHex, isNull);
    });

    test('UserPreferencesNotifier exports, imports JSON, and resets cleanly', () {
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => _TestAuthNotifier()),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(userPreferencesProvider.notifier);
      notifier.setDensityMode('compact');
      notifier.setCornerStyle('sharp');
      notifier.setContentWidthMode('full');
      notifier.setCustomAccentHex('#06B6D4');
      notifier.setHighContrastMode(true);
      notifier.setTabularNumerals(true);
      notifier.setReducedMotion(true);
      notifier.setDefaultLaunchRoute('/social');

      final jsonStr = notifier.exportStudioThemeJson();
      final parsed = jsonDecode(jsonStr) as Map<String, dynamic>;
      expect(parsed['density_mode'], 'compact');
      expect(parsed['corner_style'], 'sharp');
      expect(parsed['content_width_mode'], 'full');
      expect(parsed['custom_accent_hex'], '#06B6D4');
      expect(parsed['default_launch_route'], '/social');

      expect(notifier.importStudioThemeJson('not-json'), isFalse);
      expect(notifier.importStudioThemeJson('{"unrelated": true}'), isFalse);
      expect(
        notifier.importStudioThemeJson(
          '{"theme_mode":"light","density_mode":"spacious","corner_style":"pill"}',
        ),
        isTrue,
      );

      final imported = container.read(userPreferencesProvider);
      expect(imported.themeMode, 'light');
      expect(imported.densityMode, 'spacious');
      expect(imported.cornerStyle, 'pill');

      notifier.resetWorkspaceStudioDefaults();
      final reset = container.read(userPreferencesProvider);
      expect(reset.themeMode, 'dark');
      expect(reset.themePresetId, 'amber');
      expect(reset.customAccentHex, isNull);
      expect(reset.densityMode, 'comfortable');
      expect(reset.cornerStyle, 'standard');
      expect(reset.contentWidthMode, 'contained');
      expect(reset.defaultLaunchRoute, '/discover');
      expect(reset.tabularNumerals, isFalse);
      expect(reset.reducedMotion, isFalse);
    });

    testWidgets('AniSurfaceStyle propagates geometry, density, width, and contrast',
        (tester) async {
      late double cardRadius;
      late double inputRadius;
      late double chipRadius;
      late double maxWidth;
      late double densityScale;
      late bool highContrast;
      late bool tabularNums;

      final theme = AppTheme.darkTheme(
        customAccentColor: const Color(0xFF06B6D4),
        highContrast: true,
        densityMode: 'compact',
        cornerStyle: 'sharp',
        contentWidthMode: 'full',
        tabularNumerals: true,
        reducedMotion: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) {
              cardRadius = AniSurfaceStyle.cardRadiusOf(context);
              inputRadius = AniSurfaceStyle.inputRadiusOf(context);
              chipRadius = AniSurfaceStyle.chipRadiusOf(context);
              maxWidth = AniSurfaceStyle.maxContentWidthOf(context);
              densityScale = AniSurfaceStyle.densityScaleOf(context);
              highContrast = AniSurfaceStyle.isHighContrast(context);
              tabularNums = AniSurfaceStyle.useTabularNumerals(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(cardRadius, 4.0);
      expect(inputRadius, 3.0);
      expect(chipRadius, 3.0);
      expect(maxWidth, double.infinity);
      expect(densityScale, 0.82);
      expect(highContrast, isTrue);
      expect(tabularNums, isTrue);
      expect(AppBreakpoints.maxContentWidth, 1400.0);
    });
  });

  group('WorkspaceThemeStudioPanel widget workflow', () {
    testWidgets('navigates all 4 tabs and applies layout, type, and reset changes',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => _TestAuthNotifier()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: SizedBox(
                width: 720,
                height: 760,
                child: WorkspaceThemeStudioPanel(isDialog: true),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Workspace & Theme Studio'), findsOneWidget);
      expect(find.text('LIVE INTERACTIVE PREVIEW'), findsOneWidget);

      // Switch to Layout tab
      await tester.tap(find.text('Layout'));
      await tester.pumpAndSettle();
      expect(find.text('Information Density'), findsOneWidget);
      expect(find.text('Corner Geometry & Border Radius'), findsOneWidget);
      expect(find.text('Content Canvas Max-Width'), findsOneWidget);

      await tester.ensureVisible(find.text('Compact'));
      await tester.tap(find.text('Compact'));
      await tester.ensureVisible(find.text('Sharp Technical'));
      await tester.tap(find.text('Sharp Technical'));
      await tester.ensureVisible(find.byKey(const Key('grid_card_size_large')));
      await tester.tap(find.byKey(const Key('grid_card_size_large')));
      await tester.ensureVisible(find.byKey(const Key('list_card_size_compact')));
      await tester.tap(find.byKey(const Key('list_card_size_compact')));
      await tester.ensureVisible(find.text('Fluid Full-Bleed (100%)'));
      await tester.tap(find.text('Fluid Full-Bleed (100%)'));
      await tester.pump();

      var prefs = container.read(userPreferencesProvider);
      expect(prefs.densityMode, 'compact');
      expect(prefs.gridCardSize, 'large');
      expect(prefs.listCardSize, 'compact');
      expect(prefs.cornerStyle, 'sharp');
      expect(prefs.contentWidthMode, 'full');

      // Switch to Type & FX tab
      await tester.tap(find.text('Type & FX'));
      await tester.pumpAndSettle();
      expect(find.text('Tabular Numerals'), findsOneWidget);
      await tester.ensureVisible(find.text('Inter'));
      await tester.tap(find.text('Inter'));
      await tester.pump();
      expect(container.read(userPreferencesProvider).fontFamilyId, 'inter');

      // Switch to Presets tab
      await tester.tap(find.text('Presets'));
      await tester.pumpAndSettle();
      expect(find.text('Shareable Theme JSON'), findsOneWidget);

      // Reset to defaults via sticky footer button
      await tester.tap(find.text('Reset to Defaults'));
      await tester.pump();
      prefs = container.read(userPreferencesProvider);
      expect(prefs.densityMode, 'comfortable');
      expect(prefs.gridCardSize, 'default');
      expect(prefs.listCardSize, 'default');
      expect(prefs.cornerStyle, 'standard');
      expect(prefs.contentWidthMode, 'contained');
      expect(prefs.fontFamilyId, 'google_sans');
    });

    testWidgets(
        'Personalization Settings section embeds Theme Studio inline without duplication',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => _TestAuthNotifier()),
        ],
      );
      addTearDown(container.dispose);

      late AppLocalizations capturedL10n;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                capturedL10n = AppLocalizations.of(context)!;
                return const Scaffold(
                  body: SingleChildScrollView(
                    child: AppearanceSettingsSection(),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Category title updated to Personalization
      expect(SettingCategory.appearance.localizedTitle(capturedL10n), 'Personalization');

      // No redundant modal popup launcher or duplicate preview/theme switcher
      expect(find.text('Workspace & Theme Studio'), findsNothing);
      expect(find.text('Open Studio'), findsNothing);
      expect(find.text('LIVE INTERACTIVE PREVIEW'), findsNothing);
      expect(find.text(capturedL10n.appearanceLivePreviewTitle), findsOneWidget);
      expect(find.text(capturedL10n.appearanceThemeMode), findsOneWidget);

      // Unique Theme Studio settings are present once inline
      expect(find.text('Custom Hex Accent'), findsOneWidget);
      expect(find.text('High Contrast Mode'), findsOneWidget);
      expect(find.text('Reduced Motion & Instant Mode'), findsOneWidget);
      expect(find.text('Workspace Layout & Startup'), findsOneWidget);
      expect(find.text('Tabular Numerals'), findsOneWidget);
      expect(find.text('Studio Presets & Backup'), findsOneWidget);

      await tester.ensureVisible(find.text('Compact'));
      await tester.tap(find.text('Compact'));
      await tester.ensureVisible(find.text('Fluid Full-Bleed (100%)'));
      await tester.tap(find.text('Fluid Full-Bleed (100%)'));
      await tester.pump();

      final prefs = container.read(userPreferencesProvider);
      expect(prefs.densityMode, 'compact');
      expect(prefs.contentWidthMode, 'full');
    });
  });
}
