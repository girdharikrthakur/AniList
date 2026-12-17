import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/goblin_conspiracy/providers/goblin_conspiracy_provider.dart';
import 'package:anitrack/features/goblin_list/providers/goblin_list_provider.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/reports/providers/report_provider.dart';

class DataSyncState {
  final SyncTimestampSnapshot timestamps;
  final DateTime? lastCheckedAt;
  final DateTime? lastSyncedRefreshAt;
  final bool isSyncing;
  final bool isForeground;

  const DataSyncState({
    this.timestamps = const SyncTimestampSnapshot(),
    this.lastCheckedAt,
    this.lastSyncedRefreshAt,
    this.isSyncing = false,
    this.isForeground = true,
  });

  DataSyncState copyWith({
    SyncTimestampSnapshot? timestamps,
    DateTime? lastCheckedAt,
    DateTime? lastSyncedRefreshAt,
    bool? isSyncing,
    bool? isForeground,
  }) {
    return DataSyncState(
      timestamps: timestamps ?? this.timestamps,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      lastSyncedRefreshAt: lastSyncedRefreshAt ?? this.lastSyncedRefreshAt,
      isSyncing: isSyncing ?? this.isSyncing,
      isForeground: isForeground ?? this.isForeground,
    );
  }
}

class DataSyncNotifier extends StateNotifier<DataSyncState> {
  final Ref _ref;
  Future<bool>? _inFlightCheck;
  Timer? _bgHintTimer;

  DataSyncNotifier(this._ref)
      : super(
          DataSyncState(
            timestamps: _ref.read(dataCacheServiceProvider).timestamps,
          ),
        ) {
    _ref.listen<int>(bgSyncHintSignalProvider, (_, _) {
      if (!state.isForeground) return;
      _bgHintTimer?.cancel();
      _bgHintTimer = Timer(const Duration(seconds: 2), () {
        if (!mounted || !state.isForeground) return;
        checkAndSync(
          reason: 'bg_sync_hint',
          minInterval: const Duration(seconds: 2),
        );
      });
    });
  }

  @override
  void dispose() {
    _bgHintTimer?.cancel();
    super.dispose();
  }

  void setForeground(bool foreground) {
    if (state.isForeground == foreground) return;
    state = state.copyWith(isForeground: foreground);
    if (foreground) {
      final lowPower = _ref.read(effectiveLowPowerModeProvider);
      checkAndSync(
        reason: 'foreground_resume',
        minInterval: lowPower ? const Duration(seconds: 60) : null,
      );
    }
  }

