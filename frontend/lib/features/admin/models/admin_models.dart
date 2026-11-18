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

class AdminAnalyticsOverviewModel {
  final AdminDashboardModel stats;
  final List<AdminBreakdownModel> formatBreakdown;
  final List<AdminBreakdownModel> topGenres;
  final List<ZeroResultQueryModel> zeroResultSearches;

  const AdminAnalyticsOverviewModel({
    required this.stats,
    required this.formatBreakdown,
    required this.topGenres,
    required this.zeroResultSearches,
  });

  factory AdminAnalyticsOverviewModel.fromJson(Map<String, dynamic> json) {
    return AdminAnalyticsOverviewModel(
      stats: AdminDashboardModel.fromJson(json['stats'] as Map<String, dynamic>),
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

