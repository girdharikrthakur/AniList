import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

/// Compute the current anime season ('WINTER', 'SPRING', 'SUMMER', 'FALL') and year.
({String season, int year}) currentAnimeSeasonAndYear([DateTime? now]) {
  final dt = now ?? DateTime.now();
  final season = switch (dt.month) {
    <= 3 => 'WINTER',
    <= 6 => 'SPRING',
    <= 9 => 'SUMMER',
    _ => 'FALL',
  };
  return (season: season, year: dt.year);
}

final featuredAnimeProvider = FutureProvider<List<HeroSlideModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  return cache.fetchWithTimestampCache<List<HeroSlideModel>>(
    domain: CacheDomain.catalog,
    key: 'featured_anime_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get('/anime/featured', queryParameters: {'filter_18_plus': filter18Plus});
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
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'trending_anime_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get('/anime/trending', queryParameters: {
        'per_page': 15,
        'filter_18_plus': filter18Plus,
      });
      return res.data;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .where((a) => !filter18Plus || !a.is18Plus)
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
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'seasonal_${param.season}_${param.year}_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get(
        '/anime/seasonal',
        queryParameters: {
          'season': param.season,
          'year': param.year,
          'per_page': 15,
          'filter_18_plus': filter18Plus,
        },
      );
      return res.data;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .where((a) => !filter18Plus || !a.is18Plus)
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

final genreAnimeProvider = FutureProvider.family<List<AnimeModel>, String>((ref, genre) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'genre_${genre.toLowerCase()}_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get('/anime', queryParameters: {
        'genre': genre,
        'per_page': 14,
        'sort': 'popularity',
        'filter_18_plus': filter18Plus,
      });
      final data = res.data;
      if (data is! Map) throw const FormatException('Unexpected response format');
      return (data['items'] as List<dynamic>?) ?? [];
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .where((a) => !filter18Plus || !a.is18Plus)
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

class DiscoverRailConfigItem {
  final String id;
  final String title;
  final String type;
  final String? genre;
  final List<String>? tags;
  final bool enabled;
  final int limit;
  final bool unlimited;
  final String? icon;

  const DiscoverRailConfigItem({
    required this.id,
    required this.title,
    required this.type,
    this.genre,
    this.tags,
    this.enabled = true,
    this.limit = 20,
    this.unlimited = false,
    this.icon,
  });

  factory DiscoverRailConfigItem.fromJson(Map<String, dynamic> json) {
    final limitVal = (json['limit'] as num?)?.toInt() ?? 20;
    final rawTags = json['tags'];
    List<String>? parsedTags;
    if (rawTags is List) {
      final list = rawTags.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      if (list.isNotEmpty) parsedTags = list;
    }
    return DiscoverRailConfigItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? 'genre',
      genre: json['genre'] as String?,
      tags: parsedTags,
      enabled: json['enabled'] as bool? ?? true,
      limit: limitVal,
      unlimited: (json['unlimited'] as bool?) ?? (limitVal <= 0),
      icon: json['icon'] as String?,
    );
  }
}

class DiscoverBundleData {
  final List<HeroSlideModel> featured;
  final List<AnimeModel> trending;
  final List<AnimeModel> newEpisodes;
  final List<AnimeModel> seasonal;
  final List<AnimeModel> action;
  final List<AnimeModel> romance;
  final List<AnimeModel> sliceOfLife;
  final List<AnimeModel> psychological;
  final List<AnimeModel> sciFi;
  final List<AnimeModel> topRated;
  final List<DiscoverRailConfigItem> railsConfig;
  final Map<String, List<AnimeModel>> dynamicRails;
  final List<AnimeModel> podium2026;
  final List<AnimeModel> upcomingPreview;
  final Map<String, dynamic>? publicFlags;
  final DateTime? publicFlagsUpdatedAt;

  const DiscoverBundleData({
    required this.featured,
    required this.trending,
    this.newEpisodes = const [],
    required this.seasonal,
    required this.action,
    required this.romance,
    required this.sliceOfLife,
    required this.psychological,
    required this.sciFi,
    required this.topRated,
    this.railsConfig = const [],
    this.dynamicRails = const {},
    this.podium2026 = const [],
    this.upcomingPreview = const [],
    this.publicFlags,
    this.publicFlagsUpdatedAt,
  });

