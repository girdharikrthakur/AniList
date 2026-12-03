import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/anime_search_matcher.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class SearchFilter {
  final String? genre;
  final List<String>? genres;
  final String? tag;
  final List<String>? includeTags;
  final List<String>? excludeTags;
  final String? tagMode;
  final int? minTagRank;
  final List<String>? audioLanguages;
  final List<String>? platforms;
  final String? format;
  final String? status;
  final double? minScore;
  final String? sort;
  final String? season;
  final int? year;

  const SearchFilter({
    this.genre,
    this.genres,
    this.tag,
    this.includeTags,
    this.excludeTags,
    this.tagMode,
    this.minTagRank,
    this.audioLanguages,
    this.platforms,
    this.format,
    this.status,
    this.minScore,
    this.sort,
    this.season,
    this.year,
  });

  SearchFilter copyWith({
    String? genre,
    List<String>? genres,
    String? tag,
    List<String>? includeTags,
    List<String>? excludeTags,
    String? tagMode,
    int? minTagRank,
    List<String>? audioLanguages,
    List<String>? platforms,
    String? format,
    String? status,
    double? minScore,
    String? sort,
    String? season,
    int? year,
    bool clearGenre = false,
    bool clearGenres = false,
    bool clearTag = false,
    bool clearIncludeTags = false,
    bool clearExcludeTags = false,
    bool clearTagMode = false,
    bool clearMinTagRank = false,
    bool clearAudioLanguages = false,
    bool clearPlatforms = false,
    bool clearFormat = false,
    bool clearStatus = false,
    bool clearMinScore = false,
    bool clearSort = false,
    bool clearSeason = false,
    bool clearYear = false,
  }) {
    return SearchFilter(
      genre: clearGenre ? null : (genre ?? this.genre),
      genres: clearGenres ? null : (genres ?? this.genres),
      tag: clearTag ? null : (tag ?? this.tag),
      includeTags: clearIncludeTags ? null : (includeTags ?? this.includeTags),
      excludeTags: clearExcludeTags ? null : (excludeTags ?? this.excludeTags),
      tagMode: clearTagMode ? null : (tagMode ?? this.tagMode),
      minTagRank: clearMinTagRank ? null : (minTagRank ?? this.minTagRank),
      audioLanguages: clearAudioLanguages ? null : (audioLanguages ?? this.audioLanguages),
      platforms: clearPlatforms ? null : (platforms ?? this.platforms),
      format: clearFormat ? null : (format ?? this.format),
      status: clearStatus ? null : (status ?? this.status),
      minScore: clearMinScore ? null : (minScore ?? this.minScore),
      sort: clearSort ? null : (sort ?? this.sort),
      season: clearSeason ? null : (season ?? this.season),
      year: clearYear ? null : (year ?? this.year),
    );
  }

  bool get hasFilters =>
      genre != null ||
      (genres != null && genres!.isNotEmpty) ||
      tag != null ||
      (includeTags != null && includeTags!.isNotEmpty) ||
      (excludeTags != null && excludeTags!.isNotEmpty) ||
      (audioLanguages != null && audioLanguages!.isNotEmpty) ||
      (platforms != null && platforms!.isNotEmpty) ||
      format != null ||
      status != null ||
      minScore != null ||
      (sort != null && sort != 'popularity') ||
      season != null ||
      year != null;
}

sealed class SearchState {
  const SearchState();
}

class SearchIdle extends SearchState {
  const SearchIdle();
}

class SearchLoading extends SearchState {
  const SearchLoading();
}

class SearchSuccess extends SearchState {
  final String query;
  final List<AnimeModel> items;
  final int total;
  final SearchFilter filter;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final bool isRefining;

  const SearchSuccess({
    required this.query,
    required this.items,
    required this.total,
    required this.filter,
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
    this.isRefining = false,
  });

  SearchSuccess copyWith({
    String? query,
    List<AnimeModel>? items,
    int? total,
    SearchFilter? filter,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    bool? isRefining,
  }) {
    return SearchSuccess(
      query: query ?? this.query,
      items: items ?? this.items,
      total: total ?? this.total,
      filter: filter ?? this.filter,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefining: isRefining ?? this.isRefining,
    );
  }
}

class SearchError extends SearchState {
  final String message;
  const SearchError(this.message);
}

class RecentSearchesNotifier extends StateNotifier<List<String>> {
  final Ref _ref;
  static const _key = 'recent_searches';

