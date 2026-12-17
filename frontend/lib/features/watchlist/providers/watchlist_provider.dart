import 'dart:developer' as developer;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/offline_mutation_queue.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

sealed class WatchlistState {
  const WatchlistState();
}

class WatchlistInitial extends WatchlistState {
  const WatchlistInitial();
}

class WatchlistLoading extends WatchlistState {
  final WatchlistSummaryModel? cachedData;
  const WatchlistLoading({this.cachedData});
}

class WatchlistLoaded extends WatchlistState {
  final WatchlistSummaryModel data;
  const WatchlistLoaded(this.data);
}

class WatchlistError extends WatchlistState {
  final String message;
  final WatchlistSummaryModel? cachedData;
  const WatchlistError(this.message, {this.cachedData});
}

class WatchlistNotifier extends StateNotifier<WatchlistState> {
  final Dio _dio;
  final DataCacheService _cache;
  final OfflineMutationQueue _queue;
  final Ref _ref;
  String? _lastErrorMessage;
  final Map<int, int> _progressSeq = <int, int>{};
  final Map<int, WatchlistEntryModel> _confirmedEntries =
      <int, WatchlistEntryModel>{};

  String? get lastErrorMessage => _lastErrorMessage;

  static const _statusCacheBuckets = [
    'WATCHING',
    'REWATCHING',
    'PLAN_TO_WATCH',
    'COMPLETED',
    'PAUSED',
    'DROPPED',
  ];

  WatchlistNotifier(
    this._dio,
    this._cache,
    this._ref, {
    OfflineMutationQueue? queue,
  })  : _queue = queue ?? OfflineMutationQueue(),
        super(const WatchlistInitial()) {
    _loadFromCache();
    Future.microtask(_syncPendingCountSignal);
    if (_ref.read(isAuthenticatedProvider)) {
      Future.microtask(() async {
        if (!mounted) return;
        await replayPendingMutations(refreshAfter: false);
        if (!mounted) return;
        await fetchWatchlist();
      });
    }
    _ref.listen(isAuthenticatedProvider, (previous, next) {
      if (next) {
        Future.microtask(() async {
          await replayPendingMutations(refreshAfter: false);
          await fetchWatchlist(force: true);
        });
      } else {
        // Preserve offline queue across expiry/transient logouts; explicit logout
        // or account deletion clears user-scoped items via AuthStateNotifier.
        _syncPendingCountSignal();
        state = const WatchlistInitial();
      }
    });
  }

  void _syncPendingCountSignal() {
    try {
      final uid = _ref.read(currentUserProvider)?.id;
      _ref.read(offlinePendingCountProvider.notifier).state =
          _queue.pendingCountForUser(uid);
    } catch (_) {}
  }

  static bool _shouldEnqueueOffline(Object error) {
    if (error is! DioException) return false;
    final code = error.response?.statusCode;
    if (code == null) return true; // offline, DNS failure, socket timeout
    return code == 408 || code == 429 || code >= 500;
  }

  Future<void> _persistOfflineSummary(WatchlistSummaryModel summary) async {
    await _cache.writeEnvelope(CacheDomain.user, 'user_watchlist', summary.toJson());
    for (final s in _statusCacheBuckets) {
      await _cache.deleteKey(CacheDomain.user, 'user_watchlist_$s');
    }
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist_stats');
    _syncPendingCountSignal();
    _ref.invalidate(watchlistStatsProvider);
  }

  Future<OfflineQueueReplayResult> replayPendingMutations({
    bool refreshAfter = true,
  }) async {
    if (!mounted || !_ref.read(isAuthenticatedProvider)) {
      return const OfflineQueueReplayResult();
    }
    final currentUserId = _ref.read(currentUserProvider)?.id;
    final result = await _queue.replay(_dio, currentUserId: currentUserId);
    if (!mounted) return result;
    _syncPendingCountSignal();
    if (result.replayedCount > 0) {
      await _cache.syncAfterLocalMutation(_dio);
      if (refreshAfter && mounted) {
        await fetchWatchlist(force: true);
      }
    }
    return result;
  }

  String _cacheKey([String? statusFilter]) =>
      statusFilter == null ? 'user_watchlist' : 'user_watchlist_$statusFilter';

