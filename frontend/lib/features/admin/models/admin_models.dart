import 'package:anitrack/shared/models/anime_model.dart';

class AdminDashboardModel {
  final int totalAnime;
  final int customAnime;
  final int totalUsers;
  final String? lastSyncAt;
  final String lastSyncStatus;
  final Map<String, String> apiHealth;
  final int activeUsers;
  final int totalWatchlistItems;
  final int totalRatings;
  final int missingCoverCount;
  final int missingBannerCount;
  final int totalEpisodesCount;
  final int curationsCount;
  final double catalogCompletenessPct;
  final double cacheHitRatioPct;
  final int inFlightRequests;

  const AdminDashboardModel({
    required this.totalAnime,
    required this.customAnime,
    required this.totalUsers,
    this.lastSyncAt,
    required this.lastSyncStatus,
    required this.apiHealth,
    this.activeUsers = 0,
    this.totalWatchlistItems = 0,
    this.totalRatings = 0,
    this.missingCoverCount = 0,
    this.missingBannerCount = 0,
    this.totalEpisodesCount = 0,
    this.curationsCount = 0,
    this.catalogCompletenessPct = 100.0,
    this.cacheHitRatioPct = 100.0,
    this.inFlightRequests = 0,
  });

  factory AdminDashboardModel.fromJson(Map<String, dynamic> json) {
    final rawHealth = (json['api_health'] as Map<String, dynamic>?) ?? {};
    final health = rawHealth.map((k, v) => MapEntry(k, v.toString()));

    return AdminDashboardModel(
      totalAnime: json['total_anime'] as int? ?? 0,
      customAnime: json['custom_anime'] as int? ?? 0,
      totalUsers: json['total_users'] as int? ?? 0,
      lastSyncAt: json['last_sync_at'] as String?,
      lastSyncStatus: (json['last_sync_status'] as String?) ?? 'IDLE',
      apiHealth: health,
      activeUsers: json['active_users'] as int? ?? 0,
      totalWatchlistItems: json['total_watchlist_items'] as int? ?? 0,
      totalRatings: json['total_ratings'] as int? ?? 0,
      missingCoverCount: json['missing_cover_count'] as int? ?? 0,
      missingBannerCount: json['missing_banner_count'] as int? ?? 0,
      totalEpisodesCount: json['total_episodes_count'] as int? ?? 0,
      curationsCount: json['curations_count'] as int? ?? 0,
      catalogCompletenessPct: (json['catalog_completeness_pct'] as num?)?.toDouble() ?? 100.0,
      cacheHitRatioPct: (json['cache_hit_ratio_pct'] as num?)?.toDouble() ?? 100.0,
      inFlightRequests: (json['in_flight_requests'] as num?)?.toInt() ?? 0,
    );
  }
}

class ZeroResultQueryModel {
  final String query;
  final int hits;
  final String lastSearchedAt;

  const ZeroResultQueryModel({
    required this.query,
    required this.hits,
    required this.lastSearchedAt,
  });

  factory ZeroResultQueryModel.fromJson(Map<String, dynamic> json) {
    return ZeroResultQueryModel(
      query: json['query'] as String? ?? '',
      hits: json['hits'] as int? ?? 0,
      lastSearchedAt: json['last_searched_at'] as String? ?? '',
    );
  }
}

class AdminBreakdownModel {
  final String name;
  final int count;

  const AdminBreakdownModel({required this.name, required this.count});

  factory AdminBreakdownModel.fromJson(Map<String, dynamic> json) {
    return AdminBreakdownModel(
      name: json['name'] as String? ?? 'Unknown',
      count: json['count'] as int? ?? 0,
    );
  }
}

class AdminTimeSeriesPointModel {
  final String label;
  final int value;

  const AdminTimeSeriesPointModel({
    required this.label,
    required this.value,
  });