  RecentSearchesNotifier(this._ref) : super([]) {
    _load();
  }

  void _load() {
    try {
      final box = _ref.read(settingsCacheBoxProvider);
      final list = box.get(_key);
      if (list is List) {
        state = list.map((e) => e.toString()).toList();
      }
    } catch (_) {}
  }

  void addSearch(String query) {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final updated = [clean, ...state.where((e) => e.toLowerCase() != clean.toLowerCase())].take(8).toList();
    state = updated;
    try {
      _ref.read(settingsCacheBoxProvider).put(_key, updated);
    } catch (_) {}
  }

  void removeSearch(String query) {
    final updated = state.where((e) => e != query).toList();
    state = updated;
    try {
      _ref.read(settingsCacheBoxProvider).put(_key, updated);
    } catch (_) {}
  }

  void clearAll() {
    state = [];
    try {
      _ref.read(settingsCacheBoxProvider).delete(_key);
    } catch (_) {}
  }
}

final recentSearchesProvider = StateNotifierProvider<RecentSearchesNotifier, List<String>>((ref) {
  return RecentSearchesNotifier(ref);
});

class SearchNotifier extends StateNotifier<SearchState> {
  static const int maxQueryLength = 200;

  static String normalizeQuery(String query) {
    final trimmed = query.trim();
    if (trimmed.length <= maxQueryLength) return trimmed;
    return trimmed.substring(0, maxQueryLength);
  }

  final Ref _ref;
  final Dio _dio;
  Timer? _debounce;
  CancelToken? _activeCancelToken;
  int _searchGeneration = 0;
  String _currentQuery = '';
  SearchFilter _currentFilter = const SearchFilter();
  final Map<String, SearchSuccess> _lruCache = {};
  static const int _maxLruEntries = 50;

  SearchNotifier(this._ref, this._dio) : super(const SearchIdle());

  SearchFilter get currentFilter => _currentFilter;
  String get currentQuery => _currentQuery;

  void _cacheResult(String key, SearchSuccess success) {
    if (_lruCache.length >= _maxLruEntries) {
      _lruCache.remove(_lruCache.keys.first);
    }
    _lruCache[key] = success;
  }

  void onQueryChanged(String query) {
    _currentQuery = normalizeQuery(query);
    _debounce?.cancel();

    if (_currentQuery.isEmpty && !_currentFilter.hasFilters) {
      _searchGeneration++;
      _activeCancelToken?.cancel('Cleared search');
      state = const SearchIdle();
      return;
    }

    // 1. Instant Cache Hit Check (0ms)
    final cacheKey = _cacheKey(_buildQueryParams(page: 1));
    if (_lruCache.containsKey(cacheKey)) {
      final cached = _lruCache[cacheKey]!;
      state = cached.copyWith(isRefining: false);
      return;
    }

    // 2. Instant In-Memory Quick Index Filtering (< 1ms) across titles + genres + fuzzy/localized genres
    if (_currentQuery.isNotEmpty) {
      final quickIndexAsync = _ref.read(quickIndexProvider);
      final quickIndex = quickIndexAsync.valueOrNull ?? const [];
      if (quickIndex.isNotEmpty) {
        final resolvedGenre = AnimeSearchMatcher.resolveGenreQuery(_currentQuery);

        bool passesActiveFilters(AnimeModel anime) {
          if (_currentFilter.format != null && anime.format != _currentFilter.format) {
            return false;
          }
          if (_currentFilter.minScore != null && (anime.avgScore ?? 0) < _currentFilter.minScore!) {
            return false;
          }
          if (_currentFilter.genre != null && !anime.genres.contains(_currentFilter.genre)) {
            return false;
          }
          if (_currentFilter.genres != null &&
              !_currentFilter.genres!.every((g) => anime.genres.contains(g))) {
            return false;
          }
          return true;
        }

        var localMatches = quickIndex
            .where(
              (anime) =>
                  passesActiveFilters(anime) &&
                  AnimeSearchMatcher.matchesQuickIndex(
                    anime,
                    _currentQuery,
                    resolvedGenre: resolvedGenre,
                    allowFuzzyTitle: false,
                  ),
            )
            .take(25)
            .toList();

        if (localMatches.isEmpty && _currentQuery.length >= 5) {
          localMatches = quickIndex
              .where(
                (anime) =>
                    passesActiveFilters(anime) &&
                    AnimeSearchMatcher.matchesQuickIndex(
                      anime,
                      _currentQuery,
                      resolvedGenre: resolvedGenre,
                      allowFuzzyTitle: true,
                    ),
              )
              .take(25)
              .toList();
        }

        if (localMatches.isNotEmpty) {
          state = SearchSuccess(
            query: _currentQuery,
            items: localMatches,
            total: localMatches.length,
            filter: _currentFilter,
            page: 1,
            hasMore: false,
            isLoadingMore: false,
            isRefining: true,
          );
        } else if (state is SearchSuccess) {
          // Immediately reflect the latest typed query while backend refines
          state = (state as SearchSuccess).copyWith(
            query: _currentQuery,
            isRefining: true,
          );
        }
      }
    }

    // 3. Fast Debounce (120ms) for Deeper Full Database Search + Fallback
    _debounce = Timer(const Duration(milliseconds: 120), () {
      _executeSearch(showLoading: state is! SearchSuccess);
    });
  }

