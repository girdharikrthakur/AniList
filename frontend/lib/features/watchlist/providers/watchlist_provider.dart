import 'dart:developer' as developer;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';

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
  final Ref _ref;

  WatchlistNotifier(this._dio, this._cache, this._ref)
      : super(const WatchlistInitial()) {
    _loadFromCache();
    if (_ref.read(isAuthenticatedProvider)) {
      Future.microtask(() => fetchWatchlist());
    }
    _ref.listen(isAuthenticatedProvider, (previous, next) {
      if (next) {
        fetchWatchlist(force: true);
      } else {
        state = const WatchlistInitial();
      }
    });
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
    final isAuthenticated = _ref.read(isAuthenticatedProvider);
    if (!isAuthenticated) {
      _loadFromCache(statusFilter);
      return;
    }

    final isCacheFresh = _loadFromCache(statusFilter);
    if (!force && isCacheFresh && state is WatchlistLoaded) {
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
      await _cache.writeEnvelope(CacheDomain.user, _cacheKey(statusFilter), raw);
      if (mounted) {
        state = WatchlistLoaded(summary);
      }
    } on DioException catch (e) {
      final msg = e.response?.data?['detail'] ?? 'Failed to load watchlist';
      if (mounted) {
        state = WatchlistError(msg.toString(), cachedData: currentData);
      }
    } catch (e) {
      if (mounted) {
        state = WatchlistError(
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'watchlist'),
          cachedData: currentData,
        );
      }
    }
  }

  Future<void> _syncAndInvalidateUserCaches() async {
    await _cache.syncAfterLocalMutation(_dio);
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist');
    await _cache.deleteKey(CacheDomain.user, 'user_watchlist_stats');
    _ref.invalidate(watchlistStatsProvider);
  }

  Future<bool> addToWatchlist({
    required int animeId,
    String status = 'PLAN_TO_WATCH',
    int progress = 0,
    double? score,
  }) async {
    try {
      final Map<String, dynamic> body = {
        'anime_id': animeId,
        'status': status,
        'progress': progress,
      };
      if (score != null) body['score'] = score;

      final res = await _dio.post('/watchlist', data: body);
      if (res.statusCode == 201) {
        _ref.read(analyticsServiceProvider).trackWatchlistAction(
              animeId: animeId,
              eventName: status == 'COMPLETED'
                  ? 'anime_completed'
                  : (status == 'DROPPED' ? 'anime_dropped' : 'watchlist_add'),
              status: status,
              progress: progress,
            );
        await _syncAndInvalidateUserCaches();
        await fetchWatchlist(force: true);
        return true;
      }
    } catch (e, st) {
      developer.log('Failed to add anime $animeId to watchlist: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
    }
    return false;
  }

  Future<void> incrementProgress(int animeId) async {
    if (state is! WatchlistLoaded) return;
    final current = (state as WatchlistLoaded).data;

    final index = current.items.indexWhere((e) => e.animeId == animeId);
    if (index == -1) return;

    final entry = current.items[index];
    final newProgress = entry.progress + 1;
    final updatedEntry = entry.copyWith(progress: newProgress);

    final updatedItems = List<WatchlistEntryModel>.from(current.items);
    updatedItems[index] = updatedEntry;

    state = WatchlistLoaded(
      WatchlistSummaryModel(
        items: updatedItems,
        total: current.total,
        byStatus: current.byStatus,
        meanScore: current.meanScore,
        episodesWatched: current.episodesWatched + 1,
      ),
    );

    try {
      await _dio.patch(
        '/watchlist/$animeId',
        data: {'progress': newProgress},
      );
      _ref.read(analyticsServiceProvider).trackWatchlistAction(
            animeId: animeId,
            eventName: 'watchlist_progress',
            progress: newProgress,
          );
      await _syncAndInvalidateUserCaches();
      await fetchWatchlist(force: true);
    } catch (e, st) {
      developer.log('Failed to increment progress for anime $animeId, reverting: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      state = WatchlistLoaded(current);
    }
  }

  Future<void> updateProgress(int animeId, int newProgress) async {
    if (state is! WatchlistLoaded) return;
    final current = (state as WatchlistLoaded).data;

    final index = current.items.indexWhere((e) => e.animeId == animeId);
    if (index == -1) return;

    final entry = current.items[index];
    final updatedEntry = entry.copyWith(progress: newProgress);

    final updatedItems = List<WatchlistEntryModel>.from(current.items);
    updatedItems[index] = updatedEntry;

    state = WatchlistLoaded(
      WatchlistSummaryModel(
        items: updatedItems,
        total: current.total,
        byStatus: current.byStatus,
        meanScore: current.meanScore,
        episodesWatched:
            current.episodesWatched + (newProgress - entry.progress),
      ),
    );

    try {
      await _dio.patch(
        '/watchlist/$animeId',
        data: {'progress': newProgress},
      );
      _ref.read(analyticsServiceProvider).trackWatchlistAction(
            animeId: animeId,
            eventName: 'watchlist_progress',
            progress: newProgress,
          );
      await _syncAndInvalidateUserCaches();
      await fetchWatchlist(force: true);
    } catch (e, st) {
      developer.log('Failed to update progress for anime $animeId, reverting: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      state = WatchlistLoaded(current);
    }
  }

  Future<bool> updateStatus(int animeId, String newStatus) async {
    try {
      await _dio.patch(
        '/watchlist/$animeId',
        data: {'status': newStatus},
      );
      _ref.read(analyticsServiceProvider).trackWatchlistAction(
            animeId: animeId,
            eventName: newStatus == 'COMPLETED'
                ? 'anime_completed'
                : (newStatus == 'DROPPED' ? 'anime_dropped' : 'watchlist_add'),
            status: newStatus,
          );
      await _syncAndInvalidateUserCaches();
      await fetchWatchlist(force: true);
      return true;
    } catch (e, st) {
      developer.log('Failed to update status for anime $animeId: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      return false;
    }
  }

  Future<bool> removeFromWatchlist(int animeId) async {
    if (state is! WatchlistLoaded) return false;
    final current = (state as WatchlistLoaded).data;

    final updatedItems =
        current.items.where((e) => e.animeId != animeId).toList();
    state = WatchlistLoaded(
      WatchlistSummaryModel(
        items: updatedItems,
        total: updatedItems.length,
        byStatus: current.byStatus,
        meanScore: current.meanScore,
        episodesWatched: current.episodesWatched,
      ),
    );

    try {
      await _dio.delete('/watchlist/$animeId');
      await _syncAndInvalidateUserCaches();
      await fetchWatchlist(force: true);
      return true;
    } catch (e, st) {
      developer.log('Failed to delete anime $animeId from watchlist: $e',
          name: 'AniTrack.Watchlist', error: e, stackTrace: st);
      state = WatchlistLoaded(current);
      return false;
    }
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

final watchlistProvider =
    StateNotifierProvider<WatchlistNotifier, WatchlistState>((ref) {
  return WatchlistNotifier(
    ref.watch(dioProvider),
    ref.watch(dataCacheServiceProvider),
    ref,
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
