import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';

import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/offline_mutation_queue.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/scrobble/widgets/in_app_stream_player_dialog.dart';
import 'package:anitrack/features/settings/widgets/storage_settings_section.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/watchlist/widgets/watchlist_entry_editor_sheet.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

typedef _AdapterHandler = Future<ResponseBody> Function(
  RequestOptions options,
  Stream<Uint8List>? requestStream,
);

class _FakeAdapter implements HttpClientAdapter {
  final _AdapterHandler handler;
  _FakeAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options, requestStream);
}

ResponseBody _jsonResponse(
  Object data,
  int statusCode, {
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
      ...headers,
    },
  );
}

class _TestAuthNotifier extends AuthStateNotifier {
  _TestAuthNotifier(
    super.dio,
    super.storage,
    super.cache, {
    super.offlineQueue,
    UserModel? initialUser,
    String initialToken = 'tok_user',
  }) {
    if (initialUser != null) {
      state = Authenticated(user: initialUser, accessToken: initialToken);
    } else {
      state = const Unauthenticated();
    }
  }

  @override
  Future<void> checkAuthStatus() async {}

  @override
  Future<void> refreshUserIfNeeded() async {}

  void setSignedIn(UserModel user, {String token = 'tok_user'}) {
    state = Authenticated(user: user, accessToken: token);
  }
}

AnimeModel _sampleAnime(int id, {String title = 'Frieren', int? episodes = 28}) {
  return AnimeModel(
    id: id,
    anilistId: 1000 + id,
    malId: 2000 + id,
    titleRomaji: title,
    titleEnglish: title,
    episodes: episodes,
    avgScore: 8.9,
    format: 'TV',
    seasonYear: 2023,
    genres: const ['Adventure', 'Fantasy'],
  );
}