  factory AdminTimeSeriesPointModel.fromJson(Map<String, dynamic> json) {
    return AdminTimeSeriesPointModel(
      label: json['label'] as String? ?? '',
      value: (json['value'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminAnalyticsOverviewModel {
  final AdminDashboardModel stats;
  final List<AdminTimeSeriesPointModel> dailySignups;
  final List<AdminTimeSeriesPointModel> dailyRatings;
  final List<AdminBreakdownModel> formatBreakdown;
  final List<AdminBreakdownModel> topGenres;
  final List<ZeroResultQueryModel> zeroResultSearches;

  const AdminAnalyticsOverviewModel({
    required this.stats,
    this.dailySignups = const [],
    this.dailyRatings = const [],
    required this.formatBreakdown,
    required this.topGenres,
    required this.zeroResultSearches,
  });

  factory AdminAnalyticsOverviewModel.fromJson(Map<String, dynamic> json) {
    return AdminAnalyticsOverviewModel(
      stats: AdminDashboardModel.fromJson(json['stats'] as Map<String, dynamic>),
      dailySignups: (json['daily_signups'] as List<dynamic>? ?? [])
          .map((e) => AdminTimeSeriesPointModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      dailyRatings: (json['daily_ratings'] as List<dynamic>? ?? [])
          .map((e) => AdminTimeSeriesPointModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      formatBreakdown: (json['format_breakdown'] as List<dynamic>? ?? [])
          .map((e) => AdminBreakdownModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      topGenres: (json['top_genres'] as List<dynamic>? ?? [])
          .map((e) => AdminBreakdownModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      zeroResultSearches: (json['zero_result_searches'] as List<dynamic>? ?? [])
          .map((e) => ZeroResultQueryModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AdminAnimeRowModel {
  final int id;
  final int? anilistId;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImageLarge;
  final String? bannerImage;
  final String? status;
  final String? format;
  final int? episodes;
  final int? seasonYear;
  final double? avgScore;
  final String source;
  final bool isCustom;
  final List<String> genres;

  const AdminAnimeRowModel({
    required this.id,
    this.anilistId,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImageLarge,
    this.bannerImage,
    this.status,
    this.format,
    this.episodes,
    this.seasonYear,
    this.avgScore,
    required this.source,
    required this.isCustom,
    this.genres = const [],
  });

  String get displayTitle => titleEnglish?.isNotEmpty == true ? titleEnglish! : titleRomaji;

  factory AdminAnimeRowModel.fromJson(Map<String, dynamic> json) {
    return AdminAnimeRowModel(
      id: json['id'] as int,
      anilistId: json['anilist_id'] as int?,
      titleRomaji: json['title_romaji'] as String? ?? 'Untitled',
      titleEnglish: json['title_english'] as String?,
      coverImageLarge: resolveMediaUrl(json['cover_image_large']),
      bannerImage: resolveMediaUrl(json['banner_image']),
      status: json['status'] as String?,
      format: json['format'] as String?,
      episodes: json['episodes'] as int?,
      seasonYear: json['season_year'] as int?,
      avgScore: (json['avg_score'] as num?)?.toDouble(),
      source: json['source'] as String? ?? 'anilist',
      isCustom: json['is_custom'] as bool? ?? false,
      genres: (json['genres'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
    );
  }
}

class AdminAnimePaginationModel {
  final List<AdminAnimeRowModel> items;
  final int total;
  final int page;
  final int totalPages;

  const AdminAnimePaginationModel({
    required this.items,
    required this.total,
    required this.page,
    required this.totalPages,
  });

  factory AdminAnimePaginationModel.fromJson(Map<String, dynamic> json) {
    return AdminAnimePaginationModel(
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => AdminAnimeRowModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: json['total'] as int? ?? 0,
      page: json['page'] as int? ?? 1,
      totalPages: json['total_pages'] as int? ?? 1,
    );
  }
}

class EditorialCurationModel {
  final int id;
  final String surface;
  final String slotKey;
  final int animeId;
  final String animeTitle;
  final String? animeCover;
  final int priority;
  final String? customTitle;
  final String? customSubtitle;

  const EditorialCurationModel({
    required this.id,
    required this.surface,
    required this.slotKey,
    required this.animeId,
    required this.animeTitle,
    this.animeCover,
    required this.priority,
    this.customTitle,
    this.customSubtitle,
  });

  factory EditorialCurationModel.fromJson(Map<String, dynamic> json) {
    return EditorialCurationModel(
      id: json['id'] as int,
      surface: json['surface'] as String? ?? 'hero',
      slotKey: json['slot_key'] as String? ?? '',
      animeId: json['anime_id'] as int,
      animeTitle: json['anime_title'] as String? ?? '',
      animeCover: json['anime_cover'] as String?,
      priority: json['priority'] as int? ?? 0,
      customTitle: json['custom_title'] as String?,
      customSubtitle: json['custom_subtitle'] as String?,
    );
  }
}

class AdminPermissionMetaModel {
  final String key;
  final String label;
  final String description;

  const AdminPermissionMetaModel({
    required this.key,
    required this.label,
    required this.description,
  });

  factory AdminPermissionMetaModel.fromJson(Map<String, dynamic> json) {
    return AdminPermissionMetaModel(
      key: json['key'] as String? ?? '',
      label: json['label'] as String? ?? '',
      description: json['description'] as String? ?? '',
    );
  }
}

class AdminPermissionsCatalogModel {
  final List<AdminPermissionMetaModel> permissions;
  final Map<String, List<String>> roleDefaults;

  const AdminPermissionsCatalogModel({
    required this.permissions,
    required this.roleDefaults,
  });

  factory AdminPermissionsCatalogModel.fromJson(Map<String, dynamic> json) {
    final rawDefaults = json['role_defaults'] as Map<String, dynamic>? ?? {};
    return AdminPermissionsCatalogModel(
      permissions: (json['permissions'] as List<dynamic>? ?? [])
          .map((e) => AdminPermissionMetaModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      roleDefaults: rawDefaults.map(
        (k, v) => MapEntry(k, (v as List<dynamic>? ?? []).map((x) => x.toString()).toList()),
      ),
    );
  }
}

class AdminUserItemModel {
  final int id;
  final String email;
  final String username;
  final String role;
  final bool isActive;
  final bool isVerified;
  final List<String> permissions;
  final bool hasCustomPermissions;
  final int watchlistCount;
  final int ratingsCount;
  final String? countryCode;

  const AdminUserItemModel({
    required this.id,
    required this.email,
    required this.username,
    required this.role,
    required this.isActive,
    this.isVerified = true,
    this.permissions = const [],
    this.hasCustomPermissions = false,
    required this.watchlistCount,
    required this.ratingsCount,
    this.countryCode,
  });

  factory AdminUserItemModel.fromJson(Map<String, dynamic> json) {
    return AdminUserItemModel(
      id: json['id'] as int,
      email: json['email'] as String,
      username: json['username'] as String,
      role: json['role'] as String? ?? 'user',
      isActive: json['is_active'] as bool? ?? true,
      isVerified: json['is_verified'] as bool? ?? true,
      permissions: (json['permissions'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      hasCustomPermissions: json['has_custom_permissions'] as bool? ?? false,
      watchlistCount: json['watchlist_count'] as int? ?? 0,
      ratingsCount: json['ratings_count'] as int? ?? 0,
      countryCode: json['country_code'] as String?,
    );
  }
}

class AdminRatingItemModel {
  final int id;
  final String username;
  final int animeId;
  final String animeTitle;
  final double rating;
  final String createdAt;

  const AdminRatingItemModel({
    required this.id,
    required this.username,
    required this.animeId,
    required this.animeTitle,
    required this.rating,
    required this.createdAt,
  });

  factory AdminRatingItemModel.fromJson(Map<String, dynamic> json) {
    return AdminRatingItemModel(
      id: json['id'] as int,
      username: json['username'] as String? ?? 'unknown',
      animeId: json['anime_id'] as int,
      animeTitle: json['anime_title'] as String? ?? '',
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class AdminAuditLogModel {
  final int id;
  final String actorUsername;
  final String action;
  final String targetType;
  final String? targetId;
  final String summary;
  final String createdAt;

  const AdminAuditLogModel({
    required this.id,
    required this.actorUsername,
    required this.action,
    required this.targetType,
    this.targetId,
    required this.summary,
    required this.createdAt,
  });

  factory AdminAuditLogModel.fromJson(Map<String, dynamic> json) {
    return AdminAuditLogModel(
      id: json['id'] as int,
      actorUsername: json['actor_username'] as String? ?? 'system',
      action: json['action'] as String? ?? '',
      targetType: json['target_type'] as String? ?? '',
      targetId: json['target_id'] as String?,
      summary: json['summary'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class SystemSettingModel {
  final String key;
  final dynamic value;
  final String? description;
  final String category;

  const SystemSettingModel({
    required this.key,
    required this.value,
    this.description,
    this.category = 'core',
  });

  factory SystemSettingModel.fromJson(Map<String, dynamic> json) {
    return SystemSettingModel(
      key: json['key'] as String,
      value: json['value'],
      description: json['description'] as String?,
      category: json['category'] as String? ?? 'core',
    );
  }
}

class SyncLogItemModel {
  final int id;
  final String jobName;
  final String status;
  final int itemsSynced;
  final String? errorMsg;
  final String startedAt;
  final String? completedAt;

  const SyncLogItemModel({
    required this.id,
    required this.jobName,
    required this.status,
    required this.itemsSynced,
    this.errorMsg,
    required this.startedAt,
    this.completedAt,
  });

  factory SyncLogItemModel.fromJson(Map<String, dynamic> json) {
    return SyncLogItemModel(
      id: json['id'] as int,
      jobName: json['job_name'] as String,
      status: json['status'] as String,
      itemsSynced: json['items_synced'] as int? ?? 0,
      errorMsg: json['error_msg'] as String?,
      startedAt: json['started_at'] as String,
      completedAt: json['completed_at'] as String?,
    );
  }
}

class BehaviorFunnelStepModel {
  final String step;
  final int count;
  final double conversionPercent;

  const BehaviorFunnelStepModel({
    required this.step,
    required this.count,
    required this.conversionPercent,
  });

  factory BehaviorFunnelStepModel.fromJson(Map<String, dynamic> json) {
    return BehaviorFunnelStepModel(
      step: json['step'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      conversionPercent: (json['conversion_percent'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DeviceBreakdownModel {
  final String deviceClass;
  final int events;
  final int errors;
  final double avgDwellSeconds;

  const DeviceBreakdownModel({
    required this.deviceClass,
    required this.events,
    required this.errors,
    required this.avgDwellSeconds,
  });

  factory DeviceBreakdownModel.fromJson(Map<String, dynamic> json) {
    return DeviceBreakdownModel(
      deviceClass: json['device_class'] as String? ?? 'unknown',
      events: (json['events'] as num?)?.toInt() ?? 0,
      errors: (json['errors'] as num?)?.toInt() ?? 0,
      avgDwellSeconds: (json['avg_dwell_seconds'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class FeatureAdoptionModel {
  final String feature;
  final int hits;
  final int uniqueSessions;

  const FeatureAdoptionModel({
    required this.feature,
    required this.hits,
    required this.uniqueSessions,
  });

  factory FeatureAdoptionModel.fromJson(Map<String, dynamic> json) {
    return FeatureAdoptionModel(
      feature: json['feature'] as String? ?? '',
      hits: (json['hits'] as num?)?.toInt() ?? 0,
      uniqueSessions: (json['unique_sessions'] as num?)?.toInt() ?? 0,
    );
  }
}

class SearchCtrModel {
  final String query;
  final int searches;
  final int clicks;
  final double ctrPercent;
  final double? avgClickedRank;

  const SearchCtrModel({
    required this.query,
    required this.searches,
    required this.clicks,
    required this.ctrPercent,
    this.avgClickedRank,
  });

  factory SearchCtrModel.fromJson(Map<String, dynamic> json) {
    return SearchCtrModel(
      query: json['query'] as String? ?? '',
      searches: (json['searches'] as num?)?.toInt() ?? 0,
      clicks: (json['clicks'] as num?)?.toInt() ?? 0,
      ctrPercent: (json['ctr_percent'] as num?)?.toDouble() ?? 0.0,
      avgClickedRank: (json['avg_clicked_rank'] as num?)?.toDouble(),
    );
  }
}

class ActionableInsightModel {
  final String severity;
  final String category;
  final String title;
  final String detail;
  final String metricBadge;

  const ActionableInsightModel({
    required this.severity,
    required this.category,
    required this.title,
    required this.detail,
    this.metricBadge = '',
  });

  factory ActionableInsightModel.fromJson(Map<String, dynamic> json) {
    return ActionableInsightModel(
      severity: json['severity'] as String? ?? 'info',
      category: json['category'] as String? ?? '',
      title: json['title'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      metricBadge: json['metric_badge'] as String? ?? '',
    );
  }
}

class BehaviorAnalyticsSummaryModel {
  final int windowDays;
  final int totalEvents;
  final int dau;
  final int wau;
  final int activeSessions;
  final double avgSessionMinutes;
  final double recommendationCtrPercent;
  final int errorEventsCount;
  final List<BehaviorFunnelStepModel> watchlistFunnel;
  final List<BehaviorFunnelStepModel> postEditorFunnel;
  final List<DeviceBreakdownModel> deviceBreakdown;
  final List<FeatureAdoptionModel> featureAdoption;
  final List<SearchCtrModel> searchIntelligence;
  final List<ActionableInsightModel> actionableInsights;

  const BehaviorAnalyticsSummaryModel({
    this.windowDays = 30,
    this.totalEvents = 0,
    this.dau = 0,
    this.wau = 0,
    this.activeSessions = 0,
    this.avgSessionMinutes = 0.0,
    this.recommendationCtrPercent = 0.0,
    this.errorEventsCount = 0,
    this.watchlistFunnel = const [],
    this.postEditorFunnel = const [],
    this.deviceBreakdown = const [],
    this.featureAdoption = const [],
    this.searchIntelligence = const [],
    this.actionableInsights = const [],
  });

  factory BehaviorAnalyticsSummaryModel.fromJson(Map<String, dynamic> json) {
    return BehaviorAnalyticsSummaryModel(
      windowDays: (json['window_days'] as num?)?.toInt() ?? 30,
      totalEvents: (json['total_events'] as num?)?.toInt() ?? 0,
      dau: (json['dau'] as num?)?.toInt() ?? 0,
      wau: (json['wau'] as num?)?.toInt() ?? 0,
      activeSessions: (json['active_sessions'] as num?)?.toInt() ?? 0,
      avgSessionMinutes: (json['avg_session_minutes'] as num?)?.toDouble() ?? 0.0,
      recommendationCtrPercent:
          (json['recommendation_ctr_percent'] as num?)?.toDouble() ?? 0.0,
      errorEventsCount: (json['error_events_count'] as num?)?.toInt() ?? 0,
      watchlistFunnel: (json['watchlist_funnel'] as List<dynamic>? ?? [])
          .map((e) => BehaviorFunnelStepModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      postEditorFunnel: (json['post_editor_funnel'] as List<dynamic>? ?? [])
          .map((e) => BehaviorFunnelStepModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      deviceBreakdown: (json['device_breakdown'] as List<dynamic>? ?? [])
          .map((e) => DeviceBreakdownModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      featureAdoption: (json['feature_adoption'] as List<dynamic>? ?? [])
          .map((e) => FeatureAdoptionModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      searchIntelligence: (json['search_intelligence'] as List<dynamic>? ?? [])
          .map((e) => SearchCtrModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      actionableInsights: (json['actionable_insights'] as List<dynamic>? ?? [])
          .map((e) => ActionableInsightModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CreatorOpportunityModel {
  final String opportunityId;
  final String opportunityType;
  final String badgeLabel;
  final String title;
  final String hookAngle;
  final double opportunityScore;
  final int? animeId;
  final String? animeTitle;
  final String? coverImage;
  final String? bannerImage;
  final List<String> genres;
  final double? avgScore;
  final int viewVelocity7d;
  final double avgDwellSeconds;
  final int watchlistAdds7d;
  final double completionRatePercent;
  final int searchHits;
  final List<String> recommendedFormats;

  const CreatorOpportunityModel({
    required this.opportunityId,
    required this.opportunityType,
    required this.badgeLabel,
    required this.title,
    required this.hookAngle,
    required this.opportunityScore,
    this.animeId,
    this.animeTitle,
    this.coverImage,
    this.bannerImage,
    this.genres = const [],
    this.avgScore,
    this.viewVelocity7d = 0,
    this.avgDwellSeconds = 0.0,
    this.watchlistAdds7d = 0,
    this.completionRatePercent = 0.0,
    this.searchHits = 0,
    this.recommendedFormats = const [],
  });

  factory CreatorOpportunityModel.fromJson(Map<String, dynamic> json) {
    return CreatorOpportunityModel(
      opportunityId: json['opportunity_id'] as String? ?? '',
      opportunityType: json['opportunity_type'] as String? ?? 'breakout_rising',
      badgeLabel: json['badge_label'] as String? ?? '',
      title: json['title'] as String? ?? '',
      hookAngle: json['hook_angle'] as String? ?? '',
      opportunityScore: (json['opportunity_score'] as num?)?.toDouble() ?? 0.0,
      animeId: (json['anime_id'] as num?)?.toInt(),
      animeTitle: json['anime_title'] as String?,
      coverImage: resolveMediaUrl(json['cover_image']),
      bannerImage: resolveMediaUrl(json['banner_image']),
      genres: (json['genres'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      avgScore: (json['avg_score'] as num?)?.toDouble(),
      viewVelocity7d: (json['view_velocity_7d'] as num?)?.toInt() ?? 0,
      avgDwellSeconds: (json['avg_dwell_seconds'] as num?)?.toDouble() ?? 0.0,
      watchlistAdds7d: (json['watchlist_adds_7d'] as num?)?.toInt() ?? 0,
      completionRatePercent:
          (json['completion_rate_percent'] as num?)?.toDouble() ?? 0.0,
      searchHits: (json['search_hits'] as num?)?.toInt() ?? 0,
      recommendedFormats: (json['recommended_formats'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class CreatorOpportunitiesResponseModel {
  final String peakPostingWindow;
  final String audienceSummary;
  final List<CreatorOpportunityModel> opportunities;

  const CreatorOpportunitiesResponseModel({
    this.peakPostingWindow = 'Not enough activity yet',
    this.audienceSummary = '',
    this.opportunities = const [],
  });

  factory CreatorOpportunitiesResponseModel.fromJson(Map<String, dynamic> json) {
    return CreatorOpportunitiesResponseModel(
      peakPostingWindow:
          json['peak_posting_window'] as String? ?? 'Not enough activity yet',
      audienceSummary: json['audience_summary'] as String? ?? '',
      opportunities: (json['opportunities'] as List<dynamic>? ?? [])
          .map((e) => CreatorOpportunityModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class YouTubePackModel {
  final List<String> titles;
  final String thumbnailText;
  final String hook60s;
  final List<String> outlineChapters;
  final String description;
  final List<String> tags;

  const YouTubePackModel({
    this.titles = const [],
    this.thumbnailText = '',
    this.hook60s = '',
    this.outlineChapters = const [],
    this.description = '',
    this.tags = const [],
  });

  factory YouTubePackModel.fromJson(Map<String, dynamic> json) {
    return YouTubePackModel(
      titles: (json['titles'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      thumbnailText: json['thumbnail_text'] as String? ?? '',
      hook60s: json['hook_60s'] as String? ?? '',
      outlineChapters: (json['outline_chapters'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      description: json['description'] as String? ?? '',
      tags: (json['tags'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
    );
  }
}

class ShortFormScriptModel {
  final String hook3s;
  final List<String> bodyBeats;
  final String ctaOutro;
  final List<String> onScreenCaptions;
  final List<String> hashtags;

  const ShortFormScriptModel({
    this.hook3s = '',
    this.bodyBeats = const [],
    this.ctaOutro = '',
    this.onScreenCaptions = const [],
    this.hashtags = const [],
  });

  factory ShortFormScriptModel.fromJson(Map<String, dynamic> json) {
    return ShortFormScriptModel(
      hook3s: json['hook_3s'] as String? ?? '',
      bodyBeats: (json['body_beats'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      ctaOutro: json['cta_outro'] as String? ?? '',
      onScreenCaptions: (json['on_screen_captions'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      hashtags: (json['hashtags'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class SocialThreadPackModel {
  final List<String> xThread;
  final List<String> instagramCarousel;
  final String pollQuestion;
  final List<String> pollOptions;

  const SocialThreadPackModel({
    this.xThread = const [],
    this.instagramCarousel = const [],
    this.pollQuestion = '',
    this.pollOptions = const [],
  });

  factory SocialThreadPackModel.fromJson(Map<String, dynamic> json) {
    return SocialThreadPackModel(
      xThread: (json['x_thread'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      instagramCarousel: (json['instagram_carousel'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      pollQuestion: json['poll_question'] as String? ?? '',
      pollOptions: (json['poll_options'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class ContentPackModel {
  final String headline;
  final int? animeId;
  final String? animeTitle;
  final String? coverImage;
  final String? bannerImage;
  final String bestPostWindow;
  final List<String> statCallouts;
  final YouTubePackModel youtube;
  final ShortFormScriptModel shortForm;
  final SocialThreadPackModel social;
  final String anitrackPostTitle;
  final String anitrackPostBody;

  const ContentPackModel({
    required this.headline,
    this.animeId,
    this.animeTitle,
    this.coverImage,
    this.bannerImage,
    this.bestPostWindow = '',
    this.statCallouts = const [],
    required this.youtube,
    required this.shortForm,
    required this.social,
    this.anitrackPostTitle = '',
    this.anitrackPostBody = '',
  });

  factory ContentPackModel.fromJson(Map<String, dynamic> json) {
    return ContentPackModel(
      headline: json['headline'] as String? ?? '',
      animeId: (json['anime_id'] as num?)?.toInt(),
      animeTitle: json['anime_title'] as String?,
      coverImage: resolveMediaUrl(json['cover_image']),
      bannerImage: resolveMediaUrl(json['banner_image']),
      bestPostWindow: json['best_post_window'] as String? ?? '',
      statCallouts: (json['stat_callouts'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      youtube: YouTubePackModel.fromJson(
        (json['youtube'] as Map<String, dynamic>?) ?? const {},
      ),
      shortForm: ShortFormScriptModel.fromJson(
        (json['short_form'] as Map<String, dynamic>?) ?? const {},
      ),
      social: SocialThreadPackModel.fromJson(
        (json['social'] as Map<String, dynamic>?) ?? const {},
      ),
      anitrackPostTitle: json['anitrack_post_title'] as String? ?? '',
      anitrackPostBody: json['anitrack_post_body'] as String? ?? '',
    );
  }
}

class AdminHallOfFameSlotModel {
  final int rank;
  final AnimeModel? anime;
  final bool isPinned;
  final int? curationId;
  final String? customTitle;

  const AdminHallOfFameSlotModel({
    required this.rank,
    this.anime,
    required this.isPinned,
    this.curationId,
    this.customTitle,
  });

  factory AdminHallOfFameSlotModel.fromJson(Map<String, dynamic> json) {
    return AdminHallOfFameSlotModel(
      rank: json['rank'] as int? ?? 1,
      anime: json['anime'] != null ? AnimeModel.fromJson(json['anime'] as Map<String, dynamic>) : null,
      isPinned: json['is_pinned'] as bool? ?? false,
      curationId: json['curation_id'] as int?,
      customTitle: json['custom_title'] as String?,
    );
  }
}

class AdminHallOfFameResponseModel {
  final String era;
  final List<AdminHallOfFameSlotModel> slots;
  final List<String> availableEras;

  const AdminHallOfFameResponseModel({
    required this.era,
    required this.slots,
    this.availableEras = const [],
  });

  factory AdminHallOfFameResponseModel.fromJson(Map<String, dynamic> json) {
    return AdminHallOfFameResponseModel(
      era: json['era'] as String? ?? '2024',
      slots: (json['slots'] as List<dynamic>? ?? [])
          .map((e) => AdminHallOfFameSlotModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      availableEras: (json['available_eras'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class DiscoverRailConfigModel {
  final String id;
  final String title;
  final String type;
  final String? genre;
  final List<String> tags;
  final bool enabled;
  final int limit;
  final bool unlimited;
  final String? icon;

  const DiscoverRailConfigModel({
    required this.id,
    required this.title,
    this.type = 'builtin',
    this.genre,
    this.tags = const [],
    this.enabled = true,
    this.limit = 15,
    this.unlimited = false,
    this.icon,
  });

  DiscoverRailConfigModel copyWith({
    String? id,
    String? title,
    String? type,
    String? genre,
    List<String>? tags,
    bool? enabled,
    int? limit,
    bool? unlimited,
    String? icon,
  }) {
    return DiscoverRailConfigModel(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      genre: genre ?? this.genre,
      tags: tags ?? this.tags,
      enabled: enabled ?? this.enabled,
      limit: limit ?? this.limit,
      unlimited: unlimited ?? this.unlimited,
      icon: icon ?? this.icon,
    );
  }

  factory DiscoverRailConfigModel.fromJson(Map<String, dynamic> json) {
    return DiscoverRailConfigModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? 'builtin',
      genre: json['genre'] as String?,
      tags: (json['tags'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      enabled: json['enabled'] as bool? ?? true,
      limit: (json['limit'] as num?)?.toInt() ?? 15,
      unlimited: json['unlimited'] as bool? ?? false,
      icon: json['icon'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        if (genre != null) 'genre': genre,
        if (tags.isNotEmpty) 'tags': tags,
        'enabled': enabled,
        'limit': limit,
        'unlimited': unlimited,
        if (icon != null) 'icon': icon,
      };
}

class ServiceHealthSummaryModel {
  final String serviceType;
  final String label;
  final String category;
  final String channel;
  final String provider;
  final bool enabled;
  final bool configured;
  final bool running;
  final String healthState;
  final String statusReason;
  final List<String> missingConfig;
  final String? actionHint;
  final int total24h;
  final int succeeded24h;
  final int simulated24h;
  final int failed24h;
  final double successRate;
  final int? avgLatencyMs;
  final String? lastStatus;
  final String? lastCheckedAt;
  final String? lastError;

  const ServiceHealthSummaryModel({
    required this.serviceType,
    required this.label,
    required this.category,
    required this.channel,
    required this.provider,
    this.enabled = true,
    this.configured = false,
    this.running = false,
    this.healthState = 'unconfigured',
    this.statusReason = '',
    this.missingConfig = const [],
    this.actionHint,
    this.total24h = 0,
    this.succeeded24h = 0,
    this.simulated24h = 0,
    this.failed24h = 0,
    this.successRate = 0.0,
    this.avgLatencyMs,
    this.lastStatus,
    this.lastCheckedAt,
    this.lastError,
  });

  factory ServiceHealthSummaryModel.fromJson(Map<String, dynamic> json) {
    return ServiceHealthSummaryModel(
      serviceType: json['service_type'] as String? ?? '',
      label: json['label'] as String? ?? '',
      category: json['category'] as String? ?? '',
      channel: json['channel'] as String? ?? '',
      provider: json['provider'] as String? ?? '',
      enabled: json['enabled'] as bool? ?? true,
      configured: json['configured'] as bool? ?? false,
      running: json['running'] as bool? ?? false,
      healthState: json['health_state'] as String? ?? 'unconfigured',
      statusReason: json['status_reason'] as String? ?? '',
      missingConfig: (json['missing_config'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      actionHint: json['action_hint'] as String?,
      total24h: (json['total_24h'] as num?)?.toInt() ?? 0,
      succeeded24h: (json['succeeded_24h'] as num?)?.toInt() ?? 0,
      simulated24h: (json['simulated_24h'] as num?)?.toInt() ?? 0,
      failed24h: (json['failed_24h'] as num?)?.toInt() ?? 0,
      successRate: (json['success_rate'] as num?)?.toDouble() ?? 0.0,
      avgLatencyMs: (json['avg_latency_ms'] as num?)?.toInt(),
      lastStatus: json['last_status'] as String?,
      lastCheckedAt: json['last_checked_at']?.toString(),
      lastError: json['last_error'] as String?,
    );
  }
}

class ServiceVerificationOverviewModel {
  final int windowHours;
  final int totalEvents24h;
  final int totalFailures24h;
  final int healthyServices;
  final int runningServices;
  final int unconfiguredServices;
  final int failingServices;
  final int disabledServices;
  final int totalServices;
  final List<ServiceHealthSummaryModel> services;

  const ServiceVerificationOverviewModel({
    this.windowHours = 24,
    this.totalEvents24h = 0,
    this.totalFailures24h = 0,
    this.healthyServices = 0,
    this.runningServices = 0,
    this.unconfiguredServices = 0,
    this.failingServices = 0,
    this.disabledServices = 0,
    this.totalServices = 0,
    this.services = const [],
  });

  factory ServiceVerificationOverviewModel.fromJson(Map<String, dynamic> json) {
    return ServiceVerificationOverviewModel(
      windowHours: (json['window_hours'] as num?)?.toInt() ?? 24,
      totalEvents24h: (json['total_events_24h'] as num?)?.toInt() ?? 0,
      totalFailures24h: (json['total_failures_24h'] as num?)?.toInt() ?? 0,
      healthyServices: (json['healthy_services'] as num?)?.toInt() ?? 0,
      runningServices: (json['running_services'] as num?)?.toInt() ?? 0,
      unconfiguredServices: (json['unconfigured_services'] as num?)?.toInt() ?? 0,
      failingServices: (json['failing_services'] as num?)?.toInt() ?? 0,
      disabledServices: (json['disabled_services'] as num?)?.toInt() ?? 0,
      totalServices: (json['total_services'] as num?)?.toInt() ?? 0,
      services: (json['services'] as List<dynamic>? ?? [])
          .map((e) => ServiceHealthSummaryModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ServiceProbeResultModel {
  final bool success;
  final String provider;
  final int? latencyMs;
  final String message;
  final String? errorDetail;
  final Map<String, bool> checks;

  const ServiceProbeResultModel({
    required this.success,
    this.provider = '',
    this.latencyMs,
    this.message = '',
    this.errorDetail,
    this.checks = const {},
  });

  factory ServiceProbeResultModel.fromJson(Map<String, dynamic> json) {
    final rawChecks = json['checks'] as Map<String, dynamic>? ?? const {};
    return ServiceProbeResultModel(
      success: json['success'] as bool? ?? false,
      provider: json['provider'] as String? ?? '',
      latencyMs: (json['latency_ms'] as num?)?.toInt(),
      message: json['message'] as String? ?? '',
      errorDetail: json['error_detail'] as String?,
      checks: rawChecks.map((k, v) => MapEntry(k, v == true)),
    );
  }
}

class ServiceHealthCheckAllModel {
  final String? checkedAt;
  final int probedCount;
  final int failedProbes;
  final ServiceVerificationOverviewModel overview;

  const ServiceHealthCheckAllModel({
    this.checkedAt,
    this.probedCount = 0,
    this.failedProbes = 0,
    this.overview = const ServiceVerificationOverviewModel(),
  });

  factory ServiceHealthCheckAllModel.fromJson(Map<String, dynamic> json) {
    return ServiceHealthCheckAllModel(
      checkedAt: json['checked_at']?.toString(),
      probedCount: (json['probed_count'] as num?)?.toInt() ?? 0,
      failedProbes: (json['failed_probes'] as num?)?.toInt() ?? 0,
      overview: json['overview'] is Map<String, dynamic>
          ? ServiceVerificationOverviewModel.fromJson(
              json['overview'] as Map<String, dynamic>,
            )
          : const ServiceVerificationOverviewModel(),
    );
  }
}

class ServiceDeliveryLogModel {
  final int id;
  final String serviceType;
  final String operation;
  final String provider;
  final String status;
  final int? userId;
  final String? targetMasked;
  final int? latencyMs;
  final String? errorCode;
  final String? errorDetail;
  final String createdAt;

  const ServiceDeliveryLogModel({
    required this.id,
    required this.serviceType,
    required this.operation,
    required this.provider,
    required this.status,
    this.userId,
    this.targetMasked,
    this.latencyMs,
    this.errorCode,
    this.errorDetail,
    this.createdAt = '',
  });

  factory ServiceDeliveryLogModel.fromJson(Map<String, dynamic> json) {
    return ServiceDeliveryLogModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      serviceType: json['service_type'] as String? ?? '',
      operation: json['operation'] as String? ?? '',
      provider: json['provider'] as String? ?? '',
      status: json['status'] as String? ?? '',
      userId: (json['user_id'] as num?)?.toInt(),
      targetMasked: json['target_masked'] as String?,
      latencyMs: (json['latency_ms'] as num?)?.toInt(),
      errorCode: json['error_code'] as String?,
      errorDetail: json['error_detail'] as String?,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class ServiceDeliveryLogPageModel {
  final List<ServiceDeliveryLogModel> items;
  final int total;
  final int page;
  final int totalPages;

  const ServiceDeliveryLogPageModel({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.totalPages = 1,
  });

  factory ServiceDeliveryLogPageModel.fromJson(Map<String, dynamic> json) {
    return ServiceDeliveryLogPageModel(
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => ServiceDeliveryLogModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      totalPages: (json['total_pages'] as num?)?.toInt() ?? 1,
    );
  }
}

class AdminUserReportModel {
  final int id;
  final String ticketId;
  final String category;
  final String severity;
  final String status;
  final String title;
  final String description;
  final String platform;
  final String appVersion;
  final String? reporterEmail;
  final String? adminNotes;
  final String? resolutionSummary;
  final String createdAt;

  const AdminUserReportModel({
    required this.id,
    required this.ticketId,
    required this.category,
    required this.severity,
    required this.status,
    required this.title,
    this.description = '',
    this.platform = 'unknown',
    this.appVersion = '',
    this.reporterEmail,
    this.adminNotes,
    this.resolutionSummary,
    this.createdAt = '',
  });

  factory AdminUserReportModel.fromJson(Map<String, dynamic> json) {
    return AdminUserReportModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      ticketId: json['ticket_id'] as String? ?? '',
      category: json['category'] as String? ?? '',
      severity: json['severity'] as String? ?? 'medium',
      status: json['status'] as String? ?? 'open',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      platform: json['platform'] as String? ?? 'unknown',
      appVersion: json['app_version'] as String? ?? '',
      reporterEmail: json['reporter_email'] as String?,
      adminNotes: json['admin_notes'] as String?,
      resolutionSummary: json['resolution_summary'] as String?,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class AdminUserReportPageModel {
  final List<AdminUserReportModel> items;
  final int total;
  final int openCount;
  final int investigatingCount;
  final int resolvedCount;

  const AdminUserReportPageModel({
    this.items = const [],
    this.total = 0,
    this.openCount = 0,
    this.investigatingCount = 0,
    this.resolvedCount = 0,
  });

  factory AdminUserReportPageModel.fromJson(Map<String, dynamic> json) {
    return AdminUserReportPageModel(
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => AdminUserReportModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      openCount: (json['open_count'] as num?)?.toInt() ?? 0,
      investigatingCount: (json['investigating_count'] as num?)?.toInt() ?? 0,
      resolvedCount: (json['resolved_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminCommunityPostModel {
  final int id;
  final String? title;
  final String excerpt;
  final String postType;
  final String status;
  final String categoryTag;
  final bool isPinned;
  final int likesCount;
  final int commentsCount;
  final String authorUsername;
  final String authorRole;
  final String createdAt;

  const AdminCommunityPostModel({
    required this.id,
    this.title,
    this.excerpt = '',
    this.postType = 'news',
    this.status = 'published',
    this.categoryTag = 'general',
    this.isPinned = false,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.authorUsername = 'system',
    this.authorRole = 'user',
    this.createdAt = '',
  });

  factory AdminCommunityPostModel.fromJson(Map<String, dynamic> json) {
    final author = json['author'] as Map<String, dynamic>?;
    return AdminCommunityPostModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String?,
      excerpt: json['excerpt'] as String? ?? '',
      postType: json['post_type'] as String? ?? 'news',
      status: json['status'] as String? ?? 'published',
      categoryTag: (json['category_tag'] as String?) ?? 'general',
      isPinned: json['is_pinned'] as bool? ?? false,
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      authorUsername: author?['username'] as String? ??
          json['author_username'] as String? ??
          'system',
      authorRole: author?['role'] as String? ??
          json['author_role'] as String? ??
          'user',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class AdminCommunityPostPageModel {
  final List<AdminCommunityPostModel> items;
  final int total;
  final int page;
  final int totalPages;

  const AdminCommunityPostPageModel({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.totalPages = 1,
  });

  factory AdminCommunityPostPageModel.fromJson(Map<String, dynamic> json) {
    return AdminCommunityPostPageModel(
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => AdminCommunityPostModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      totalPages: (json['total_pages'] as num?)?.toInt() ?? 1,
    );
  }
}

class AdminSourceHealthModel {
  final String name;
  final String label;
  final String status;
  final bool isOpen;
  final double recentSuccessRate;
  final int recentTotalCalls;
  final int recentErrorCount;
  final double? avgLatencyMs;

  const AdminSourceHealthModel({
    required this.name,
    required this.label,
    required this.status,
    this.isOpen = false,
    this.recentSuccessRate = 100.0,
    this.recentTotalCalls = 0,
    this.recentErrorCount = 0,
    this.avgLatencyMs,
  });

  factory AdminSourceHealthModel.fromJson(Map<String, dynamic> json) {
    return AdminSourceHealthModel(
      name: json['name'] as String? ?? '',
      label: json['label'] as String? ?? '',
      status: json['status'] as String? ?? 'CLOSED',
      isOpen: json['is_open'] as bool? ?? false,
      recentSuccessRate: (json['recent_success_rate'] as num?)?.toDouble() ?? 100.0,
      recentTotalCalls: (json['recent_total_calls'] as num?)?.toInt() ?? 0,
      recentErrorCount: (json['recent_error_count'] as num?)?.toInt() ?? 0,
      avgLatencyMs: (json['avg_latency_ms'] as num?)?.toDouble(),
    );
  }
}

class AdminSourceLogModel {
  final int id;
  final String source;
  final String action;
  final String? itemIdentifier;
  final String status;
  final double? latencyMs;

  const AdminSourceLogModel({
    required this.id,
    required this.source,
    required this.action,
    this.itemIdentifier,
    required this.status,
    this.latencyMs,
  });

  factory AdminSourceLogModel.fromJson(Map<String, dynamic> json) {
    return AdminSourceLogModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      source: json['source'] as String? ?? '',
      action: json['action'] as String? ?? '',
      itemIdentifier: json['item_identifier'] as String?,
      status: json['status'] as String? ?? 'SUCCESS',
      latencyMs: (json['latency_ms'] as num?)?.toDouble(),
    );
  }
}

class AdminBackupSnapshotModel {
  final String filename;
  final double sizeMb;
  final String createdAt;
  final String? integrity;

  const AdminBackupSnapshotModel({
    required this.filename,
    this.sizeMb = 0.0,
    this.createdAt = '',
    this.integrity,
  });

  factory AdminBackupSnapshotModel.fromJson(Map<String, dynamic> json) {
    return AdminBackupSnapshotModel(
      filename: json['filename'] as String? ?? '',
      sizeMb: (json['size_mb'] as num?)?.toDouble() ?? 0.0,
      createdAt: json['created_at']?.toString() ?? '',
      integrity: json['integrity'] as String?,
    );
  }
}

class ApiEndpointMetricModel {
  final String endpoint;
  final String method;
  final String domain;
  final String healthStatus;
  final int totalCalls24h;
  final double p95LatencyMs;
  final double p99LatencyMs;
  final double errorRate;

  const ApiEndpointMetricModel({
    required this.endpoint,
    required this.method,
    required this.domain,
    required this.healthStatus,
    this.totalCalls24h = 0,
    this.p95LatencyMs = 0.0,
    this.p99LatencyMs = 0.0,
    this.errorRate = 0.0,
  });

  factory ApiEndpointMetricModel.fromJson(Map<String, dynamic> json) {
    return ApiEndpointMetricModel(
      endpoint: json['endpoint'] as String? ?? '',
      method: json['method'] as String? ?? 'GET',
      domain: json['domain'] as String? ?? '',
      healthStatus: json['health_status'] as String? ?? 'healthy',
      totalCalls24h: (json['total_calls_24h'] as num?)?.toInt() ?? 0,
      p95LatencyMs: (json['p95_latency_ms'] as num?)?.toDouble() ?? 0.0,
      p99LatencyMs: (json['p99_latency_ms'] as num?)?.toDouble() ?? 0.0,
      errorRate: (json['error_rate'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ApiEndpointCatalogModel {
  final List<ApiEndpointMetricModel> endpoints;
  final int totalEndpoints;
  final int healthyEndpoints;
  final double avgSystemLatencyMs;
  final int totalQueries24h;

  const ApiEndpointCatalogModel({
    this.endpoints = const [],
    this.totalEndpoints = 0,
    this.healthyEndpoints = 0,
    this.avgSystemLatencyMs = 0.0,
    this.totalQueries24h = 0,
  });

  factory ApiEndpointCatalogModel.fromJson(Map<String, dynamic> json) {
    return ApiEndpointCatalogModel(
      endpoints: (json['endpoints'] as List<dynamic>? ?? [])
          .map((e) => ApiEndpointMetricModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalEndpoints: (json['total_endpoints'] as num?)?.toInt() ?? 0,
      healthyEndpoints: (json['healthy_endpoints'] as num?)?.toInt() ?? 0,
      avgSystemLatencyMs:
          (json['avg_system_latency_ms'] as num?)?.toDouble() ?? 0.0,
      totalQueries24h: (json['total_queries_24h'] as num?)?.toInt() ?? 0,
    );
  }
}

class ApiQueryLogModel {
  final String id;
  final String method;
  final String path;
  final int statusCode;
  final double latencyMs;
  final String clientIp;
  final String actor;
  final String dataSource;
  final bool isThreat;
  final String? threatType;

  const ApiQueryLogModel({
    required this.id,
    required this.method,
    required this.path,
    required this.statusCode,
    required this.latencyMs,
    required this.clientIp,
    this.actor = 'anon',
    this.dataSource = 'db',
    this.isThreat = false,
    this.threatType,
  });

  factory ApiQueryLogModel.fromJson(Map<String, dynamic> json) {
    return ApiQueryLogModel(
      id: json['id']?.toString() ?? '',
      method: json['method'] as String? ?? 'GET',
      path: json['path'] as String? ?? '',
      statusCode: (json['status_code'] as num?)?.toInt() ?? 200,
      latencyMs: (json['latency_ms'] as num?)?.toDouble() ?? 0.0,
      clientIp: json['client_ip'] as String? ?? '',
      actor: json['actor'] as String? ?? 'anon',
      dataSource: json['data_source'] as String? ?? 'db',
      isThreat: json['is_threat'] as bool? ?? false,
      threatType: json['threat_type'] as String?,
    );
  }
}

class AttackFlowStageModel {
  final int stageNumber;
  final String title;
  final String status;
  final String detail;

  const AttackFlowStageModel({
    required this.stageNumber,
    required this.title,
    required this.status,
    required this.detail,
  });

  factory AttackFlowStageModel.fromJson(Map<String, dynamic> json) {
    return AttackFlowStageModel(
      stageNumber: (json['stage_number'] as num?)?.toInt() ?? 1,
      title: json['title'] as String? ?? '',
      status: json['status'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
    );
  }
}

class SecurityIncidentModel {
  final String id;
  final String title;
  final String severity;
  final String threatType;
  final String sourceIp;
  final String targetEndpoint;
  final String status;
  final String summary;
  final bool isQuarantined;
  final List<AttackFlowStageModel> attackFlow;

  const SecurityIncidentModel({
    required this.id,
    required this.title,
    required this.severity,
    required this.threatType,
    required this.sourceIp,
    required this.targetEndpoint,
    required this.status,
    required this.summary,
    this.isQuarantined = false,
    this.attackFlow = const [],
  });

  factory SecurityIncidentModel.fromJson(Map<String, dynamic> json) {
    return SecurityIncidentModel(
      id: json['id']?.toString() ?? '',
      title: json['title'] as String? ?? '',
      severity: json['severity'] as String? ?? 'medium',
      threatType: json['threat_type'] as String? ?? '',
      sourceIp: json['source_ip'] as String? ?? '',
      targetEndpoint: json['target_endpoint'] as String? ?? '',
      status: json['status'] as String? ?? 'open',
      summary: json['summary'] as String? ?? '',
      isQuarantined: json['is_quarantined'] as bool? ?? false,
      attackFlow: (json['attack_flow'] as List<dynamic>? ?? [])
          .map((e) => AttackFlowStageModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SecurityIncidentPageModel {
  final List<SecurityIncidentModel> incidents;
  final int total;
  final int criticalCount;
  final int highCount;
  final int quarantinedIpsCount;

  const SecurityIncidentPageModel({
    this.incidents = const [],
    this.total = 0,
    this.criticalCount = 0,
    this.highCount = 0,
    this.quarantinedIpsCount = 0,
  });

  factory SecurityIncidentPageModel.fromJson(Map<String, dynamic> json) {
    return SecurityIncidentPageModel(
      incidents: (json['incidents'] as List<dynamic>? ?? [])
          .map((e) => SecurityIncidentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      criticalCount: (json['critical_count'] as num?)?.toInt() ?? 0,
      highCount: (json['high_count'] as num?)?.toInt() ?? 0,
      quarantinedIpsCount:
          (json['quarantined_ips_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class ThreatActorModel {
  final String ip;
  final String organization;
  final String countryCode;
  final String infrastructureType;
  final int threatScore;
  final String riskLevel;
  final int totalIncidents;
  final int totalQueries;
  final bool isQuarantined;

  const ThreatActorModel({
    required this.ip,
    this.organization = '',
    this.countryCode = '',
    this.infrastructureType = '',
    this.threatScore = 0,
    this.riskLevel = 'low',
    this.totalIncidents = 0,
    this.totalQueries = 0,
    this.isQuarantined = false,
  });

  factory ThreatActorModel.fromJson(Map<String, dynamic> json) {
    return ThreatActorModel(
      ip: json['ip'] as String? ?? '',
      organization: json['organization'] as String? ?? '',
      countryCode: json['country_code'] as String? ?? '',
      infrastructureType: json['infrastructure_type'] as String? ?? '',
      threatScore: (json['threat_score'] as num?)?.toInt() ?? 0,
      riskLevel: json['risk_level'] as String? ?? 'low',
      totalIncidents: (json['total_incidents'] as num?)?.toInt() ?? 0,
      totalQueries: (json['total_queries'] as num?)?.toInt() ?? 0,
      isQuarantined: json['is_quarantined'] as bool? ?? false,
    );
  }
}

class ServerLogItemModel {
  final String id;
  final String timestamp;
  final String level;
  final String logger;
  final String message;
  final String? traceback;

  const ServerLogItemModel({
    required this.id,
    required this.timestamp,
    required this.level,
    required this.logger,
    required this.message,
    this.traceback,
  });

  factory ServerLogItemModel.fromJson(Map<String, dynamic> json) {
    return ServerLogItemModel(
      id: json['id']?.toString() ?? '',
      timestamp: json['timestamp'] as String? ?? '',
      level: json['level'] as String? ?? 'INFO',
      logger: json['logger'] as String? ?? '',
      message: json['message'] as String? ?? '',
      traceback: json['traceback'] as String?,
    );
  }
}

class AdminUserBehaviorInsightsModel {
  final int? userId;
  final String? username;
  final String? email;
  final String lifecycleTier;
  final int totalEvents;
  final double totalDwellMinutes;
  final String peakWindowLabel;
  final String preferredDevice;
  final List<AdminBreakdownModel> topGenres;
  final Map<String, double> axisScores;

  const AdminUserBehaviorInsightsModel({
    this.userId,
    this.username,
    this.email,
    this.lifecycleTier = 'new',
    this.totalEvents = 0,
    this.totalDwellMinutes = 0.0,
    this.peakWindowLabel = 'Unknown',
    this.preferredDevice = 'unknown',
    this.topGenres = const [],
    this.axisScores = const {},
  });

  factory AdminUserBehaviorInsightsModel.fromJson(Map<String, dynamic> json) {
    final rawGenres = json['top_genres'] as List<dynamic>? ?? [];
    final parsedGenres = rawGenres.map((e) {
      final m = e as Map<String, dynamic>;
      return AdminBreakdownModel(
        name: m['name'] as String? ?? 'Unknown',
        count: (m['count'] as num?)?.toInt() ??
            (m['score'] as num?)?.round() ??
            0,
      );
    }).toList();
    final rawAxis = json['axis_scores'] as Map<String, dynamic>? ?? const {};
    return AdminUserBehaviorInsightsModel(
      userId: (json['user_id'] as num?)?.toInt(),
      username: json['username'] as String?,
      email: json['email'] as String?,
      lifecycleTier: json['lifecycle_tier'] as String? ?? 'new',
      totalEvents: (json['total_events'] as num?)?.toInt() ?? 0,
      totalDwellMinutes:
          (json['total_dwell_minutes'] as num?)?.toDouble() ?? 0.0,
      peakWindowLabel: json['peak_window_label'] as String? ?? 'Unknown',
      preferredDevice: json['preferred_device'] as String? ?? 'unknown',
      topGenres: parsedGenres,
      axisScores: rawAxis.map((k, v) => MapEntry(k, (v as num).toDouble())),
    );
  }
}

class UserAnalyticsOverviewModel {
  final int dau;
  final int wau;
  final int mau;
  final double dauGrowthPct;
  final int newUsersPeriod;
  final int returningUsersPeriod;
  final double avgSessionDurationSec;
  final int totalUsers;

  const UserAnalyticsOverviewModel({
    this.dau = 0,
    this.wau = 0,
    this.mau = 0,
    this.dauGrowthPct = 0.0,
    this.newUsersPeriod = 0,
    this.returningUsersPeriod = 0,
    this.avgSessionDurationSec = 0.0,
    this.totalUsers = 0,
  });

  factory UserAnalyticsOverviewModel.fromJson(Map<String, dynamic> json) {
    return UserAnalyticsOverviewModel(
      dau: (json['dau'] as num?)?.toInt() ?? 0,
      wau: (json['wau'] as num?)?.toInt() ?? 0,
      mau: (json['mau'] as num?)?.toInt() ?? 0,
      dauGrowthPct: (json['dau_growth_pct'] as num?)?.toDouble() ?? 0.0,
      newUsersPeriod: (json['new_users_period'] as num?)?.toInt() ?? 0,
      returningUsersPeriod:
          (json['returning_users_period'] as num?)?.toInt() ?? 0,
      avgSessionDurationSec:
          (json['avg_session_duration_sec'] as num?)?.toDouble() ?? 0.0,
      totalUsers: (json['total_users'] as num?)?.toInt() ?? 0,
    );
  }
}

class AutomatedInsightItemModel {
  final String severity;
  final String category;
  final String title;
  final String summary;
  final String recommendation;
  final String evidenceMetric;

  const AutomatedInsightItemModel({
    this.severity = 'info',
    this.category = 'general',
    required this.title,
    this.summary = '',
    this.recommendation = '',
    this.evidenceMetric = '',
  });

  factory AutomatedInsightItemModel.fromJson(Map<String, dynamic> json) {
    return AutomatedInsightItemModel(
      severity: json['severity'] as String? ?? 'info',
      category: json['category'] as String? ?? 'general',
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ??
          json['detail'] as String? ??
          '',
      recommendation: json['recommendation'] as String? ?? '',
      evidenceMetric: json['evidence_metric'] as String? ??
          json['metric_badge'] as String? ??
          '',
    );
  }
}

class AdminTournamentCompetitorModel {
  final int animeId;
  final String title;
  final String? coverImage;
  final int seed;
  final int votes;

  int get id => animeId;

  const AdminTournamentCompetitorModel({
    required this.animeId,
    required this.title,
    this.coverImage,
    required this.seed,
    this.votes = 0,
  });

  factory AdminTournamentCompetitorModel.fromJson(Map<String, dynamic> json) {
    return AdminTournamentCompetitorModel(
      animeId: (json['anime_id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      coverImage: json['cover_image'] as String?,
      seed: (json['seed'] as num?)?.toInt() ?? 1,
      votes: (json['votes'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminTournamentModel {
  final String id;
  final String title;
  final String season;
  final int year;
  final String status;
  final int totalVotes;
  final List<AdminTournamentCompetitorModel> competitors;

  const AdminTournamentModel({
    required this.id,
    required this.title,
    required this.season,
    required this.year,
    required this.status,
    this.totalVotes = 0,
    this.competitors = const [],
  });

  factory AdminTournamentModel.fromJson(Map<String, dynamic> json) {
    return AdminTournamentModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      season: json['season'] as String? ?? 'FALL',
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      status: json['status'] as String? ?? 'active',
      totalVotes: (json['total_votes'] as num?)?.toInt() ?? 0,
      competitors: (json['competitors'] as List<dynamic>? ?? [])
          .map((e) => AdminTournamentCompetitorModel.fromJson(
              e as Map<String, dynamic>))
          .toList(),
    );
  }
}

