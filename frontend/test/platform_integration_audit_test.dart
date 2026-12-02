import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:mocktail/mocktail.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/app_background_manager.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/settings/widgets/notifications_settings_section.dart';
import 'package:anitrack/features/splash/screens/splash_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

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

class _SpyNotificationService extends PlatformNotificationService {
  final String platform;
  final NotificationPermissionState status;
  final bool allowSettingsOpen;
  int openSettingsCalls = 0;
  int showInstantCalls = 0;

  _SpyNotificationService({
    this.platform = 'android',
    this.status = NotificationPermissionState.denied,
    this.allowSettingsOpen = true,
  });

  @override
  String get platformKey => platform;

  @override
  Future<void> initialize({void Function(String? route)? onTap}) async {}

  @override
  bool get canOpenNotificationSettings => allowSettingsOpen;

  @override
  Future<bool> openNotificationSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<NotificationPermissionState> checkPermissionStatus() async => status;

  @override
  Future<bool> requestPermission() async =>
      status == NotificationPermissionState.granted;

  @override
  Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    String? route,
    String channelId = 'anitrack_alerts',
  }) async {
    showInstantCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late Box settingsBox;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('anitrack_plat_audit_');
    Hive.init(tempDir.path);
    settingsBox = await Hive.openBox(AppConstants.settingsBoxName);
  });

  setUp(() async {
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

  group('TokenStorage KeyStore/Keychain Error Recovery', () {
    test('recovers safely and clears corrupted keys when read throws', () async {
      final mockStorage = _MockSecureStorage();
      when(() => mockStorage.read(key: any(named: 'key'))).thenThrow(
        PlatformException(code: 'InvalidKeyException', message: 'Keystore corrupted'),
      );
      when(() => mockStorage.delete(key: any(named: 'key')))
          .thenAnswer((_) async {});

      final tokenStorage = TokenStorage(mockStorage);

      expect(await tokenStorage.getAccessToken(), isNull);
      expect(await tokenStorage.getRefreshToken(), isNull);
      expect(await tokenStorage.getTrustedDeviceToken(), isNull);

      verify(() => mockStorage.delete(key: AppConstants.tokenKey)).called(1);
      verify(() => mockStorage.delete(key: AppConstants.refreshTokenKey)).called(1);
      verify(() => mockStorage.delete(key: 'anitrack_trusted_device_token')).called(1);
    });
  });

  group('External URL Validation & Fallback', () {
    test('parseExternalWebUri accepts only http/https with valid host', () {
      expect(parseExternalWebUri('https://anilist.co/anime/1')?.host, 'anilist.co');
      expect(parseExternalWebUri('  http://example.com/path  ')?.scheme, 'http');
      expect(parseExternalWebUri('javascript:alert(1)'), isNull);
      expect(parseExternalWebUri('file:///etc/passwd'), isNull);
      expect(parseExternalWebUri('https://'), isNull);
      expect(parseExternalWebUri('not a url'), isNull);
      expect(parseExternalWebUri(null), isNull);
    });

    testWidgets('safeLaunchExternalUrl shows warning on invalid URL without throwing',
        (tester) async {
      late bool result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await safeLaunchExternalUrl(
                    'javascript:alert(1)',
                    context: context,
                    failureMessage: 'Blocked invalid URL',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(result, isFalse);
      expect(find.text('Blocked invalid URL'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Cold-Start Notification Routing & Splash Handoff', () {
    test('stores only internal slash routes and consumes once', () {
      final svc = PlatformNotificationService();
      svc.setPendingLaunchRouteForTesting('https://evil.example/phish');
      expect(svc.consumePendingLaunchRoute(), isNull);

      svc.setPendingLaunchRouteForTesting('/anime/42');
      expect(svc.consumePendingLaunchRoute(), '/anime/42');
      expect(svc.consumePendingLaunchRoute(), isNull);
    });

    testWidgets('SplashScreen navigates to Discover then pushes pending launch route',
        (tester) async {
      final spySvc = _SpyNotificationService()
        ..setPendingLaunchRouteForTesting('/anime/77');

      final router = GoRouter(
        initialLocation: AppRoutes.splash,
        routes: [
          GoRoute(
            path: AppRoutes.splash,
            builder: (_, _) => const SplashScreen(),
          ),
          GoRoute(
            path: AppRoutes.discover,
            builder: (_, _) => const Scaffold(body: Text('DiscoverPage')),
          ),
          GoRoute(
            path: '/anime/:id',
            builder: (_, state) => Scaffold(
              body: Text('AnimeDetail:${state.pathParameters['id']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            platformNotificationServiceProvider.overrideWithValue(spySvc),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.darkTheme(),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pumpAndSettle();

      expect(find.text('AnimeDetail:77'), findsOneWidget);
      expect(spySvc.consumePendingLaunchRoute(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Platform Lifecycle Channel & OS Settings', () {
    const channel = MethodChannel('com.anitrack/lifecycle');

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('isPowerSaveMode queries lifecycle channel on both Android and iOS', () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'isPowerSaveMode') return true;
        if (call.method == 'openNotificationSettings') return true;
        return null;
      });

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await AppBackgroundManager.isPowerSaveMode(), isTrue);
      expect(await AppBackgroundManager.openNotificationSettings(), isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await AppBackgroundManager.isPowerSaveMode(), isTrue);
      expect(await AppBackgroundManager.openNotificationSettings(), isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(await AppBackgroundManager.isPowerSaveMode(), isFalse);
      expect(await AppBackgroundManager.openNotificationSettings(), isFalse);

      expect(calls, [
        'isPowerSaveMode',
        'openNotificationSettings',
        'isPowerSaveMode',
        'openNotificationSettings',
      ]);
    });
  });

  group('Notification Permission UX & Reminder Deduplication', () {
    test('syncScheduleReminders deduplicates instant alerts inside lead window',
        () async {
      final spySvc = _SpyNotificationService(
        platform: 'android',
        status: NotificationPermissionState.granted,
      );

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(
            Dio()..httpClientAdapter = _OfflineHttpAdapter(),
          ),
          authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
          featureFlagsProvider.overrideWith(
            (_) => _StaticFlagsNotifier({
              'feature_notifications_enabled': true,
              'feature_notifications_os_enabled': true,
              'feature_notifications_schedule_enabled': true,
              'feature_notifications_card_bell_enabled': true,
            }),
          ),
          platformNotificationServiceProvider.overrideWithValue(spySvc),
          airingScheduleProvider(0).overrideWith((_) async => []),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(animeNotificationSubsProvider.notifier);
      await notifier.toggleSubscription(
        animeId: 888,
        animeTitle: 'Solo Leveling',
      );

      final soon = DateTime.now().add(const Duration(minutes: 5));
      final scheduleItem = AiringScheduleItem(
        id: 1,
        animeId: 888,
        episode: 3,
        airingAt: soon.millisecondsSinceEpoch ~/ 1000,
        timeUntilAiring: 300,
        titleRomaji: 'Solo Leveling',
        genres: const ['Action'],
      );

      await notifier.syncScheduleReminders([scheduleItem]);
      await notifier.syncScheduleReminders([scheduleItem]);

      expect(spySvc.showInstantCalls, 1);
    });

    testWidgets('NotificationsSettingsSection renders Open System Settings on mobile only',
        (tester) async {
      final mobileSvc = _SpyNotificationService(
        platform: 'ios',
        status: NotificationPermissionState.denied,
        allowSettingsOpen: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(
              Dio()..httpClientAdapter = _OfflineHttpAdapter(),
            ),
            authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
            featureFlagsProvider.overrideWith(
              (_) => _StaticFlagsNotifier({
                'feature_notifications_enabled': true,
                'feature_notifications_os_enabled': true,
              }),
            ),
            platformNotificationServiceProvider.overrideWithValue(mobileSvc),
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
              body: SingleChildScrollView(child: NotificationsSettingsSection()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open System Settings'), findsOneWidget);
      await tester.tap(find.text('Open System Settings'));
      await tester.pump();
      expect(mobileSvc.openSettingsCalls, 1);

      final webSvc = _SpyNotificationService(
        platform: 'web',
        status: NotificationPermissionState.denied,
        allowSettingsOpen: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            dioProvider.overrideWithValue(
              Dio()..httpClientAdapter = _OfflineHttpAdapter(),
            ),
            authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
            featureFlagsProvider.overrideWith(
              (_) => _StaticFlagsNotifier({
                'feature_notifications_enabled': true,
                'feature_notifications_os_enabled': true,
              }),
            ),
            platformNotificationServiceProvider.overrideWithValue(webSvc),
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
              body: SingleChildScrollView(child: NotificationsSettingsSection()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open System Settings'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('AnimeReminderBellButton warns when OS permission is denied',
        (tester) async {
      final deniedSvc = _SpyNotificationService(
        platform: 'android',
        status: NotificationPermissionState.denied,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(
              Dio()..httpClientAdapter = _OfflineHttpAdapter(),
            ),
            authStateProvider.overrideWith((_) => _GuestAuthNotifier()),
            featureFlagsProvider.overrideWith(
              (_) => _StaticFlagsNotifier({
                'feature_notifications_enabled': true,
                'feature_notifications_os_enabled': true,
                'feature_notifications_card_bell_enabled': true,
              }),
            ),
            platformNotificationServiceProvider.overrideWithValue(deniedSvc),
            airingScheduleProvider(0).overrideWith((_) async => []),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: AnimeReminderBellButton(
                animeId: 505,
                animeTitle: 'Dandadan',
                label: 'Notify',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Symbols.notifications));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.textContaining('Allow notifications in system settings for OS popups'),
        findsOneWidget,
      );
      InAppNotification.dismiss();
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