  void updateFilter(SearchFilter newFilter) {
    _debounce?.cancel();
    _currentFilter = newFilter;
    if (_currentQuery.isNotEmpty || _currentFilter.hasFilters) {
      _executeSearch(showLoading: true);
    } else {
      _searchGeneration++;
      _activeCancelToken?.cancel('Cleared filters');
      state = const SearchIdle();
    }
  }

  Map<String, dynamic> _buildQueryParams({int page = 1}) {
    final params = <String, dynamic>{
      'per_page': 25,
      'page': page,
    };
    if (_currentQuery.isNotEmpty) params['q'] = _currentQuery;
    if (_currentFilter.genre != null && _currentFilter.genre!.isNotEmpty) {
      params['genre'] = _currentFilter.genre;
    }
    if (_currentFilter.genres != null && _currentFilter.genres!.isNotEmpty) {
      params['genres'] = _currentFilter.genres!.join(',');
    }
    if (_currentFilter.tag != null && _currentFilter.tag!.isNotEmpty) {
      params['tag'] = _currentFilter.tag;
    }
    if (_currentFilter.includeTags != null && _currentFilter.includeTags!.isNotEmpty) {
      params['include_tags'] = _currentFilter.includeTags!.join(',');
    }
    if (_currentFilter.excludeTags != null && _currentFilter.excludeTags!.isNotEmpty) {
      params['exclude_tags'] = _currentFilter.excludeTags!.join(',');
    }
    if (_currentFilter.tagMode != null && _currentFilter.tagMode!.isNotEmpty) {
      params['tag_mode'] = _currentFilter.tagMode;
    }
    if (_currentFilter.minTagRank != null) {
      params['min_tag_rank'] = _currentFilter.minTagRank;
    }
    if (_currentFilter.audioLanguages != null && _currentFilter.audioLanguages!.isNotEmpty) {
      params['audio_languages'] = _currentFilter.audioLanguages!.join(',');
    }
    if (_currentFilter.platforms != null && _currentFilter.platforms!.isNotEmpty) {
      params['platforms'] = _currentFilter.platforms!.join(',');
    }
    if (_currentFilter.format != null && _currentFilter.format!.isNotEmpty) {
      params['format'] = _currentFilter.format;
    }
    if (_currentFilter.status != null && _currentFilter.status!.isNotEmpty) {
      params['status'] = _currentFilter.status;
    }
    if (_currentFilter.minScore != null) {
      params['min_score'] = _currentFilter.minScore;
    }
    if (_currentFilter.sort != null && _currentFilter.sort!.isNotEmpty) {
      params['sort'] = _currentFilter.sort;
    }
    if (_currentFilter.season != null && _currentFilter.season!.isNotEmpty) {
      params['season'] = _currentFilter.season;
    }
    if (_currentFilter.year != null) {
      params['year'] = _currentFilter.year;
    }
    return params;
  }

