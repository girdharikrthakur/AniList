import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/genre_chip.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class _StubAuthNotifier extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  _StubAuthNotifier() : super(const Unauthenticated());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory tempHiveDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
    tempHiveDir = await Directory.systemTemp.createTemp(
      'anitrack_corner_style_test_',
    );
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

  group('AniCornerRadii semantic token resolution', () {
    test(
      'sharp, standard, and pill resolve distinct monotonically increasing radii',
      () {
        final sharp = AniCornerRadii.resolve('sharp');
        final standard = AniCornerRadii.resolve('standard');
        final pill = AniCornerRadii.resolve('pill');

        expect(sharp, equals(AniCornerRadii.sharp));
        expect(standard, equals(AniCornerRadii.standard));
        expect(pill, equals(AniCornerRadii.pill));
        expect(AniCornerRadii.resolve('unknown_fallback'), equals(standard));

        expect(sharp.card, lessThan(standard.card));
        expect(standard.card, lessThan(pill.card));

        expect(sharp.panel, lessThan(standard.panel));
        expect(standard.panel, lessThan(pill.panel));

        expect(sharp.dialog, lessThan(standard.dialog));
        expect(standard.dialog, lessThan(pill.dialog));

        expect(sharp.sheet, lessThan(standard.sheet));
        expect(standard.sheet, lessThan(pill.sheet));

        expect(sharp.menu, lessThan(standard.menu));
        expect(standard.menu, lessThan(pill.menu));

        expect(sharp.input, lessThan(standard.input));
        expect(standard.input, lessThan(pill.input));

        expect(sharp.chip, lessThan(standard.chip));
        expect(standard.chip, lessThan(pill.chip));

        expect(sharp.button, lessThan(standard.button));
        expect(standard.button, lessThan(pill.button));

        expect(sharp.media, lessThan(standard.media));
        expect(standard.media, lessThan(pill.media));

        expect(sharp.navIndicator, lessThan(standard.navIndicator));
        expect(standard.navIndicator, lessThan(pill.navIndicator));
      },
    );

    test(
      'AppTheme wires all Material component shapes in both light and dark themes',
      () {
        for (final style in ['sharp', 'standard', 'pill']) {
          final expected = AniCornerRadii.resolve(style);
          for (final brightness in [Brightness.light, Brightness.dark]) {
            final theme = brightness == Brightness.dark
                ? AppTheme.darkTheme(
                    preset: AppColors.themePresets.first,
                    cornerStyle: style,
                  )
                : AppTheme.lightTheme(
                    preset: AppColors.themePresets.last,
                    cornerStyle: style,
                  );

            final ext = theme.extension<AniSurfaceStyle>();
            expect(ext, isNotNull);
            expect(ext!.cornerStyle, equals(style));

            expect(
              (theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius,
              equals(BorderRadius.circular(expected.card)),
            );
            expect(
              (theme.dialogTheme.shape! as RoundedRectangleBorder).borderRadius,
              equals(BorderRadius.circular(expected.dialog)),
            );
            expect(
              (theme.bottomSheetTheme.shape! as RoundedRectangleBorder)
                  .borderRadius,
              equals(
                BorderRadius.vertical(top: Radius.circular(expected.sheet)),
              ),
            );
            expect(
              (theme.popupMenuTheme.shape! as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.menu)),
            );
            expect(
              (theme.menuTheme.style!.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.menu)),
            );
            expect(
              (theme.dropdownMenuTheme.menuStyle!.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.menu)),
            );
            expect(
              (theme.tooltipTheme.decoration! as BoxDecoration).borderRadius,
              equals(BorderRadius.circular(expected.tooltip)),
            );
            expect(
              (theme.snackBarTheme.shape! as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.toast)),
            );
            expect(
              (theme.searchBarTheme.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.input)),
            );
            expect(
              (theme.listTileTheme.shape! as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.nav)),
            );
            expect(
              (theme.expansionTileTheme.shape! as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.panel)),
            );
            expect(
              (theme.chipTheme.shape! as RoundedRectangleBorder).borderRadius,
              equals(BorderRadius.circular(expected.chip)),
            );
            expect(
              (theme.inputDecorationTheme.border! as OutlineInputBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.input)),
            );
            expect(
              (theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.input)),
            );
            expect(
              (theme.elevatedButtonTheme.style!.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.button)),
            );
            expect(
              (theme.filledButtonTheme.style!.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.button)),
            );
            expect(
              (theme.outlinedButtonTheme.style!.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.button)),
            );
            expect(
              (theme.textButtonTheme.style!.shape!.resolve({})!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.button)),
            );
            expect(
              (theme.navigationBarTheme.indicatorShape!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.navIndicator)),
            );
            expect(
              (theme.navigationRailTheme.indicatorShape!
                      as RoundedRectangleBorder)
                  .borderRadius,
              equals(BorderRadius.circular(expected.navIndicator)),
            );
          }
        }
      },
    );
  });

  group('Live corner-roundness UI propagation', () {
    testWidgets(
      'Shared & design-system widgets update immediately without restart in both light and dark themes while circular badges stay circular',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final textCtrl = TextEditingController();
        addTearDown(textCtrl.dispose);

        final container = ProviderContainer(
          overrides: [
            authStateProvider.overrideWith((ref) => _StubAuthNotifier()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: Consumer(
              builder: (context, ref, _) {
                final cornerStyle = ref.watch(cornerStyleProvider);
                final themeMode = ref.watch(themeModeProvider);
                final lightTheme = AppTheme.lightTheme(
                  cornerStyle: cornerStyle,
                );
                final darkTheme = AppTheme.darkTheme(cornerStyle: cornerStyle);
                return MaterialApp(
                  themeMode: themeMode,
                  theme: lightTheme,
                  darkTheme: darkTheme,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const GlassContainer(
                            key: Key('probe_glass_card'),
                            enableBlur: false,
                            child: Text('Glass Surface'),
                          ),
                          const SizedBox(height: 8),
                          AniButton.primary(
                            key: const Key('probe_btn'),
                            label: 'Action',
                            onPressed: () {},
                          ),
                          const SizedBox(height: 8),
                          AniFilterChip(
                            key: const Key('probe_filter_chip'),
                            label: 'TV',
                            isSelected: true,
                            onTap: () {},
                          ),
                          const SizedBox(height: 8),
                          GenreChip(
                            key: const Key('probe_genre_chip'),
                            label: 'Action',
                            onTap: () {},
                          ),
                          const SizedBox(height: 8),
                          AniTextField(
                            key: const Key('probe_ani_text_field'),
                            controller: textCtrl,
                            hintText: 'Search...',
                          ),
                          const SizedBox(height: 8),
                          const TextField(
                            key: Key('probe_plain_text_field'),
                            decoration: InputDecoration(hintText: 'Plain'),
                          ),
                          const SizedBox(height: 8),
                          AniDropdown<String>(
                            key: const Key('probe_dropdown'),
                            value: 'a',
                            items: const [
                              AniDropdownItem(value: 'a', label: 'Alpha'),
                              AniDropdownItem(value: 'b', label: 'Beta'),
                            ],
                            onChanged: (_) {},
                          ),
                          const SizedBox(height: 8),
                          AniNavCard(
                            key: const Key('probe_nav_card'),
                            icon: Symbols.explore,
                            title: 'Discover',
                            isSelected: true,
                            onTap: () {},
                          ),
                          const SizedBox(height: 8),
                          const SizedBox(
                            width: 170,
                            height: 360,
                            child: AnimeCard(
                              key: Key('probe_anime_card'),
                              anime: AnimeModel(
                                id: 77,
                                titleRomaji: 'Frieren',
                                avgScore: 91,
                                format: 'TV',
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const ScoreBadge(
                            key: Key('probe_score_badge'),
                            score: 91,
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
        await tester.pumpAndSettle();

        for (final mode in [ThemeMode.dark, ThemeMode.light]) {
          container.read(userPreferencesProvider.notifier).setThemeMode(mode);
          for (final style in ['sharp', 'standard', 'pill']) {
            container
                .read(userPreferencesProvider.notifier)
                .setCornerStyle(style);
            await tester.pumpAndSettle();
            final radii = AniCornerRadii.resolve(style);

            final glassDecorated = tester.widget<Container>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_glass_card')),
                    matching: find.byType(Container),
                  )
                  .first,
            );
            expect(
              (glassDecorated.decoration! as BoxDecoration).borderRadius,
              equals(BorderRadius.circular(radii.card)),
              reason: 'GlassContainer mismatch for $mode/$style',
            );

            final btnContainer = tester.widget<AnimatedContainer>(
              find.descendant(
                of: find.byKey(const Key('probe_btn')),
                matching: find.byType(AnimatedContainer),
              ),
            );
            expect(
              (btnContainer.decoration! as BoxDecoration).borderRadius,
              equals(BorderRadius.circular(radii.button)),
              reason: 'AniButton mismatch for $mode/$style',
            );

            final filterChipContainer = tester.widget<Container>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_filter_chip')),
                    matching: find.byType(Container),
                  )
                  .first,
            );
            expect(
              (filterChipContainer.decoration! as BoxDecoration).borderRadius,
              equals(BorderRadius.circular(radii.chip)),
              reason: 'AniFilterChip mismatch for $mode/$style',
            );

            final genreChipInkWell = tester.widget<InkWell>(
              find.descendant(
                of: find.byKey(const Key('probe_genre_chip')),
                matching: find.byType(InkWell),
              ),
            );
            expect(
              genreChipInkWell.borderRadius,
              equals(BorderRadius.circular(radii.chip)),
              reason: 'GenreChip mismatch for $mode/$style',
            );

            final aniInputContainer = tester.widget<AnimatedContainer>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_ani_text_field')),
                    matching: find.byType(AnimatedContainer),
                  )
                  .first,
            );
            expect(
              (aniInputContainer.decoration! as BoxDecoration).borderRadius,
              equals(BorderRadius.circular(radii.input)),
              reason: 'AniTextField mismatch for $mode/$style',
            );

            final plainTf = tester.widget<TextField>(
              find.byKey(const Key('probe_plain_text_field')),
            );
            final ctx = tester.element(
              find.byKey(const Key('probe_plain_text_field')),
            );
            expect(
              (Theme.of(ctx).inputDecorationTheme.border! as OutlineInputBorder)
                  .borderRadius,
              equals(BorderRadius.circular(radii.input)),
              reason:
                  'Plain TextField theme border mismatch for $mode/$style ($plainTf)',
            );

            final dropdownContainer = tester.widget<AnimatedContainer>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_dropdown')),
                    matching: find.byType(AnimatedContainer),
                  )
                  .first,
            );
            expect(
              (dropdownContainer.decoration! as BoxDecoration).borderRadius,
              equals(BorderRadius.circular(radii.input)),
              reason: 'AniDropdown trigger mismatch for $mode/$style',
            );

            final navInkWell = tester.widget<InkWell>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_nav_card')),
                    matching: find.byType(InkWell),
                  )
                  .first,
            );
            expect(
              navInkWell.borderRadius,
              equals(BorderRadius.circular(radii.nav)),
              reason: 'AniNavCard mismatch for $mode/$style',
            );

            final animeCardClip = tester.widget<ClipRRect>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_anime_card')),
                    matching: find.byType(ClipRRect),
                  )
                  .first,
            );
            expect(
              animeCardClip.borderRadius,
              equals(
                BorderRadius.circular(AniSurfaceStyle.innerRadius(radii.card)),
              ),
              reason: 'AnimeCard inner ClipRRect mismatch for $mode/$style',
            );

            // Circular ScoreBadge must always preserve BoxShape.circle
            final scoreContainer = tester.widget<Container>(
              find
                  .descendant(
                    of: find.byKey(const Key('probe_score_badge')),
                    matching: find.byType(Container),
                  )
                  .first,
            );
            expect(
              (scoreContainer.decoration! as BoxDecoration).shape,
              equals(BoxShape.circle),
              reason: 'ScoreBadge must stay circular in $mode/$style',
            );
          }
        }
      },
    );

    testWidgets(
      'AniDialog and AniBottomSheet honor cornerStyle in sharp and pill presets across screen sizes',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(
          overrides: [
            authStateProvider.overrideWith((ref) => _StubAuthNotifier()),
          ],
        );
        addTearDown(container.dispose);

        late BuildContext rootContext;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: Consumer(
              builder: (context, ref, _) {
                final cornerStyle = ref.watch(cornerStyleProvider);
                return MaterialApp(
                  theme: AppTheme.darkTheme(cornerStyle: cornerStyle),
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: Builder(
                    builder: (ctx) {
                      rootContext = ctx;
                      return const Scaffold(body: Text('Host'));
                    },
                  ),
                );
              },
            ),
          ),
        );

        for (final style in ['sharp', 'pill']) {
          container
              .read(userPreferencesProvider.notifier)
              .setCornerStyle(style);
          await tester.pumpAndSettle();
          final expected = AniCornerRadii.resolve(style);

          AniDialog.show(
            context: rootContext,
            title: 'Test Dialog',
            child: const Text('Dialog Body'),
          );
          await tester.pumpAndSettle();

          final dialogContainer = tester.widget<Container>(
            find
                .descendant(
                  of: find.byType(AniDialog),
                  matching: find.byType(Container),
                )
                .first,
          );
          expect(
            (dialogContainer.decoration! as BoxDecoration).borderRadius,
            equals(BorderRadius.circular(expected.dialog)),
          );
          Navigator.of(rootContext).pop();
          await tester.pumpAndSettle();

          AniBottomSheet.show(
            context: rootContext,
            title: 'Test Sheet',
            child: const Text('Sheet Body'),
          );
          await tester.pumpAndSettle();

          final sheetContainer = tester.widget<Container>(
            find
                .descendant(
                  of: find.byType(AniBottomSheet),
                  matching: find.byType(Container),
                )
                .first,
          );
          expect(
            (sheetContainer.decoration! as BoxDecoration).borderRadius,
            equals(BorderRadius.vertical(top: Radius.circular(expected.sheet))),
          );
          Navigator.of(rootContext).pop();
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      'Corner style setting persists in Hive across ProviderScope restarts',
      (tester) async {
        Widget buildScope(Key key) {
          return ProviderScope(
            key: key,
            child: Consumer(
              builder: (context, ref, _) {
                final corner = ref.watch(cornerStyleProvider);
                return MaterialApp(
                  theme: AppTheme.darkTheme(cornerStyle: corner),
                  home: Scaffold(
                    body: Column(
                      children: [
                        Text('corner:$corner'),
                        TextButton(
                          key: const Key('set_pill_btn'),
                          onPressed: () {
                            ref
                                .read(userPreferencesProvider.notifier)
                                .setCornerStyle('pill');
                          },
                          child: const Text('Set Pill'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        }

        await tester.pumpWidget(buildScope(const Key('scope_initial')));
        await tester.pump();
        expect(find.text('corner:standard'), findsOneWidget);

        await tester.tap(find.byKey(const Key('set_pill_btn')));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        expect(find.text('corner:pill'), findsOneWidget);

        final saved =
            Hive.box(AppConstants.settingsBoxName).get('user_preferences_v2')
                as String?;
        expect(saved, isNotNull);
        expect(saved, contains('"corner_style":"pill"'));

        // Simulate app relaunch with a fresh ProviderScope reading from Hive.
        await tester.pumpWidget(buildScope(const Key('scope_relaunch')));
        await tester.pump();
        expect(find.text('corner:pill'), findsOneWidget);
      },
    );
  });
}
