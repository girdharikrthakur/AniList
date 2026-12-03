import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/models/auth_security_config_model.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';

final adminDashboardProvider = FutureProvider<AdminDashboardModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/dashboard');
  return AdminDashboardModel.fromJson(res.data as Map<String, dynamic>);
});

final adminAnalyticsProvider = FutureProvider<AdminAnalyticsOverviewModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/analytics/overview');
  return AdminAnalyticsOverviewModel.fromJson(res.data as Map<String, dynamic>);
});

final adminBehaviorAnalyticsProvider = FutureProvider<BehaviorAnalyticsSummaryModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/analytics/behavior', queryParameters: {'days': 30});
  return BehaviorAnalyticsSummaryModel.fromJson(res.data as Map<String, dynamic>);
});

final creatorOpportunitiesProvider = FutureProvider<CreatorOpportunitiesResponseModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/analytics/creator-opportunities', queryParameters: {'limit': 8});
  return CreatorOpportunitiesResponseModel.fromJson(res.data as Map<String, dynamic>);
});

typedef CatalogQuery = ({String q, String filterBy, String sortBy, int page});

final adminCatalogProvider = FutureProvider.family<AdminAnimePaginationModel, CatalogQuery>(
  (ref, query) async {
    final dio = ref.watch(dioProvider);
    final res = await dio.get(
      '/admin/anime',
      queryParameters: {
        if (query.q.isNotEmpty) 'q': query.q,
        'filter_by': query.filterBy,
        'sort_by': query.sortBy,
        'page': query.page,
        'per_page': 20,
      },
    );
    return AdminAnimePaginationModel.fromJson(res.data as Map<String, dynamic>);
  },
);

final adminCurationsProvider = FutureProvider<List<EditorialCurationModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/curations');
  final list = res.data as List<dynamic>;
  return list.map((e) => EditorialCurationModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminHallOfFameProvider = FutureProvider.family<AdminHallOfFameResponseModel, String>((ref, era) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/hall-of-fame', queryParameters: {'era': era});
  return AdminHallOfFameResponseModel.fromJson(res.data as Map<String, dynamic>);
});

final adminPermissionsCatalogProvider = FutureProvider<AdminPermissionsCatalogModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/permissions');
  return AdminPermissionsCatalogModel.fromJson(res.data as Map<String, dynamic>);
});

final adminUsersProvider = FutureProvider.family<List<AdminUserItemModel>, String>(
  (ref, query) async {
    final dio = ref.watch(dioProvider);
    final res = await dio.get(
      '/admin/users',
      queryParameters: {
        if (query.isNotEmpty) 'q': query,
        'per_page': 40,
      },
    );
    final items = (res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
    return items.map((e) => AdminUserItemModel.fromJson(e as Map<String, dynamic>)).toList();
  },
);

final adminRatingsProvider = FutureProvider.family<List<AdminRatingItemModel>, String>(
  (ref, query) async {
    final dio = ref.watch(dioProvider);
    final res = await dio.get(
      '/admin/ratings',
      queryParameters: {
        if (query.isNotEmpty) 'q': query,
        'per_page': 40,
      },
    );
    final items = (res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
    return items.map((e) => AdminRatingItemModel.fromJson(e as Map<String, dynamic>)).toList();
  },
);

final adminAuditLogsProvider = FutureProvider<List<AdminAuditLogModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/audit-logs', queryParameters: {'per_page': 40});
  final items = (res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
  return items.map((e) => AdminAuditLogModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminSettingsProvider = FutureProvider<List<SystemSettingModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/settings');
  final list = res.data as List<dynamic>;
  return list.map((e) => SystemSettingModel.fromJson(e as Map<String, dynamic>)).toList();
});

final syncLogsProvider = FutureProvider<List<SyncLogItemModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/sync/logs', queryParameters: {'limit': 20});
  final List<dynamic> data = res.data;
  return data.map((e) => SyncLogItemModel.fromJson(e as Map<String, dynamic>)).toList();
});

typedef ServiceLogQuery = ({String serviceType, String statusFilter, String search});

final serviceVerificationOverviewProvider =
    FutureProvider<ServiceVerificationOverviewModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/service-verification/overview');
  return ServiceVerificationOverviewModel.fromJson(res.data as Map<String, dynamic>);
});

