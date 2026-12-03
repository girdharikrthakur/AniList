import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';

class _RecordingAdapter implements HttpClientAdapter {
  String catalogTs = '2026-11-12T10:00:00.000000Z';
  String communityTs = '2026-11-12T10:00:00.000000Z';
  String trendingTitle = 'Trending V1';
  String detailTitle = 'Detail V1';
  String feedTitle = 'Post V1';
  final List<String> pathsCalled = [];

  String get dbTs =>
      catalogTs.compareTo(communityTs) >= 0 ? catalogTs : communityTs;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    pathsCalled.add(options.path);

    dynamic body;
    if (options.path == '/sync/timestamp') {
      body = {
        'db_timestamp': dbTs,
        'domains': {
          'catalog': catalogTs,
          'community': communityTs,
          'user': null,
        },
        'server_time': dbTs,
      };
    } else if (options.path == '/anime/trending') {
      body = [
        {
          'id': 1,
          'title_romaji': trendingTitle,
          'genres': ['Action'],
        },
      ];
    } else if (options.path == '/anime/99') {
      body = {
        'id': 99,
        'title_romaji': detailTitle,
        'genres': ['Drama'],
        'characters': [
          {'id': 1, 'name': 'Hero', 'role': 'MAIN'},
          {'id': 2, 'name': 'Rival', 'role': 'SUPPORTING'},
        ],
      };
    } else if (options.path == '/community/posts') {
      body = {
        'items': [
          {
            'id': 5,
            'post_type': 'news',
            'status': 'published',
            'title': feedTitle,
            'created_at': '2026-11-12T10:00:00Z',
            'author': {'id': 1, 'username': 'desk', 'role': 'admin'},
          },
        ],
        'total': 1,
        'page': 1,
        'per_page': 20,
        'has_next': false,
      };
    } else if (options.path == '/community/posts/77') {
      body = {
        'id': 77,
        'post_type': 'social',
        'status': 'published',
        'title': 'Detail Post $communityTs',
        'created_at': '2026-11-12T10:00:00Z',
        'author': {'id': 1, 'username': 'desk', 'role': 'admin'},
        'comments': [],
      };
    } else {
      body = {'detail': 'Not found'};
      return ResponseBody.fromString(
        jsonEncode(body),
        404,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late Box animeBox;
  late Box communityBox;
  late Box watchlistBox;
  late Box settingsBox;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('anitrack_cache_test_');
    Hive.init(tempDir.path);
    animeBox = await Hive.openBox(AppConstants.animeBoxName);
    communityBox = await Hive.openBox(AppConstants.communityBoxName);
    watchlistBox = await Hive.openBox(AppConstants.watchlistBoxName);
    settingsBox = await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('DataCacheService stores timestamp envelopes and skips refetch when db_timestamp matches',
      () async {
    final adapter = _RecordingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);

    // 1. Initial sync stores T1
    await container.read(dataSyncProvider.notifier).checkAndSync(reason: 'test_init');
    expect(cache.timestamps.dbTimestamp, equals(adapter.catalogTs));

    // 2. Read trending & community feed -> fetches once and writes timestamped envelope
    final t1 = await container.read(trendingAnimeProvider.future);
    expect(t1.first.titleRomaji, equals('Trending V1'));

    const feedParams = (
      postType: 'news',
      sort: 'latest',
      tag: 'All',
      query: '',
      drafts: false,
      page: 1,
    );
    final f1 = await container.read(feedPostsProvider(feedParams).future);
    expect(f1.items.first.title, equals('Post V1'));

    final entryStr = (animeBox.get('trending_anime_f18_true') ?? animeBox.get('trending_anime')) as String;
    final rawAnimeEntry = jsonDecode(entryStr) as Map;
    expect(rawAnimeEntry['__anitrack_envelope'], isTrue);
    expect(rawAnimeEntry['db_timestamp'], equals(adapter.catalogTs));
    expect(rawAnimeEntry['cached_at'], isNotNull);

    // 3. Second sync check with SAME db_timestamp -> NO provider refresh calls!
    adapter.pathsCalled.clear();
    final changed = await container.read(dataSyncProvider.notifier).checkAndSync(reason: 'no_change');
    expect(changed, isFalse);
    expect(adapter.pathsCalled, equals(['/sync/timestamp']));

    // Re-reading from fresh container using same Hive boxes hits local cache (0 network calls)
    adapter.pathsCalled.clear();
    final cache2 = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );
    final container2 = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(cache2),
      ],
    );
    addTearDown(container2.dispose);
    final cachedTrending = await container2.read(trendingAnimeProvider.future);
    expect(cachedTrending.first.titleRomaji, equals('Trending V1'));
    expect(adapter.pathsCalled, isEmpty);
  });

  test('Timestamp change refreshes ONLY foreground-watched cards and lazily refreshes detail page when opened',
      () async {
    final adapter = _RecordingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);

    // Sync baseline T1
    await container.read(dataSyncProvider.notifier).checkAndSync(reason: 'init');

    // Keep trendingAnimeProvider actively watched (simulates Discover cards in foreground)
    final trendingSub = container.listen(trendingAnimeProvider, (_, _) {});
    addTearDown(trendingSub.close);
    await container.read(trendingAnimeProvider.future);

    // Open & then close detail page 99 so it's cached at T1 in Hive, but NO active listener now
    final detailSub = container.listen(animeDetailProvider(99), (_, _) {});
    final d1 = await container.read(animeDetailProvider(99).future);
    expect(d1.titleRomaji, equals('Detail V1'));
    detailSub.close();

    // Wait a tick and advance catalog timestamp + server payloads
    adapter.pathsCalled.clear();
    adapter.catalogTs = '2026-11-12T10:05:00.000000Z';
    adapter.trendingTitle = 'Trending V2';
    adapter.detailTitle = 'Detail V2';

    // When backgrounded, checkAndSync does NOTHING
    container.read(dataSyncProvider.notifier).setForeground(false);
    final bgSync = await container.read(dataSyncProvider.notifier).checkAndSync(reason: 'bg_tick');
    expect(bgSync, isFalse);
    expect(adapter.pathsCalled, isEmpty);

    // Resume to foreground -> detects timestamp change -> refreshes foreground trending cards,
    // DOES NOT eagerly fetch closed animeDetailProvider(99)!
    container.read(dataSyncProvider.notifier).setForeground(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final refreshedTrending = await container.read(trendingAnimeProvider.future);
    expect(refreshedTrending.first.titleRomaji, equals('Trending V2'));
    expect(adapter.pathsCalled.contains('/anime/trending'), isTrue);
    expect(adapter.pathsCalled.contains('/anime/99'), isFalse);

    // Now user opens AnimeDetail(99) -> stale T1 != T2 triggers lazy fetch!
    final d2 = await container.read(animeDetailProvider(99).future);
    expect(d2.titleRomaji, equals('Detail V2'));
    expect(adapter.pathsCalled.contains('/anime/99'), isTrue);
  });

  test('clearNonImageDataCaches preserves settings prefs box', () async {
    await settingsBox.put('theme_mode', 'dark');
    await animeBox.put('sample', 'val');
    await communityBox.put('sample_post', 'val');
    await watchlistBox.put('sample_wl', 'val');

    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    await cache.clearNonImageDataCaches();
    expect(animeBox.isEmpty, isTrue);
    expect(communityBox.isEmpty, isTrue);
    expect(watchlistBox.isEmpty, isTrue);
    expect(settingsBox.get('theme_mode'), equals('dark'));
  });

  test('Catalog timestamp change invalidates discoverBundleProvider and clears catalog Hive cache', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(cache),
      ],
    );
    addTearDown(container.dispose);

    // Initial sync
    await container.read(dataSyncProvider.notifier).checkAndSync(reason: 'initial');

    // Put a dummy envelope in the animeBox (catalog)
    await animeBox.put('discover_bundle_FALL_2024', jsonEncode({
      '__anitrack_envelope': true,
      'domain': 'catalog',
      'db_timestamp': adapter.catalogTs,
      'data': {'trending': []},
    }));
    expect(animeBox.containsKey('discover_bundle_FALL_2024'), isTrue);

    // Advance catalog timestamp on the server
    adapter.catalogTs = '2026-11-12T11:00:00.000000Z';

    // checkAndSync detects the change
    final updated = await container.read(dataSyncProvider.notifier).checkAndSync(reason: 'auto_heartbeat', force: true);
    expect(updated, isTrue);

    // Verify catalog box was cleared of stale entries
    expect(animeBox.containsKey('discover_bundle_FALL_2024'), isFalse);
  });

  test('DataCacheService coalesces concurrent in-flight network fetches for the same key', () async {
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    var fetchCalls = 0;
    Future<dynamic> delayedFetch() async {
      fetchCalls += 1;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return {'value': 42};
    }

    final results = await Future.wait([
      cache.fetchWithTimestampCache<int>(
        domain: CacheDomain.catalog,
        key: 'coalesce_test',
        networkFetch: delayedFetch,
        parser: (raw) => (raw as Map)['value'] as int,
      ),
      cache.fetchWithTimestampCache<int>(
        domain: CacheDomain.catalog,
        key: 'coalesce_test',
        networkFetch: delayedFetch,
        parser: (raw) => (raw as Map)['value'] as int,
      ),
    ]);

    expect(results, equals([42, 42]));
    expect(fetchCalls, equals(1));
  });

  test('FeatureFlagsNotifier hydrateFromBundle populates cache and skips /system/flags fallback', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    final notifier = FeatureFlagsNotifier(dio, cache: cache);
    await notifier.hydrateFromBundle({
      'maintenance_mode': false,
      'section_recommendations_enabled': false,
    });
    // Wait past the 500ms deep-link fallback window to verify /system/flags was skipped.
    await Future<void>.delayed(const Duration(milliseconds: 560));

    expect(notifier.state.isSectionEnabled('recommendations'), isFalse);
    expect(adapter.pathsCalled.where((p) => p == '/system/flags'), isEmpty);
    expect(cache.readEnvelope(CacheDomain.catalog, 'public_system_flags')?.data, isNotNull);
    notifier.dispose();
  });

  test('personalizedRecommendationsProvider skips network request for unauthenticated guests', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(cache),
        currentUserProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);

    final res = await container.read(personalizedRecommendationsProvider.future);
    expect(res.items, isEmpty);
    expect(adapter.pathsCalled.where((p) => p == '/analytics/recommendations'), isEmpty);
  });
}
