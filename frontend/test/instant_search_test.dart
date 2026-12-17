import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'Offline',
    );
  }
}

class _SequenceSearchAdapter implements HttpClientAdapter {
  int callCount = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    callCount++;
    final payload = callCount == 1
        ? {'items': <dynamic>[], 'total': 0, 'page': 1, 'per_page': 25, 'has_next': false}
        : {
            'items': [
              {
                'id': 777,
                'anilist_id': 171018,
                'title_romaji': 'Dandadan',
                'title_english': 'DAN DA DAN',
                'format': 'TV',
                'status': 'FINISHED',
                'avg_score': 8.6,
                'genres': ['Action', 'Comedy', 'Sci-Fi'],
              }
            ],
            'total': 1,
            'page': 1,
            'per_page': 25,
            'has_next': false,
          };
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SearchNotifier instant in-memory quick index filtering and LRU cache', () async {
    const dummyQuickIndex = [
      AnimeModel(
        id: 101,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        avgScore: 91.0,
        genres: ['Adventure', 'Drama', 'Fantasy'],
      ),
      AnimeModel(
        id: 102,
        titleRomaji: 'Fullmetal Alchemist: Brotherhood',
        titleEnglish: 'Fullmetal Alchemist: Brotherhood',
        format: 'TV',
        avgScore: 91.0,
        genres: ['Action', 'Adventure', 'Drama', 'Fantasy'],
      ),
      AnimeModel(
        id: 103,
        titleRomaji: 'Fate/Zero',
        titleEnglish: 'Fate/Zero',
        format: 'TV',
        avgScore: 83.0,
        genres: ['Action', 'Fantasy', 'Supernatural'],
      ),
      AnimeModel(
        id: 104,
        titleRomaji: 'Steins;Gate',
        titleEnglish: 'Steins;Gate',
        format: 'TV',
        avgScore: 90.0,
        genres: ['Drama', 'Sci-Fi', 'Thriller'],
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(Dio()),
        quickIndexProvider.overrideWith((ref) async => dummyQuickIndex),
      ],
    );
    addTearDown(container.dispose);

    // Warm up the quick index
    await container.read(quickIndexProvider.future);

    final notifier = container.read(searchProvider.notifier);

    // 1. Initial State: Idle
    expect(container.read(searchProvider), isA<SearchIdle>());

    // 2. Keystroke 'frieren': Instant in-memory result in 0ms (no shimmer/loading wipe)
    notifier.onQueryChanged('frieren');
    final instantState = container.read(searchProvider);
    expect(instantState, isA<SearchSuccess>());
    final success = instantState as SearchSuccess;
    expect(success.isRefining, isTrue);
    expect(success.items.length, equals(1));
    expect(success.items.first.titleRomaji, equals('Sousou no Frieren'));

    // 3. Keystroke 'f': Instant in-memory result matches all 3 'F' titles
    notifier.onQueryChanged('f');
    final fState = container.read(searchProvider) as SearchSuccess;
    expect(fState.isRefining, isTrue);
    expect(fState.items.length, equals(3));
    final matchedIds = fState.items.map((e) => e.id).toList();
    expect(matchedIds, containsAll([101, 102, 103]));
    expect(matchedIds, isNot(contains(104)));

