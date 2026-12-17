import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

final animeDetailProvider =
    FutureProvider.autoDispose.family<AnimeDetailModel, int>((ref, animeId) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  final detail = await cache.fetchWithTimestampCache<AnimeDetailModel>(
    domain: CacheDomain.catalog,
    key: 'detail_$animeId',
    networkFetch: () async {
      final res = await dio.get('/anime/$animeId');
      return res.data as Map<String, dynamic>;
    },
    parser: (raw) => AnimeDetailModel.fromJson(raw as Map<String, dynamic>),
    isValidCache: (model) => model.id > 0 && model.displayTitle.trim().isNotEmpty,
    shouldCacheNetworkJson: (raw) =>
        raw is Map<String, dynamic> && (raw['id'] as num?) != null,
  );
  await cache.recordRecentlyViewed(detail.toJson());
  return detail;
});

Future<AnimeDetailModel> forceRefreshAnimeDetail(WidgetRef ref, int animeId) async {
  final dio = ref.read(dioProvider);
  final cache = ref.read(dataCacheServiceProvider);

  final res = await dio.post('/anime/$animeId/refresh');
  await cache.syncAfterLocalMutation(dio);
  final detail = AnimeDetailModel.fromJson(res.data as Map<String, dynamic>);
  await cache.writeEnvelope(CacheDomain.catalog, 'detail_$animeId', res.data);
  await cache.deleteKey(CacheDomain.catalog, 'episodes_$animeId');
  ref.invalidate(animeDetailProvider(animeId));
  ref.invalidate(animeEpisodesProvider(animeId));
  return detail;
}

bool _isPlaceholderEpTitle(String? title, int number) {
  if (title == null || title.trim().isEmpty) return true;
  return title.trim().toLowerCase() == 'episode $number';
}

/// Returns true when episode entries are empty or still have placeholder titles / missing stills.
bool episodesNeedEnrichment(List<EpisodeItemModel> list) {
  if (list.isEmpty) return true;
  final hasPlaceholderTitle = list.any(
    (e) => _isPlaceholderEpTitle(e.title, e.number),
  );
  final missingAllThumbnails = list.every((e) => e.thumbnailUrl == null);
  return hasPlaceholderTitle || missingAllThumbnails;
}

Future<List<dynamic>> _fetchAllEpisodePages(
  dynamic dio,
  int animeId, {
  bool forceRefresh = false,
}) async {
  const perPage = 100;
  const maxPages = 20;
  final all = <dynamic>[];
  for (var page = 1; page <= maxPages; page++) {
    final res = await dio.get(
      '/anime/$animeId/episodes',
      queryParameters: {
        'page': page,
        'per_page': perPage,
        if (forceRefresh && page == 1) 'force_refresh': true,
      },
    );
    final batch = res.data as List<dynamic>;
    all.addAll(batch);
    if (batch.length < perPage) break;
  }
  return all;
}

final animeEpisodesProvider =
    FutureProvider.autoDispose.family<List<EpisodeItemModel>, int>((ref, animeId) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<EpisodeItemModel>>(
    domain: CacheDomain.catalog,
    key: 'episodes_$animeId',
    networkFetch: () => _fetchAllEpisodePages(dio, animeId),
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => EpisodeItemModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    shouldCacheNetworkJson: (raw) => raw is List,
    offlineFallback: () => [],
  );
});

Future<List<EpisodeItemModel>> forceRefreshEpisodes(WidgetRef ref, int animeId) async {
  final dio = ref.read(dioProvider);
  final cache = ref.read(dataCacheServiceProvider);
  final cacheKey = 'episodes_$animeId';

  await cache.deleteKey(CacheDomain.catalog, cacheKey);
  final list = await _fetchAllEpisodePages(dio, animeId, forceRefresh: true);
  await cache.syncAfterLocalMutation(dio);
  final parsed = list
      .map((e) => EpisodeItemModel.fromJson(e as Map<String, dynamic>))
      .toList();
  if (parsed.isNotEmpty) {
    await cache.writeEnvelope(CacheDomain.catalog, cacheKey, list);
  }
  ref.invalidate(animeEpisodesProvider(animeId));
  return parsed;
}

class SkipFillerNotifier extends StateNotifier<bool> {
  final Ref _ref;

  SkipFillerNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).skipFillerEnabled) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      if (state != next.skipFillerEnabled) {
        state = next.skipFillerEnabled;
      }
    });
  }

  void setEnabled(bool enabled) {
    state = enabled;
    _ref.read(userPreferencesProvider.notifier).setSkipFillerEnabled(enabled);
  }
}

final skipFillerModeProvider = StateNotifierProvider<SkipFillerNotifier, bool>((ref) {
  return SkipFillerNotifier(ref);
});

final animeDetailRecommendationsProvider =
    FutureProvider.autoDispose.family<List<AnimeModel>, int>((ref, animeId) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus = ref.watch(userPreferencesProvider).filter18Plus;

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'anime_recs_v2_${animeId}_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get(
        '/anime/$animeId/recommendations',
        queryParameters: {'limit': 6, 'filter_18_plus': filter18Plus},
      );
      return res.data as List<dynamic>;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    shouldCacheNetworkJson: (raw) => raw is List,
    offlineFallback: () => const [],
  );
});
