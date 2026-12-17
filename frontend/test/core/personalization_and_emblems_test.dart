import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/features/profile/widgets/avatar_emblems.dart';
import 'package:anitrack/features/profile/widgets/avatar_picker_dialog.dart';
import 'package:anitrack/features/settings/widgets/workspace_theme_studio_sheet.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class _TestAuthNotifier extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  final List<String> uploadedFilenames = [];

  _TestAuthNotifier(UserModel? user)
      : super(
          user == null
              ? const Unauthenticated()
              : Authenticated(user: user, accessToken: 'test-token'),
        );

  @override
  Future<({bool ok, UserModel? user, String? error})> uploadAvatar({
    required Uint8List bytes,
    required String filename,
  }) async {
    uploadedFilenames.add(filename);
    return (ok: true, user: null, error: null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Two-tone and Supporter Golden Emblems', () {
    test('All 10 emblems define distinct two-tone primary and secondary colors', () {
      expect(kAvatarEmblemPresets, hasLength(10));
      for (final preset in kAvatarEmblemPresets) {
        expect(preset.primaryColor, isNot(equals(preset.secondaryColor)));
      }
      expect(
        resolveGoldenEmblemFromUrl('https://cdn.example/emblem_gold_torii.png')?.id,
        equals('torii'),
      );
      expect(
        resolveGoldenEmblemFromUrl('https://cdn.example/emblem_torii.png'),
        isNull,
      );
    });

    testWidgets('Non-supporter cannot select Golden Supporter emblems', (tester) async {
      const regularUser = UserModel(
        id: 1,
        email: 'user@anitrack.local',
        username: 'RegularUser',
        isSupporter: false,
      );
      final authNotifier = _TestAuthNotifier(regularUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authStateProvider.overrideWith((_) => authNotifier)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: Center(child: AvatarPickerDialog())),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Golden Supporter Emblems'), findsOneWidget);
      expect(find.text('App Supporter'), findsOneWidget);

      final lockedTile = find.byKey(const Key('golden_emblem_tile_torii'));
      await tester.ensureVisible(lockedTile);
      await tester.pump();
      await tester.tap(lockedTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(authNotifier.uploadedFilenames, isEmpty);
      expect(
        find.textContaining('exclusive to AniTrack App Supporters'),
        findsOneWidget,
      );
    });

    testWidgets('Supporter can select Golden Supporter emblem and badge animates', (tester) async {
      const supporterUser = UserModel(
        id: 2,
        email: 'supporter@anitrack.local',
        username: 'SupporterUser',
        isSupporter: true,
        avatarUrl: 'https://cdn.example/uploads/emblem_gold_strawhat.png',
      );
      final authNotifier = _TestAuthNotifier(supporterUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authStateProvider.overrideWith((_) => authNotifier)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: Column(
                children: [
                  UserAvatarBadge(
                    avatarUrl: 'https://cdn.example/uploads/emblem_gold_strawhat.png',
                    username: 'SupporterUser',
                    size: 28,
                  ),
                  Expanded(child: AvatarPickerDialog()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(UserAvatarBadge), findsAtLeastNWidgets(1));
      final goldenTile = find.byKey(const Key('golden_emblem_tile_torii'));
      await tester.ensureVisible(goldenTile);
      await tester.pump();
      await tester.tap(goldenTile);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump();

      expect(authNotifier.uploadedFilenames, contains('emblem_gold_torii.png'));
    });

    testWidgets('Admin account has access to Golden Supporter emblems', (tester) async {
      const adminUser = UserModel(
        id: 3,
        email: 'admin@anitrack.local',
        username: 'AdminUser',
        role: 'admin',
        isSupporter: false,
      );
      final authNotifier = _TestAuthNotifier(adminUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authStateProvider.overrideWith((_) => authNotifier)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: Center(child: AvatarPickerDialog())),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(adminUser.canUseSupporterEmblems, isTrue);
      final goldenTile = find.byKey(const Key('golden_emblem_tile_torii'));
      await tester.ensureVisible(goldenTile);
      await tester.pump();
      await tester.tap(goldenTile);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump();

      expect(authNotifier.uploadedFilenames, contains('emblem_gold_torii.png'));
    });
  });

  group('Centralized Custom Colors, Shadows, Font Weight & Font Presets', () {
    test('UserPreferences round-trips custom color slots, shadow mode, and font weight step', () {
      const original = UserPreferences(
        customAccentHex: '#14B8A6',
        customSecondaryHex: '#F43F5E',
        customBackgroundHex: '#101820',
        customForegroundHex: '#1E293B',
        customTextHex: '#FDE68A',
        customBorderHex: '#38BDF8',
        customShadowHex: '#8B5CF6',
        shadowMode: 'elevated',
        fontFamilyId: 'noto_sans_jp',
        fontWeightStep: 3,
      );
      final restored = UserPreferences.fromMap(original.toStorageMap());
      expect(restored.customAccentHex, '#14B8A6');
      expect(restored.customSecondaryHex, '#F43F5E');
      expect(restored.customBackgroundHex, '#101820');
      expect(restored.customForegroundHex, '#1E293B');
      expect(restored.customTextHex, '#FDE68A');
      expect(restored.customBorderHex, '#38BDF8');
      expect(restored.customShadowHex, '#8B5CF6');
      expect(restored.shadowMode, 'elevated');
      expect(restored.fontFamilyId, 'noto_sans_jp');
      expect(restored.fontWeightStep, 3);
    });

    test('All 15 curated font presets resolve via AppTheme and persist cleanly', () {
      expect(kAppFontPresets.length, equals(15));
      for (final font in kAppFontPresets) {
        final theme = AppTheme.darkTheme(fontId: font.id);
        expect(theme.textTheme.bodyMedium?.fontFamily, isNotNull);
        final parsed = UserPreferences.fromMap({'font_family_id': font.id});
        expect(parsed.fontFamilyId, equals(font.id));
      }
    });

    testWidgets('Custom colors, shadow mode, and font weight propagate across AppTheme and AppShadows', (tester) async {
      const customBg = Color(0xFF101820);
      const customFg = Color(0xFF1E293B);
      const customAccent = Color(0xFF14B8A6);
      const customSecondary = Color(0xFFF43F5E);
      const customText = Color(0xFFFDE68A);
      const customBorder = Color(0xFF38BDF8);
      const customShadow = Color(0xFF8B5CF6);

      late ThemeData capturedTheme;
      late List<BoxShadow> shadowNone;
      late List<BoxShadow> shadowElevated;

      Widget buildHarness({required String shadowMode, required int fontWeightStep}) {
        return MaterialApp(
          theme: AppTheme.darkTheme(
            customAccentColor: customAccent,
            customSecondaryColor: customSecondary,
            customBackgroundColor: customBg,
            customForegroundColor: customFg,
            customTextColor: customText,
            customBorderColor: customBorder,
            customShadowColor: customShadow,
            shadowMode: shadowMode,
            fontWeightStep: fontWeightStep,
          ),
          home: Builder(
            builder: (context) {
              capturedTheme = Theme.of(context);
              if (shadowMode == 'none') {
                shadowNone = AppShadows.elevation1(context);
              } else {
                shadowElevated = AppShadows.elevation2(context);
              }
              return const Scaffold(body: SizedBox.shrink());
            },
          ),
        );
      }

      await tester.pumpWidget(buildHarness(shadowMode: 'none', fontWeightStep: 0));
      final baseBodyWeight = capturedTheme.textTheme.bodyMedium?.fontWeight ?? FontWeight.w400;
      expect(capturedTheme.scaffoldBackgroundColor, equals(customBg));
      expect(capturedTheme.colorScheme.surface, equals(customBg));
      expect(capturedTheme.colorScheme.surfaceContainer, equals(customFg));
      expect(capturedTheme.colorScheme.primary, equals(customAccent));
      expect(capturedTheme.colorScheme.secondary, equals(customSecondary));
      expect(capturedTheme.colorScheme.onSurface, equals(customText));
      expect(capturedTheme.textTheme.titleLarge?.color, equals(customText));
      expect(capturedTheme.colorScheme.outline, equals(customBorder));
      expect(shadowNone, isEmpty);

      await tester.pumpWidget(buildHarness(shadowMode: 'elevated', fontWeightStep: 2));
      await tester.pumpAndSettle();
      final boostedBodyWeight = capturedTheme.textTheme.bodyMedium?.fontWeight ?? FontWeight.w400;
      expect(
        FontWeight.values.indexOf(boostedBodyWeight),
        greaterThan(FontWeight.values.indexOf(baseBodyWeight)),
      );
      expect(shadowElevated, isNotEmpty);
      expect(
        shadowElevated.first.color.toARGB32() & 0x00FFFFFF,
        equals(customShadow.toARGB32() & 0x00FFFFFF),
      );
    });

    testWidgets('StudioCustomColorsSection shows builder card, opens chromatic color wheel dialog, seeds preset, and toggles cleanly', (tester) async {
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((_) => _TestAuthNotifier(null)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    StudioCustomColorsSection(),
                    StudioShadowDepthSection(),
                    StudioFontWeightSection(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      // No inline hex text field on the main card
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Custom Hex Accent'), findsNothing);
      expect(find.text('Custom Theme Builder & Color Picker'), findsOneWidget);
      expect(find.text('Seed from Current Preset'), findsOneWidget);

      // Tapping a color role opens the Chromatic Color Wheel dialog
      await tester.tap(find.byKey(const Key('custom_color_role_accent')));
      await tester.pumpAndSettle();

      expect(find.text('Pick Primary Accent Color'), findsOneWidget);
      expect(find.byKey(const Key('chromatic_color_wheel')), findsOneWidget);
      expect(find.byKey(const Key('color_wheel_brightness_slider')), findsOneWidget);
      expect(find.byKey(const Key('color_wheel_alpha_slider')), findsOneWidget);
      expect(find.byKey(const Key('color_wheel_hex_input')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('color_wheel_hex_input')),
        '#FF06B6D4',
      );
      await tester.pump();
      final applyBtn = find.byKey(const Key('color_wheel_apply_btn'));
      await tester.ensureVisible(applyBtn);
      await tester.pump();
      await tester.tap(applyBtn);
      await tester.pumpAndSettle();

      final afterColor = container.read(userPreferencesProvider);
      expect(afterColor.customThemeEnabled, isTrue);
      expect(afterColor.customAccentHex, '#06B6D4');

      // Seed from Current Preset populates Background/Foreground/Text/Border/Shadow
      await tester.tap(find.byKey(const Key('custom_colors_seed_preset_btn')));
      await tester.pump();
      final seeded = container.read(userPreferencesProvider);
      expect(seeded.customBackgroundHex, isNotNull);
      expect(seeded.customForegroundHex, isNotNull);
      expect(seeded.customTextHex, isNotNull);

      // Toggle off keeps saved custom colors intact while deactivating override
      await tester.tap(find.byKey(const Key('custom_theme_enabled_switch')));
      await tester.pump();
      final toggledOff = container.read(userPreferencesProvider);
      expect(toggledOff.customThemeEnabled, isFalse);
      expect(toggledOff.activeCustomAccentColor, isNull);
      expect(toggledOff.resolvedCustomAccentColor, isNotNull);

      // Switch shadow mode & font weight boost
      final shadowNoneBtn = find.byKey(const Key('shadow_mode_none'));
      await tester.ensureVisible(shadowNoneBtn);
      await tester.pump();
      await tester.tap(shadowNoneBtn);
      await tester.pump();
      expect(container.read(userPreferencesProvider).shadowMode, equals('none'));

      final weightBtn = find.byKey(const Key('font_weight_step_2'));
      await tester.ensureVisible(weightBtn);
      await tester.pump();
      await tester.tap(weightBtn);
      await tester.pump();
      expect(container.read(userPreferencesProvider).fontWeightStep, equals(2));
    });
  });
}
