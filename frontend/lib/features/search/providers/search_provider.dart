import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/anime_search_matcher.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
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
  Timer? _bgSyncTimer;
  CancelToken? _activeCancelToken;
  int _searchGeneration = 0;
  String _currentQuery = '';
  SearchFilter _currentFilter = const SearchFilter();
  final Map<String, SearchSuccess> _lruCache = {};
  static const int _maxLruEntries = 50;
  List<AnimeModel> _cachedHiveModels = const [];
  DateTime? _cachedHiveBuiltAt;

  SearchNotifier(this._ref, this._dio) : super(const SearchIdle());

  SearchFilter get currentFilter => _currentFilter;
  String get currentQuery => _currentQuery;

  void _cacheResult(String key, SearchSuccess success) {
    if (success.items.isEmpty) return;
    if (_lruCache.length >= _maxLruEntries) {
      _lruCache.remove(_lruCache.keys.first);
    }
    _lruCache[key] = success;
  }

  List<AnimeModel> _collectLocalCatalog({bool forceHiveRescan = false}) {
    final quickIndex = _ref.read(quickIndexProvider).valueOrNull ?? const <AnimeModel>[];
    final now = DateTime.now();
    final hiveCacheExpired = forceHiveRescan ||
        _cachedHiveBuiltAt == null ||
        now.difference(_cachedHiveBuiltAt!) > const Duration(seconds: 15);

    if (hiveCacheExpired) {
      final cache = _ref.read(dataCacheServiceProvider);
      final parsed = <AnimeModel>[];

      void addRawMaps(List<Map<String, dynamic>> maps) {
        for (final raw in maps) {
          try {
            parsed.add(AnimeModel.fromJson(raw));
          } catch (_) {}
        }
      }

      try {
        addRawMaps(cache.readRecentlyViewedMaps());
        addRawMaps(cache.readCachedAnimeMaps(includeUserBox: true));
      } catch (_) {}

      _cachedHiveModels = parsed;
      _cachedHiveBuiltAt = now;
    }

    if (_cachedHiveModels.isEmpty) return quickIndex;
    if (quickIndex.isEmpty) return dedupeAnimeResults(_cachedHiveModels);
    return dedupeAnimeResults([...quickIndex, ..._cachedHiveModels]);
  }

  bool get _filter18Plus => _ref.read(userPreferencesProvider).filter18Plus;

  void resetForPreferenceChange() {
    _lruCache.clear();
    _cachedHiveBuiltAt = null;
    if (_currentQuery.isNotEmpty || _currentFilter.hasFilters) {
      unawaited(refreshIfActive(forceRefresh: true));
    }
  }

  static bool _matchesLocalFilters(
    AnimeModel anime,
    SearchFilter filter, {
    bool filter18Plus = true,
  }) {
    if (filter18Plus && anime.is18Plus) {
      return false;
    }
    if (filter.format != null &&
        (anime.format ?? '').toUpperCase() != filter.format!.toUpperCase()) {
      return false;
    }
    if (filter.status != null &&
        (anime.status ?? '').toUpperCase() != filter.status!.toUpperCase()) {
      return false;
    }
    if (filter.season != null &&
        (anime.season ?? '').toUpperCase() != filter.season!.toUpperCase()) {
      return false;
    }
    if (filter.year != null && anime.seasonYear != filter.year) {
      return false;
    }
    if (filter.minScore != null) {
      final raw = anime.avgScore;
      if (raw == null) return false;
      final normalized = raw > 10.0 ? raw / 10.0 : raw;
      if (normalized < filter.minScore!) return false;
    }
    final animeGenresLower = anime.genres.map((g) => g.toLowerCase()).toSet();
    if (filter.genre != null && !animeGenresLower.contains(filter.genre!.toLowerCase())) {
      return false;
    }
    if (filter.genres != null &&
        !filter.genres!.every((g) => animeGenresLower.contains(g.toLowerCase()))) {
      return false;
    }
    if (filter.audioLanguages != null && filter.audioLanguages!.isNotEmpty) {
      final langsLower = anime.availableLanguages.map((l) => l.toLowerCase()).toSet();
      final anyLang = filter.audioLanguages!.any((l) => langsLower.contains(l.toLowerCase()));
      if (!anyLang) return false;
    }
    if (filter.platforms != null && filter.platforms!.isNotEmpty) {
      final platsLower = anime.watchPlatforms.map((p) => p.toLowerCase()).toList();
      final anyPlat = filter.platforms!.any(
        (target) => platsLower.any((p) => p.contains(target.toLowerCase())),
      );
      if (!anyPlat) return false;
    }
    return true;
  }

  List<AnimeModel> quickSearchLocal(String query, {int limit = 10}) {
    final normalized = normalizeQuery(query);
    return _searchLocalCatalog(
      query: normalized,
      filter: const SearchFilter(),
      limit: limit,
    );
  }

  List<AnimeModel> _searchLocalCatalog({
    required String query,
    required SearchFilter filter,
    int limit = 25,
    bool forceHiveRescan = false,
  }) {
    final catalog = _collectLocalCatalog(forceHiveRescan: forceHiveRescan);
    if (catalog.isEmpty) return const [];

    final filter18Plus = _filter18Plus;
    List<AnimeModel> matched;
    final relevanceById = <int, double>{};
    if (query.isEmpty) {
      matched = catalog
          .where((anime) => _matchesLocalFilters(anime, filter, filter18Plus: filter18Plus))
          .toList();
    } else {
      final resolvedGenre = AnimeSearchMatcher.resolveGenreQuery(query);
      final allowFuzzy = query.length >= 3;
      final scored = <(AnimeModel, double)>[];
      for (final anime in catalog) {
        if (!_matchesLocalFilters(anime, filter, filter18Plus: filter18Plus)) continue;
        final s = AnimeSearchMatcher.scoreQuickIndexMatch(
          anime,
          query,
          resolvedGenre: resolvedGenre,
          allowFuzzyTitle: allowFuzzy,
        );
        if (s > 0.0) {
          scored.add((anime, s));
          relevanceById[anime.id] = s;
        }
      }
      matched = scored.map((e) => e.$1).toList();
    }

    final deduped = dedupeAnimeResults(matched);
    final sortKey = filter.sort;
    if (sortKey == 'score') {
      deduped.sort((a, b) => (b.avgScore ?? 0).compareTo(a.avgScore ?? 0));
    } else if (sortKey == 'year') {
      deduped.sort((a, b) => (b.seasonYear ?? 0).compareTo(a.seasonYear ?? 0));
    } else if (sortKey == 'title') {
      deduped.sort((a, b) => a.titleRomaji.toLowerCase().compareTo(b.titleRomaji.toLowerCase()));
    } else if (query.isNotEmpty) {
      deduped.sort((a, b) {
        final scoreCmp = (relevanceById[b.id] ?? 0.0).compareTo(relevanceById[a.id] ?? 0.0);
        if (scoreCmp != 0) return scoreCmp;
        return (b.popularity ?? 0).compareTo(a.popularity ?? 0);
      });
    } else {
      deduped.sort((a, b) => (b.popularity ?? 0).compareTo(a.popularity ?? 0));
    }

    return deduped.take(limit).toList();
  }

  void onQueryChanged(String query) {
    _currentQuery = normalizeQuery(query);
    _debounce?.cancel();
    _bgSyncTimer?.cancel();

    if (_currentQuery.isEmpty && !_currentFilter.hasFilters) {
      _searchGeneration++;
      _activeCancelToken?.cancel('Cleared search');
      state = const SearchIdle();
      return;
    }

    // 1. Instant Cache Hit Check (0ms)
    final cacheKey = _cacheKey(_buildQueryParams(page: 1));
    final cached = _lruCache[cacheKey];
    if (cached != null && cached.items.isNotEmpty) {
      state = cached.copyWith(isRefining: false);
      return;
    }

    // 2. Instant In-Memory Local Search (< 1ms) across quick index + Hive caches
    final localMatches = _searchLocalCatalog(
      query: _currentQuery,
      filter: _currentFilter,
      limit: 25,
    );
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
      state = SearchSuccess(
        query: _currentQuery,
        items: const [],
        total: 0,
        filter: _currentFilter,
        page: 1,
        hasMore: false,
        isLoadingMore: false,
        isRefining: true,
      );
    }

    // 3. Debounced Full Database + Online Search:
    // Avoid remote network churn on 1-2 char prefixes when instant local matches already exist.
    final skipRemoteShortPrefix =
        _currentQuery.length < 3 && localMatches.isNotEmpty && !_currentFilter.hasFilters;
    if (skipRemoteShortPrefix) {
      _debounce = Timer(const Duration(milliseconds: 180), () {
        if (!mounted || state is! SearchSuccess) return;
        state = (state as SearchSuccess).copyWith(isRefining: false);
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 180), () {
      _executeSearch(showLoading: state is! SearchSuccess);
    });
  }

  /// Immediately executes full search without typing debounce (Enter or "Search Online").
  Future<void> submitSearch(String query, {bool forceOnline = false}) async {
    _currentQuery = normalizeQuery(query);
    _debounce?.cancel();
    _bgSyncTimer?.cancel();

    if (_currentQuery.isEmpty && !_currentFilter.hasFilters) {
      _searchGeneration++;
      _activeCancelToken?.cancel('Cleared search');
      state = const SearchIdle();
      return;
    }

    if (forceOnline) {
      _lruCache.remove(_cacheKey(_buildQueryParams(page: 1)));
    }
    final localMatches = _searchLocalCatalog(
      query: _currentQuery,
      filter: _currentFilter,
      limit: 25,
    );
    if (localMatches.isNotEmpty && state is! SearchSuccess) {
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
    }
    await _executeSearch(
      showLoading: state is! SearchSuccess,
      forceRefresh: forceOnline,
      forceOnline: forceOnline,
    );
  }

  void updateFilter(SearchFilter newFilter) {
    _debounce?.cancel();
    _bgSyncTimer?.cancel();
    _currentFilter = newFilter;
    if (_currentQuery.isNotEmpty || _currentFilter.hasFilters) {
      final localMatches = _searchLocalCatalog(
        query: _currentQuery,
        filter: _currentFilter,
        limit: 25,
      );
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
        _executeSearch(showLoading: false);
      } else {
        _executeSearch(showLoading: true);
      }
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
      'filter_18_plus': _filter18Plus,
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

  static String _normalizeDedupeTitle(String? raw) {
    if (raw == null) return '';
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty || cleaned == 'unknown' || cleaned == 'none' || cleaned == 'tba') {
      return '';
    }
    return cleaned;
  }

  /// Deduplicates anime records by AniList/canonical ID and normalized title,
  /// keeping the richest record across local index and remote API results.
  static List<AnimeModel> dedupeAnimeResults(List<AnimeModel> items) {
    final bestIndexById = <int, int>{};
    final bestIndexByKey = <String, int>{};
    final out = <AnimeModel>[];

    int completenessScore(AnimeModel a) {
      var score = 0;
      if (a.anilistId != null) score += 100;
      if (a.genres.isNotEmpty) score += 20;
      if (a.malId != null) score += 10;
      if (a.avgScore != null) score += 5;
      if (a.season != null) score += 3;
      if (a.watchPlatforms.isNotEmpty) score += 2;
      if (a.availableLanguages.isNotEmpty) score += 2;
      if (a.popularity != null) score += 1;
      return score;
    }

    for (final item in items) {
      final existingById = bestIndexById[item.id];
      if (existingById != null) {
        if (completenessScore(item) > completenessScore(out[existingById])) {
          out[existingById] = item;
        }
        continue;
      }

      final normRomaji = _normalizeDedupeTitle(item.titleRomaji);
      final normEnglish = _normalizeDedupeTitle(item.titleEnglish);
      final baseTitle = normRomaji.isNotEmpty ? normRomaji : normEnglish;
      if (baseTitle.isEmpty) {
        bestIndexById[item.id] = out.length;
        out.add(item);
        continue;
      }
      final key = '$baseTitle|${item.seasonYear ?? 0}|${(item.format ?? '').toUpperCase()}';
      final existingIdx = bestIndexByKey[key];
      if (existingIdx == null) {
        final idx = out.length;
        bestIndexById[item.id] = idx;
        bestIndexByKey[key] = idx;
        out.add(item);
      } else if (completenessScore(item) > completenessScore(out[existingIdx])) {
        bestIndexById.remove(out[existingIdx].id);
        bestIndexById[item.id] = existingIdx;
        out[existingIdx] = item;
      }
    }
    return out;
  }

  static bool _hasNonEmptySearchItems(dynamic payload) {
    return payload is Map &&
        payload['items'] is List &&
        (payload['items'] as List).isNotEmpty;
  }

  /// Re-run current active search only when the user actually has results/filters active.
  /// Preserves active deep pagination (page > 1) so background sync does not drop scrolled items.
  Future<void> refreshIfActive({bool forceRefresh = false}) async {
    if (_currentQuery.isEmpty && !_currentFilter.hasFilters) return;
    if (state is! SearchSuccess) return;
    final success = state as SearchSuccess;
    if (success.page > 1) return;
    if (forceRefresh) {
      _lruCache.remove(_cacheKey(_buildQueryParams(page: 1)));
      _cachedHiveBuiltAt = null;
    }
    await _executeSearch(showLoading: false, forceRefresh: forceRefresh);
  }

  /// Waits briefly after backend signals X-Bg-Sync: 1 so the background remote fetch finishes
  /// before refreshing active search results and warming quickIndexProvider.
  void scheduleBgSyncRefresh() {
    if (_currentQuery.isEmpty && !_currentFilter.hasFilters) return;
    if (state is! SearchSuccess) return;
    _bgSyncTimer?.cancel();
    _bgSyncTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      _cachedHiveBuiltAt = null;
      _ref.invalidate(quickIndexProvider);
      unawaited(refreshIfActive(forceRefresh: true));
    });
  }

  bool _applyOfflineFallback() {
    final localFallback = _searchLocalCatalog(
      query: _currentQuery,
      filter: _currentFilter,
      limit: 50,
      forceHiveRescan: true,
    );
    if (localFallback.isEmpty) return false;
    state = SearchSuccess(
      query: _currentQuery,
      items: localFallback,
      total: localFallback.length,
      filter: _currentFilter,
      page: 1,
      hasMore: false,
      isLoadingMore: false,
      isRefining: false,
    );
    return true;
  }

  Future<void> _executeSearch({
    bool showLoading = true,
    bool forceRefresh = false,
    bool forceOnline = false,
  }) async {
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
      final networkParams = forceOnline
          ? <String, dynamic>{...queryParams, 'force_online': true}
          : queryParams;
      final cache = _ref.read(dataCacheServiceProvider);
      final raw = await cache.fetchWithTimestampCache<Map<String, dynamic>>(
        domain: CacheDomain.catalog,
        key: _cacheKey(queryParams),
        networkFetch: () async {
          final res = await _dio.get(
            '/search',
            queryParameters: networkParams,
            cancelToken: cancelToken,
          );
          return res.data as Map<String, dynamic>;
        },
        parser: (r) => r as Map<String, dynamic>,
        isValidCache: _hasNonEmptySearchItems,
        shouldCacheNetworkJson: _hasNonEmptySearchItems,
        forceRefresh: forceRefresh,
      );

      if (!mounted || gen != _searchGeneration) return;

      final List<dynamic> rawItems = raw['items'] ?? [];
      final total = raw['total'] as int? ?? rawItems.length;

      final rawList = rawItems
          .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
          .where((a) => !_filter18Plus || !a.is18Plus)
          .toList();
      final items = dedupeAnimeResults(rawList);
      final adjustedTotal = items.length < rawList.length
          ? (total - (rawList.length - items.length)).clamp(items.length, total)
          : total;
      final hasNext = (raw['has_next'] as bool?) ?? (rawItems.length >= 25);
      final success = SearchSuccess(
        query: _currentQuery,
        items: items,
        total: adjustedTotal,
        filter: _currentFilter,
        page: 1,
        hasMore: hasNext,
        isLoadingMore: false,
        isRefining: false,
      );
      state = success;
      if (items.isNotEmpty) {
        _cacheResult(_cacheKey(queryParams), success);
        final quickIdx = _ref.read(quickIndexProvider);
        if (quickIdx.hasValue && (quickIdx.valueOrNull?.isEmpty ?? false)) {
          _ref.invalidate(quickIndexProvider);
        }
      }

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
      if (!_applyOfflineFallback()) {
        state = SearchError(
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'search results'),
        );
      }
    } catch (e) {
      if (!mounted || gen != _searchGeneration) return;
      if (!_applyOfflineFallback()) {
        state = SearchError(
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'search results'),
        );
      }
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
          .where((a) => !_filter18Plus || !a.is18Plus)
          .toList();

      final existingIds = latest.items.map((e) => e.id).toSet();
      final filteredNew =
          newItems.where((e) => !existingIds.contains(e.id)).toList();

      final combined = dedupeAnimeResults([...latest.items, ...filteredNew]);

      state = latest.copyWith(
        items: combined,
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
    _bgSyncTimer?.cancel();
    _activeCancelToken?.cancel('Disposed');
    super.dispose();
  }
}

