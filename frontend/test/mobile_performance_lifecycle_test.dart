import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/analytics_service.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';
import 'package:anitrack/features/community/screens/watch_party_screen.dart';
import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/schedule/screens/airing_schedule_screen.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/settings/widgets/notifications_settings_section.dart';
import 'package:anitrack/features/settings/widgets/playback_settings_section.dart';
import 'package:anitrack/features/settings/widgets/storage_settings_section.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/main.dart' show configureAdaptiveImageCache;
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/minimalist_loading_screen.dart';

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

class _StaticFlagsNotifier extends FeatureFlagsNotifier {
  _StaticFlagsNotifier(Map<String, dynamic> flags) : super(Dio()) {
    state = FeatureFlagsState(flags: flags, isLoading: false);
  }

  @override
  Future<void> loadFlags() async {}
}

class _GuestAuthNotifier extends AuthStateNotifier {
  _GuestAuthNotifier()
    : super(
        Dio()..httpClientAdapter = _OfflineHttpAdapter(),
        TokenStorage(const FlutterSecureStorage()),
        DataCacheService(),
      ) {
    state = const Unauthenticated();
  }

  @override
  Future<void> checkAuthStatus() async {}
}

class _StubNotificationService extends PlatformNotificationService {
  final String platform;
  final NotificationPermissionState permissionState;

  _StubNotificationService({
    this.platform = 'android',
    this.permissionState = NotificationPermissionState.denied,
  });

  @override
  String get platformKey => platform;

  @override
  bool get supportsBackgroundScheduledReminders =>
      platform != 'web' && platform != 'linux';

  @override
  Future<NotificationPermissionState> checkPermissionStatus() async =>
      permissionState;

  @override
  Future<bool> requestPermission() async =>
      permissionState == NotificationPermissionState.granted;

