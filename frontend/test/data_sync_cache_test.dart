import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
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
import 'package:anitrack/core/services/media_cache_manager_io.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';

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
    } else if (options.path == '/anime/schedule') {
      body = [
        {
          'anime_id': 1,
          'title_romaji': 'Schedule Show',
          'episode': 4,
          'airing_at': 1794484800,
          'airing_time': '12:00',
        }
      ];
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

  test('FIX-12 DataCacheService enforces 30/60/90-day retention while protecting user & pinned data', () async {
    var now = DateTime.utc(2026, 6, 1, 12, 0, 0);
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
      clock: () => now,
      retentionDays: 30,
    );

    await cache.writeEnvelope(CacheDomain.catalog, 'detail_untouched', {'title': 'Ephemeral 10'});
    await cache.writeEnvelope(CacheDomain.community, 'feed_untouched', {'post': 'Hello'});
    await cache.writeEnvelope(CacheDomain.user, 'user_watchlist', {'items': [1, 2]});
    await cache.recordRecentlyViewed({'id': 99, 'title_romaji': 'Pinned Favorite'});

    // At 29 days 23 hours: inspect without triggering LRU bump (enforceRetention check)
    now = DateTime.utc(2026, 7, 1, 11, 0, 0);
    expect(cache.readEnvelope(CacheDomain.catalog, 'detail_untouched')?.data, {'title': 'Ephemeral 10'});
    // Let throttled microtask finish for detail_untouched; feed_untouched stays untouched since t0
    await Future<void>.delayed(Duration.zero);

    // At 31 days from t0: feed_untouched is expired under 30d; switching to 60d preserves it
    now = DateTime.utc(2026, 7, 2, 12, 0, 0);
    expect(cache.readEnvelope(CacheDomain.community, 'feed_untouched'), isNull);
    cache.updatePolicy(retentionDays: 60);
    expect(cache.readEnvelope(CacheDomain.community, 'feed_untouched')?.data, {'post': 'Hello'});
    await Future<void>.delayed(Duration.zero);

    // Switch to 90 days & advance clock to 85 days from t0 -> write an untouched 90d test entry
    now = DateTime.utc(2026, 6, 1, 12, 0, 0);
    await cache.writeEnvelope(CacheDomain.catalog, 'detail_90d', {'title': '90d Window'});
    now = DateTime.utc(2026, 8, 25, 12, 0, 0); // 85 days later -> valid at 90d, expired at 60d
    cache.updatePolicy(retentionDays: 60);
    expect(cache.readEnvelope(CacheDomain.catalog, 'detail_90d'), isNull);
    cache.updatePolicy(retentionDays: 90);
    expect(cache.readEnvelope(CacheDomain.catalog, 'detail_90d')?.data, {'title': '90d Window'});
    await Future<void>.delayed(Duration.zero);

    // Advance past 95 days from last access (2026-12-10) -> all ephemeral entries expire & purge
    now = DateTime.utc(2026, 12, 10, 12, 0, 0);
    final removed = await cache.pruneExpiredAndOversized(retentionDays: 90);
    expect(removed, greaterThanOrEqualTo(3));
    expect(animeBox.containsKey('detail_untouched'), isFalse);
    expect(animeBox.containsKey('detail_90d'), isFalse);
    expect(communityBox.containsKey('feed_untouched'), isFalse);
    expect(cache.readEnvelope(CacheDomain.user, 'user_watchlist')?.data, {'items': [1, 2]});
    expect(cache.readRecentlyViewedMaps().single['id'], 99);
  });

  test('FIX-12 DataCacheService enforces structured byte-size LRU cap & cleans corrupt envelopes', () async {
    var now = DateTime.utc(2026, 6, 1, 12, 0, 0);
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
      clock: () => now,
      maxStructuredBytes: 900,
    );

    final filler = 'x' * 220;
    await cache.writeEnvelope(CacheDomain.catalog, 'k1', {'blob': filler});
    now = now.add(const Duration(hours: 2));
    await cache.writeEnvelope(CacheDomain.catalog, 'k2', {'blob': filler});
    now = now.add(const Duration(hours: 2));
    await cache.writeEnvelope(CacheDomain.catalog, 'k3', {'blob': filler});

    // k1 (oldest) should be evicted by byte budget while k3 survives
    expect(animeBox.containsKey('k1'), isFalse);
    expect(animeBox.containsKey('k3'), isTrue);

    // Corrupt entry is ignored on read and purged on prune
    await animeBox.put('corrupt_entry', '{broken-json');
    expect(cache.readEnvelope(CacheDomain.catalog, 'corrupt_entry'), isNull);
    final removed = await cache.pruneExpiredAndOversized();
    expect(removed, greaterThanOrEqualTo(1));
    expect(animeBox.containsKey('corrupt_entry'), isFalse);
  });

  test('FIX-12 AniMediaCacheManagerImpl enforces disk TTL and LRU byte budget safely', () async {
    final diskDir = await Directory.systemTemp.createTemp('anitrack_img_cache_test_');
    addTearDown(() async {
      if (await diskDir.exists()) {
        await diskDir.delete(recursive: true);
      }
    });

    final now = DateTime.utc(2026, 7, 15, 12, 0, 0);
    final oldFile = File('${diskDir.path}${Platform.pathSeparator}expired.bin');
    final olderKeep = File('${diskDir.path}${Platform.pathSeparator}older_lru.bin');
    final newerKeep = File('${diskDir.path}${Platform.pathSeparator}newer_lru.bin');

    await oldFile.writeAsBytes(List<int>.filled(600, 1));
    await olderKeep.writeAsBytes(List<int>.filled(600, 2));
    await newerKeep.writeAsBytes(List<int>.filled(600, 3));

    await oldFile.setLastModified(now.subtract(const Duration(days: 35)));
    await oldFile.setLastAccessed(now.subtract(const Duration(days: 35)));
    await olderKeep.setLastModified(now.subtract(const Duration(days: 10)));
    await olderKeep.setLastAccessed(now.subtract(const Duration(days: 10)));
    await newerKeep.setLastModified(now.subtract(const Duration(days: 1)));
    await newerKeep.setLastAccessed(now.subtract(const Duration(days: 1)));

    final mgr = AniMediaCacheManagerImpl();
    final res = await mgr.enforceImageDiskCachePolicy(
      cacheDir: diskDir,
      retentionDays: 30,
      maxBytes: 700,
      now: now,
    );

    expect(res.deletedByTtl, 1);
    expect(res.deletedBySize, 1);
    expect(res.fileCount, 1);
    expect(res.remainingBytes, 600);
    expect(await oldFile.exists(), isFalse);
    expect(await olderKeep.exists(), isFalse);
    expect(await newerKeep.exists(), isTrue);
  });

  test('FIX-13 invalidateDomainSoft preserves pinned recently viewed & watching schedule routes to user domain', () async {
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );

    await cache.saveTimestamps(const SyncTimestampSnapshot(
      dbTimestamp: 'ts_1',
      catalogTimestamp: 'ts_1',
      communityTimestamp: 'ts_1',
      userTimestamp: 'ts_u1',
    ));
    await cache.recordRecentlyViewed({'id': 501, 'title_romaji': 'Preserved Show'});
    await cache.writeEnvelope(CacheDomain.catalog, 'detail_501', {'title_romaji': 'Preserved Show'});

    await cache.invalidateDomainSoft(CacheDomain.catalog);

    // Pinned recently viewed survives intact, while ephemeral detail entry is cleared
    expect(cache.readRecentlyViewedMaps().single['id'], 501);
    expect(animeBox.containsKey('detail_501'), isFalse);

    // Verify airingScheduleProvider writes watchingOnly=true into user box instead of catalog box
    final adapter = _RecordingAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(cache),
        scheduleWatchingOnlyProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);

    final scheduleItems = await container.read(airingScheduleProvider(0).future);
    expect(scheduleItems, isNotEmpty);
    expect(watchlistBox.keys.any((k) => k.toString().contains('_wtrue_')), isTrue);
    expect(animeBox.keys.any((k) => k.toString().contains('_wtrue_')), isFalse);
  });

  test('AUDIT-02 enforceImageDiskCachePolicy syncs removals to CacheInfoRepository & honors touched timestamp', () async {
    final diskDir = await Directory.systemTemp.createTemp('anitrack_repo_sync_');
    addTearDown(() async {
      if (await diskDir.exists()) {
        await diskDir.delete(recursive: true);
      }
    });

    final now = DateTime.utc(2026, 8, 1, 12, 0, 0);
    final aFile = File('${diskDir.path}${Platform.pathSeparator}a.bin');
    final bFile = File('${diskDir.path}${Platform.pathSeparator}b.bin');
    await aFile.writeAsBytes(List<int>.filled(600, 1));
    await bFile.writeAsBytes(List<int>.filled(600, 2));
    // Both appear equally old on filesystem mtime/atime, simulating NTFS disabled atime
    await aFile.setLastModified(now.subtract(const Duration(days: 20)));
    await aFile.setLastAccessed(now.subtract(const Duration(days: 20)));
    await bFile.setLastModified(now.subtract(const Duration(days: 10)));
    await bFile.setLastAccessed(now.subtract(const Duration(days: 10)));

    final repo = CacheObjectMemoryRepository();
    await repo.insert(
      CacheObject(
        'https://cdn.example/a.bin',
        relativePath: 'a.bin',
        validTill: now.add(const Duration(days: 30)),
        id: 101,
        touched: now.subtract(const Duration(hours: 2)), // recently read!
      ),
      setTouchedToNow: false,
    );
    await repo.insert(
      CacheObject(
        'https://cdn.example/b.bin',
        relativePath: 'b.bin',
        validTill: now.add(const Duration(days: 30)),
        id: 102,
        touched: now.subtract(const Duration(days: 10)),
      ),
      setTouchedToNow: false,
    );

    final mgr = AniMediaCacheManagerImpl();
    final res = await mgr.enforceImageDiskCachePolicy(
      cacheDir: diskDir,
      retentionDays: 30,
      maxBytes: 700,
      now: now,
      infoRepo: repo,
    );

    expect(res.deletedBySize, 1);
    expect(await aFile.exists(), isTrue);
    expect(await bFile.exists(), isFalse);
    final remainingObjs = await repo.getAllObjects();
    expect(remainingObjs.map((o) => o.id).toList(), [101]);
  });

  test('AUDIT-06 EtagCacheInterceptor attaches If-None-Match and hydrates cached payload on 304', () async {
    final adapter = _EtagAdapter();
    final etagInterceptor = EtagCacheInterceptor.isolated();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter
      ..interceptors.add(etagInterceptor);

    final first = await dio.get('/anime/discover-bundle');
    expect(first.statusCode, 200);
    expect(first.data['version'], 1);
    expect(adapter.sentIfNoneMatch.first, isNull);

    final second = await dio.get('/anime/discover-bundle');
    expect(second.statusCode, 200);
    expect(second.headers.value('x-client-etag-hit'), '1');
    expect(second.data['version'], 1);
    expect(adapter.sentIfNoneMatch.last, '"etag-v1"');
  });

  test('fetchWithTimestampCache honors localTtl across global catalog timestamp bumps & cooldown persists', () async {
    var clockNow = DateTime.utc(2026, 12, 4, 10, 0, 0);
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
      clock: () => clockNow,
    );

    await cache.saveTimestamps(const SyncTimestampSnapshot(
      dbTimestamp: 'ts_initial',
      catalogTimestamp: 'ts_initial',
      communityTimestamp: 'ts_initial',
    ));

    var networkCalls = 0;
    final first = await cache.fetchWithTimestampCache<Map<String, dynamic>>(
      domain: CacheDomain.catalog,
      key: 'detail_1642',
      localTtl: const Duration(hours: 12),
      networkFetch: () async {
        networkCalls++;
        return {'id': 1642, 'title_romaji': 'Raeliana'};
      },
      parser: (raw) => Map<String, dynamic>.from(raw as Map),
    );
    expect(first['title_romaji'], 'Raeliana');
    expect(networkCalls, 1);

    // Unrelated catalog mutation bumps server catalogTimestamp 5 minutes later
    clockNow = clockNow.add(const Duration(minutes: 5));
    await cache.saveTimestamps(const SyncTimestampSnapshot(
      dbTimestamp: 'ts_other_anime',
      catalogTimestamp: 'ts_other_anime',
      communityTimestamp: 'ts_initial',
    ));

    // Local Hive entry is still within 12h localTtl -> zero network calls!
    final second = await cache.fetchWithTimestampCache<Map<String, dynamic>>(
      domain: CacheDomain.catalog,
      key: 'detail_1642',
      localTtl: const Duration(hours: 12),
      networkFetch: () async {
        networkCalls++;
        return {'id': 1642, 'title_romaji': 'ShouldNotFetch'};
      },
      parser: (raw) => Map<String, dynamic>.from(raw as Map),
    );
    expect(second['title_romaji'], 'Raeliana');
    expect(networkCalls, 1);

    // Persistent auto-heal cooldown stays active across notifier instances within 24h
    expect(cache.isActionOnCooldown('heal_1642', const Duration(hours: 24)), isFalse);
    await cache.markActionCooldown('heal_1642');
    expect(cache.isActionOnCooldown('heal_1642', const Duration(hours: 24)), isTrue);
    clockNow = clockNow.add(const Duration(hours: 25));
    expect(cache.isActionOnCooldown('heal_1642', const Duration(hours: 24)), isFalse);
  });

  test('DataCacheService writes single-pass envelopes with exact byte_size and reads >24KB envelopes via readEnvelopeAsync', () async {
    final now = DateTime.utc(2026, 6, 1, 12, 0, 0);
    final cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
      clock: () => now,
      maxStructuredBytes: 4 * 1024 * 1024,
    );

    final bigItems = List<Map<String, dynamic>>.generate(
      120,
      (i) => {'id': i + 1, 'title_romaji': 'Anime Entry #$i ${'x' * 220}'},
    );
    await cache.writeEnvelope(CacheDomain.catalog, 'big_bundle', {'items': bigItems});

    final rawString = animeBox.get('big_bundle') as String;
    expect(rawString.length, greaterThan(24 * 1024));

    final env = await cache.readEnvelopeAsync(CacheDomain.catalog, 'big_bundle');
    expect(env, isNotNull);
    expect(env!.byteSize, equals(utf8.encode(rawString).length));
    final items = (env.data as Map)['items'] as List;
    expect(items.length, 120);
  });
}