UserModel _sampleUser(int id, {String name = 'tester', bool hasPassword = true}) {
  return UserModel(
    id: id,
    email: '$name@anitrack.local',
    username: name,
    hasPassword: hasPassword,
    isVerified: true,
    profileCompleted: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late Box animeBox;
  late Box communityBox;
  late Box watchlistBox;
  late Box settingsBox;
  late Box offlineQueueBox;
  late DataCacheService cache;
  var testSeq = 0;

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    hiveDir = await Directory.systemTemp.createTemp('anitrack_phase3_gate_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async => hiveDir.path);
    Hive.init(hiveDir.path);
    settingsBox = await Hive.openBox(AppConstants.settingsBoxName);
  });

  setUp(() async {
    testSeq++;
    EtagCacheInterceptor.instance.clear();
    AppConstants.setCustomBackendOrigin(null);
    animeBox = await Hive.openBox('p3_anime_$testSeq');
    communityBox = await Hive.openBox('p3_comm_$testSeq');
    watchlistBox = await Hive.openBox('p3_wl_$testSeq');
    offlineQueueBox = await Hive.openBox('p3_q_$testSeq');
    cache = DataCacheService(
      animeBox: animeBox,
      communityBox: communityBox,
      watchlistBox: watchlistBox,
      settingsBox: settingsBox,
    );
  });

  tearDown(() async {
    InAppNotification.dismiss();
    for (final b in [animeBox, communityBox, watchlistBox, offlineQueueBox]) {
      try {
        if (b.isOpen) await b.close().timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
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

  group('Phase 3 P1-09: Offline Queue Session Expiry Preservation & Isolation', () {
    test('session expiry preserves userId-scoped offline mutations while explicit logout clears only that user', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((inv) async {
        final key = inv.namedArguments[#key] as String;
        if (key == 'anitrack_trusted_device_token') return 'trusted_tok_10';
        return 'tok_10';
      });
      when(() => secure.delete(key: any(named: 'key'))).thenAnswer((_) async {});
      when(() => secure.write(key: any(named: 'key'), value: any(named: 'value')))
          .thenAnswer((_) async {});

      final dioCalls = <String>[];
      final testDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _FakeAdapter((opts, _) async {
          dioCalls.add('${opts.method} ${opts.path}');
          throw DioException.connectionError(
            requestOptions: opts,
            reason: 'Simulated offline prior to session expiry',
          );
        });

      final queue = OfflineMutationQueue(queueBox: offlineQueueBox);
      await queue.enqueue(OfflineWatchlistMutation(
        animeId: 501,
        userId: 10,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 4},
        queuedAt: DateTime.now().toUtc(),
      ));

      final storage = TokenStorage(secure);
      late _TestAuthNotifier authNotifier;

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(testDio),
          tokenStorageProvider.overrideWithValue(storage),
          dataCacheServiceProvider.overrideWithValue(cache),
          offlineMutationQueueProvider.overrideWithValue(queue),
          authStateProvider.overrideWith((ref) {
            authNotifier = _TestAuthNotifier(
              testDio,
              storage,
              cache,
              offlineQueue: queue,
              initialUser: _sampleUser(10, name: 'alice'),
            );
            return authNotifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      // Attach watchlistProvider and immediately simulate 401 session expiry;
      // offline queue MUST preserve User 10's pending mutation across expiry.
      container.read(watchlistProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await authNotifier.handleSessionExpired();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(authStateProvider), isA<Unauthenticated>());
      expect(queue.pendingCountForUser(10), 1);

      // Add a queued mutation for User 20 and replay as User 20:
      // User 10's item must be dropped (not replayed into User 20's account).
      await queue.enqueue(OfflineWatchlistMutation(
        animeId: 502,
        userId: 20,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 2},
        queuedAt: DateTime.now().toUtc(),
      ));
      final replayAs20 = await queue.replay(
        Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
          ..httpClientAdapter = _FakeAdapter((opts, _) async {
            return _jsonResponse({
              'id': 9,
              'user_id': 20,
              'anime_id': 502,
              'status': 'WATCHING',
              'progress': 2,
              'total_rewatches': 0,
              'is_private': false,
              'anime': _sampleAnime(502).toJson(),
            }, 200);
          }),
        currentUserId: 20,
      );
      expect(replayAs20.replayedCount, 1);
      expect(replayAs20.droppedClientErrors, 1);

      // Create fresh user 10 + user 20 entries cleanly with no background replay active,
      // then verify clearLocalAfterAccountDeletion(10) wipes only user 10's entries.
      container.dispose();
      await queue.clearAll();
      await queue.enqueue(OfflineWatchlistMutation(
        animeId: 601,
        userId: 10,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 9},
        queuedAt: DateTime.now().toUtc(),
      ));
      await queue.enqueue(OfflineWatchlistMutation(
        animeId: 602,
        userId: 20,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 5},
        queuedAt: DateTime.now().toUtc(),
      ));
      late _TestAuthNotifier authNotifier2;
      final container2 = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(testDio),
          tokenStorageProvider.overrideWithValue(storage),
          dataCacheServiceProvider.overrideWithValue(cache),
          offlineMutationQueueProvider.overrideWithValue(queue),
          authStateProvider.overrideWith((ref) {
            authNotifier2 = _TestAuthNotifier(
              testDio,
              storage,
              cache,
              offlineQueue: queue,
              initialUser: _sampleUser(10, name: 'alice'),
            );
            return authNotifier2;
          }),
        ],
      );
      addTearDown(container2.dispose);
      expect(container2.read(authStateProvider), isA<Authenticated>());
      await storage.saveTrustedDeviceToken('trusted_tok_10');
      dioCalls.clear();

      await authNotifier2.clearLocalAfterAccountDeletion(deletedUserId: 10);

      expect(container2.read(authStateProvider), isA<Unauthenticated>());
      expect(await storage.getTrustedDeviceToken(), isNull);
      verify(() => secure.delete(key: 'anitrack_trusted_device_token')).called(1);
      expect(dioCalls.where((c) => c.contains('/auth/logout')), isEmpty);
      expect(queue.loadAll().map((e) => e.userId).toList(), [20]);
    });
  });

  group('Phase 3 P1-10: EtagCacheInterceptor Scoping & Invalidation', () {
    test('separates ETag cache by user token & Accept-Language and clears on locale/origin change', () async {
      final etagInterceptor = EtagCacheInterceptor.isolated();
      final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
      dio.interceptors.add(etagInterceptor);
      dio.httpClientAdapter = _FakeAdapter((opts, _) async {
        final auth = opts.headers['Authorization'] ?? 'anon';
        final lang = opts.headers['Accept-Language'] ?? 'en';
        final inm = opts.headers['If-None-Match'];
        if (inm == '"etag_${auth}_$lang"') {
          return ResponseBody.fromString('', 304);
        }
        return _jsonResponse(
          {'title': 'Anime-$auth-$lang'},
          200,
          headers: {
            'etag': ['"etag_${auth}_$lang"'],
          },
        );
      });

      final resUserAEn = await dio.get(
        '/anime/1',
        options: Options(headers: {'Authorization': 'Bearer tok_A', 'Accept-Language': 'en'}),
      );
      final resUserBEn = await dio.get(
        '/anime/1',
        options: Options(headers: {'Authorization': 'Bearer tok_B', 'Accept-Language': 'en'}),
      );
      final resUserAJa = await dio.get(
        '/anime/1',
        options: Options(headers: {'Authorization': 'Bearer tok_A', 'Accept-Language': 'ja'}),
      );

      expect(resUserAEn.data['title'], 'Anime-Bearer tok_A-en');
      expect(resUserBEn.data['title'], 'Anime-Bearer tok_B-en');
      expect(resUserAJa.data['title'], 'Anime-Bearer tok_A-ja');
      expect(etagInterceptor.entryCount, 3);

      // Subsequent matching request for User A (ja) reuses User A (ja)'s 304 cache.
      final resHit = await dio.get(
        '/anime/1',
        options: Options(headers: {'Authorization': 'Bearer tok_A', 'Accept-Language': 'ja'}),
      );
      expect(resHit.statusCode, 200);
      expect(resHit.headers.value('x-client-etag-hit'), '1');
      expect(resHit.data['title'], 'Anime-Bearer tok_A-ja');

      // Singleton interceptor clears on UserPreferences locale/18+ changes and backend origin switches.
      await Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
          .also((d) {
            d.interceptors.add(EtagCacheInterceptor.instance);
            d.httpClientAdapter = _FakeAdapter((_, _) async {
              return _jsonResponse({'ok': true}, 200, headers: {'etag': ['"v1"']});
            });
          })
          .get('/anime/list');
      expect(EtagCacheInterceptor.instance.entryCount, 1);

      final container = ProviderContainer(
        overrides: [
          dataCacheServiceProvider.overrideWithValue(cache),
          settingsCacheBoxProvider.overrideWithValue(settingsBox),
        ],
      );
      addTearDown(container.dispose);

      container.read(userPreferencesProvider.notifier).setAppLocale('ja');
      expect(EtagCacheInterceptor.instance.entryCount, 0);

      await cache.writeEnvelope(CacheDomain.catalog, 'cat_k', {'v': 1});
      await cache.writeEnvelope(CacheDomain.user, 'usr_k', {'v': 2});
      await container
          .read(backendEndpointProvider.notifier)
          .setCustomOrigin('http://192.168.1.77:8000');
      expect(cache.readEnvelope(CacheDomain.catalog, 'cat_k'), isNull);
      expect(cache.readEnvelope(CacheDomain.user, 'usr_k'), isNull);
    });
  });

  group('Phase 3 P1-11: Cleartext Origin Validation & Scrobble Dio Rebuild', () {
    test('rejects cleartext remote http:// in release policy while allowing LAN/loopback', () {
      expect(AppConstants.isLoopbackOrPrivateHost('127.0.0.1'), isTrue);
      expect(AppConstants.isLoopbackOrPrivateHost('localhost'), isTrue);
      expect(AppConstants.isLoopbackOrPrivateHost('10.0.2.2'), isTrue);
      expect(AppConstants.isLoopbackOrPrivateHost('192.168.1.50'), isTrue);
      expect(AppConstants.isLoopbackOrPrivateHost('api.example.com'), isFalse);

      expect(AppConstants.isCleartextRemoteHttp('http://api.example.com:8000'), isTrue);
      expect(AppConstants.isCleartextRemoteHttp('https://api.example.com:8000'), isFalse);
      expect(AppConstants.isCleartextRemoteHttp('http://192.168.1.50:8000'), isFalse);

      expect(
        AppConstants.validateCustomBackendOrigin(
          'http://api.example.com:8000',
          enforceHttpsForRemote: true,
        ),
        isNotNull,
      );
      expect(
        AppConstants.validateCustomBackendOrigin(
          'https://api.example.com:8443',
          enforceHttpsForRemote: true,
        ),
        isNull,
      );
    });

    test('scrobbleProvider rebuilds with new Dio instance on backend origin switch', () async {
      final container = ProviderContainer(
        overrides: [
          dataCacheServiceProvider.overrideWithValue(cache),
        ],
      );
      addTearDown(container.dispose);

      final initialDio = container.read(dioProvider);
      final initialScrobble = container.read(scrobbleProvider.notifier);

      final ok = await container
          .read(backendEndpointProvider.notifier)
          .setCustomOrigin('http://192.168.1.88:8090');
      expect(ok, isTrue);

      final nextDio = container.read(dioProvider);
      final nextScrobble = container.read(scrobbleProvider.notifier);
      expect(nextDio.options.baseUrl, 'http://192.168.1.88:8090/api/v1');
      expect(identical(initialDio, nextDio), isFalse);
      expect(identical(initialScrobble, nextScrobble), isFalse);
    });
  });

  group('Phase 3 P1-12: Watchlist & GDPR File Export Hygiene', () {
    test('buildWatchlistExportPayload preserves rewatches, privacy, notes, dates, and external IDs', () {
      final started = DateTime.utc(2026, 1, 5);
      final completed = DateTime.utc(2026, 2, 10);
      final entry = WatchlistEntryModel(
        id: 1,
        userId: 7,
        animeId: 44,
        status: 'REWATCHING',
        progress: 12,
        totalRewatches: 3,
        score: 9.5,
        notes: 'Masterpiece rewatch',
        isPrivate: true,
        startedAt: started,
        completedAt: completed,
        anime: _sampleAnime(44),
      );

      final payload = buildWatchlistExportPayload([entry]);
      expect(payload['version'], AppConstants.appVersion);
      final exported = (payload['watchlist'] as List).single as Map<String, dynamic>;
      expect(exported['total_rewatches'], 3);
      expect(exported['notes'], 'Masterpiece rewatch');
      expect(exported['is_private'], isTrue);
      expect(exported['started_at'], started.toIso8601String());
      expect(exported['completed_at'], completed.toIso8601String());
      expect(exported['anilist_id'], 1044);
      expect(exported['mal_id'], 2044);
    });

    testWidgets('StorageSettingsSection saves Watchlist & GDPR JSON files without copying PII to clipboard', (tester) async {
      final clipboardWrites = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardWrites.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final savedFiles = <({String fileName, Map<String, dynamic> decoded})>[];
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      final storage = TokenStorage(secure);

      final fakeAnime = _sampleAnime(99);
      final wlEntry = WatchlistEntryModel(
        id: 10,
        userId: 5,
        animeId: 99,
        status: 'REWATCHING',
        progress: 7,
        totalRewatches: 2,
        score: 9.0,
        notes: 'Hidden gem',
        isPrivate: true,
        startedAt: DateTime.utc(2026, 3, 1),
        anime: fakeAnime,
      );
      await tester.runAsync(() async {
        await cache.writeEnvelope(CacheDomain.user, 'user_watchlist', {
          'items': [wlEntry.toJson()],
          'total': 1,
          'by_status': {'REWATCHING': 1},
          'mean_score': 9.0,
          'episodes_watched': 7,
        });
      });

      final testDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _FakeAdapter((opts, _) async {
          if (opts.path == '/auth/me/export') {
            return _jsonResponse({
              'format': 'AniTrack GDPR User Archive v1.1',
              'profile': {'email': 'secret@anitrack.local'},
              'watchlist': [],
            }, 200);
          }
          if (opts.path == '/watchlist') {
            return _jsonResponse({
              'items': [wlEntry.toJson()],
              'total': 1,
              'by_status': {'REWATCHING': 1},
              'mean_score': 9.0,
              'episodes_watched': 7,
            }, 200);
          }
          return _jsonResponse({'ok': true}, 200);
        });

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
            tokenStorageProvider.overrideWithValue(storage),
            dioProvider.overrideWithValue(testDio),
            authStateProvider.overrideWith(
              (_) => _TestAuthNotifier(
                testDio,
                storage,
                cache,
                initialUser: _sampleUser(5, name: 'gdpruser'),
              ),
            ),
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
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: StorageSettingsSection(
                  exportFileSaver: ({
                    required dialogTitle,
                    required fileName,
                    required bytes,
                  }) async {
                    final decoded =
                        jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
                    savedFiles.add((fileName: fileName, decoded: decoded));
                    return '/tmp/$fileName';
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 350));

      final wlTile = find.byKey(const Key('storage_export_watchlist_tile'));
      await tester.ensureVisible(wlTile);
      await tester.tap(wlTile);
      await tester.pump(const Duration(milliseconds: 200));

      final gdprTile = find.byKey(const Key('storage_export_gdpr_tile'));
      await tester.ensureVisible(gdprTile);
      await tester.tap(gdprTile);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 200));

      expect(clipboardWrites, isEmpty);
      expect(savedFiles.length, 2);
      final wlExportItem =
          (savedFiles.first.decoded['watchlist'] as List).single as Map<String, dynamic>;
      expect(wlExportItem['total_rewatches'], 2);
      expect(wlExportItem['notes'], 'Hidden gem');
      expect(wlExportItem['is_private'], isTrue);
      expect(savedFiles.last.decoded['profile']['email'], 'secret@anitrack.local');
    });
  });

  group('Phase 3 P1-13 & P1-14: Watchlist Parity & Optimistic Progress Race', () {
    test('out-of-order failure after newer +1 tap keeps latest progress and formats errors via AppErrorFormatter', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      final storage = TokenStorage(secure);

      final completer1 = Completer<ResponseBody>();
      final completer2 = Completer<ResponseBody>();

      final testDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _FakeAdapter((opts, _) async {
          if (opts.method == 'GET' && opts.path == '/watchlist') {
            return _jsonResponse({
              'items': [
                WatchlistEntryModel(
                  id: 1,
                  userId: 1,
                  animeId: 99,
                  status: 'WATCHING',
                  progress: 2,
                  anime: _sampleAnime(99, episodes: 12),
                ).toJson(),
                WatchlistEntryModel(
                  id: 2,
                  userId: 1,
                  animeId: 100,
                  status: 'WATCHING',
                  progress: 5,
                  anime: _sampleAnime(100, title: 'Other', episodes: 12),
                ).toJson(),
              ],
              'total': 2,
              'by_status': {'WATCHING': 2},
              'mean_score': null,
              'episodes_watched': 7,
            }, 200);
          }
          if (opts.method == 'PATCH' && opts.path == '/watchlist/99') {
            final body = opts.data as Map?;
            final progress = (body?['progress'] as num?)?.toInt();
            return progress == 3 ? completer1.future : completer2.future;
          }
          return _jsonResponse({'ok': true}, 200);
        });

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(testDio),
          tokenStorageProvider.overrideWithValue(storage),
          dataCacheServiceProvider.overrideWithValue(cache),
          offlineMutationQueueProvider.overrideWithValue(
            OfflineMutationQueue(queueBox: offlineQueueBox),
          ),
          authStateProvider.overrideWith(
            (_) => _TestAuthNotifier(testDio, storage, cache, initialUser: _sampleUser(1)),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(watchlistProvider.notifier);
      await notifier.fetchWatchlist(force: true);

      // Fire two rapid +1 increments concurrently.
      final f1 = notifier.incrementProgress(99);
      final f2 = notifier.incrementProgress(99);

      expect(
        (container.read(watchlistProvider) as WatchlistLoaded)
            .data
            .items
            .firstWhere((e) => e.animeId == 99)
            .progress,
        4,
      );

      // Wait briefly for both PATCH requests to enter the adapter before completing completer2.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // Newer tap (progress=4) settles first cleanly.
      completer2.complete(_jsonResponse({
        'id': 1,
        'user_id': 1,
        'anime_id': 99,
        'status': 'WATCHING',
        'progress': 4,
        'total_rewatches': 0,
        'is_private': false,
        'anime': _sampleAnime(99, episodes: 12).toJson(),
      }, 200));
      expect(await f2, isTrue);

      // Older tap (progress=3) arrives late with Pydantic 422 list validation error.
      completer1.complete(_jsonResponse({
        'detail': [
          {
            'loc': ['body', 'progress'],
            'msg': 'Input should be greater than 0',
          }
        ],
      }, 422));
      expect(await f1, isFalse);

      // Progress MUST stay at 4 (not reverted back to 2 by stale failure!)
      final current = (container.read(watchlistProvider) as WatchlistLoaded).data;
      expect(current.items.firstWhere((e) => e.animeId == 99).progress, 4);
      expect(current.items.firstWhere((e) => e.animeId == 100).progress, 5);
      expect(notifier.lastErrorMessage, isNotNull);
      expect(notifier.lastErrorMessage, isNot(contains('{loc:')));
    });

    testWidgets('WatchlistEntryEditorSheet supports REWATCHING, rewatch count, privacy, and dates', (tester) async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      final storage = TokenStorage(secure);
      Map<String, dynamic>? sentPatch;

      final entry = WatchlistEntryModel(
        id: 5,
        userId: 1,
        animeId: 77,
        status: 'REWATCHING',
        progress: 6,
        totalRewatches: 1,
        isPrivate: false,
        startedAt: DateTime.utc(2026, 2, 1),
        anime: _sampleAnime(77, episodes: 12),
      );

      final testDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _FakeAdapter((opts, _) async {
          if (opts.method == 'GET' && opts.path == '/watchlist') {
            return _jsonResponse({
              'items': [entry.toJson()],
              'total': 1,
              'by_status': {'REWATCHING': 1},
              'mean_score': null,
              'episodes_watched': 6,
            }, 200);
          }
          if (opts.method == 'PATCH' && opts.path == '/watchlist/77') {
            sentPatch = Map<String, dynamic>.from(opts.data as Map);
            return _jsonResponse({
              ...entry.toJson(),
              ...sentPatch!,
            }, 200);
          }
          return _jsonResponse({'ok': true}, 200);
        });

      await tester.binding.setSurfaceSize(const Size(1280, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(testDio),
            tokenStorageProvider.overrideWithValue(storage),
            dataCacheServiceProvider.overrideWithValue(cache),
            offlineMutationQueueProvider.overrideWithValue(
              OfflineMutationQueue(queueBox: offlineQueueBox),
            ),
            authStateProvider.overrideWith(
              (_) => _TestAuthNotifier(testDio, storage, cache, initialUser: _sampleUser(1)),
            ),
            watchlistProvider.overrideWith((ref) {
              return WatchlistNotifier(
                testDio,
                cache,
                ref,
                queue: OfflineMutationQueue(queueBox: offlineQueueBox),
              );
            }),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: TextButton(
                    key: const Key('open_editor_btn'),
                    onPressed: () => WatchlistEntryEditorSheet.show(ctx, entry),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final editorContainer = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('open_editor_btn'))),
      );
      await tester.runAsync(
        () => editorContainer.read(watchlistProvider.notifier).fetchWatchlist(force: true),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('open_editor_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Rewatching'), findsOneWidget);
      expect(find.byKey(const Key('watchlist_rewatch_count')), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.byKey(const Key('watchlist_started_date_chip')), findsOneWidget);
      expect(find.text('Started: 2026-02-01'), findsOneWidget);

      final incFinder = find.byKey(const Key('watchlist_rewatch_inc'));
      await tester.ensureVisible(incFinder);
      await tester.tap(incFinder);
      await tester.pump();
      expect(find.text('2'), findsWidgets);

      final switchFinder = find.byKey(const Key('watchlist_private_switch'));
      await tester.ensureVisible(switchFinder);
      await tester.tap(switchFinder);
      await tester.pump();

      final saveFinder = find.text('Save');
      await tester.ensureVisible(saveFinder);
      await tester.tap(saveFinder);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 200));

      expect(sentPatch, isNotNull);
      expect(sentPatch!['status'], 'REWATCHING');
      expect(sentPatch!['total_rewatches'], 2);
      expect(sentPatch!['is_private'], isTrue);
    });
  });

  group('Phase 3 Batch 3D: FormData Retry, Deep-Link Allowlist & WebView Scoping', () {
    test('AuthInterceptor clones finalized FormData on 401 retry and emits AppConstants User-Agent', () async {
      final secure = _MockSecureStorage();
      when(() => secure.read(key: any(named: 'key'))).thenAnswer((inv) async {
        final key = inv.namedArguments[#key] as String;
        if (key == AppConstants.tokenKey) return 'expired_tok';
        if (key == AppConstants.refreshTokenKey) return 'refresh_ok';
        return null;
      });
      when(() => secure.write(key: any(named: 'key'), value: any(named: 'value')))
          .thenAnswer((_) async {});

      final storage = TokenStorage(secure);
      final serviceDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _FakeAdapter((opts, reqStream) async {
          if (opts.path == '/auth/refresh') {
            return _jsonResponse({'access_token': 'fresh_tok', 'refresh_token': 'refresh_2'}, 200);
          }
          if (opts.path == '/community/media') {
            final streamed = await reqStream!.expand((c) => c).toList();
            expect(utf8.decode(streamed, allowMalformed: true), contains('a.png'));
            expect(opts.headers['Authorization'], 'Bearer fresh_tok');
            return _jsonResponse({'url': '/media/ok.png'}, 201);
          }
          return _jsonResponse({}, 500);
        });

      String? capturedUa;
      final mainDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _FakeAdapter((opts, reqStream) async {
          capturedUa = opts.headers['User-Agent']?.toString();
          await reqStream?.drain<void>();
          final form = opts.data as FormData;
          expect(form.isFinalized, isTrue);
          return _jsonResponse({'detail': 'Expired'}, 401);
        });
      mainDio.interceptors.add(AuthInterceptor(storage, serviceDio: serviceDio));

      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(Uint8List.fromList([1, 2, 3]), filename: 'a.png'),
      });
      final res = await mainDio.post('/community/media', data: form);
      expect(res.statusCode, 201);
      expect(capturedUa, contains('AniTrack/${AppConstants.appVersion}'));
    });

    test('AppRoutes.sanitizeInternalDeepLink enforces strict route allowlist', () {
      expect(AppRoutes.sanitizeInternalDeepLink('/anime/42'), '/anime/42');
      expect(AppRoutes.sanitizeInternalDeepLink('/post/7?tab=comments'), '/post/7?tab=comments');
      expect(AppRoutes.sanitizeInternalDeepLink('/community/post/19'), '/post/19');
      expect(AppRoutes.sanitizeInternalDeepLink('/u/gk101'), '/u/gk101');
      expect(AppRoutes.sanitizeInternalDeepLink('/settings/security'), '/settings/security');

      expect(AppRoutes.sanitizeInternalDeepLink('//evil.com/phish'), isNull);
      expect(AppRoutes.sanitizeInternalDeepLink('/\\evil.com'), isNull);
      expect(AppRoutes.sanitizeInternalDeepLink('https://evil.com'), isNull);
      expect(AppRoutes.sanitizeInternalDeepLink('javascript:alert(1)'), isNull);
      expect(AppRoutes.sanitizeInternalDeepLink('/anime/../admin'), isNull);
      expect(AppRoutes.sanitizeInternalDeepLink('/post/%2e%2e/secret'), isNull);
      expect(AppRoutes.sanitizeInternalDeepLink('/unknown-admin-route'), isNull);
    });

    test('InAppStreamPlayerDialog scopes injected JS observer and rejects non-HTTP(S) URLs', () {
      expect(InAppStreamPlayerDialog.isSafeHttpStreamUrl('https://stream.example.com/ep1'), isTrue);
      expect(InAppStreamPlayerDialog.isSafeHttpStreamUrl('data:text/html,<script>1</script>'), isFalse);
      expect(InAppStreamPlayerDialog.isSafeHttpStreamUrl('javascript:alert(1)'), isFalse);

      final script = InAppStreamPlayerDialog.buildScopedObserverScript('stream.example.com');
      expect(script, contains('const allowedHost = "stream.example.com"'));
      expect(script, contains("location.protocol !== 'https:'"));
    });
  });
}

extension _Also<T> on T {
  T also(void Function(T it) fn) {
    fn(this);
    return this;
  }
}
