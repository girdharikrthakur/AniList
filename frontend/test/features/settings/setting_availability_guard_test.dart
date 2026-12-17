import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/offline_mutation_queue.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/widgets/account_profile_overview.dart';
import 'package:anitrack/features/profile/widgets/taste_dna_radar_chart.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/features/settings/widgets/notifications_settings_section.dart';
import 'package:anitrack/features/settings/widgets/playback_settings_section.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class _OfflineHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return Future<ResponseBody>.error(
      DioException.connectionError(
        requestOptions: options,
        reason: 'Offline test',
      ),
    );
  }

  @override
  void close({bool force = false}) {}
}

class _StaticFeatureFlagsNotifier extends FeatureFlagsNotifier {
  _StaticFeatureFlagsNotifier(FeatureFlagsState initial)
      : super(Dio()..httpClientAdapter = _OfflineHttpAdapter()) {
    state = initial;
  }

  @override
  Future<void> loadFlags({bool forceRefresh = false}) async {}
}

class _StaticScrobbleNotifier extends ScrobbleNotifier {
  _StaticScrobbleNotifier(Ref ref)
      : super(Dio()..httpClientAdapter = _OfflineHttpAdapter(), ref) {
    state = const ScrobbleState();
  }
}

class _StubNotificationService extends PlatformNotificationService {
  @override
  String get platformKey => 'windows';

  @override
  bool get canOpenNotificationSettings => false;

  @override
  bool get supportsBackgroundScheduledReminders => true;

  @override
  Future<NotificationPermissionState> checkPermissionStatus() async =>
      NotificationPermissionState.granted;
}

Widget _wrapWithApp(
  Widget child, {
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(child: child),
      ),
    ),
  );
}