  List<AnimeModel> getRailAnime(String railId) {
    switch (railId) {
      case 'trending':
        return trending;
      case 'new_episodes':
        return newEpisodes;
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

  factory DiscoverBundleData.fromJson(Map<String, dynamic> json, {bool filter18Plus = false}) {
    List<AnimeModel> parseAnimeList(String key) =>
        ((json[key] as List<dynamic>?) ?? const [])
            .whereType<Map>()
            .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => !filter18Plus || !a.is18Plus)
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
              .where((a) => !filter18Plus || !a.is18Plus)
              .toList();
        }
      }
    }
    for (final rail in railsConfigList) {
      if (!dynamicRailsMap.containsKey(rail.id) && json[rail.id] is List) {
        dynamicRailsMap[rail.id] = (json[rail.id] as List)
            .whereType<Map>()
            .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => !filter18Plus || !a.is18Plus)
            .toList();
      }
    }

    final rawPublicFlags = json['public_flags'];
    final publicFlagsMap = rawPublicFlags is Map
        ? Map<String, dynamic>.from(rawPublicFlags)
        : null;
    final publicFlagsUpdated = json['public_flags_updated_at'] != null
        ? DateTime.tryParse(json['public_flags_updated_at'].toString())
        : null;

    return DiscoverBundleData(
      featured: featuredList,
      trending: parseAnimeList('trending'),
      newEpisodes: parseAnimeList('new_episodes'),
      seasonal: parseAnimeList('seasonal'),
      action: parseAnimeList('action'),
      romance: parseAnimeList('romance'),
      sliceOfLife: parseAnimeList('slice_of_life'),
      psychological: parseAnimeList('psychological'),
      sciFi: parseAnimeList('sci_fi'),
      topRated: parseAnimeList('top_rated'),
      railsConfig: railsConfigList,
      dynamicRails: dynamicRailsMap,
      podium2026: parseAnimeList('podium_2026'),
      upcomingPreview: parseAnimeList('upcoming_preview'),
      publicFlags: publicFlagsMap,
      publicFlagsUpdatedAt: publicFlagsUpdated,
    );
  }
}

final discoverBundleProvider = FutureProvider<DiscoverBundleData>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));
  final current = currentAnimeSeasonAndYear();

  final bundle = await cache.fetchWithTimestampCache<DiscoverBundleData>(
    domain: CacheDomain.catalog,
    key: 'discover_bundle_v2_${current.season}_${current.year}_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get(
        '/anime/discover-bundle',
        queryParameters: {
          'season': current.season,
          'year': current.year,
          'filter_18_plus': filter18Plus,
        },
      );
      return res.data;
    },
    parser: (raw) => DiscoverBundleData.fromJson(
      Map<String, dynamic>.from(raw as Map),
      filter18Plus: filter18Plus,
    ),
    isValidCache: (bundle) =>
        bundle.railsConfig.isNotEmpty &&
        (bundle.trending.isNotEmpty || bundle.featured.isNotEmpty || bundle.topRated.isNotEmpty),
    staleWhileRevalidate: true,
    onBackgroundUpdated: () => ref.invalidateSelf(),
  );

  final flags = bundle.publicFlags;
  if (flags != null && flags.isNotEmpty) {
    Future.microtask(() {
      unawaited(
        ref.read(featureFlagsProvider.notifier).hydrateFromBundle(
              flags,
              updatedAt: bundle.publicFlagsUpdatedAt,
            ),
      );
    });
  }

  return bundle;
});

final topRatedAnimeProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'top_rated_anime_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get('/anime', queryParameters: {
        'sort': 'score',
        'per_page': 14,
        'filter_18_plus': filter18Plus,
      });
      final data = res.data;
      if (data is! Map) throw const FormatException('Unexpected response format');
      return (data['items'] as List<dynamic>?) ?? [];
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .where((a) => !filter18Plus || !a.is18Plus)
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
  );
});

class NewEpisodesPageData {
  final List<AnimeModel> items;
  final int page;
  final int perPage;
  final int total;
  final bool hasNext;

  const NewEpisodesPageData({
    required this.items,
    required this.page,
    required this.perPage,
    required this.total,
    required this.hasNext,
  });
}

typedef NewEpisodesQuery = ({int page, int perPage, int windowHours});

final newEpisodesProvider =
    FutureProvider.family<NewEpisodesPageData, NewEpisodesQuery>(
        (ref, args) async {
  final dio = ref.watch(dioProvider);
  final filter18Plus =
      ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  final res = await dio.get(
    '/anime/new-episodes',
    queryParameters: {
      'page': args.page,
      'per_page': args.perPage,
      'window_hours': args.windowHours,
      'filter_18_plus': filter18Plus,
    },
  );
  final data = res.data;
  if (data is! Map) {
    throw const FormatException('Unexpected response format');
  }
  final rawItems = (data['items'] as List<dynamic>?) ?? const [];
  final items = rawItems
      .whereType<Map>()
      .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
      .where((a) => !filter18Plus || !a.is18Plus)
      .toList(growable: false);
  final total = (data['total'] as num?)?.toInt() ?? items.length;
  final perPage = (data['per_page'] as num?)?.toInt() ?? args.perPage;
  final page = (data['page'] as num?)?.toInt() ?? args.page;
  final hasNext = (data['has_next'] as bool?) ?? (page * perPage < total);
  return NewEpisodesPageData(
    items: items,
    page: page,
    perPage: perPage,
    total: total,
    hasNext: hasNext,
  );
});