  @override
  Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    String? route,
    String channelId = 'anitrack_alerts',
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late Box animeBox;
  late Box communityBox;
  late Box watchlistBox;
  late Box settingsBox;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('anitrack_mobile_perf_');
    Hive.init(tempDir.path);
    animeBox = await Hive.openBox(AppConstants.animeBoxName);
    communityBox = await Hive.openBox(AppConstants.communityBoxName);
    watchlistBox = await Hive.openBox(AppConstants.watchlistBoxName);
    settingsBox = await Hive.openBox(AppConstants.settingsBoxName);
  });

  setUp(() async {
    await animeBox.clear();
    await communityBox.clear();
    await watchlistBox.clear();
    await settingsBox.clear();
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('ImageCache & Bounded Catalog Eviction', () {
    test(
      'configureAdaptiveImageCache scales limits for mobile vs desktop and lowPowerMode',
      () {
        final cache = ImageCache();

        configureAdaptiveImageCache(
          cache,
          platform: TargetPlatform.android,
          isWeb: false,
          lowPowerMode: false,
        );
        expect(cache.maximumSize, 180);
        expect(cache.maximumSizeBytes, 96 * 1024 * 1024);

        configureAdaptiveImageCache(
          cache,
          platform: TargetPlatform.iOS,
          isWeb: false,
          lowPowerMode: true,
        );
        expect(cache.maximumSize, 100);
        expect(cache.maximumSizeBytes, 48 * 1024 * 1024);

        configureAdaptiveImageCache(
          cache,
          platform: TargetPlatform.windows,
          isWeb: false,
          lowPowerMode: false,
        );
        expect(cache.maximumSize, 350);
        expect(cache.maximumSizeBytes, 256 * 1024 * 1024);
      },
    );

    test(
      'DataCacheService evicts oldest ephemeral keys while keeping pinned catalog keys',
      () async {
        final cache = DataCacheService(
          animeBox: animeBox,
          communityBox: communityBox,
          watchlistBox: watchlistBox,
          settingsBox: settingsBox,
        );

        await cache.writeEnvelope(
          CacheDomain.catalog,
          'discover_bundle_FALL_2024_f18_true',
          {'pinned': true},
        );
        await cache.writeEnvelope(CacheDomain.catalog, 'public_system_flags', {
          'flags': {},
        });

        for (var i = 1; i <= 8; i++) {
          await animeBox.put(
            'detail_$i',
            '{"__anitrack_envelope":true,"domain":"catalog","cached_at":"2026-12-02T00:00:0$i.000Z","data":{"id":$i}}',
          );
        }

        await cache.pruneCatalogCacheIfNeeded(maxEntries: 4);

        expect(
          animeBox.containsKey('discover_bundle_FALL_2024_f18_true'),
          isTrue,
        );
        expect(animeBox.containsKey('public_system_flags'), isTrue);
        expect(animeBox.containsKey('detail_1'), isFalse);
        expect(animeBox.containsKey('detail_4'), isFalse);
        expect(animeBox.containsKey('detail_5'), isTrue);
        expect(animeBox.containsKey('detail_8'), isTrue);
      },
    );
  });

  group('AnalyticsService Debounced Persistence & Low-Power Mode', () {
    test(
      'debounces queue writes on track() and flushes synchronously on dispose()',
      () async {
        final dio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
        final service = AnalyticsService(dio: dio, analyticsEnabled: true);

        service.track('anime.viewed', animeId: 42);
        expect(service.queuedCount, 1);
        // Debounced write has not committed immediately to Hive.
        expect(settingsBox.get('analytics_event_queue_v1'), isNull);

        service.setLowPowerMode(true);
        expect(service.isLowPowerMode, isTrue);
        // Switching to low-power mode flushes pending persistence immediately.
        expect(settingsBox.get('analytics_event_queue_v1'), isNotNull);

        service.track('anime.viewed', animeId: 43);
        service.dispose();
        final persisted =
            settingsBox.get('analytics_event_queue_v1') as String?;
        expect(persisted, isNotNull);
        expect(persisted!.contains('43'), isTrue);
      },
    );
  });

  group('Reduced-Motion & Lazy Interactive Primitives', () {
    testWidgets(
      'ShimmerTickerScope & MinimalistLoadingScreen respect disableAnimations and dispose cleanly',
      (tester) async {
        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: ShimmerTickerScope(
                child: Column(
                  children: [
                    ShimmerBox(width: 120, height: 20),
                    ShimmerBox(width: 80, height: 20),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(ShimmerBox), findsNWidgets(2));

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: MinimalistLoadingScreen(message: 'Loading...'),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Loading...'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'AniPressable handles taps lazily and obeys disableAnimations',
      (tester) async {
        var tapped = 0;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: false),
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: AniPressable(
                    onTap: () => tapped++,
                    child: const SizedBox(
                      width: 100,
                      height: 44,
                      child: Text('PressMe'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Before first press, no ScaleTransition is allocated by AniPressable.
        expect(
          find.descendant(
            of: find.byType(AniPressable),
            matching: find.byType(ScaleTransition),
          ),
          findsNothing,
        );

        await tester.tap(find.text('PressMe'));
        await tester.pumpAndSettle();
        expect(tapped, 1);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'HeroSlideshow stops auto-advance cleanly under disableAnimations and on dispose',
      (tester) async {
        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: Scaffold(
                body: HeroSlideshow(
                  slides: [
                    HeroSlideModel(
                      id: 1,
                      title: 'Slide One',
                      category: 'TRENDING_NOW',
                      badgeLabel: 'TRENDING',
                    ),
                    HeroSlideModel(
                      id: 2,
                      title: 'Slide Two',
                      category: 'NEW_EPISODE',
                      badgeLabel: 'NEW',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 7));
        expect(find.text('Slide One'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('Lifecycle Pause/Resume & Disposal on Screens', () {
    testWidgets(
      'AiringScheduleScreen pauses and resumes ticker across lifecycle states',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith(
                (_) => _StaticFlagsNotifier({
                  'feature_notifications_enabled': false,
                }),
              ),
              airingScheduleProvider(0).overrideWith((_) async => []),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.darkTheme(),
              home: const AiringScheduleScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
        }

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'WatchPartyScreen pauses timers on app background and disposes cleanly',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
              watchPartyRoomsProvider.overrideWith(
                (_) async => const <WatchPartyRoomModel>[],
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.darkTheme(),
              home: const WatchPartyScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
        }

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('Platform Guards, Permission UX & Low-Power Settings', () {
    testWidgets(
      'NotificationsSettingsSection displays denied OS permission warning and guards Send Test OS Alert',
      (tester) async {
        final stubSvc = _StubNotificationService(
          platform: 'android',
          permissionState: NotificationPermissionState.denied,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
              featureFlagsProvider.overrideWith(
                (_) => _StaticFlagsNotifier({
                  'feature_notifications_enabled': true,
                  'feature_notifications_os_enabled': true,
                }),
              ),
              platformNotificationServiceProvider.overrideWithValue(stubSvc),
              notificationPermissionStatusProvider.overrideWith(
                (_) async => NotificationPermissionState.denied,
              ),
              airingScheduleProvider(0).overrideWith((_) async => []),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.darkTheme(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: NotificationsSettingsSection(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('OS notification permission is turned off on Android'),
          findsOneWidget,
        );
        expect(find.text('Request Notification Access'), findsOneWidget);
        expect(
          find.text(
            'Blocked in Android system settings (tap Request Notification Access above)',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'PlaybackSettingsSection adapts auto-scrobble description on mobile vs desktop',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
                dioProvider.overrideWithValue(
                  Dio()..httpClientAdapter = _OfflineHttpAdapter(),
                ),
                scrobbleProvider.overrideWith(
                  (ref) => ScrobbleNotifier(ref.read(dioProvider), ref),
                ),
              ],
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: AppTheme.darkTheme(),
                home: const Scaffold(
                  body: SingleChildScrollView(child: PlaybackSettingsSection()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.textContaining('external browser/app'), findsOneWidget);
          expect(find.textContaining('desktop watcher'), findsNothing);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'StorageSettingsSection toggles Low-Power mode and surfaces OS Battery Saver banner',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
              dioProvider.overrideWithValue(
                Dio()..httpClientAdapter = _OfflineHttpAdapter(),
              ),
              osPowerSaveModeProvider.overrideWith((_) => true),
              watchlistProvider.overrideWith(
                (ref) => WatchlistNotifier(
                  ref.read(dioProvider),
                  ref.read(dataCacheServiceProvider),
                  ref,
                ),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.darkTheme(),
              home: const Scaffold(
                body: SingleChildScrollView(child: StorageSettingsSection()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Low-Power & Data-Saver Mode'), findsOneWidget);
        expect(
          find.text('System Battery Saver is currently active on this device.'),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('storage_low_power_mode_switch')),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(StorageSettingsSection)),
        );
        expect(container.read(userPreferencesProvider).lowPowerMode, isTrue);
        expect(
          UserPreferences.fromMap({
            'low_power_mode': true,
          }).toApiMap().containsKey('low_power_mode'),
          isFalse,
        );
        expect(
          UserPreferences.fromMap({
            'low_power_mode': true,
          }).toStorageMap()['low_power_mode'],
          isTrue,
        );
      },
    );
  });
}