  String _cacheKey(Map<String, dynamic> params) {
    final sorted = Map.fromEntries(
      params.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
    return 'search_res_${jsonEncode(sorted)}';
  }

  static bool _hasNonEmptySearchItems(dynamic payload) {
    return payload is Map &&
        payload['items'] is List &&
        (payload['items'] as List).isNotEmpty;
  }

  /// Re-run current active search only when the user actually has results/filters active.
  /// Preserves active deep pagination (page > 1) so background sync does not drop scrolled items.
  Future<void> refreshIfActive() async {
    if (_currentQuery.isEmpty && !_currentFilter.hasFilters) return;
    if (state is! SearchSuccess) return;
    final success = state as SearchSuccess;
    if (success.page > 1) return;
    await _executeSearch(showLoading: false);
  }

  Future<void> _executeSearch({bool showLoading = true}) async {
    final gen = ++_searchGeneration;
    _activeCancelToken?.cancel('Superseded by newer search');
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    if (showLoading && state is! SearchSuccess) {
      state = const SearchLoading();
    } else if (state is SearchSuccess) {
      state = (state as SearchSuccess).copyWith(isRefining: true);
    }
    try {
      final queryParams = _buildQueryParams(page: 1);
      final cache = _ref.read(dataCacheServiceProvider);
      final raw = await cache.fetchWithTimestampCache<Map<String, dynamic>>(
        domain: CacheDomain.catalog,
        key: _cacheKey(queryParams),
        networkFetch: () async {
          final res = await _dio.get(
            '/search',
            queryParameters: queryParams,
            cancelToken: cancelToken,
          );
          return res.data as Map<String, dynamic>;
        },
        parser: (r) => r as Map<String, dynamic>,
        isValidCache: _hasNonEmptySearchItems,
        shouldCacheNetworkJson: _hasNonEmptySearchItems,
      );

      if (!mounted || gen != _searchGeneration) return;

      final List<dynamic> rawItems = raw['items'] ?? [];
      final total = raw['total'] as int? ?? rawItems.length;

      final items = rawItems
          .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
          .toList();
      final hasNext = (raw['has_next'] as bool?) ?? (rawItems.length >= 25);
      final success = SearchSuccess(
        query: _currentQuery,
        items: items,
        total: total,
        filter: _currentFilter,
        page: 1,
        hasMore: hasNext,
        isLoadingMore: false,
        isRefining: false,
      );
      state = success;
      _cacheResult(_cacheKey(queryParams), success);

      if (_currentQuery.isNotEmpty && items.isNotEmpty) {
        _ref.read(recentSearchesProvider.notifier).addSearch(_currentQuery);
      }
      _ref.read(analyticsServiceProvider).trackSearch(
            query: _currentQuery,
            resultCount: total,
            hasFilters: _currentFilter.hasFilters,
          );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel ||
          !mounted ||
          gen != _searchGeneration) {
        return;
      }
      state = SearchError(
        AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'search results'),
      );
    } catch (e) {
      if (!mounted || gen != _searchGeneration) return;
      state = SearchError(
        AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'search results'),
      );
    }
  }

  Future<void> loadNextPage() async {
    if (state is! SearchSuccess) return;
    final current = state as SearchSuccess;
    if (current.isLoadingMore || !current.hasMore) return;

    final gen = _searchGeneration;
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    state = current.copyWith(isLoadingMore: true);
    final nextPage = current.page + 1;

    try {
      final queryParams = _buildQueryParams(page: nextPage);
      final cache = _ref.read(dataCacheServiceProvider);
      final raw = await cache.fetchWithTimestampCache<Map<String, dynamic>>(
        domain: CacheDomain.catalog,
        key: _cacheKey(queryParams),
        networkFetch: () async {
          final res = await _dio.get(
            '/search',
            queryParameters: queryParams,
            cancelToken: cancelToken,
          );
          return res.data as Map<String, dynamic>;
        },
        parser: (r) => r as Map<String, dynamic>,
        isValidCache: _hasNonEmptySearchItems,
        shouldCacheNetworkJson: _hasNonEmptySearchItems,
      );

      if (!mounted || gen != _searchGeneration || state is! SearchSuccess) return;
      final latest = state as SearchSuccess;

      final List<dynamic> rawItems = raw['items'] ?? [];
      final hasNext = (raw['has_next'] as bool?) ?? (rawItems.length >= 25);
      final newItems = rawItems
          .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
          .toList();

      final existingIds = latest.items.map((e) => e.id).toSet();
      final filteredNew =
          newItems.where((e) => !existingIds.contains(e.id)).toList();

      state = latest.copyWith(
        items: [...latest.items, ...filteredNew],
        page: nextPage,
        hasMore: hasNext && newItems.isNotEmpty,
        isLoadingMore: false,
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel ||
          !mounted ||
          gen != _searchGeneration ||
          state is! SearchSuccess) {
        return;
      }
      state = (state as SearchSuccess).copyWith(isLoadingMore: false);
    } catch (_) {
      if (!mounted || gen != _searchGeneration || state is! SearchSuccess) {
        return;
      }
      state = (state as SearchSuccess).copyWith(isLoadingMore: false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _activeCancelToken?.cancel('Disposed');
    super.dispose();
  }
}

final searchProvider = StateNotifierProvider<SearchNotifier, SearchState>((ref) {
  return SearchNotifier(ref, ref.watch(dioProvider));
});

final quickIndexProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'search_quick_index',
    networkFetch: () async {
      final res = await dio.get('/search/quick-index', queryParameters: {'limit': 1200});
      return res.data as Map<String, dynamic>;
    },
    parser: (raw) {
      final items = ((raw as Map<String, dynamic>)['items'] as List<dynamic>? ?? []);
      return items
          .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    },
    isValidCache: (items) => items.isNotEmpty,
    offlineFallback: () => const [],
  );
});

