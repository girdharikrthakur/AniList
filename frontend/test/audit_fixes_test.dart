import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/admin_dashboard_screen.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/design_system/ani_dialog.dart';

void main() {
  test('UserModel RBAC role getters match backend role matrix', () {
    const regular = UserModel(id: 1, email: 'u@x.com', username: 'u', role: 'user');
    const analyst = UserModel(id: 2, email: 'a@x.com', username: 'a', role: 'analyst');
    const moderator = UserModel(id: 3, email: 'm@x.com', username: 'm', role: 'moderator');
    const editor = UserModel(id: 4, email: 'e@x.com', username: 'e', role: 'catalog_editor');
    const admin = UserModel(id: 5, email: 'ad@x.com', username: 'ad', role: 'admin');
    const superAdmin = UserModel(id: 6, email: 'sa@x.com', username: 'sa', role: 'super_admin');

    expect(regular.isAdmin, isFalse);
    expect(regular.canViewAnalytics, isFalse);

    expect(analyst.isAdmin, isTrue);
    expect(analyst.canViewAnalytics, isTrue);
    expect(analyst.canManageCatalog, isFalse);
    expect(analyst.canModerate, isFalse);

    expect(moderator.isAdmin, isTrue);
    expect(moderator.canModerate, isTrue);
    expect(moderator.canManageCatalog, isFalse);
    expect(moderator.isSuperAdmin, isFalse);

    expect(editor.isAdmin, isTrue);
    expect(editor.canManageCatalog, isTrue);
    expect(editor.canModerate, isFalse);

    expect(admin.isAdmin, isTrue);
    expect(admin.canManageCatalog, isTrue);
    expect(admin.canModerate, isTrue);
    expect(admin.isSuperAdmin, isFalse);

    expect(superAdmin.isSuperAdmin, isTrue);
    expect(superAdmin.canManageCatalog, isTrue);
    expect(superAdmin.canModerate, isTrue);
    expect(superAdmin.canViewAnalytics, isTrue);
  });

  testWidgets(
      'AniDialog.select pops only dialog route when opened from a nested shell Navigator',
      (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            builder: (innerContext) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    picked = await AniDialog.select<String>(
                      context: innerContext,
                      title: 'Choose Theme Mode',
                      selectedValue: 'dark',
                      options: const [
                        (value: 'dark', label: 'Dark Mode', sublabel: null, icon: null),
                        (value: 'light', label: 'Light Mode', sublabel: null, icon: null),
                      ],
                    );
                  },
                  child: const Text('Open Settings'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Light Mode'), findsOneWidget);
    await tester.tap(find.text('Light Mode'));
    await tester.pumpAndSettle();

    expect(picked, equals('light'));
    // Inner shell page must still be mounted (not popped to black screen)
    expect(find.text('Open Settings'), findsOneWidget);
  });

  test('UserPreferences sanitizes values and round-trips JSON map cleanly', () {
    final prefs = UserPreferences.fromMap({
      'theme_mode': 'invalid_mode',
      'theme_preset_id': 'cyan',
      'oled_mode': true,
      'font_family_id': 'jetbrains_mono',
      'font_scale': 1.25,
      'title_language': 'English',
      'preferred_streaming': 'Netflix',
      'auto_play_trailers': true,
      'skip_filler_enabled': true,
      'taste_seed_axes': ['Psychological', 'Classics', 'Wholesome', 'Extra'],
    });

    expect(prefs.themeMode, equals('dark'));
    expect(prefs.resolvedThemeMode, equals(ThemeMode.dark));
    expect(prefs.themePresetId, equals('cyan'));
    expect(prefs.oledMode, isTrue);
    expect(prefs.fontFamilyId, equals('jetbrains_mono'));
    expect(prefs.fontScale, equals(1.25));
    expect(prefs.titleLanguage, equals('English'));
    expect(prefs.preferredStreaming, equals('Netflix'));
    expect(prefs.autoPlayTrailers, isTrue);
    expect(prefs.skipFillerEnabled, isTrue);
    expect(prefs.tasteSeedAxes.length, equals(3));

    final restored = UserPreferences.fromMap(prefs.toStorageMap());
    expect(restored.themePresetId, equals('cyan'));
    expect(restored.oledMode, isTrue);
    expect(restored.fontScale, equals(1.25));
    expect(restored.titleLanguage, equals('English'));

    final clampedHigh = UserPreferences.fromMap({'font_scale': 4.0});
    final clampedLow = UserPreferences.fromMap({'font_scale': 0.2});
    expect(clampedHigh.fontScale, equals(UserPreferences.maxFontScale));
    expect(clampedLow.fontScale, equals(UserPreferences.minFontScale));
  });

  test('SearchFilter.hasFilters treats default popularity sort as no active filter', () {
    const empty = SearchFilter();
    const defaultSort = SearchFilter(sort: 'popularity');
    const customSort = SearchFilter(sort: 'score');
    const withGenre = SearchFilter(genre: 'Action');

    expect(empty.hasFilters, isFalse);
    expect(defaultSort.hasFilters, isFalse);
    expect(customSort.hasFilters, isTrue);
    expect(withGenre.hasFilters, isTrue);
  });

  testWidgets('AdminDashboardScreen hides Users tab and catalog write actions for analyst role',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const overview = AdminAnalyticsOverviewModel(
      stats: AdminDashboardModel(
        totalAnime: 120,
        customAnime: 4,
        totalUsers: 40,
        lastSyncStatus: 'SUCCESS',
        apiHealth: {'anilist': 'ONLINE'},
      ),
      formatBreakdown: [],
      topGenres: [],
      zeroResultSearches: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(
            const UserModel(
              id: 2,
              email: 'analyst@anitrack.local',
              username: 'analyst_user',
              role: 'analyst',
            ),
          ),
          adminAnalyticsProvider.overrideWith((ref) async => overview),
          adminBehaviorAnalyticsProvider.overrideWith(
            (ref) async => const BehaviorAnalyticsSummaryModel(),
          ),
        ],
        child: const MaterialApp(
          home: AdminDashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Executive Overview'), findsWidgets);
    expect(find.text('Analytics & BI'), findsOneWidget);
    expect(find.text('Catalog Grid'), findsNothing);
    expect(find.text('Users & Permissions'), findsNothing);
    expect(find.text('Create Anime'), findsNothing);
    expect(find.byTooltip('Add Custom Anime'), findsNothing);
  });
}