final serviceDeliveryLogsProvider =
    FutureProvider.family<ServiceDeliveryLogPageModel, ServiceLogQuery>((ref, query) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/admin/service-verification/logs',
    queryParameters: {
      if (query.serviceType != 'all') 'service_type': query.serviceType,
      if (query.statusFilter != 'all') 'status': query.statusFilter,
      if (query.search.isNotEmpty) 'search': query.search,
      'per_page': 40,
    },
  );
  return ServiceDeliveryLogPageModel.fromJson(res.data as Map<String, dynamic>);
});

// Web-Parity Additional Admin Providers

typedef ReportsQuery = ({String status, String severity, String category, String search, int page});

final adminReportsProvider =
    FutureProvider.family<AdminUserReportPageModel, ReportsQuery>((ref, query) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/admin/reports',
    queryParameters: {
      if (query.status.isNotEmpty) 'status': query.status,
      if (query.severity.isNotEmpty) 'severity': query.severity,
      if (query.category.isNotEmpty) 'category': query.category,
      if (query.search.isNotEmpty) 'search': query.search,
      'page': query.page,
      'per_page': 20,
    },
  );
  return AdminUserReportPageModel.fromJson(res.data as Map<String, dynamic>);
});

typedef PostsQuery = ({String postType, String status, String q, int page});

final adminPostsProvider =
    FutureProvider.family<AdminCommunityPostPageModel, PostsQuery>((ref, query) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/community/posts',
    queryParameters: {
      'post_type': query.postType,
      if (query.status != 'all') 'status': query.status,
      if (query.q.isNotEmpty) 'q': query.q,
      'page': query.page,
      'per_page': 20,
    },
  );
  return AdminCommunityPostPageModel.fromJson(res.data as Map<String, dynamic>);
});

final adminAnimeGenresProvider = FutureProvider<List<AdminBreakdownModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/anime/genres');
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) {
    final m = e as Map<String, dynamic>;
    return AdminBreakdownModel(
      name: m['genre'] as String? ?? '',
      count: (m['count'] as num?)?.toInt() ?? 0,
    );
  }).toList();
});

final adminSourcesHealthProvider = FutureProvider<List<AdminSourceHealthModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/sources/health');
  final data = res.data as Map<String, dynamic>? ?? const {};
  final sources = data['sources'] as List<dynamic>? ?? const [];
  return sources.map((e) => AdminSourceHealthModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminSourceLogsProvider = FutureProvider<List<AdminSourceLogModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/source-logs', queryParameters: {'page': 1, 'page_size': 30});
  final data = res.data as Map<String, dynamic>? ?? const {};
  final items = data['items'] as List<dynamic>? ?? const [];
  return items.map((e) => AdminSourceLogModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminBackupsProvider = FutureProvider<List<AdminBackupSnapshotModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/backups');
  final data = res.data as Map<String, dynamic>? ?? const {};
  final list = data['backups'] as List<dynamic>? ?? const [];
  return list.map((e) => AdminBackupSnapshotModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminApiEndpointsProvider = FutureProvider<ApiEndpointCatalogModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/api-telemetry/endpoints');
  return ApiEndpointCatalogModel.fromJson(res.data as Map<String, dynamic>);
});

final adminApiQueriesProvider = FutureProvider.family<List<ApiQueryLogModel>, String>((ref, search) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/admin/api-telemetry/queries',
    queryParameters: {
      if (search.isNotEmpty) 'search': search,
      'page': 1,
      'page_size': 35,
    },
  );
  final data = res.data as Map<String, dynamic>? ?? const {};
  final items = data['items'] as List<dynamic>? ?? const [];
  return items.map((e) => ApiQueryLogModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminSecurityIncidentsProvider = FutureProvider<SecurityIncidentPageModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/security/incidents');
  return SecurityIncidentPageModel.fromJson(res.data as Map<String, dynamic>);
});