  /// Checks server DB timestamp against client timestamp ONLY while app is in foreground.
  /// Returns true if a timestamp change triggered selective invalidation/refresh.
  Future<bool> checkAndSync({
    String reason = 'manual',
    Duration? minInterval,
    bool force = false,
  }) async {
    if (!force && !state.isForeground) {
      return false;
    }

    if (!force &&
        reason == 'foreground_periodic' &&
        _ref.read(effectiveLowPowerModeProvider)) {
      return false;
    }

    if (!force && minInterval != null && state.lastCheckedAt != null) {
      if (DateTime.now().difference(state.lastCheckedAt!) < minInterval) {
        return false;
      }
    }

    if (_inFlightCheck != null) {
      return _inFlightCheck!;
    }

    final future = _performCheck(reason: reason, force: force);
    _inFlightCheck = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightCheck, future)) {
        _inFlightCheck = null;
      }
    }
  }

  Future<bool> _performCheck({required String reason, bool force = false}) async {
    final cache = _ref.read(dataCacheServiceProvider);
    final dio = _ref.read(dioProvider);
    final activity = _ref.read(activityProvider.notifier);

    state = state.copyWith(isSyncing: true);
    activity.startTask(
      'data_sync',
      title: 'Cloud Data Sync',
      description: 'Checking server timestamps ($reason)...',
    );

    try {
      final server = await cache.fetchServerTimestamps(dio);
      final now = DateTime.now();

      if (server == null) {
        if (mounted) {
          state = state.copyWith(isSyncing: false, lastCheckedAt: now);
        }
        activity.completeTask('data_sync', description: 'Offline — cached data active');
        return false;
      }

      if (_ref.read(isAuthenticatedProvider)) {
        try {
          await _ref
              .read(watchlistProvider.notifier)
              .replayPendingMutations(refreshAfter: false);
        } catch (_) {}
      }

      final local = cache.timestamps;
      final globalDiff = local.dbTimestamp != server.dbTimestamp;
      final catalogDiff = local.catalogTimestamp != server.catalogTimestamp;
      final communityDiff = local.communityTimestamp != server.communityTimestamp;
      final userDiff =
          server.userTimestamp != null && local.userTimestamp != server.userTimestamp;

      if (!globalDiff && !catalogDiff && !communityDiff && !userDiff) {
        if (force) {
          await cache.saveTimestamps(server);
          await cache.clearDomain(CacheDomain.catalog);
          await cache.clearDomain(CacheDomain.community);
          _invalidateCatalogProviders();
          _invalidateCommunityProviders();
          await _invalidateUserProviders();
        }
        if (mounted) {
          state = state.copyWith(
            timestamps: server,
            lastCheckedAt: now,
            lastSyncedRefreshAt: force ? now : state.lastSyncedRefreshAt,
            isSyncing: false,
          );
        }
        activity.completeTask('data_sync', description: 'Cloud data up to date');
        return force;
      }

      developer.log(
        'DB timestamp changed ($reason): ${local.dbTimestamp} -> ${server.dbTimestamp}',
        name: 'AniTrack.Sync',
      );

      activity.updateTask(
        'data_sync',
        description: 'Updating catalog and community caches...',
      );

      // Persist new timestamps first so any invalidated/subsequently opened provider
      // compares its Hive entry timestamp against the new server timestamp.
      await cache.saveTimestamps(server);

      // Save new server timestamps first; stale keys automatically re-fetch lazily when opened.
      // Only wipe Hive envelopes when force=true so offline stale fallback stays intact.
      if (catalogDiff || (globalDiff && !communityDiff && !userDiff)) {
        if (force) {
          await cache.invalidateDomainSoft(CacheDomain.catalog);
        }
        _invalidateCatalogProviders();
      }
      if (communityDiff || (globalDiff && !catalogDiff && !userDiff)) {
        if (force) {
          await cache.invalidateDomainSoft(CacheDomain.community);
        }
        _invalidateCommunityProviders();
      }
      if (userDiff) {
        await _invalidateUserProviders();
      }

      if (mounted) {
        state = state.copyWith(
          timestamps: server,
          lastCheckedAt: now,
          lastSyncedRefreshAt: now,
          isSyncing: false,
        );
      }
      activity.completeTask('data_sync', description: 'Synchronized with latest updates');
      return true;
    } catch (e) {
      developer.log('Sync timestamp check skipped/failed: $e', name: 'AniTrack.Sync');
      if (mounted) {
        state = state.copyWith(isSyncing: false, lastCheckedAt: DateTime.now());
      }
      activity.failTask('data_sync', error: 'Sync failed: $e');
      return false;
    }
  }

  void _invalidateCatalogProviders() {
    // Avoid cancelling/resetting discoverBundleProvider while its initial cold boot
    // fetch is still in flight without a value, which would leave the screen stuck loading.
    final discoverState = _ref.read(discoverBundleProvider);
    if (!(discoverState.isLoading && !discoverState.hasValue)) {
      _ref.invalidate(discoverBundleProvider);
    }
    _ref.invalidate(featuredAnimeProvider);
    _ref.invalidate(trendingAnimeProvider);
    _ref.invalidate(seasonalAnimeProvider);
    _ref.invalidate(genreAnimeProvider);
    _ref.invalidate(topRatedAnimeProvider);
    // categoryPagingProvider is deliberately preserved to avoid wiping active infinite scroll sessions
    // AutoDispose family providers (detail, episodes, rating, schedule, podium) are lazily re-evaluated on mount
    _ref.invalidate(availableGenresProvider);
    _ref.invalidate(availableTagsProvider);
    _ref.invalidate(searchDiscoveryProvider);
    _ref.invalidate(quickIndexProvider);
    _ref.invalidate(suggestionsProvider);
    _ref.invalidate(goblinListProvider);
    _ref.invalidate(goblinConspiracyProvider);
    _ref.read(featureFlagsProvider.notifier).schedulePostSyncRefresh();
    _ref.read(searchProvider.notifier).refreshIfActive(forceRefresh: true);
  }

  void _invalidateCommunityProviders() {
    _ref.invalidate(feedPostsProvider);
  }

  Future<void> _invalidateUserProviders() async {
    _ref.invalidate(watchlistStatsProvider);
    _ref.invalidate(personalizedRecommendationsProvider);
    await _ref.read(watchlistProvider.notifier).refreshIfStale();
    await _ref.read(authStateProvider.notifier).refreshUserIfNeeded();
    await _ref.read(userPreferencesProvider.notifier).syncWithServer();
    await _ref.read(reportProvider.notifier).syncQueuedReports();
  }
}

final dataSyncProvider = StateNotifierProvider<DataSyncNotifier, DataSyncState>((ref) {
  return DataSyncNotifier(ref);
});