  bool _loadFromCache([String? statusFilter]) {
    try {
      final env = _cache.readEnvelope(CacheDomain.user, _cacheKey(statusFilter));
      if (env != null && env.data is Map<String, dynamic>) {
        final summary =
            WatchlistSummaryModel.fromJson(env.data as Map<String, dynamic>);
        state = WatchlistLoaded(summary);
        return env.isFresh;
      }
    } catch (_) {}
    return false;
  }

  Future<void> refreshIfStale() async {
    if (!_ref.read(isAuthenticatedProvider)) return;
    final env = _cache.readEnvelope(CacheDomain.user, _cacheKey());
    if (env == null || !env.isFresh) {
      await fetchWatchlist(force: true);
    }
  }

  Future<void> fetchWatchlist({String? statusFilter, bool force = false}) async {
    if (!mounted) return;
    final isAuthenticated = _ref.read(isAuthenticatedProvider);
    if (!isAuthenticated) {
      _loadFromCache(statusFilter);
      return;
    }

    if (force && _queue.pendingCount > 0) {
      await replayPendingMutations(refreshAfter: false);
    }

    final isCacheFresh = _loadFromCache(statusFilter);
    if (!force && isCacheFresh && state is WatchlistLoaded && _queue.pendingCount == 0) {
      return;
    }

    final currentData =
        state is WatchlistLoaded ? (state as WatchlistLoaded).data : null;
    if (currentData == null) {
      state = WatchlistLoading(cachedData: currentData);
    }

    try {
      final res = await _dio.get(
        '/watchlist',
        queryParameters: statusFilter != null ? {'status': statusFilter} : null,
      );

      final raw = res.data as Map<String, dynamic>;
      final summary = WatchlistSummaryModel.fromJson(raw);
      if (statusFilter == null) {
        _confirmedEntries
          ..clear()
          ..addEntries(summary.items.map((e) => MapEntry(e.animeId, e)));
      } else {
        for (final item in summary.items) {
          _confirmedEntries[item.animeId] = item;
        }
      }
      _lastErrorMessage = null;
      await _cache.writeEnvelope(CacheDomain.user, _cacheKey(statusFilter), raw);
      if (mounted) {
        state = WatchlistLoaded(summary);
      }
    } on DioException catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'watchlist');
      _lastErrorMessage = msg;
      if (mounted) {
        state = WatchlistError(msg, cachedData: currentData);
      }
    } catch (e) {
      final msg = AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'watchlist');
      _lastErrorMessage = msg;
      if (mounted) {
        state = WatchlistError(msg, cachedData: currentData);
      }
    }
  }

  WatchlistSummaryModel _recomputeSummary(List<WatchlistEntryModel> items) {
    final byStatus = <String, int>{};
    var episodesWatched = 0;
    var scoreSum = 0.0;
    var scoreCount = 0;

    for (final entry in items) {
      final normStatus = entry.status == 'ON_HOLD' ? 'PAUSED' : entry.status;
      byStatus[normStatus] = (byStatus[normStatus] ?? 0) + 1;
      episodesWatched += entry.progress;
      if (entry.score != null && entry.score! > 0) {
        scoreSum += entry.score!;
        scoreCount++;
      }
    }

    return WatchlistSummaryModel(
      items: items,
      total: items.length,
      byStatus: byStatus,
      meanScore: scoreCount > 0 ? scoreSum / scoreCount : null,
      episodesWatched: episodesWatched,
    );
  }

  Future<void> _persistLocalSummary(WatchlistSummaryModel summary) async {
    await _cache.syncAfterLocalMutation(_dio);
    await _cache.writeEnvelope(CacheDomain.user, 'user_watchlist', summary.toJson());
    for (final s in _statusCacheBuckets) {
      await _cache.deleteKey(CacheDomain.user, 'user_watchlist_$s');
    }
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist_stats');
    _ref.invalidate(watchlistStatsProvider);
  }

  Future<void> _syncAndInvalidateUserCaches() async {
    await _cache.syncAfterLocalMutation(_dio);
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist');
    for (final s in _statusCacheBuckets) {
      await _cache.deleteKey(CacheDomain.user, 'user_watchlist_$s');
    }
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist_stats');
    _ref.invalidate(watchlistStatsProvider);
  }

  Future<bool> addToWatchlist({
    required int animeId,
    String status = 'PLAN_TO_WATCH',
    int progress = 0,
    int totalRewatches = 0,
    double? score,
    String? notes,
    bool isPrivate = false,
    DateTime? startedAt,
    DateTime? completedAt,
    AnimeModel? animeFallback,
  }) async {
    final normalizedStatus = status == 'ON_HOLD' ? 'PAUSED' : status;
    final Map<String, dynamic> body = {
      'anime_id': animeId,
      'status': normalizedStatus,
      'progress': progress,
      if (totalRewatches > 0) 'total_rewatches': totalRewatches,
      if (isPrivate) 'is_private': true,
      if (startedAt != null) 'started_at': startedAt.toUtc().toIso8601String(),
      if (completedAt != null) 'completed_at': completedAt.toUtc().toIso8601String(),
    };
    if (score != null) body['score'] = score;
    if (notes != null && notes.isNotEmpty) body['notes'] = notes;

    try {
      final res = await _dio.post('/watchlist', data: body);
      if (res.statusCode == 201) {
        _lastErrorMessage = null;
        _ref.read(analyticsServiceProvider).trackWatchlistAction(
              animeId: animeId,
              eventName: normalizedStatus == 'COMPLETED'
                  ? 'anime_completed'
                  : (normalizedStatus == 'DROPPED' ? 'anime_dropped' : 'watchlist_add'),
              status: normalizedStatus,
              progress: progress,
            );
        await _syncAndInvalidateUserCaches();
        await fetchWatchlist(force: true);
        return true;
      }
    } catch (e, st) {
      if (_shouldEnqueueOffline(e)) {
        await _queue.enqueue(
          OfflineWatchlistMutation(
            animeId: animeId,
            userId: _ref.read(currentUserProvider)?.id,
            op: OfflineWatchlistOpType.add,
            payload: {
              'status': normalizedStatus,
              'progress': progress,
              if (totalRewatches > 0) 'total_rewatches': totalRewatches,
              if (isPrivate) 'is_private': true,
              if (startedAt != null) 'started_at': startedAt.toUtc().toIso8601String(),
              if (completedAt != null) 'completed_at': completedAt.toUtc().toIso8601String(),
              'score': ?score,
              if (notes != null && notes.isNotEmpty) 'notes': notes,
            },
            queuedAt: DateTime.now().toUtc(),
          ),
        );
        final currentData = state is WatchlistLoaded ? (state as WatchlistLoaded).data : null;
        if (currentData != null && animeFallback != null) {
          final currentUserId = _ref.read(currentUserProvider)?.id ?? 0;
          final items = List<WatchlistEntryModel>.from(currentData.items);
          if (!items.any((item) => item.animeId == animeId)) {
            items.insert(
              0,
              WatchlistEntryModel(
                id: -animeId,
                userId: currentUserId,
                animeId: animeId,
                status: normalizedStatus,
                progress: progress,
                totalRewatches: totalRewatches,
                score: score,
                notes: notes,
                isPrivate: isPrivate,
                startedAt: startedAt,
                completedAt: completedAt,
                syncStatus: 'PENDING_LOCAL',
                anime: animeFallback,
              ),
            );
            final summary = _recomputeSummary(items);
            if (mounted) state = WatchlistLoaded(summary);
            await _persistOfflineSummary(summary);
          } else {
            _syncPendingCountSignal();
          }
        } else {
          _syncPendingCountSignal();
        }
        return true;
      }
      _lastErrorMessage =
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'watchlist');
      developer.log('Failed to add anime $animeId to watchlist: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
    }
    return false;
  }

  Future<bool> incrementProgress(int animeId) async {
    if (state is! WatchlistLoaded) return false;
    final current = (state as WatchlistLoaded).data;

    final index = current.items.indexWhere((e) => e.animeId == animeId);
    if (index == -1) return false;

    final entry = current.items[index];
    final availableEps = entry.anime.effectiveAvailableEpisodes;
    if (availableEps != null && entry.progress >= availableEps) {
      return false;
    }

    final newProgress = (availableEps != null)
        ? (entry.progress + 1).clamp(0, availableEps)
        : entry.progress + 1;

    return updateProgress(animeId, newProgress);
  }

  Future<bool> updateProgress(int animeId, int newProgress) async {
    if (state is! WatchlistLoaded) return false;
    final current = (state as WatchlistLoaded).data;

    final index = current.items.indexWhere((e) => e.animeId == animeId);
    if (index == -1) return false;

    final entry = current.items[index];
    final availableEps = entry.anime.effectiveAvailableEpisodes;
    final clampedProgress = (availableEps != null)
        ? newProgress.clamp(0, availableEps)
        : newProgress.clamp(0, 999999);
    if (clampedProgress == entry.progress) return true;

    final seq = (_progressSeq[animeId] ?? 0) + 1;
    _progressSeq[animeId] = seq;
    _confirmedEntries.putIfAbsent(animeId, () => entry);

    final updatedItems = List<WatchlistEntryModel>.from(current.items);
    updatedItems[index] = entry.copyWith(progress: clampedProgress);
    final optimisticSummary = _recomputeSummary(updatedItems);
    state = WatchlistLoaded(optimisticSummary);

    try {
      final res = await _dio.patch(
        '/watchlist/$animeId',
        data: {'progress': clampedProgress},
      );
      _lastErrorMessage = null;
      _ref.read(analyticsServiceProvider).trackWatchlistAction(
            animeId: animeId,
            eventName: 'watchlist_progress',
            progress: clampedProgress,
          );

      var summaryToPersist = optimisticSummary;
      if (res.data is Map<String, dynamic>) {
        final serverEntry =
            WatchlistEntryModel.fromJson(res.data as Map<String, dynamic>);
        _confirmedEntries[animeId] = serverEntry;
        if ((_progressSeq[animeId] ?? 0) == seq && state is WatchlistLoaded) {
          final liveItems =
              List<WatchlistEntryModel>.from((state as WatchlistLoaded).data.items);
          final liveIdx = liveItems.indexWhere((e) => e.animeId == animeId);
          if (liveIdx != -1) {
            liveItems[liveIdx] = serverEntry;
            summaryToPersist = _recomputeSummary(liveItems);
            if (mounted) {
              state = WatchlistLoaded(summaryToPersist);
            }
          }
        }
      }
      if ((_progressSeq[animeId] ?? 0) == seq) {
        await _persistLocalSummary(summaryToPersist);
      }
      return true;
    } catch (e, st) {
      if (_shouldEnqueueOffline(e)) {
        if ((_progressSeq[animeId] ?? 0) != seq) {
          return true;
        }
        final liveItems = state is WatchlistLoaded
            ? List<WatchlistEntryModel>.from((state as WatchlistLoaded).data.items)
            : updatedItems;
        final liveIdx = liveItems.indexWhere((item) => item.animeId == animeId);
        if (liveIdx != -1) {
          liveItems[liveIdx] = liveItems[liveIdx].copyWith(
            progress: clampedProgress,
            syncStatus: 'PENDING_LOCAL',
          );
        }
        final queuedSummary = _recomputeSummary(liveItems);
        if (mounted) state = WatchlistLoaded(queuedSummary);
        await _queue.enqueue(
          OfflineWatchlistMutation(
            animeId: animeId,
            userId: _ref.read(currentUserProvider)?.id,
            op: OfflineWatchlistOpType.update,
            payload: {'progress': clampedProgress},
            queuedAt: DateTime.now().toUtc(),
          ),
        );
        await _persistOfflineSummary(queuedSummary);
        return true;
      }
      _lastErrorMessage =
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'episode progress');
      developer.log('Failed to update progress for anime $animeId: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      if (mounted &&
          (_progressSeq[animeId] ?? 0) == seq &&
          state is WatchlistLoaded) {
        final fallback = _confirmedEntries[animeId] ?? entry;
        final liveItems =
            List<WatchlistEntryModel>.from((state as WatchlistLoaded).data.items);
        final liveIdx = liveItems.indexWhere((item) => item.animeId == animeId);
        if (liveIdx != -1) {
          liveItems[liveIdx] = fallback;
          state = WatchlistLoaded(_recomputeSummary(liveItems));
        }
      }
      return false;
    }
  }

  Future<bool> updateEntry(
    int animeId, {
    String? status,
    int? progress,
    int? totalRewatches,
    double? score,
    bool clearScore = false,
    String? notes,
    bool? isPrivate,
    DateTime? startedAt,
    bool clearStartedAt = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) async {
    final previousState = state;
    final current = previousState is WatchlistLoaded ? previousState.data : null;
    final normalizedStatus = status == 'ON_HOLD' ? 'PAUSED' : status;
    final seq = (_progressSeq[animeId] ?? 0) + 1;
    _progressSeq[animeId] = seq;

    final payload = <String, dynamic>{
      'status': ?normalizedStatus,
      'progress': ?progress,
      'total_rewatches': ?totalRewatches,
      if (clearScore) 'score': 0.0 else 'score': ?score,
      'notes': ?notes,
      'is_private': ?isPrivate,
      if (clearStartedAt)
        'clear_started_at': true
      else if (startedAt != null)
        'started_at': startedAt.toUtc().toIso8601String(),
      if (clearCompletedAt)
        'clear_completed_at': true
      else if (completedAt != null)
        'completed_at': completedAt.toUtc().toIso8601String(),
    };
    if (payload.isEmpty) return true;

    try {
      final res = await _dio.patch('/watchlist/$animeId', data: payload);
      _lastErrorMessage = null;
      if (normalizedStatus != null || progress != null) {
        _ref.read(analyticsServiceProvider).trackWatchlistAction(
              animeId: animeId,
              eventName: normalizedStatus == 'COMPLETED'
                  ? 'anime_completed'
                  : (normalizedStatus == 'DROPPED' ? 'anime_dropped' : 'watchlist_add'),
              status: normalizedStatus,
              progress: progress,
            );
      }
      if (current != null && res.data is Map<String, dynamic>) {
        final updatedEntry = WatchlistEntryModel.fromJson(res.data as Map<String, dynamic>);
        _confirmedEntries[animeId] = updatedEntry;
        final nextItems = List<WatchlistEntryModel>.from(current.items);
        final idx = nextItems.indexWhere((e) => e.animeId == animeId);
        if (idx != -1) {
          nextItems[idx] = updatedEntry;
          final nextSummary = _recomputeSummary(nextItems);
          if (mounted) state = WatchlistLoaded(nextSummary);
          await _persistLocalSummary(nextSummary);
          return true;
        }
      }
      await _syncAndInvalidateUserCaches();
      await fetchWatchlist(force: true);
      return true;
    } catch (e, st) {
      if (_shouldEnqueueOffline(e)) {
        await _queue.enqueue(
          OfflineWatchlistMutation(
            animeId: animeId,
            userId: _ref.read(currentUserProvider)?.id,
            op: OfflineWatchlistOpType.update,
            payload: payload,
            queuedAt: DateTime.now().toUtc(),
          ),
        );
        if (current != null) {
          final nextItems = List<WatchlistEntryModel>.from(current.items);
          final idx = nextItems.indexWhere((item) => item.animeId == animeId);
          if (idx != -1) {
            final existing = nextItems[idx];
            nextItems[idx] = existing.copyWith(
              status: normalizedStatus ?? existing.status,
              progress: progress ?? existing.progress,
              totalRewatches: totalRewatches ?? existing.totalRewatches,
              score: clearScore ? null : (score ?? existing.score),
              clearScore: clearScore,
              notes: notes ?? existing.notes,
              isPrivate: isPrivate ?? existing.isPrivate,
              startedAt: clearStartedAt ? null : (startedAt ?? existing.startedAt),
              clearStartedAt: clearStartedAt,
              completedAt:
                  clearCompletedAt ? null : (completedAt ?? existing.completedAt),
              clearCompletedAt: clearCompletedAt,
              syncStatus: 'PENDING_LOCAL',
            );
            final nextSummary = _recomputeSummary(nextItems);
            if (mounted) state = WatchlistLoaded(nextSummary);
            await _persistOfflineSummary(nextSummary);
            return true;
          }
        }
        _syncPendingCountSignal();
        return true;
      }
      _lastErrorMessage =
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'watchlist');
      developer.log('Failed to update entry for anime $animeId: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      if (mounted &&
          (_progressSeq[animeId] ?? 0) == seq &&
          previousState is WatchlistLoaded) {
        state = previousState;
      }
      return false;
    }
  }

  Future<bool> updateStatus(int animeId, String newStatus) async {
    return updateEntry(animeId, status: newStatus);
  }

  Future<bool> removeFromWatchlist(int animeId) async {
    if (state is! WatchlistLoaded) return false;
    final current = (state as WatchlistLoaded).data;

    final updatedItems =
        current.items.where((e) => e.animeId != animeId).toList();
    final updatedSummary = _recomputeSummary(updatedItems);
    state = WatchlistLoaded(updatedSummary);

    try {
      await _dio.delete('/watchlist/$animeId');
      await _persistLocalSummary(updatedSummary);
      return true;
    } catch (e, st) {
      if (_shouldEnqueueOffline(e)) {
        await _queue.enqueue(
          OfflineWatchlistMutation(
            animeId: animeId,
            userId: _ref.read(currentUserProvider)?.id,
            op: OfflineWatchlistOpType.delete,
            payload: const {},
            queuedAt: DateTime.now().toUtc(),
          ),
        );
        await _persistOfflineSummary(updatedSummary);
        return true;
      }
      developer.log('Failed to delete anime $animeId from watchlist: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      if (mounted) state = WatchlistLoaded(current);
      return false;
    }
  }

  Future<AniListSyncResultModel> syncWithAniList({String policy = 'detect'}) async {
    await replayPendingMutations(refreshAfter: false);
    final res = await _dio.post(
      '/watchlist/sync/anilist',
      queryParameters: {'policy': policy},
    );
    final parsed = AniListSyncResultModel.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
    await _syncAndInvalidateUserCaches();
    await fetchWatchlist(force: true);
    return parsed;
  }

  Future<void> resolveAniListConflict(int animeId, String resolution) async {
    await _dio.post(
      '/watchlist/$animeId/resolve-conflict',
      data: {'resolution': resolution},
    );
    await _syncAndInvalidateUserCaches();
    await fetchWatchlist(force: true);
  }

  Future<({int imported, int failed, List<String> errors})> importWatchlist({
    required List<Map<String, dynamic>> items,
    String? source,
  }) async {
    try {
      final res = await _dio.post(
        '/watchlist/import',
        data: {
          'source': source ?? 'Manual',
          'items': items,
        },
      );
      final data = res.data as Map<String, dynamic>;
      final imported = data['imported_count'] as int? ?? 0;
      final failed = data['failed_count'] as int? ?? 0;
      final errors = (data['errors'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [];

      await _syncAndInvalidateUserCaches();
      await fetchWatchlist(force: true);

      return (imported: imported, failed: failed, errors: errors);
    } catch (e, st) {
      developer.log('Failed to import watchlist: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      return (
        imported: 0,
        failed: items.length,
        errors: [
          AppErrorFormatter.friendlyMessage(e,
              fallbackSubject: 'watchlist import'),
        ],
      );
    }
  }
}

final offlinePendingCountProvider = StateProvider<int>((ref) {
  return ref.read(offlineMutationQueueProvider).pendingCount;
});

final watchlistProvider =
    StateNotifierProvider<WatchlistNotifier, WatchlistState>((ref) {
  return WatchlistNotifier(
    ref.watch(dioProvider),
    ref.watch(dataCacheServiceProvider),
    ref,
    queue: ref.watch(offlineMutationQueueProvider),
  );
});

final watchlistStatsProvider = FutureProvider<WatchlistStatsModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final isAuth = ref.watch(isAuthenticatedProvider);
  if (!isAuth) {
    return WatchlistStatsModel.empty();
  }
  return cache.fetchWithTimestampCache<WatchlistStatsModel>(
    domain: CacheDomain.user,
    key: 'user_watchlist_stats',
    networkFetch: () async {
      final res = await dio.get('/watchlist/stats');
      return res.data as Map<String, dynamic>;
    },
    parser: (raw) => WatchlistStatsModel.fromJson(raw as Map<String, dynamic>),
    offlineFallback: () => WatchlistStatsModel.empty(),
  );
});
