import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/offline_mutation_queue.dart';

class _MockDio extends Mock implements Dio {}

void main() {
  late Directory tempDir;
  late Box queueBox;
  late Box animeBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('anitrack_phase2_test_');
    Hive.init(tempDir.path);
  });

  setUp(() async {
    queueBox = await Hive.openBox('test_queue_${DateTime.now().microsecondsSinceEpoch}');
    animeBox = await Hive.openBox('test_anime_${DateTime.now().microsecondsSinceEpoch}');
  });

  tearDown(() async {
    if (queueBox.isOpen) await queueBox.deleteFromDisk();
    if (animeBox.isOpen) await animeBox.deleteFromDisk();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 2 OfflineMutationQueue & RecentlyViewed', () {
    test('coalesces sequential +1 updates and persists across Hive reopen', () async {
      final boxName = queueBox.name;
      final q = OfflineMutationQueue(queueBox: queueBox);

      await q.enqueue(OfflineWatchlistMutation(
        animeId: 42,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 1},
        queuedAt: DateTime.now().toUtc(),
      ));
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 42,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 2},
        queuedAt: DateTime.now().toUtc(),
      ));
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 42,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 3, 'status': 'WATCHING'},
        queuedAt: DateTime.now().toUtc(),
      ));

      expect(q.pendingCount, 1);
      expect(q.loadAll().first.payload['progress'], 3);

      await queueBox.close();
      queueBox = await Hive.openBox(boxName);
      final qReopened = OfflineMutationQueue(queueBox: queueBox);
      expect(qReopened.pendingCount, 1);
      expect(qReopened.loadAll().first.payload['progress'], 3);
      expect(qReopened.loadAll().first.payload['status'], 'WATCHING');
    });

    test('add + delete offline cancels cleanly without queuing phantom requests', () async {
      final q = OfflineMutationQueue(queueBox: queueBox);
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 77,
        op: OfflineWatchlistOpType.add,
        payload: {'status': 'PLAN_TO_WATCH', 'progress': 0},
        queuedAt: DateTime.now().toUtc(),
      ));
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 77,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 1, 'status': 'WATCHING'},
        queuedAt: DateTime.now().toUtc(),
      ));
      expect(q.loadAll().single.op, OfflineWatchlistOpType.add);
      expect(q.loadAll().single.payload['progress'], 1);

      await q.enqueue(OfflineWatchlistMutation(
        animeId: 77,
        op: OfflineWatchlistOpType.delete,
        payload: const {},
        queuedAt: DateTime.now().toUtc(),
      ));
      expect(q.pendingCount, 0);
    });

    test('replay pushes FIFO when online and retains on network timeout', () async {
      final dio = _MockDio();
      final q = OfflineMutationQueue(queueBox: queueBox);
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 10,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 5},
        queuedAt: DateTime.now().toUtc(),
      ));
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 20,
        op: OfflineWatchlistOpType.delete,
        payload: const {},
        queuedAt: DateTime.now().toUtc(),
      ));

      when(() => dio.patch('/watchlist/10', data: {'progress': 5})).thenAnswer(
        (_) async => Response(
          requestOptions: RequestOptions(path: '/watchlist/10'),
          statusCode: 200,
          data: {'id': 1, 'user_id': 1, 'anime_id': 10, 'status': 'WATCHING', 'progress': 5},
        ),
      );
      when(() => dio.delete('/watchlist/20')).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/watchlist/20'),
          type: DioExceptionType.connectionError,
        ),
      );

      final res = await q.replay(dio);
      expect(res.replayedCount, 1);
      expect(res.remainingCount, 1);
      expect(q.loadAll().single.animeId, 20);
    });

    test('DataCacheService persists ordered deduplicated recently viewed anime', () async {
      final cache = DataCacheService(animeBox: animeBox);
      await cache.recordRecentlyViewed({'id': 1, 'title_romaji': 'First'});
      await cache.recordRecentlyViewed({'id': 2, 'title_romaji': 'Second'});
      await cache.recordRecentlyViewed({'id': 1, 'title_romaji': 'First'});

      final recent = cache.readRecentlyViewedMaps();
      expect(recent.map((e) => e['id']).toList(), [1, 2]);
    });

    test('OfflineMutationQueue isolates mutations by userId on replay', () async {
      final dio = _MockDio();
      final q = OfflineMutationQueue(queueBox: queueBox);
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 10,
        userId: 101,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 5},
        queuedAt: DateTime.now().toUtc(),
      ));
      await q.enqueue(OfflineWatchlistMutation(
        animeId: 20,
        userId: 202,
        op: OfflineWatchlistOpType.update,
        payload: {'progress': 3},
        queuedAt: DateTime.now().toUtc(),
      ));

      when(() => dio.patch('/watchlist/20', data: {'progress': 3})).thenAnswer(
        (_) async => Response(
          requestOptions: RequestOptions(path: '/watchlist/20'),
          statusCode: 200,
          data: {'id': 2, 'user_id': 202, 'anime_id': 20, 'status': 'WATCHING', 'progress': 3},
        ),
      );

      final res = await q.replay(dio, currentUserId: 202);
      expect(res.replayedCount, 1);
      expect(res.droppedClientErrors, 1);
      expect(res.remainingCount, 0);
      verifyNever(() => dio.patch('/watchlist/10', data: any(named: 'data')));
    });

    test('OfflineMutationQueue deserializes legacy mutations without user_id', () {
      final legacy = OfflineWatchlistMutation.fromJson({
        'anime_id': 55,
        'op': 'add',
        'payload': {'status': 'WATCHING', 'progress': 1},
        'queued_at': '2026-01-01T00:00:00Z',
        'retry_count': 2,
      });
      expect(legacy.animeId, 55);
      expect(legacy.userId, isNull);
      expect(legacy.op, OfflineWatchlistOpType.add);
      expect(legacy.retryCount, 2);
    });
  });
}