class CacheObjectMemoryRepository implements CacheInfoRepository {
  final Map<int, CacheObject> _items = {};
  @override
  Future<bool> close() async => true;
  @override
  Future<int> delete(int id) async => _items.remove(id) != null ? 1 : 0;
  @override
  Future<int> deleteAll(Iterable<int> ids) async {
    var count = 0;
    for (final id in ids) {
      if (_items.remove(id) != null) count++;
    }
    return count;
  }
  @override
  Future<void> deleteDataFile() async => _items.clear();
  @override
  Future<bool> exists() async => true;
  @override
  Future<CacheObject?> get(String key) async => _items.values.where((e) => e.key == key).firstOrNull;
  @override
  Future<List<CacheObject>> getAllObjects() async => _items.values.toList();
  @override
  Future<List<CacheObject>> getObjectsOverCapacity(int capacity) async => const [];
  @override
  Future<List<CacheObject>> getOldObjects(Duration maxAge) async => const [];
  @override
  Future<CacheObject> insert(CacheObject cacheObject, {bool setTouchedToNow = true}) async {
    final id = cacheObject.id ?? (_items.length + 1);
    final saved = CacheObject(
      cacheObject.url,
      key: cacheObject.key,
      relativePath: cacheObject.relativePath,
      validTill: cacheObject.validTill,
      eTag: cacheObject.eTag,
      id: id,
      length: cacheObject.length,
      touched: setTouchedToNow ? DateTime.now().toUtc() : cacheObject.touched,
    );
    _items[id] = saved;
    return saved;
  }
  @override
  Future<bool> open() async => true;
  @override
  Future<int> update(CacheObject cacheObject, {bool setTouchedToNow = true}) async {
    if (cacheObject.id == null) return 0;
    _items[cacheObject.id!] = cacheObject;
    return 1;
  }
  @override
  Future<dynamic> updateOrInsert(CacheObject cacheObject) async => insert(cacheObject, setTouchedToNow: false);
}

class _EtagAdapter implements HttpClientAdapter {
  final List<String?> sentIfNoneMatch = [];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final inm = options.headers['If-None-Match'] as String?;
    sentIfNoneMatch.add(inm);
    if (inm == '"etag-v1"') {
      return ResponseBody.fromString(
        '',
        304,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          'etag': ['"etag-v1"'],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'version': 1}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        'etag': ['"etag-v1"'],
      },
    );
  }
  @override
  void close({bool force = false}) {}
}