void main() {
  group('SettingAvailability unit guards', () {
    test('local backend & Android preset respect Web and Android boundaries', () {
      expect(SettingAvailability.supportsLocalBackendConfig(isWebOverride: false), isTrue);
      expect(SettingAvailability.supportsLocalBackendConfig(isWebOverride: true), isFalse);

      expect(
        SettingAvailability.supportsAndroidEmulatorPreset(
          isWebOverride: false,
          platformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        SettingAvailability.supportsAndroidEmulatorPreset(
          isWebOverride: true,
          platformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(
        SettingAvailability.supportsAndroidEmulatorPreset(
          isWebOverride: false,
          platformOverride: TargetPlatform.windows,
        ),
        isFalse,
      );
    });

    test('extension & watcher tokens exclude native mobile only', () {
      expect(
        SettingAvailability.supportsExtensionAndWatcherTokens(
          isWebOverride: false,
          platformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(
        SettingAvailability.supportsExtensionAndWatcherTokens(
          isWebOverride: false,
          platformOverride: TargetPlatform.iOS,
        ),
        isFalse,
      );
      expect(
        SettingAvailability.supportsExtensionAndWatcherTokens(
          isWebOverride: false,
          platformOverride: TargetPlatform.windows,
        ),
        isTrue,
      );
      expect(
        SettingAvailability.supportsExtensionAndWatcherTokens(
          isWebOverride: true,
          platformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
    });

    test('glass blur is enabled on Android and disabled only under Low Power Mode', () {
      expect(
        SettingAvailability.supportsRealtimeGlassBlur(
          lowPowerMode: false,
          isWebOverride: false,
          platformOverride: TargetPlatform.windows,
        ),
        isTrue,
      );
      expect(
        SettingAvailability.supportsRealtimeGlassBlur(
          lowPowerMode: true,
          isWebOverride: false,
          platformOverride: TargetPlatform.windows,
        ),
        isFalse,
      );
      expect(
        SettingAvailability.supportsRealtimeGlassBlur(
          lowPowerMode: false,
          isWebOverride: false,
          platformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
    });

    test('notifications & launch routes honor feature flags and OS capabilities', () {
      const pausedNotifs = FeatureFlagsState(
        flags: {'feature_notifications_enabled': false},
      );
      expect(
        SettingAvailability.visibleCategories(flags: pausedNotifs)
            .contains(SettingCategory.notifications),
        isFalse,
      );
      expect(
        SettingAvailability.supportsScheduledReminders(
          flags: pausedNotifs,
          isWebOverride: false,
          platformOverride: TargetPlatform.windows,
        ),
        isFalse,
      );
      expect(
        SettingAvailability.supportsScheduledReminders(
          flags: const FeatureFlagsState(),
          isWebOverride: false,
          platformOverride: TargetPlatform.linux,
        ),
        isFalse,
      );

      const restrictedRoutes = FeatureFlagsState(
        flags: {
          'page_feed_enabled': false,
          'page_social_enabled': false,
          'page_schedule_enabled': false,
          'detail_section_trailer_enabled': false,
          'anilist_sync_enabled': false,
        },
      );
      expect(
        SettingAvailability.availableLaunchRoutes(restrictedRoutes),
        equals(['/discover', '/search', '/watchlist']),
      );
      expect(SettingAvailability.isAutoPlayTrailersAvailable(restrictedRoutes), isFalse);
      expect(SettingAvailability.isAniListSyncAvailable(restrictedRoutes), isFalse);
    });
  });

  group('Settings widget guards & Account page cleanup', () {
    late Directory hiveDir;
    late Box animeBox;
    late Box communityBox;
    late Box watchlistBox;
    late Box settingsBox;
    late Box offlineQueueBox;
    late DataCacheService cache;

    setUpAll(() async {
      hiveDir = Directory.systemTemp.createTempSync('anitrack_settings_guard_');
      Hive.init(hiveDir.path);
      animeBox = await Hive.openBox('anime_cache_guard_test');
      communityBox = await Hive.openBox('community_cache_guard_test');
      watchlistBox = await Hive.openBox('watchlist_cache_guard_test');
      settingsBox = await Hive.openBox('settings_cache_guard_test');
      offlineQueueBox = await Hive.openBox('offline_queue_guard_test');
      cache = DataCacheService(
        animeBox: animeBox,
        communityBox: communityBox,
        watchlistBox: watchlistBox,
        settingsBox: settingsBox,
      );
    });

    tearDownAll(() async {
      try {
        await Hive.close().timeout(const Duration(seconds: 2));
      } catch (_) {}
      try {
        if (hiveDir.existsSync()) {
          hiveDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    testWidgets('Account overview omits Anime Taste DNA & Soundtracks section', (
      tester,
    ) async {
      final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
      await tester.pumpWidget(
        _wrapWithApp(
          const AccountAnalyticsAndTasteSection(),
          overrides: [
            dioProvider.overrideWithValue(testDio),
            dataCacheServiceProvider.overrideWithValue(cache),
            currentUserProvider.overrideWith((ref) => null),
            watchlistProvider.overrideWith(
              (ref) => WatchlistNotifier(
                testDio,
                cache,
                ref,
                queue: OfflineMutationQueue(queueBox: offlineQueueBox),
              ),
            ),
            watchlistStatsProvider.overrideWith(
              (ref) async => const WatchlistStatsModel(
                totalAnime: 0,
                totalEpisodes: 0,
                daysWatched: 0,
                hoursWatched: 0,
                meanScore: null,
                byStatus: {},
                byGenre: {},
                byFormat: {},
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Otaku Analytics & Watch Time'), findsOneWidget);
      expect(find.text('Anime Taste DNA & Soundtracks'), findsNothing);
      expect(find.byType(TasteDnaRadarCard), findsNothing);
      expect(find.text('View Detailed Taste & Activity Insights'), findsNothing);
      expect(find.byType(SavedOstFavoritesCard), findsNothing);
    });

    testWidgets('Appearance enables glassmorphism toggle on Android', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(_wrapWithApp(const AppearanceSettingsSection()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final tile = tester.widget<SwitchListTile>(
          find.byKey(const Key('appearance_glassmorphism_switch')),
        );
        expect(tile.onChanged, isNotNull);
        expect(
          find.text('Bypassed on Android to keep scrolling smooth'),
          findsNothing,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Playback hides Extension Tokens on Android and Trailers when flag disabled', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          _wrapWithApp(
            const PlaybackSettingsSection(),
            overrides: [
              currentUserProvider.overrideWith((ref) => null),
              featureFlagsProvider.overrideWith(
                (ref) => _StaticFeatureFlagsNotifier(
                  const FeatureFlagsState(
                    flags: {'detail_section_trailer_enabled': false},
                  ),
                ),
              ),
              scrobbleProvider.overrideWith((ref) => _StaticScrobbleNotifier(ref)),
            ],
          ),
        );
        await tester.pump();

        expect(find.text('Extension & Watcher Tokens'), findsNothing);
        expect(find.text('Auto-Play Trailers'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Notifications disables lead time dropdown when paused by admin', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
      try {
        await tester.pumpWidget(
          _wrapWithApp(
            const NotificationsSettingsSection(),
            overrides: [
              dioProvider.overrideWithValue(testDio),
              dataCacheServiceProvider.overrideWithValue(cache),
              featureFlagsProvider.overrideWith(
                (ref) => _StaticFeatureFlagsNotifier(
                  const FeatureFlagsState(
                    flags: {'feature_notifications_enabled': false},
                  ),
                ),
              ),
              platformNotificationServiceProvider.overrideWithValue(
                _StubNotificationService(),
              ),
              notificationPermissionStatusProvider.overrideWith(
                (ref) async => NotificationPermissionState.granted,
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        final dropdown = tester.widget<AniDropdown<int>>(
          find.byType(AniDropdown<int>),
        );
        expect(dropdown.enabled, isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
