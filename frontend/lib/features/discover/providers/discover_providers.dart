import 'dart:isolate';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

final featuredAnimeProvider = FutureProvider<List<HeroSlideModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<HeroSlideModel>>(
    domain: CacheDomain.catalog,
    key: 'featured_anime',
    networkFetch: () async {
      final res = await dio.get('/anime/featured');
      return res.data;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => HeroSlideModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

final trendingAnimeProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'trending_anime',
    networkFetch: () async {
      final res = await dio.get('/anime/trending', queryParameters: {'per_page': 15});
      return res.data;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

class SeasonalParam {
  final String season;
  final int year;

  const SeasonalParam({required this.season, required this.year});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SeasonalParam &&
          runtimeType == other.runtimeType &&
          season == other.season &&
          year == other.year;

  @override
  int get hashCode => season.hashCode ^ year.hashCode;
}

final seasonalAnimeProvider =
    FutureProvider.family<List<AnimeModel>, SeasonalParam>((ref, param) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'seasonal_${param.season}_${param.year}',
    networkFetch: () async {
      final res = await dio.get(
        '/anime/seasonal',
        queryParameters: {
          'season': param.season,
          'year': param.year,
          'per_page': 15,
        },
      );
      return res.data;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

final genreAnimeProvider = FutureProvider.family<List<AnimeModel>, String>((ref, genre) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'genre_${genre.toLowerCase()}',
    networkFetch: () async {
      final res = await dio.get('/anime', queryParameters: {
        'genre': genre,
        'per_page': 14,
        'sort': 'popularity',
      });
      return (res.data['items'] as List<dynamic>?) ?? [];
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

class DiscoverRailConfigItem {
  final String id;
  final String title;
  final String type;
  final String? genre;
  final bool enabled;
  final int limit;

  const DiscoverRailConfigItem({
    required this.id,
    required this.title,
    required this.type,
    this.genre,
    this.enabled = true,
    this.limit = 20,
  });

  factory DiscoverRailConfigItem.fromJson(Map<String, dynamic> json) {
    return DiscoverRailConfigItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? 'genre',
      genre: json['genre'] as String?,
      enabled: json['enabled'] as bool? ?? true,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
    );
  }
}

class DiscoverBundleData {
  final List<HeroSlideModel> featured;
  final List<AnimeModel> trending;
  final List<AnimeModel> seasonal;
  final List<AnimeModel> action;
  final List<AnimeModel> romance;
  final List<AnimeModel> sliceOfLife;
  final List<AnimeModel> psychological;
  final List<AnimeModel> sciFi;
  final List<AnimeModel> topRated;
  final List<DiscoverRailConfigItem> railsConfig;
  final Map<String, List<AnimeModel>> dynamicRails;

  const DiscoverBundleData({
    required this.featured,
    required this.trending,
    required this.seasonal,
    required this.action,
    required this.romance,
    required this.sliceOfLife,
    required this.psychological,
    required this.sciFi,
    required this.topRated,
    this.railsConfig = const [],
    this.dynamicRails = const {},
  });

  List<AnimeModel> getRailAnime(String railId) {
    switch (railId) {
      case 'trending':
        return trending;
      case 'seasonal':
        return seasonal;
      case 'action':
        return action;
      case 'romance':
        return romance;
      case 'slice_of_life':
        return sliceOfLife;
      case 'psychological':
        return psychological;
      case 'sci_fi':
        return sciFi;
      case 'top_rated':
        return topRated;
      default:
        return dynamicRails[railId] ?? const [];
    }
  }

  factory DiscoverBundleData.fromJson(Map<String, dynamic> json) {
    List<AnimeModel> parseAnimeList(String key) =>
        ((json[key] as List<dynamic>?) ?? const [])
            .whereType<Map>()
            .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();

    final featuredList = ((json['featured'] as List<dynamic>?) ?? const [])
        .whereType<Map>()
        .map((e) => HeroSlideModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final rawRailsConfig = (json['rails_config'] as List<dynamic>?) ?? const [];
    final railsConfigList = rawRailsConfig
        .whereType<Map>()
        .map((e) => DiscoverRailConfigItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final dynamicRailsMap = <String, List<AnimeModel>>{};
    final rawDynamicRails = json['dynamic_rails'] as Map?;
    if (rawDynamicRails != null) {
      for (final entry in rawDynamicRails.entries) {
        if (entry.value is List) {
          dynamicRailsMap[entry.key.toString()] = (entry.value as List)
              .whereType<Map>()
              .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    }
    for (final rail in railsConfigList) {
      if (!dynamicRailsMap.containsKey(rail.id) && json[rail.id] is List) {
        dynamicRailsMap[rail.id] = (json[rail.id] as List)
            .whereType<Map>()
            .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    }

    return DiscoverBundleData(
      featured: featuredList,
      trending: parseAnimeList('trending'),
      seasonal: parseAnimeList('seasonal'),
      action: parseAnimeList('action'),
      romance: parseAnimeList('romance'),
      sliceOfLife: parseAnimeList('slice_of_life'),
      psychological: parseAnimeList('psychological'),
      sciFi: parseAnimeList('sci_fi'),
      topRated: parseAnimeList('top_rated'),
      railsConfig: railsConfigList,
      dynamicRails: dynamicRailsMap,
    );
  }
}

final discoverBundleProvider = FutureProvider<DiscoverBundleData>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<DiscoverBundleData>(
    domain: CacheDomain.catalog,
    key: 'discover_bundle_FALL_2024',
    networkFetch: () async {
      final res = await dio.get(
        '/anime/discover-bundle',
        queryParameters: const {'season': 'FALL', 'year': 2024},
      );
      return res.data;
    },
    parser: (raw) async {
      final rawMap = Map<String, dynamic>.from(raw as Map);
      return await Isolate.run(() => DiscoverBundleData.fromJson(rawMap));
    },
    isValidCache: (bundle) =>
        bundle.railsConfig.isNotEmpty &&
        (bundle.trending.isNotEmpty || bundle.featured.isNotEmpty || bundle.topRated.isNotEmpty),
  );
});

final topRatedAnimeProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'top_rated_anime',
    networkFetch: () async {
      final res = await dio.get('/anime', queryParameters: {
        'sort': 'score',
        'per_page': 14,
      });
      return (res.data['items'] as List<dynamic>?) ?? [];
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});