    // 4. Backspace or Clear: Resets to SearchIdle
    notifier.onQueryChanged('');
    expect(container.read(searchProvider), isA<SearchIdle>());
  });

  test('SearchNotifier falls back to local quickIndex and cached Hive discover data when offline', () async {
    final tempDir = await Directory.systemTemp.createTemp('anitrack_search_offline_');
    Hive.init(tempDir.path);
    final animeBox = await Hive.openBox('test_anime_${tempDir.path.hashCode}');
    final settingsBox = await Hive.openBox('test_settings_${tempDir.path.hashCode}');
    addTearDown(() async {
      await animeBox.close();
      await settingsBox.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final cacheService = DataCacheService(
      animeBox: animeBox,
      settingsBox: settingsBox,
    );
    await cacheService.writeEnvelope(
      CacheDomain.catalog,
      'discover_bundle_WINTER_2024_f18_false',
      {
        'trending': [
          {
            'id': 201,
            'anilist_id': 151807,
            'title_romaji': 'Ore dake Level Up na Ken',
            'title_english': 'Solo Leveling',
            'format': 'TV',
            'status': 'FINISHED',
            'season': 'WINTER',
            'season_year': 2024,
            'avg_score': 8.5,
            'popularity': 420000,
            'genres': ['Action', 'Adventure', 'Fantasy'],
          }
        ],
      },
    );

    const quickIndex = [
      AnimeModel(
        id: 101,
        anilistId: 154587,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        status: 'FINISHED',
        season: 'FALL',
        seasonYear: 2023,
        avgScore: 9.1,
        genres: ['Adventure', 'Drama', 'Fantasy'],
      ),
    ];

    final offlineDio = Dio(BaseOptions(baseUrl: 'http://offline.local'));
    offlineDio.httpClientAdapter = _OfflineAdapter();

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(offlineDio),
        dataCacheServiceProvider.overrideWithValue(cacheService),
        quickIndexProvider.overrideWith((ref) async => quickIndex),
      ],
    );
    addTearDown(container.dispose);

    await container.read(quickIndexProvider.future);
    final notifier = container.read(searchProvider.notifier);

    // 1. Offline text search matches cached discover_bundle item and retains SearchSuccess after Dio fails
    notifier.onQueryChanged('Solo Leveling');
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final textState = container.read(searchProvider);
    expect(textState, isA<SearchSuccess>());
    final textSuccess = textState as SearchSuccess;
    expect(textSuccess.isRefining, isFalse);
    expect(textSuccess.items.map((e) => e.id).toList(), equals([201]));

    // 2. Offline filter-only search applies status, season, and minScore against local catalog
    notifier.onQueryChanged('');
    notifier.updateFilter(
      const SearchFilter(
        status: 'FINISHED',
        season: 'FALL',
        minScore: 8.8,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final filterState = container.read(searchProvider);
    expect(filterState, isA<SearchSuccess>());
    final filterSuccess = filterState as SearchSuccess;
    expect(filterSuccess.isRefining, isFalse);
    expect(filterSuccess.items.map((e) => e.id).toList(), equals([101]));

    // 3. Offline miss with zero local matches surfaces SearchError cleanly
    notifier.updateFilter(const SearchFilter());
    notifier.onQueryChanged('NonexistentAnimeTitleXYZ');
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(container.read(searchProvider), isA<SearchError>());
  });

  test('SearchNotifier does not lock empty network results in in-memory LRU cache', () async {
    final adapter = _SequenceSearchAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'));
    dio.httpClientAdapter = adapter;

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        quickIndexProvider.overrideWith((ref) async => const <AnimeModel>[]),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(searchProvider.notifier);

    notifier.onQueryChanged('Dandadan');
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final firstState = container.read(searchProvider) as SearchSuccess;
    expect(firstState.items, isEmpty);
    expect(adapter.callCount, equals(1));

    notifier.onQueryChanged('');
    notifier.onQueryChanged('Dandadan');
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final secondState = container.read(searchProvider) as SearchSuccess;
    expect(adapter.callCount, equals(2));
    expect(secondState.items.map((e) => e.id).toList(), equals([777]));
  });

  test('SearchNotifier quickSearchLocal tolerates typos, skipped words, plurals, and merged spaces', () async {
    const catalog = [
      AnimeModel(
        id: 101,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        popularity: 450000,
        genres: ['Adventure', 'Fantasy'],
      ),
      AnimeModel(
        id: 201,
        titleRomaji: 'Ginga Eiyuu Densetsu',
        titleEnglish: 'Legend of the Galactic Heroes',
        format: 'OVA',
        popularity: 180000,
        genres: ['Drama', 'Sci-Fi'],
      ),
      AnimeModel(
        id: 202,
        titleRomaji: 'Densetsu no Yuusha no Densetsu',
        titleEnglish: 'The Legend of the Legendary Heroes',
        format: 'TV',
        popularity: 60501,
        genres: ['Action', 'Adventure', 'Fantasy'],
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(Dio()),
        quickIndexProvider.overrideWith((ref) async => catalog),
      ],
    );
    addTearDown(container.dispose);

    await container.read(quickIndexProvider.future);
    final notifier = container.read(searchProvider.notifier);

    for (final q in [
      'the legend of the legendary hero',
      'legend of the legendary heros',
      'the legend of legndary hero',
      'legend legendary heroes',
      'thelegend legendary hero',
    ]) {
      final hits = notifier.quickSearchLocal(q);
      expect(hits, isNotEmpty, reason: 'Expected match for "$q"');
      expect(hits.first.id, equals(202), reason: 'Expected Legendary Heroes first for "$q"');
    }

    final frierenTypo = notifier.quickSearchLocal('frierne beyond end');
    expect(frierenTypo, isNotEmpty);
    expect(frierenTypo.first.id, equals(101));
  });

  test('SearchNotifier submitSearch triggers immediate force_online=true and skips remote on short local prefix', () async {
    final recordedParams = <Map<String, dynamic>>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          recordedParams.add(Map<String, dynamic>.from(options.queryParameters));
          return handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: const {
                'items': [
                  {
                    'id': 888,
                    'anilist_id': 188888,
                    'title_romaji': 'Frieren: Online Sync',
                    'title_english': 'Frieren: Online Sync',
                    'format': 'TV',
                    'status': 'FINISHED',
                    'genres': ['Fantasy'],
                  }
                ],
                'total': 1,
                'page': 1,
                'per_page': 25,
                'has_next': false,
              },
            ),
          );
        },
      ),
    );

    const catalog = [
      AnimeModel(
        id: 101,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        genres: ['Adventure', 'Fantasy'],
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        quickIndexProvider.overrideWith((ref) async => catalog),
      ],
    );
    addTearDown(container.dispose);

    await container.read(quickIndexProvider.future);
    final notifier = container.read(searchProvider.notifier);

    // 1. Short 1-char query with local match finishes without hammering remote /search
    notifier.onQueryChanged('f');
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(recordedParams, isEmpty);
    final shortState = container.read(searchProvider) as SearchSuccess;
    expect(shortState.isRefining, isFalse);

    // 2. Explicit submitSearch(forceOnline: true) dispatches immediately with force_online=true
    await notifier.submitSearch('Frieren', forceOnline: true);
    expect(recordedParams.length, equals(1));
    expect(recordedParams.first['force_online'], isTrue);
    final onlineState = container.read(searchProvider) as SearchSuccess;
    expect(onlineState.items.first.id, equals(888));
  });
}
