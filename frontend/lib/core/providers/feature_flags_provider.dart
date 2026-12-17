import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';

class SocialLinkConfig {
  final String id;
  final String name;
  final String icon;
  final String url;
  final bool enabled;

  const SocialLinkConfig({
    required this.id,
    required this.name,
    required this.icon,
    required this.url,
    this.enabled = true,
  });

  factory SocialLinkConfig.fromJson(Map<String, dynamic> json, int index) {
    return SocialLinkConfig(
      id: (json['id'] as String?) ?? 'slot_${index + 1}',
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? (json['name'] as String).trim()
          : 'Link ${index + 1}',
      icon: (json['icon'] as String?)?.trim().isNotEmpty == true
          ? (json['icon'] as String).trim()
          : 'globe',
      url: (json['url'] as String?)?.trim() ?? '',
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
    );
  }

  static const List<SocialLinkConfig> defaults = [
    SocialLinkConfig(id: 'slot_1', name: 'Discord', icon: 'discord', url: 'https://discord.com'),
    SocialLinkConfig(id: 'slot_2', name: 'X / Twitter', icon: 'x', url: 'https://x.com'),
    SocialLinkConfig(id: 'slot_3', name: 'YouTube', icon: 'youtube', url: 'https://youtube.com'),
    SocialLinkConfig(id: 'slot_4', name: 'Instagram', icon: 'instagram', url: 'https://instagram.com'),
    SocialLinkConfig(id: 'slot_5', name: 'Reddit', icon: 'reddit', url: 'https://reddit.com'),
    SocialLinkConfig(id: 'slot_6', name: 'Telegram', icon: 'telegram', url: 'https://t.me'),
  ];
}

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

  /// Resolves Anime Detail page section visibility flags (`detail_section_*_enabled`).
  bool isDetailSectionEnabled(String sectionKey) {
    final normalized = sectionKey.startsWith('detail_section_')
        ? sectionKey.substring(15).replaceFirst(RegExp(r'_enabled$'), '')
        : sectionKey.replaceFirst(RegExp(r'_enabled$'), '');
    final candidateKeys = <String>[
      sectionKey.startsWith('detail_section_')
          ? sectionKey
          : 'detail_section_${normalized}_enabled',
      sectionKey.endsWith('_enabled') ? sectionKey : '${sectionKey}_enabled',
      sectionKey,
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  /// Whether at least one section in the Anime Detail companion sidebar is active.
  bool get hasAnyDetailSidebarSection =>
      isDetailSectionEnabled('recommendations') ||
      (isDetailSectionEnabled('social_links') &&
          socialLinks.any((s) => s.enabled)) ||
      isDetailSidebarAdEnabled;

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
  bool get isGoblinListEnabled => isPageEnabled('goblin_list');
  bool get isGoblinListHeroEnabled =>
      isEnabled('goblin_list_hero_enabled', defaultValue: true);
  bool get isGoblinListWeeklyPicksEnabled =>
      isEnabled('goblin_list_weekly_picks_enabled', defaultValue: true);
  bool get isGoblinListHiddenGemsEnabled =>
      isEnabled('goblin_list_hidden_gems_enabled', defaultValue: true);
  bool get isGoblinListArchivesEnabled =>
      isEnabled('goblin_list_archives_enabled', defaultValue: true);
  bool get isGoblinConspiracyEnabled => isPageEnabled('goblin_conspiracy');
  bool get isGoblinConspiracyGameEnabled =>
      isEnabled('goblin_conspiracy_game_enabled', defaultValue: true);
  bool get isGoblinConspiracyDailyEnabled =>
      isEnabled('goblin_conspiracy_daily_challenge_enabled', defaultValue: true);
  bool get isGoblinConspiracyStoriesEnabled =>
      isEnabled('goblin_conspiracy_stories_enabled', defaultValue: true);
  bool get isGoblinConspiracyReactionsEnabled =>
      isEnabled('goblin_conspiracy_reactions_enabled', defaultValue: true);
  bool get isCommunityPostsEnabled => isEnabled('community_posts_enabled', defaultValue: true) && isSocialEnabled;
  bool get isNewsPublishingEnabled => isEnabled('community_posts_enabled', defaultValue: true) && isFeedEnabled;

  // Granular Community Hub v2 controls
  bool get isCommunityHubSubnavEnabled =>
      isEnabled('community_hub_subnav_enabled', defaultValue: true);
  bool get isCommunityPollsEnabled =>
      isEnabled('community_polls_enabled', defaultValue: true);
  bool get isCommunityCommentLikesEnabled =>
      isEnabled('community_comment_likes_enabled', defaultValue: true);
  bool get isCommunityCommentEditingEnabled =>
      isEnabled('community_comment_editing_enabled', defaultValue: true);
  int get communityCommentEditWindowMinutes {
    final raw = flags['community_comment_edit_window_minutes'];
    if (raw is int) return raw.clamp(0, 1440);
    if (raw is num) return raw.toInt().clamp(0, 1440);
    return 15;
  }
  bool get isCommunityCommentPinningEnabled =>
      isEnabled('community_comment_pinning_enabled', defaultValue: true);
  bool get isCommunityUserBlockingEnabled =>
      isEnabled('community_user_blocking_enabled', defaultValue: true);
  bool get isCommunityReportingEnabled =>
      isEnabled('community_reporting_enabled', defaultValue: true);
  bool get isCommunityTierListSocialEnabled =>
      isEnabled('community_tier_list_social_enabled', defaultValue: true);
  bool get isCommunityTierListCreationEnabled =>
      isEnabled('community_tier_list_creation_enabled', defaultValue: true);
  bool get isWatchPartyWsEnabled =>
      isEnabled('community_watch_party_ws_enabled', defaultValue: true);
  bool get isWatchPartyEmbedsEnabled =>
      isEnabled('community_watch_party_embeds_enabled', defaultValue: true);
  bool get isCommunityGifChatEnabled =>
      isEnabled('community_gif_chat_enabled', defaultValue: true);
  bool get isCommunityVideoPostsEnabled =>
      isEnabled('community_video_posts_enabled', defaultValue: true);
  bool get isCommunityLinkPreviewsEnabled =>
      isEnabled('community_link_previews_enabled', defaultValue: true);
  bool get isCommunityPublicProfilesEnabled =>
      isEnabled('community_public_profiles_enabled', defaultValue: true);
  bool get isCommunityProfileBannersEnabled =>
      isEnabled('community_profile_banners_enabled', defaultValue: true);
  bool get isNewEpisodesRailEnabled => isSectionEnabled('new_episodes_rail');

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

  bool get isDetailSidebarAdEnabled =>
      isEnabled('feature_detail_sidebar_ad_enabled', defaultValue: true);

  String get detailSidebarAdDefaultSlot {
    final raw = (flags['detail_sidebar_ad_default_slot'] as String?)?.trim().toLowerCase();
    if (raw == 'secondary' || raw == 'builtin' || raw == 'primary') {
      return raw!;
    }
    return 'primary';
  }

  Map<String, dynamic>? get detailSidebarAdPrimaryPayload {
    final val = flags['detail_sidebar_ad_payload'];
    if (val is Map<String, dynamic>) return val;
    if (val is Map) return Map<String, dynamic>.from(val);
    return null;
  }

  Map<String, dynamic>? get detailSidebarAdSecondaryPayload {
    final val = flags['detail_sidebar_ad_secondary_payload'];
    if (val is Map<String, dynamic>) return val;
    if (val is Map) return Map<String, dynamic>.from(val);
    return null;
  }

  Map<String, dynamic>? get detailSidebarAdPayload {
    return switch (detailSidebarAdDefaultSlot) {
      'builtin' => null,
      'secondary' =>
        detailSidebarAdSecondaryPayload ?? detailSidebarAdPrimaryPayload ?? launchAdPayload,
      _ => detailSidebarAdPrimaryPayload ?? launchAdPayload,
    };
  }

  List<SocialLinkConfig> get socialLinks {
    final raw = flags['community_social_links'];
    if (raw is List && raw.isNotEmpty) {
      final parsed = <SocialLinkConfig>[];
      for (var i = 0; i < raw.length && i < 6; i++) {
        final item = raw[i];
        if (item is Map) {
          parsed.add(
            SocialLinkConfig.fromJson(Map<String, dynamic>.from(item), i),
          );
        }
      }
      if (parsed.isNotEmpty) return parsed;
    }
    return SocialLinkConfig.defaults;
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
