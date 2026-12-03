import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class CategoryArgs {
  final String title;
  final IconData icon;
  final String categoryType; // 'trending', 'seasonal', 'genre', 'top_rated'
  final String? genre;
  final List<String>? tags;
  final String? season;
  final int? year;

  const CategoryArgs({
    required this.title,
    required this.icon,
    required this.categoryType,
    this.genre,
    this.tags,
    this.season,
    this.year,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryArgs &&
          runtimeType == other.runtimeType &&
          title == other.title &&
          categoryType == other.categoryType &&
          genre == other.genre &&
          (tags?.join(',') ?? '') == (other.tags?.join(',') ?? '') &&
          season == other.season &&
          year == other.year;

  @override
  int get hashCode => Object.hash(title, categoryType, genre, tags?.join(','), season, year);
}

class CategoryPagingState {
  final List<AnimeModel> items;
  final int page;
  final bool hasMore;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final String? error;

  const CategoryPagingState({
    this.items = const [],
    this.page = 1,
    this.hasMore = true,
    this.isInitialLoading = false,
    this.isLoadingMore = false,
    this.error,
  });

  CategoryPagingState copyWith({
    List<AnimeModel>? items,
    int? page,
    bool? hasMore,
    bool? isInitialLoading,
    bool? isLoadingMore,
    String? error,
  }) {
    return CategoryPagingState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: error,
    );
  }
}

String _normalizeFranchise(String title) {
  if (title.isEmpty) return '';
  var t = title.trim().toLowerCase();
  t = t.replaceAll(
    RegExp(
      r'[:\-–—]\s*(season\s*\d+|part\s*\d+|the final.*|shippuuden|shippuden|sennen kessen.*|2nd season|3rd season|4th season|second season|.*arc|.*stage|the movie.*|edgerunners.*)',
      caseSensitive: false,
    ),
    '',
  );
  t = t.replaceAll(
    RegExp(
      r'\s+(season\s*\d+|\d+(st|nd|rd|th)\s+season|second\s+season|\bii\b|\biii\b|\biv\b|\bv\b|\b\d+\b)$',
      caseSensitive: false,
    ),
    '',
  );
  return t.trim();
}

class CategoryPagingNotifier extends StateNotifier<CategoryPagingState> {
  final Ref ref;
  final CategoryArgs args;
  int _generation = 0;

  CategoryPagingNotifier(this.ref, this.args) : super(const CategoryPagingState()) {
    loadInitial();
  }

  Future<void> loadInitial({bool forceRefresh = false}) async {
    final gen = ++_generation;
    state = state.copyWith(
      isInitialLoading: state.items.isEmpty,
      error: null,
    );
    try {
      final (items, hasMore) = await _fetchPage(1, forceRefresh: forceRefresh);
      if (!mounted || gen != _generation) return;
      final seenFranchises = <String>{};
      final dedupedItems = items.where((e) {
        final f = _normalizeFranchise(e.displayTitle);
        return f.isNotEmpty && seenFranchises.add(f);
      }).toList();
      state = state.copyWith(
        items: dedupedItems,
        page: 1,
        hasMore: hasMore,
        isInitialLoading: false,
        error: null,
      );
    } catch (e) {
      if (!mounted || gen != _generation) return;
      state = state.copyWith(
        items: state.items.isNotEmpty ? state.items : const [],
        page: state.items.isNotEmpty ? state.page : 1,
        hasMore: state.items.isNotEmpty ? state.hasMore : false,
        isInitialLoading: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'category list'),
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isInitialLoading) return;
    final gen = _generation;
    state = state.copyWith(isLoadingMore: true, error: null);
    final nextPage = state.page + 1;
    try {
      final (newItems, hasMore) = await _fetchPage(nextPage);
      if (!mounted || gen != _generation) return;
      // Deduplicate by ID and base franchise
      final existingIds = state.items.map((e) => e.id).toSet();
      final existingFranchises = state.items.map((e) => _normalizeFranchise(e.displayTitle)).toSet();
      final filteredNew = newItems.where((e) {
        if (existingIds.contains(e.id)) return false;
        final f = _normalizeFranchise(e.displayTitle);
        return f.isNotEmpty && existingFranchises.add(f);
      }).toList();

      state = state.copyWith(
        items: [...state.items, ...filteredNew],
        page: nextPage,
        hasMore: hasMore && newItems.isNotEmpty,
        isLoadingMore: false,
        error: null,
      );

      // If all new items were franchise duplicates but more pages exist, advance to next page
      if (filteredNew.isEmpty && hasMore && newItems.isNotEmpty) {
        await loadMore();
      }
    } catch (e) {
      if (!mounted || gen != _generation) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'category titles'),
      );
    }
  }

  Future<(List<AnimeModel>, bool)> _fetchPage(int page, {bool forceRefresh = false}) async {
    final dio = ref.read(dioProvider);
    final cache = ref.read(dataCacheServiceProvider);
    final filter18Plus = ref.read(userPreferencesProvider).filter18Plus;
    const perPage = 50;
    final cacheKey =
        'category_${args.categoryType}_${args.genre ?? ""}_${args.tags?.join("_") ?? ""}_${args.season ?? ""}_${args.year ?? ""}_f18_${filter18Plus}_p$page';

    return cache.fetchWithTimestampCache<(List<AnimeModel>, bool)>(
      domain: CacheDomain.catalog,
      key: cacheKey,
      forceRefresh: forceRefresh,
      networkFetch: () async {
        switch (args.categoryType) {
          case 'trending': {
            final res = await dio.get('/anime/trending', queryParameters: {
              'page': page,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            });
            final list = res.data as List<dynamic>;
            return {'items': list, 'has_more': list.length >= perPage};
          }
          case 'seasonal': {
            final res = await dio.get('/anime/seasonal', queryParameters: {
              if (args.season != null) 'season': args.season,
              if (args.year != null) 'year': args.year,
              'page': page,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            });
            final list = res.data as List<dynamic>;
            return {'items': list, 'has_more': list.length >= perPage};
          }
          case 'genre': {
            final res = await dio.get('/anime', queryParameters: {
              if (args.genre != null && args.genre!.isNotEmpty) 'genre': args.genre,
              if (args.tags != null && args.tags!.isNotEmpty) 'tags': args.tags!.join(','),
              'page': page,
              'per_page': perPage,
              'sort': 'popularity',
              'filter_18_plus': filter18Plus,
            });
            final data = res.data;
            if (data is! Map) throw const FormatException('Unexpected response format');
            final list = (data['items'] as List<dynamic>?) ?? [];
            final totalPages = (data['total_pages'] as int?) ?? 1;
            final hasNext = (data['has_next'] as bool?) ??
                (page < totalPages || list.length >= perPage);
            return {'items': list, 'has_more': hasNext};
          }
          case 'top_rated': {
            final res = await dio.get('/anime', queryParameters: {
              'sort': 'score',
              'page': page,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            });
            final data = res.data;
            if (data is! Map) throw const FormatException('Unexpected response format');
            final list = (data['items'] as List<dynamic>?) ?? [];
            final totalPages = (data['total_pages'] as int?) ?? 1;
            final hasNext = (data['has_next'] as bool?) ??
                (page < totalPages || list.length >= perPage);
            return {'items': list, 'has_more': hasNext};
          }
          default: {
            final res = await dio.get('/anime/trending', queryParameters: {
              'page': page,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            });
            final list = res.data as List<dynamic>;
            return {'items': list, 'has_more': list.length >= perPage};
          }
        }
      },
      parser: (raw) {
        final map = raw as Map<String, dynamic>;
        final list = (map['items'] as List<dynamic>?) ?? [];
        final hasMore = (map['has_more'] as bool?) ?? false;
        final items = list
            .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
            .where((a) => !filter18Plus || !a.is18Plus)
            .toList();
        return (items, hasMore);
      },
    );
  }
}

final categoryPagingProvider =
    StateNotifierProvider.family<CategoryPagingNotifier, CategoryPagingState, CategoryArgs>(
  (ref, args) => CategoryPagingNotifier(ref, args),
);
