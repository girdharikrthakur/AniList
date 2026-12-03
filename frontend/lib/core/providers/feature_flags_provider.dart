import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';

class FeatureFlagsState {
  final Map<String, dynamic> flags;
  final bool isLoading;
  final String? error;
  final DateTime? updatedAt;

  const FeatureFlagsState({
    this.flags = const {},
    this.isLoading = false,
    this.error,
    this.updatedAt,
  });

  bool isEnabled(String key, {bool defaultValue = true}) {
    if (!flags.containsKey(key)) return defaultValue;
    final val = flags[key];
    if (val is bool) return val;
    return defaultValue;
  }

  static const Set<String> _mvpDisabledPages = {
    'feed',
    'social',
    'tournaments',
    'tier_list',
    'watch_party',
    'compare',
  };

  static const Set<String> _mvpDisabledFeatures = {
    'creator_studio',
    'journey_receipt',
    'seiyuu_graph',
    'theme_vault',
  };

  bool get isMvpMode => isEnabled('mvp_mode', defaultValue: false);

  bool isPageEnabled(String pageKey) {
    final normalized = pageKey.startsWith('page_')
        ? pageKey.substring(5).replaceFirst(RegExp(r'_enabled$'), '')
        : pageKey.replaceFirst(RegExp(r'_enabled$'), '');
    if (isMvpMode && _mvpDisabledPages.contains(normalized)) {
      return false;
    }
    final candidateKeys = [
      pageKey.startsWith('page_') ? pageKey : 'page_${pageKey}_enabled',
      pageKey.endsWith('_enabled') ? pageKey : '${pageKey}_enabled',
      pageKey,
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  static const Map<String, List<String>> _sectionAliases = {
    'spotlight': ['section_hero_slideshow_enabled'],
    'hall_of_fame': ['section_podium_enabled'],
    'recommendations': ['section_recommendations_rail_enabled'],
    'schedule_bar': ['section_schedule_bar_enabled'],
    'genre_rails': ['section_genre_rails_enabled'],
  };

  bool isSectionEnabled(String sectionKey) {
    final normalized = sectionKey.startsWith('section_') && sectionKey.endsWith('_enabled')
        ? sectionKey.substring(8, sectionKey.length - 8)
        : sectionKey;
    final candidateKeys = <String>[
      sectionKey.startsWith('section_') ? sectionKey : 'section_${sectionKey}_enabled',
      sectionKey.endsWith('_enabled') ? sectionKey : '${sectionKey}_enabled',
      sectionKey,
      ...?_sectionAliases[normalized],
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  bool isFeatureEnabled(String featureKey) {
    final normalized = featureKey.startsWith('feature_')
        ? featureKey.substring(8).replaceFirst(RegExp(r'_enabled$'), '')
        : featureKey.replaceFirst(RegExp(r'_enabled$'), '');
    if (isMvpMode && _mvpDisabledFeatures.contains(normalized)) {
      return false;
    }
    final candidateKeys = [
      featureKey.startsWith('feature_') ? featureKey : 'feature_${featureKey}_enabled',
      featureKey.endsWith('_enabled') ? featureKey : '${featureKey}_enabled',
      featureKey,
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  bool get isMaintenanceMode => isEnabled('maintenance_mode', defaultValue: false);
  bool get isVibeSearchEnabled => isFeatureEnabled('vibe_search');
  bool get isSocialWebhooksEnabled => isEnabled('social_webhooks_enabled', defaultValue: true);
  bool get isCreatorStudioEnabled => isFeatureEnabled('creator_studio');
  bool get isLaunchAdEnabled => isEnabled('feature_launch_ad_enabled', defaultValue: false);
  bool get isFeedEnabled => isPageEnabled('feed');
  bool get isSocialEnabled => isPageEnabled('social');
  bool get isCommunityPostsEnabled => isEnabled('community_posts_enabled', defaultValue: true) && isSocialEnabled;
  bool get isNewsPublishingEnabled => isEnabled('community_posts_enabled', defaultValue: true) && isFeedEnabled;

  // Granular Notification Engine & Kill-Switch Getters
  bool get isNotificationsEnabled =>
      isEnabled('feature_notifications_enabled', defaultValue: true);
  bool get isOsNotificationsEnabled =>
      isNotificationsEnabled &&
      isEnabled('feature_notifications_os_enabled', defaultValue: true);
  bool get isNotificationCardBellEnabled =>
      isNotificationsEnabled &&
      isEnabled('feature_notifications_card_bell_enabled', defaultValue: true);
  bool get isWatchlistNotificationsEnabled =>
      isNotificationsEnabled &&
      isEnabled('feature_notifications_watchlist_enabled', defaultValue: true);
  bool get isInterestNotificationsEnabled =>
      isNotificationsEnabled &&
      isEnabled('feature_notifications_interests_enabled', defaultValue: true);
  bool get isPostNotificationsEnabled =>
      isNotificationsEnabled &&
      isEnabled('feature_notifications_posts_enabled', defaultValue: true);
  bool get isScheduleNotificationsEnabled =>
      isNotificationsEnabled &&
      isEnabled('feature_notifications_schedule_enabled', defaultValue: true);
  int get notificationsDefaultLeadMinutes {
    final raw = flags['notifications_default_lead_minutes'];
    if (raw is int) return raw.clamp(0, 180);
    if (raw is num) return raw.toInt().clamp(0, 180);
    return 15;
  }
  Map<String, dynamic>? get launchAdPayload {
    final val = flags['launch_ad_payload'];
    if (val is Map<String, dynamic>) return val;
    return null;
  }

  FeatureFlagsState copyWith({
    Map<String, dynamic>? flags,
    bool? isLoading,
    String? error,
    DateTime? updatedAt,
  }) {
    return FeatureFlagsState(
      flags: flags ?? this.flags,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class FeatureFlagsNotifier extends StateNotifier<FeatureFlagsState> {
  static const String _cacheKey = 'public_system_flags';

  final Dio _dio;
  final DataCacheService? cache;
  Timer? _fallbackTimer;
  bool _hydratedFromBundle = false;

  FeatureFlagsNotifier(this._dio, {this.cache})
      : super(const FeatureFlagsState(isLoading: true)) {
    _initFromCacheOrScheduleLoad();
  }

  void _initFromCacheOrScheduleLoad() {
    final cachedEnv = cache?.readEnvelope(CacheDomain.catalog, _cacheKey);
    if (cachedEnv != null && cachedEnv.data is Map) {
      final data = Map<String, dynamic>.from(cachedEnv.data as Map);
      final rawFlags = data['flags'];
      final flagsMap =
          rawFlags is Map ? Map<String, dynamic>.from(rawFlags) : <String, dynamic>{};
      final updated = data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null;
      state = FeatureFlagsState(
        flags: flagsMap,
        isLoading: false,
        updatedAt: updated,
      );
      if (cachedEnv.isFresh) {
        return;
      }
    }

    if (cache == null) {
      // Preserves immediate load behavior for standalone test subclasses.
      loadFlags();
      return;
    }

    // Give the primary Discover bundle 500ms to hydrate flags so cold boot avoids a
    // redundant GET /system/flags call. Deep-link launches fall back automatically.
    _scheduleFallbackLoad();
  }

  void _scheduleFallbackLoad() {
    _fallbackTimer?.cancel();
    _fallbackTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || _hydratedFromBundle) return;
      final cachedEnv = cache?.readEnvelope(CacheDomain.catalog, _cacheKey);
      if (cachedEnv != null && cachedEnv.isFresh && state.flags.isNotEmpty) {
        return;
      }
      unawaited(loadFlags());
    });
  }

  /// Hydrate feature flags embedded inside `/anime/discover-bundle`.
  Future<void> hydrateFromBundle(
    Map<String, dynamic> flags, {
    DateTime? updatedAt,
  }) async {
    _hydratedFromBundle = true;
    _fallbackTimer?.cancel();
    final copied = Map<String, dynamic>.from(flags);
    if (!mounted) return;
    state = FeatureFlagsState(
      flags: copied,
      isLoading: false,
      updatedAt: updatedAt ?? state.updatedAt,
    );
    await cache?.writeEnvelope(CacheDomain.catalog, _cacheKey, {
      'flags': copied,
      'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    });
  }

  /// Mark flags eligible for re-hydration after a catalog sync invalidation.
  void schedulePostSyncRefresh() {
    _hydratedFromBundle = false;
    _scheduleFallbackLoad();
  }

  Future<void> loadFlags() async {
    _fallbackTimer?.cancel();
    try {
      state = state.copyWith(isLoading: state.flags.isEmpty, error: null);
      final res = await _dio.get('/system/flags');
      final data = Map<String, dynamic>.from(res.data as Map);
      final rawFlags = data['flags'];
      final flagsMap =
          rawFlags is Map ? Map<String, dynamic>.from(rawFlags) : <String, dynamic>{};
      DateTime? updated;
      if (data['updated_at'] != null) {
        updated = DateTime.tryParse(data['updated_at'].toString());
      }
      if (!mounted) return;
      state = FeatureFlagsState(
        flags: flagsMap,
        isLoading: false,
        updatedAt: updated,
      );
      await cache?.writeEnvelope(CacheDomain.catalog, _cacheKey, {
        'flags': flagsMap,
        'updated_at': data['updated_at'],
      });
    } catch (e) {
      // Keep existing flags or defaults on network error
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'feature flags'),
      );
    }
  }

  void updateFlagLocal(String key, dynamic value) {
    final next = Map<String, dynamic>.from(state.flags);
    next[key] = value;
    state = state.copyWith(flags: next);
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    super.dispose();
  }
}

final featureFlagsProvider =
    StateNotifierProvider<FeatureFlagsNotifier, FeatureFlagsState>((ref) {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  return FeatureFlagsNotifier(dio, cache: cache);
});