final searchProvider = StateNotifierProvider<SearchNotifier, SearchState>((ref) {
  final notifier = SearchNotifier(ref, ref.watch(dioProvider));
  ref.listen<int>(bgSyncHintSignalProvider, (prev, next) {
    if (prev != null && next != prev) {
      notifier.scheduleBgSyncRefresh();
    }
  });
  ref.listen<bool>(userPreferencesProvider.select((p) => p.filter18Plus), (prev, next) {
    if (prev != null && next != prev) {
      notifier.resetForPreferenceChange();
    }
  });
  return notifier;
});

final quickIndexProvider = FutureProvider<List<AnimeModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'search_quick_index_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get(
        '/search/quick-index',
        queryParameters: {'limit': 1200, 'filter_18_plus': filter18Plus},
      );
      return res.data as Map<String, dynamic>;
    },
    parser: (raw) {
      final items = ((raw as Map<String, dynamic>)['items'] as List<dynamic>? ?? []);
      return items
          .map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((a) => !filter18Plus || !a.is18Plus)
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
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));
  return cache.fetchWithTimestampCache<List<String>>(
    domain: CacheDomain.catalog,
    key: 'search_suggestions_f18_${filter18Plus}_${clean.toLowerCase()}',
    networkFetch: () async {
      final res = await dio.get('/search/suggestions',
          queryParameters: {'q': clean, 'limit': 6, 'filter_18_plus': filter18Plus});
      return res.data as List<dynamic>;
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => (e['title_romaji'] as String?) ?? '')
        .where((s) => s.isNotEmpty)
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
    shouldCacheNetworkJson: (raw) => raw is List && raw.isNotEmpty,
    offlineFallback: () {
      final quickIndex = ref.read(quickIndexProvider).valueOrNull ?? const <AnimeModel>[];
      final local = <AnimeModel>[...quickIndex];
      try {
        for (final raw in cache.readCachedAnimeMaps()) {
          local.add(AnimeModel.fromJson(raw));
        }
      } catch (_) {}
      final deduped = SearchNotifier.dedupeAnimeResults(local)
          .where((a) => !filter18Plus || !a.is18Plus);
      final q = clean.toLowerCase();
      return deduped
          .where((a) =>
              a.titleRomaji.toLowerCase().contains(q) ||
              (a.titleEnglish?.toLowerCase().contains(q) ?? false) ||
              (a.titleNative?.toLowerCase().contains(q) ?? false))
          .map((a) => a.titleRomaji)
          .where((s) => s.isNotEmpty)
          .take(6)
          .toList();
    },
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
  final filter18Plus = ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));
  return cache.fetchWithTimestampCache<SearchDiscoveryMetadata>(
    domain: CacheDomain.catalog,
    key: 'search_discovery_metadata_f18_$filter18Plus',
    networkFetch: () async {
      final res = await dio.get(
        '/search/discovery',
        queryParameters: {'filter_18_plus': filter18Plus},
      );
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