final suggestionsProvider =
    FutureProvider.family<List<String>, String>((ref, prefix) async {
  final clean = prefix.trim();
  if (clean.length < 2) return [];
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  return cache.fetchWithTimestampCache<List<String>>(
    domain: CacheDomain.catalog,
    key: 'search_suggestions_${clean.toLowerCase()}',
    networkFetch: () async {
      final res = await dio.get('/search/suggestions',
          queryParameters: {'q': clean, 'limit': 6});
      return res.data as List<dynamic>;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => (e['title_romaji'] as String?) ?? '')
        .where((s) => s.isNotEmpty)
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
    shouldCacheNetworkJson: (raw) => raw is List && raw.isNotEmpty,
    offlineFallback: () => [],
  );
});

class GenreCount {
  final String genre;
  final int count;
  const GenreCount({required this.genre, required this.count});
}

class TagCount {
  final String tag;
  final int count;
  final String? category;
  final String? description;
  const TagCount({
    required this.tag,
    required this.count,
    this.category,
    this.description,
  });
}

final availableGenresProvider = FutureProvider<List<GenreCount>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  return cache.fetchWithTimestampCache<List<GenreCount>>(
    domain: CacheDomain.catalog,
    key: 'search_available_genres',
    networkFetch: () async {
      final res = await dio.get('/anime/genres');
      return res.data as List<dynamic>;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => GenreCount(
              genre: (e['genre'] as String?) ?? '',
              count: (e['count'] as int?) ?? 0,
            ))
        .where((e) => e.genre.isNotEmpty)
        .toList(),
    isValidCache: (list) => list.isNotEmpty,
    offlineFallback: () => [],
  );
});

class SearchDiscoveryMetadata {
  final List<String> trendingTerms;
  final List<String> genres;
  final List<String> popularTags;

  const SearchDiscoveryMetadata({
    this.trendingTerms = const [],
    this.genres = const [],
    this.popularTags = const [],
  });

  factory SearchDiscoveryMetadata.fromJson(Map<String, dynamic> json) {
    return SearchDiscoveryMetadata(
      trendingTerms: (json['trending_terms'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      genres: (json['genres'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      popularTags: (json['popular_tags'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }
}

final searchDiscoveryProvider = FutureProvider<SearchDiscoveryMetadata>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  return cache.fetchWithTimestampCache<SearchDiscoveryMetadata>(
    domain: CacheDomain.catalog,
    key: 'search_discovery_metadata',
    networkFetch: () async {
      final res = await dio.get('/search/discovery');
      return res.data as Map<String, dynamic>;
    },
    parser: (raw) => SearchDiscoveryMetadata.fromJson(raw as Map<String, dynamic>),
    isValidCache: (m) => m.genres.isNotEmpty || m.trendingTerms.isNotEmpty,
    offlineFallback: () => const SearchDiscoveryMetadata(),
  );
});

final availableTagsProvider = FutureProvider<List<TagCount>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  return cache.fetchWithTimestampCache<List<TagCount>>(
    domain: CacheDomain.catalog,
    key: 'search_available_tags',
    networkFetch: () async {
      final res = await dio.get('/anime/tags', queryParameters: {'limit': 50});
      return res.data as List<dynamic>;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => TagCount(
              tag: (e['tag'] as String?) ?? '',
              count: (e['count'] as int?) ?? 0,
              category: e['category'] as String?,
              description: e['description'] as String?,
            ))
        .where((e) => e.tag.isNotEmpty)
        .toList(),
    isValidCache: (list) => list.isNotEmpty,
    offlineFallback: () => [],
  );
});

/// Incremented by global shell keyboard shortcuts (Ctrl+K / `/`) to focus the Search bar.
final searchFocusRequestProvider = StateProvider<int>((ref) => 0);