final adminThreatActorsProvider = FutureProvider.family<List<ThreatActorModel>, bool>((ref, quarantinedOnly) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/admin/security/threat-intel/actors',
    queryParameters: {
      if (quarantinedOnly) 'quarantined_only': true,
      'page': 1,
      'page_size': 30,
    },
  );
  final data = res.data as Map<String, dynamic>? ?? const {};
  final actors = data['actors'] as List<dynamic>? ?? const [];
  return actors.map((e) => ThreatActorModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminServerLogsProvider = FutureProvider.family<List<ServerLogItemModel>, ({String level, String logType, String search})>(
  (ref, query) async {
    final dio = ref.watch(dioProvider);
    final res = await dio.get(
      '/admin/server-logs',
      queryParameters: {
        if (query.level != 'ALL') 'level': query.level,
        'log_type': query.logType,
        if (query.search.isNotEmpty) 'search': query.search,
        'limit': 100,
      },
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    final items = data['items'] as List<dynamic>? ?? const [];
    return items.map((e) => ServerLogItemModel.fromJson(e as Map<String, dynamic>)).toList();
  },
);

final adminUserAnalyticsOverviewProvider = FutureProvider.family<UserAnalyticsOverviewModel, int>((ref, days) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/analytics/users', queryParameters: {'days': days});
  return UserAnalyticsOverviewModel.fromJson(res.data as Map<String, dynamic>);
});

final adminAutomatedInsightsProvider = FutureProvider.family<List<AutomatedInsightItemModel>, int>((ref, days) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/analytics/automated-insights', queryParameters: {'days': days});
  final data = res.data as Map<String, dynamic>? ?? const {};
  final items = data['insights'] as List<dynamic>? ?? const [];
  return items.map((e) => AutomatedInsightItemModel.fromJson(e as Map<String, dynamic>)).toList();
});

final adminUserInsightsProvider = FutureProvider.family<AdminUserBehaviorInsightsModel, int>((ref, userId) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/users/$userId/insights');
  return AdminUserBehaviorInsightsModel.fromJson(res.data as Map<String, dynamic>);
});

final adminNotificationStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/notifications/stats');
  return Map<String, dynamic>.from(res.data as Map);
});

final adminStorageStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/storage/stats');
  return Map<String, dynamic>.from(res.data as Map);
});

final adminRedisStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/redis/stats');
  return Map<String, dynamic>.from(res.data as Map);
});

final adminTournamentsProvider = FutureProvider<List<AdminTournamentModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/admin/tournaments');
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) => AdminTournamentModel.fromJson(e as Map<String, dynamic>)).toList();
});

class AdminActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Dio _dio;
  final Ref _ref;
  String? _lastError;

  AdminActionsNotifier(this._dio, this._ref) : super(const AsyncValue.data(null));

  /// Last human-readable backend error detail from an admin mutation, or null.
  String? get lastError => _lastError;

  void _invalidateCatalogAndMetrics() {
    _ref.invalidate(adminDashboardProvider);
    _ref.invalidate(adminAnalyticsProvider);
    _ref.invalidate(adminCatalogProvider);
    _ref.invalidate(adminAuditLogsProvider);
  }

  String _extractError(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map<String, dynamic>) {
        final detail = data['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          return detail.trim();
        }
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] != null) {
            return first['msg'].toString();
          }
          return detail.first.toString();
        }
      }
      final statusCode = error.response?.statusCode;
      if (statusCode == 403) {
        return 'Permission denied for your admin role.';
      }
      if (error.message != null && error.message!.trim().isNotEmpty) {
        return error.message!.trim();
      }
    }
    return fallback;
  }

  Future<bool> _executeBoolAction({
    required Future<Response<dynamic>> Function() request,
    required String fallbackError,
    List<int> expectedStatuses = const [200, 201, 202, 204],
    void Function()? onSuccess,
    bool updateLoadingState = false,
  }) async {
    _lastError = null;
    if (updateLoadingState) {
      state = const AsyncValue.loading();
    }
    try {
      final res = await request();
      if (expectedStatuses.contains(res.statusCode)) {
        if (updateLoadingState) {
          state = const AsyncValue.data(null);
        }
        onSuccess?.call();
        return true;
      }
      _lastError = fallbackError;
      if (updateLoadingState) {
        state = AsyncValue.error(_lastError!, StackTrace.current);
      }
    } catch (e, st) {
      _lastError = _extractError(e, fallbackError);
      if (updateLoadingState) {
        state = AsyncValue.error(_lastError!, st);
      }
    }
    return false;
  }

  Future<bool> createCustomAnime(Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/anime', data: payload),
      fallbackError: 'Creation failed',
      expectedStatuses: const [201],
      updateLoadingState: true,
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> updateAnime(int animeId, Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.patch('/admin/anime/$animeId', data: payload),
      fallbackError: 'Update failed',
      expectedStatuses: const [200],
      updateLoadingState: true,
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> deleteAnime(int animeId) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/anime/$animeId'),
      fallbackError: 'Failed to delete anime',
      expectedStatuses: const [200, 204],
      updateLoadingState: true,
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<AnimeDetailModel?> importFromAniList(int anilistId) async {
    _lastError = null;
    state = const AsyncValue.loading();
    try {
      final res = await _dio.post('/admin/anime/import', data: {'anilist_id': anilistId});
      if (res.statusCode == 201) {
        state = const AsyncValue.data(null);
        _invalidateCatalogAndMetrics();
        return AnimeDetailModel.fromJson(res.data as Map<String, dynamic>);
      }
      _lastError = 'Import failed';
      state = AsyncValue.error(_lastError!, StackTrace.current);
    } catch (e, st) {
      _lastError = _extractError(e, 'Import failed');
      state = AsyncValue.error(_lastError!, st);
    }
    return null;
  }

  Future<Map<String, dynamic>?> bulkImportFromAniList(List<int> ids) async {
    _lastError = null;
    state = const AsyncValue.loading();
    try {
      final res = await _dio.post('/admin/anime/bulk-import', data: {'anilist_ids': ids});
      state = const AsyncValue.data(null);
      _invalidateCatalogAndMetrics();
      return res.data as Map<String, dynamic>;
    } catch (e, st) {
      _lastError = _extractError(e, 'Bulk import failed');
      state = AsyncValue.error(_lastError!, st);
      return null;
    }
  }

  Future<Map<String, dynamic>?> repairMissingAssets({int limit = 10}) async {
    _lastError = null;
    state = const AsyncValue.loading();
    try {
      final res = await _dio.post('/admin/anime/repair-assets', queryParameters: {'limit': limit});
      state = const AsyncValue.data(null);
      _invalidateCatalogAndMetrics();
      return res.data as Map<String, dynamic>;
    } catch (e, st) {
      _lastError = _extractError(e, 'Artwork repair failed');
      state = AsyncValue.error(_lastError!, st);
      return null;
    }
  }

  Future<bool> createCuration(Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/curations', data: payload),
      fallbackError: 'Failed to pin anime',
      expectedStatuses: const [201],
      onSuccess: () {
        _ref.invalidate(adminCurationsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> deleteCuration(int id) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/curations/$id'),
      fallbackError: 'Failed to remove curation',
      expectedStatuses: const [200, 204],
      onSuccess: () {
        _ref.invalidate(adminCurationsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> setHallOfFameSlot({
    required int animeId,
    required String era,
    required int rank,
    String? customTitle,
  }) {
    return _executeBoolAction(
      request: () => _dio.post(
        '/admin/hall-of-fame/slot',
        data: {
          'anime_id': animeId,
          'era': era,
          'rank': rank,
          if (customTitle != null && customTitle.isNotEmpty) 'custom_title': customTitle,
        },
      ),
      fallbackError: 'Failed to update Hall of Fame slot',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminHallOfFameProvider(era));
        _ref.invalidate(adminCurationsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> clearHallOfFameSlot({
    required int curationId,
    required String era,
  }) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/hall-of-fame/slot/$curationId'),
      fallbackError: 'Failed to revert Hall of Fame slot',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminHallOfFameProvider(era));
        _ref.invalidate(adminCurationsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> updateUserRole(int userId, String role) {
    return _executeBoolAction(
      request: () => _dio.patch('/admin/users/$userId/role', data: {'role': role}),
      fallbackError: 'Role update denied',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminUsersProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> updateUserStatus(int userId, bool isActive) {
    return _executeBoolAction(
      request: () => _dio.patch('/admin/users/$userId/status', data: {'is_active': isActive}),
      fallbackError: 'Failed to update user status',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminUsersProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> deleteRating(int ratingId) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/ratings/$ratingId'),
      fallbackError: 'Failed to remove rating',
      expectedStatuses: const [200, 204],
      onSuccess: () {
        _ref.invalidate(adminRatingsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> bulkDeleteAnime(List<int> ids) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/anime/bulk-delete', data: {'ids': ids}),
      fallbackError: 'Bulk delete denied or failed',
      expectedStatuses: const [200],
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> bulkDeleteCurations(List<int> ids) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/curations/bulk-delete', data: {'ids': ids}),
      fallbackError: 'Bulk remove curations failed',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminCurationsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> bulkDeleteRatings(List<int> ids) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/ratings/bulk-delete', data: {'ids': ids}),
      fallbackError: 'Bulk delete ratings denied',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminRatingsProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> createUser(Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/users', data: payload),
      fallbackError: 'Failed to create user',
      expectedStatuses: const [201],
      onSuccess: () {
        _ref.invalidate(adminUsersProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> updateUserPermissions(int userId, List<String>? permissions) {
    return _executeBoolAction(
      request: () => _dio.patch(
        '/admin/users/$userId/permissions',
        data: {'permissions': permissions},
      ),
      fallbackError: 'Failed to update permissions',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminUsersProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> bulkUserAction(List<int> ids, String action) {
    return _executeBoolAction(
      request: () => _dio.post(
        '/admin/users/bulk-action',
        data: {'ids': ids, 'action': action},
      ),
      fallbackError: 'Bulk user action denied',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminUsersProvider);
        _invalidateCatalogAndMetrics();
      },
    );
  }

  Future<bool> updateSetting(String key, dynamic value) {
    return _executeBoolAction(
      request: () => _dio.patch('/admin/settings/$key', data: {'value': value}),
      fallbackError: 'Setting change denied',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminSettingsProvider);
        _ref.invalidate(adminAuditLogsProvider);
        _ref.invalidate(featureFlagsProvider);
      },
    );
  }

  Future<bool> bulkUpdateSettings(Map<String, dynamic> settings) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/settings/bulk', data: {'settings': settings}),
      fallbackError: 'Bulk settings update failed',
      expectedStatuses: const [200],
      updateLoadingState: true,
      onSuccess: () {
        _ref.invalidate(adminSettingsProvider);
        _ref.invalidate(adminAuditLogsProvider);
        _ref.invalidate(featureFlagsProvider);
      },
    );
  }

  Future<bool> triggerSync({String job = 'all'}) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/sync/trigger', data: {'job': job}),
      fallbackError: 'Sync failed',
      expectedStatuses: const [200, 202],
      updateLoadingState: true,
      onSuccess: () {
        _invalidateCatalogAndMetrics();
        _ref.invalidate(syncLogsProvider);
      },
    );
  }

  Future<ContentPackModel?> generateContentPack({
    required String opportunityType,
    int? animeId,
    String? topicQuery,
    String creatorTone = 'analytical',
  }) async {
    _lastError = null;
    try {
      final res = await _dio.post(
        '/admin/analytics/content-pack',
        data: {
          'opportunity_type': opportunityType,
          'anime_id': ?animeId,
          if (topicQuery != null && topicQuery.isNotEmpty) 'topic_query': topicQuery,
          'creator_tone': creatorTone,
        },
      );
      return ContentPackModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      _lastError = _extractError(e, 'Failed to generate content pack');
      return null;
    }
  }

  Future<ServiceProbeResultModel?> probeService({
    required String endpoint,
    required Map<String, dynamic> data,
  }) async {
    _lastError = null;
    try {
      final res = await _dio.post(endpoint, data: data);
      _ref.invalidate(serviceVerificationOverviewProvider);
      _ref.invalidate(serviceDeliveryLogsProvider);
      _ref.invalidate(adminAuditLogsProvider);
      return ServiceProbeResultModel.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _lastError = _extractError(e, 'Service verification probe failed');
      return null;
    }
  }

  Future<ServiceHealthCheckAllModel?> runLiveServiceChecks() async {
    _lastError = null;
    try {
      final res = await _dio.post('/admin/service-verification/check-all');
      _ref.invalidate(serviceVerificationOverviewProvider);
      _ref.invalidate(serviceDeliveryLogsProvider);
      _ref.invalidate(adminAuditLogsProvider);
      return ServiceHealthCheckAllModel.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _lastError = _extractError(e, 'Live service check failed');
      return null;
    }
  }

  Future<bool> updateReport(int reportId, Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.patch('/admin/reports/$reportId', data: payload),
      fallbackError: 'Failed to update report',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminReportsProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> reviewCommunityPost(int postId, {required String action, String? reviewNotes}) {
    return _executeBoolAction(
      request: () => _dio.post(
        '/admin/community/posts/$postId/review',
        data: {
          'action': action,
          if (reviewNotes != null && reviewNotes.isNotEmpty) 'review_notes': reviewNotes,
        },
      ),
      fallbackError: 'Failed to review post',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminPostsProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> deleteCommunityPost(int postId) {
    return _executeBoolAction(
      request: () => _dio.delete('/community/posts/$postId'),
      fallbackError: 'Failed to delete post',
      expectedStatuses: const [200, 204],
      onSuccess: () {
        _ref.invalidate(adminPostsProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> bulkDeleteCommunityPosts(List<int> ids) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/community/posts/bulk-delete', data: {'ids': ids}),
      fallbackError: 'Bulk delete posts failed',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminPostsProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> resetSourceBreaker(String source) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/sources/$source/reset-breaker'),
      fallbackError: 'Failed to reset circuit breaker',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminSourcesHealthProvider);
      },
    );
  }

  Future<bool> createManagedBackup() {
    return _executeBoolAction(
      request: () => _dio.post('/admin/backups/create'),
      fallbackError: 'Failed to create backup snapshot',
      expectedStatuses: const [200, 201],
      onSuccess: () {
        _ref.invalidate(adminBackupsProvider);
        _ref.invalidate(adminAuditLogsProvider);
      },
    );
  }

  Future<bool> quarantineIp(String ip, {String? reason}) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/security/quarantine', data: {
        'ip': ip,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      }),
      fallbackError: 'Failed to quarantine IP',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminSecurityIncidentsProvider);
        _ref.invalidate(adminThreatActorsProvider);
      },
    );
  }

  Future<bool> unquarantineIp(String ip) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/security/quarantine/${Uri.encodeComponent(ip)}'),
      fallbackError: 'Failed to release IP',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminSecurityIncidentsProvider);
        _ref.invalidate(adminThreatActorsProvider);
      },
    );
  }

  Future<bool> broadcastNotification(Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/notifications/broadcast', data: payload),
      fallbackError: 'Broadcast failed',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminNotificationStatsProvider);
      },
    );
  }

  Future<bool> dispatchNotificationsNow() {
    return _executeBoolAction(
      request: () => _dio.post('/admin/notifications/dispatch'),
      fallbackError: 'Dispatch failed',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminNotificationStatsProvider);
      },
    );
  }

  Future<bool> createTournament({
    required String title,
    required String season,
    required int year,
    required String status,
    required List<int> animeIds,
  }) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/tournaments', data: {
        'title': title,
        'season': season,
        'year': year,
        'status': status,
        'anime_ids': animeIds,
      }),
      fallbackError: 'Failed to create tournament',
      expectedStatuses: const [201],
      onSuccess: () {
        _ref.invalidate(adminTournamentsProvider);
        _ref.invalidate(communityTournamentsProvider);
        _ref.invalidate(seasonalTournamentProvider);
        _ref.invalidate(seasonalTournamentByIdProvider);
      },
    );
  }

  Future<bool> updateTournament({
    required String tournamentId,
    required String title,
    required String season,
    required int year,
    required String status,
    required List<int> animeIds,
  }) {
    return _executeBoolAction(
      request: () => _dio.patch('/admin/tournaments/$tournamentId', data: {
        'title': title,
        'season': season,
        'year': year,
        'status': status,
        'anime_ids': animeIds,
      }),
      fallbackError: 'Failed to update tournament',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminTournamentsProvider);
        _ref.invalidate(communityTournamentsProvider);
        _ref.invalidate(seasonalTournamentProvider);
        _ref.invalidate(seasonalTournamentByIdProvider);
      },
    );
  }

  Future<bool> activateTournament(String tournamentId) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/tournaments/$tournamentId/activate'),
      fallbackError: 'Failed to activate tournament',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminTournamentsProvider);
        _ref.invalidate(communityTournamentsProvider);
        _ref.invalidate(seasonalTournamentProvider);
        _ref.invalidate(seasonalTournamentByIdProvider);
      },
    );
  }

  Future<bool> resetTournamentVotes(String tournamentId) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/tournaments/$tournamentId/reset-votes'),
      fallbackError: 'Failed to reset votes',
      expectedStatuses: const [200],
      onSuccess: () {
        _ref.invalidate(adminTournamentsProvider);
        _ref.invalidate(communityTournamentsProvider);
        _ref.invalidate(seasonalTournamentProvider);
        _ref.invalidate(seasonalTournamentByIdProvider);
      },
    );
  }

  Future<bool> deleteTournament(String tournamentId) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/tournaments/$tournamentId'),
      fallbackError: 'Failed to delete tournament',
      expectedStatuses: const [200, 204],
      onSuccess: () {
        _ref.invalidate(adminTournamentsProvider);
        _ref.invalidate(communityTournamentsProvider);
        _ref.invalidate(seasonalTournamentProvider);
        _ref.invalidate(seasonalTournamentByIdProvider);
      },
    );
  }

  Future<AnimeDetailModel?> fetchAdminAnimeDetail(int animeId) async {
    _lastError = null;
    try {
      final res = await _dio.get('/admin/anime/$animeId');
      return AnimeDetailModel.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _lastError = _extractError(e, 'Failed to load anime details');
      return null;
    }
  }

  Future<bool> updateContinuation(int animeId, Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.put('/anime/$animeId/continuation', data: payload),
      fallbackError: 'Failed to update manga continuation',
      expectedStatuses: const [200],
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> replaceAudioTracks(int animeId, List<Map<String, dynamic>> tracks) {
    return _executeBoolAction(
      request: () => _dio.put('/anime/$animeId/audio-tracks', data: {'tracks': tracks}),
      fallbackError: 'Failed to save audio tracks',
      expectedStatuses: const [200],
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> replaceStreamingLinks(int animeId, List<Map<String, dynamic>> links) {
    return _executeBoolAction(
      request: () => _dio.put('/anime/$animeId/streaming-links', data: {'links': links}),
      fallbackError: 'Failed to save streaming platforms',
      expectedStatuses: const [200],
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> upsertAdminEpisode(int animeId, Map<String, dynamic> payload) {
    return _executeBoolAction(
      request: () => _dio.post('/admin/anime/$animeId/episodes', data: payload),
      fallbackError: 'Failed to save episode canon entry',
      expectedStatuses: const [200],
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<bool> deleteAdminEpisode(int animeId, int episodeId) {
    return _executeBoolAction(
      request: () => _dio.delete('/admin/anime/$animeId/episodes/$episodeId'),
      fallbackError: 'Failed to delete episode entry',
      expectedStatuses: const [200, 204],
      onSuccess: _invalidateCatalogAndMetrics,
    );
  }

  Future<int?> syncMicroTropeTaxonomy() async {
    _lastError = null;
    try {
      final res = await _dio.post('/anime/tags/sync');
      _invalidateCatalogAndMetrics();
      final data = res.data as Map<String, dynamic>?;
      return (data?['synced_count'] as num?)?.toInt() ?? 0;
    } catch (e) {
      _lastError = _extractError(e, 'Failed to sync AniList micro-trope taxonomy');
      return null;
    }
  }

  Future<AuthSecurityConfigModel?> fetchAuthSecurityConfig() async {
    _lastError = null;
    try {
      final res = await _dio.get('/admin/auth-security/config');
      return AuthSecurityConfigModel.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _lastError = _extractError(e, 'Failed to load OAuth & security configuration');
      return null;
    }
  }

  Future<AuthSecurityConfigModel?> saveAuthSecurityConfig(Map<String, dynamic> payload) async {
    _lastError = null;
    try {
      final res = await _dio.post('/admin/auth-security/config', data: payload);
      _ref.invalidate(serviceVerificationOverviewProvider);
      _ref.invalidate(adminAuditLogsProvider);
      return AuthSecurityConfigModel.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      _lastError = _extractError(e, 'Failed to save OAuth & security configuration');
      return null;
    }
  }
}

final adminActionsProvider = StateNotifierProvider<AdminActionsNotifier, AsyncValue<void>>((ref) {
  return AdminActionsNotifier(ref.watch(dioProvider), ref);
});
