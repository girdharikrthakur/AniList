import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/offline_mutation_queue.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/settings/widgets/storage_settings_section.dart';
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

class _GuestAuthNotifier extends AuthStateNotifier {
  _GuestAuthNotifier(DataCacheService cache)
      : super(
          Dio()..httpClientAdapter = _OfflineHttpAdapter(),
          TokenStorage(const FlutterSecureStorage()),
          cache,
        ) {
    state = const Unauthenticated();
  }

  @override
  Future<void> checkAuthStatus() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDir;
  late Box animeBox;
  late Box communityBox;
  late Box watchlistBox;
  late Box settingsBox;
  late Box offlineQueueBox;

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    hiveDir = await Directory.systemTemp.createTemp('anitrack_storage_settings_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      switch (call.method) {
        case 'getTemporaryDirectory':
        case 'getApplicationSupportDirectory':
        case 'getApplicationDocumentsDirectory':
        case 'getLibraryDirectory':
          return hiveDir.path;
        default:
          return hiveDir.path;
      }
    });
    Hive.init(hiveDir.path);
    animeBox = await Hive.openBox(AppConstants.animeBoxName);
    communityBox = await Hive.openBox(AppConstants.communityBoxName);
    watchlistBox = await Hive.openBox(AppConstants.watchlistBoxName);
    settingsBox = await Hive.openBox(AppConstants.settingsBoxName);
    offlineQueueBox = await Hive.openBox(AppConstants.offlineQueueBoxName);
  });

  setUp(() async {
    await animeBox.clear();
    await communityBox.clear();
    await watchlistBox.clear();
    await settingsBox.clear();
    await offlineQueueBox.clear();
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (hiveDir.existsSync()) {
        hiveDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  testWidgets('FIX-13 StorageSettingsSection renders retention/size selectors and preserves watchlist/settings on Clear Cache', (tester) async {
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );
    await tester.runAsync(() async {
      await cache.writeEnvelope(CacheDomain.catalog, 'detail_1', {'title': 'Cached Anime'});
      await cache.writeEnvelope(CacheDomain.community, 'post_1', {'title': 'Cached Post'});
      await cache.writeEnvelope(CacheDomain.user, 'user_watchlist', {'items': [101]});
      await settingsBox.put(
        'user_preferences_v2',
        '{"cache_retention_days":30,"cache_max_size_mb":200}',
      );
    });

    final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();

    await tester.binding.setSurfaceSize(const Size(1280, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeCacheBoxProvider.overrideWithValue(animeBox),
          communityCacheBoxProvider.overrideWithValue(communityBox),
          watchlistCacheBoxProvider.overrideWithValue(watchlistBox),
          settingsCacheBoxProvider.overrideWithValue(settingsBox),
          dataCacheServiceProvider.overrideWithValue(cache),
          authStateProvider.overrideWith((_) => _GuestAuthNotifier(cache)),
          dioProvider.overrideWithValue(testDio),
          dataSyncProvider.overrideWith((ref) => DataSyncNotifier(ref)),
          watchlistProvider.overrideWith(
            (ref) => WatchlistNotifier(
              testDio,
              cache,
              ref,
              queue: OfflineMutationQueue(queueBox: offlineQueueBox),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StorageSettingsSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Sync & Offline Health'), findsOneWidget);
    expect(find.byKey(const Key('storage_sync_health_badge')), findsOneWidget);
    expect(find.byKey(const Key('storage_advanced_diagnostics_tile')), findsOneWidget);
    expect(find.text('Cache Storage Usage'), findsOneWidget);
    expect(find.byKey(const Key('cache_retention_30d')), findsOneWidget);
    expect(find.byKey(const Key('cache_retention_60d')), findsOneWidget);
    expect(find.byKey(const Key('cache_retention_90d')), findsOneWidget);
    expect(find.byKey(const Key('cache_limit_200mb')), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(StorageSettingsSection)),
    );

    // Simulate 2 queued offline edits and verify Pending Sync + Retry Sync banner appear
    container.read(offlinePendingCountProvider.notifier).state = 2;
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Pending Sync (2)'), findsOneWidget);
    expect(find.byKey(const Key('storage_retry_sync_button')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('cache_retention_60d')));
    await tester.tap(find.byKey(const Key('cache_retention_60d')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(userPreferencesProvider).cacheRetentionDays, 60);

    await tester.ensureVisible(find.byKey(const Key('cache_limit_500mb')));
    await tester.tap(find.byKey(const Key('cache_limit_500mb')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(userPreferencesProvider).cacheMaxSizeMb, 500);

    await tester.ensureVisible(find.byKey(const Key('storage_advanced_diagnostics_tile')));
    await tester.tap(find.byKey(const Key('storage_advanced_diagnostics_tile')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('Catalog entries:'), findsOneWidget);

    final clearBtnFinder = find.byKey(const Key('storage_clear_cache_button'));
    expect(clearBtnFinder, findsOneWidget);
    final clearBtn = tester.widget<AniButton>(clearBtnFinder);
    await tester.runAsync(() async {
      final dynamic fn = clearBtn.onPressed;
      if (fn != null) {
        await (fn() as Future<dynamic>);
      }
    });
    await tester.pump(const Duration(seconds: 5));

    expect(animeBox.keys.toList(), isEmpty);
    expect(communityBox.keys.toList(), isEmpty);
    expect(watchlistBox.containsKey('user_watchlist'), isTrue);
    expect(settingsBox.containsKey('user_preferences_v2'), isTrue);
  });
}
