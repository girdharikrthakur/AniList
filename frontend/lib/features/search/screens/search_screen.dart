import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/category_screen.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final ScrollController _scrollController;

  static final Map<String, ({IconData icon, Color color})> _genreVisuals = {
    'Action': (icon: Symbols.swords, color: const Color(0xFFEF4444)),
    'Romance': (icon: Symbols.favorite, color: const Color(0xFFEC4899)),
    'Fantasy': (icon: Symbols.castle, color: const Color(0xFF8B5CF6)),
    'Sci-Fi': (icon: Symbols.rocket_launch, color: const Color(0xFF06B6D4)),
    'Supernatural': (icon: Symbols.nights_stay, color: const Color(0xFF6366F1)),
    'Comedy': (icon: Symbols.mood, color: const Color(0xFFF59E0B)),
    'Mystery': (icon: Symbols.search, color: const Color(0xFF10B981)),
    'Sports': (icon: Symbols.sports_basketball, color: const Color(0xFFF97316)),
    'Slice of Life': (icon: Symbols.local_cafe, color: const Color(0xFF14B8A6)),
    'Psychological': (icon: Symbols.psychology, color: const Color(0xFF9333EA)),
    'Thriller': (icon: Symbols.warning, color: const Color(0xFFE11D48)),
    'Adventure': (icon: Symbols.explore, color: const Color(0xFF3B82F6)),
    'Drama': (icon: Symbols.theater_comedy, color: const Color(0xFFE11D48)),
    'Horror': (icon: Symbols.skull, color: const Color(0xFFDC2626)),
    'Mecha': (icon: Symbols.precision_manufacturing, color: const Color(0xFF0284C7)),
    'Music': (icon: Symbols.music_note, color: const Color(0xFFDB2777)),
  };

  ({IconData icon, Color color}) _genreStyle(String genreName, Color fallbackColor) {
    return _genreVisuals[genreName] ??
        (icon: Symbols.category, color: fallbackColor);
  }

  static const List<String> _formats = ['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'];
  static const List<String> _statuses = ['RELEASING', 'FINISHED', 'NOT_YET_RELEASED'];
  static const List<String> _seasons = ['WINTER', 'SPRING', 'SUMMER', 'FALL'];
  static const List<({String label, String value, IconData icon})> _sortOptions = [
    (label: 'Popularity', value: 'popularity', icon: Symbols.trending_up),
    (label: 'Highest Score', value: 'score', icon: Symbols.leaderboard),
    (label: 'Trending', value: 'trending', icon: Symbols.bolt),
    (label: 'Release Year', value: 'year', icon: Symbols.calendar_month),
    (label: 'Title (A-Z)', value: 'title', icon: Symbols.sort_by_alpha),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    // Pre-warm the compact in-memory index in the background for zero-latency instant search
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(quickIndexProvider);
      }
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final current = _scrollController.position.pixels;
    if (current >= maxScroll - 350) {
      ref.read(searchProvider.notifier).loadNextPage();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSelectQuery(String query) {
    _searchController.text = query;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: query.length),
    );
    ref.read(searchProvider.notifier).onQueryChanged(query);
    setState(() {});
  }

  void _onSelectTag(String tag) {
    final current = ref.read(searchProvider.notifier).currentFilter;
    ref.read(searchProvider.notifier).updateFilter(
      current.copyWith(tag: current.tag == tag ? null : tag, clearTag: current.tag == tag),
    );
  }

  void _showFilterModal() {
    final currentFilter = ref.read(searchProvider.notifier).currentFilter;
    final discovery = ref.read(searchDiscoveryProvider).valueOrNull;
    final liveGenres = (discovery != null && discovery.genres.isNotEmpty)
        ? discovery.genres
        : (ref.read(availableGenresProvider).valueOrNull?.map((e) => e.genre).toList() ??
            const <String>[]);
    final liveTags = (discovery != null && discovery.popularTags.isNotEmpty)
        ? discovery.popularTags
        : (ref.read(availableTagsProvider).valueOrNull?.map((e) => e.tag).toList() ??
            const <String>[]);
    final selectedGenres = Set<String>.from(currentFilter.genres ?? (currentFilter.genre != null ? [currentFilter.genre!] : []));
    String? selectedTag = currentFilter.tag;
    String? selectedFormat = currentFilter.format;
    String? selectedStatus = currentFilter.status;
    String? selectedSeason = currentFilter.season;
    String selectedSort = currentFilter.sort ?? 'popularity';
    double? selectedMinScore = currentFilter.minScore;

    Widget buildFilterContent(BuildContext context, StateSetter setModalState, {ScrollController? scrollController}) {
      final theme = Theme.of(context);
      final colorScheme = theme.colorScheme;

      return ListView(
        controller: scrollController,
        shrinkWrap: scrollController == null,
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Symbols.tune, size: 20, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Filter & Sort Anime',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              AniButton.ghost(
                size: AniButtonSize.small,
                label: 'Reset All',
                onPressed: () {
                  setModalState(() {
                    selectedGenres.clear();
                    selectedTag = null;
                    selectedFormat = null;
                    selectedStatus = null;
                    selectedSeason = null;
                    selectedSort = 'popularity';
                    selectedMinScore = null;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 1. Sort Order
          Text('Sort Order', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _sortOptions.map((opt) {
              final isSel = selectedSort == opt.value;
              return AniFilterChip(
                isSelected: isSel,
                icon: opt.icon,
                label: opt.label,
                onSelected: (_) => setModalState(() => selectedSort = opt.value),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 2. Genres (Multi-Select)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Genres', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              if (selectedGenres.isNotEmpty)
                Text(
                  '${selectedGenres.length} selected',
                  style: TextStyle(fontSize: 11, color: colorScheme.primary, fontWeight: FontWeight.bold),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: liveGenres.map((genreName) {
              final style = _genreStyle(genreName, colorScheme.primary);
              final isSel = selectedGenres.contains(genreName);
              return AniFilterChip(
                label: genreName,
                icon: style.icon,
                isSelected: isSel,
                onTap: () {
                  setModalState(() {
                    if (isSel) {
                      selectedGenres.remove(genreName);
                    } else {
                      selectedGenres.add(genreName);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 3. Tropes & Tags
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Tropes & Tags', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              if (selectedTag != null)
                Text(
                  selectedTag!,
                  style: TextStyle(fontSize: 11, color: colorScheme.primary, fontWeight: FontWeight.bold),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: liveTags.map((tag) {
              final isSel = selectedTag == tag;
              return AniFilterChip(
                isSelected: isSel,
                icon: Symbols.sell,
                label: tag,
                onSelected: (_) => setModalState(() => selectedTag = isSel ? null : tag),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 4. Format
          Text('Format', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _formats.map((fmt) {
              final isSel = selectedFormat == fmt;
              return AniFilterChip(
                label: fmt,
                isSelected: isSel,
                onTap: () => setModalState(() => selectedFormat = isSel ? null : fmt),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 5. Airing Status
          Text('Status', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _statuses.map((st) {
              final isSel = selectedStatus == st;
              return AniFilterChip(
                label: st.replaceAll('_', ' '),
                isSelected: isSel,
                onTap: () => setModalState(() => selectedStatus = isSel ? null : st),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 6. Season
          Text('Season', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _seasons.map((season) {
              final isSel = selectedSeason == season;
              return AniFilterChip(
                label: season,
                isSelected: isSel,
                onTap: () => setModalState(() => selectedSeason = isSel ? null : season),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 7. Minimum Score
          Text('Minimum Score', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              (label: 'Any', value: null),
              (label: '60%+', value: 6.0),
              (label: '70%+', value: 7.0),
              (label: '80%+', value: 8.0),
              (label: '85%+', value: 8.5),
            ].map((scoreItem) {
              final isSel = selectedMinScore == scoreItem.value;
              return AniFilterChip(
                isSelected: isSel,
                label: scoreItem.label,
                onSelected: (_) => setModalState(() => selectedMinScore = scoreItem.value),
              );
            }).toList(),
          ),
          const SizedBox(height: 28),

          AniButton.primary(
            isFullWidth: true,
            icon: Symbols.check,
            label: 'Apply Filters',
            onPressed: () {
              ref.read(searchProvider.notifier).updateFilter(
                SearchFilter(
                  genres: selectedGenres.isNotEmpty ? selectedGenres.toList() : null,
                  genre: selectedGenres.length == 1 ? selectedGenres.first : null,
                  tag: selectedTag,
                  format: selectedFormat,
                  status: selectedStatus,
                  season: selectedSeason,
                  sort: selectedSort == 'popularity' ? null : selectedSort,
                  minScore: selectedMinScore,
                ),
              );
              Navigator.of(context).pop();
            },
          ),
        ],
      );
    }

    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;

    if (isWide) {
      AniDialog.show(
        context: context,
        icon: Symbols.tune,
        title: 'Filter & Sort Anime',
        maxWidth: 520,
        child: StatefulBuilder(
          builder: (context, setModalState) {
            return ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 560),
              child: buildFilterContent(context, setModalState),
            );
          },
        ),
      );
    } else {
      AniBottomSheet.show(
        context: context,
        icon: Symbols.tune,
        title: 'Filter & Sort Anime',
        child: StatefulBuilder(
          builder: (context, setModalState) {
            return buildFilterContent(context, setModalState);
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(searchProvider);
    final hasFilters = ref.watch(searchProvider.notifier).currentFilter.hasFilters;
    final currentFilter = ref.watch(searchProvider.notifier).currentFilter;
    final recentSearches = ref.watch(recentSearchesProvider);
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
            child: Column(
              children: [
                // Unified Full-Width Aligned Search Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: _SearchHeaderBar(
                    controller: _searchController,
                    hasFilters: hasFilters,
                    onQueryChanged: (val) {
                      ref.read(searchProvider.notifier).onQueryChanged(val);
                      setState(() {});
                    },
                    onClear: () {
                      _searchController.clear();
                      ref.read(searchProvider.notifier).onQueryChanged('');
                      setState(() {});
                    },
                    onOpenFilters: _showFilterModal,
                  ),
                ),

                // Active Filter Chips Ribbon
                if (hasFilters)
                  _buildActiveFilterRibbon(context, currentFilter)
                else
                  _buildQuickFilterRibbon(context, currentFilter),

                // Instant Search Background Refining Progress Indicator
                if (searchState is SearchSuccess && searchState.isRefining)
                  LinearProgressIndicator(
                    minHeight: 2,
                    backgroundColor: Colors.transparent,
                    color: colorScheme.primary.withValues(alpha: 0.8),
                  )
                else
                  const SizedBox(height: 2),

              // Main Body
              Expanded(
                child: AniContentSwitcher(
                  duration: AppMotion.tabDuration,
                  animateSize: false,
                  child: KeyedSubtree(
                    key: ValueKey(searchState.runtimeType),
                    child: switch (searchState) {
                  SearchIdle() => _buildIdleDiscoveryHub(context, recentSearches),
                  SearchLoading() => const SingleChildScrollView(
                      child: ShimmerGrid(count: 12, aspectRatio: 0.48),
                    ),
                  SearchError(:final message) => ErrorStateWidget(
                      message: message,
                      onRetry: () => ref.read(searchProvider.notifier).onQueryChanged(_searchController.text),
                    ),
                  SearchSuccess(:final items, :final query, :final total, :final hasMore, :final isLoadingMore) => items.isEmpty
                      ? EmptyStateWidget(
                          icon: Symbols.search_off,
                          title: 'No anime matches found',
                          message: 'No results for "$query". Try adjusting filters or keywords.',
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final availableWidth = constraints.maxWidth;
                            final textScale = MediaQuery.textScalerOf(context).scale(1.0);

                            return CustomScrollView(
                              key: const PageStorageKey<String>('search_results_scroll_view'),
                              controller: _scrollController,
                              scrollCacheExtent: const ScrollCacheExtent.viewport(2.0),
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                                  sliver: SliverToBoxAdapter(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            query.isNotEmpty
                                                ? 'Found $total results for "$query"'
                                                : 'Showing $total filtered anime',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (hasFilters) ...[
                                          const SizedBox(width: 8),
                                          InkWell(
                                            onTap: () {
                                              ref.read(searchProvider.notifier).updateFilter(const SearchFilter());
                                            },
                                            child: Text(
                                              'Clear filters',
                                              style: TextStyle(
                                                color: colorScheme.primary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                SliverPadding(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                                  sliver: SliverGrid(
                                    gridDelegate: AnimeGridDelegate.posterGrid(
                                      maxWidth: availableWidth,
                                      textScale: textScale,
                                    ),
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) {
                                        final anime = items[index];
                                        return AnimeCard(
                                          key: ValueKey<int>(anime.id),
                                          anime: anime,
                                          onTap: () {
                                            ref.read(analyticsServiceProvider).trackSearchResultClick(
                                                  query: query,
                                                  animeId: anime.id,
                                                  rank: index + 1,
                                                );
                                            context.push(AppRoutes.animeDetailRoute(anime.id), extra: anime);
                                          },
                                        );
                                      },
                                      childCount: items.length,
                                      findChildIndexCallback: (Key key) {
                                        if (key is ValueKey<int>) {
                                          final idx = items.indexWhere((element) => element.id == key.value);
                                          return idx >= 0 ? idx : null;
                                        }
                                        return null;
                                      },
                                      addAutomaticKeepAlives: true,
                                      addRepaintBoundaries: true,
                                    ),
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 24),
                                    child: Center(
                                      child: isLoadingMore
                                          ? Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Text(
                                                  'Loading more anime...',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: colorScheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            )
                                          : (!hasMore && items.isNotEmpty
                                              ? Text(
                                                  'All results loaded (${items.length} titles)',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: colorScheme.onSurfaceVariant,
                                                  ),
                                                )
                                              : const SizedBox.shrink()),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildActiveFilterRibbon(BuildContext context, SearchFilter currentFilter) {
    final colorScheme = Theme.of(context).colorScheme;

    final chips = <Widget>[];

    // Clear All Button
    chips.add(
      AniButton.ghost(
        size: AniButtonSize.small,
        icon: Symbols.close,
        label: 'Clear All',
        customColor: colorScheme.error,
        onPressed: () => ref.read(searchProvider.notifier).updateFilter(const SearchFilter()),
      ),
    );

    // Genres
    final genres = currentFilter.genres ?? (currentFilter.genre != null ? [currentFilter.genre!] : []);
    for (final g in genres) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.category,
          label: 'Genre: $g',
          onDeleted: () {
            final next = List<String>.from(genres)..remove(g);
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(
                genres: next.isNotEmpty ? next : null,
                clearGenres: next.isEmpty,
                genre: next.length == 1 ? next.first : null,
                clearGenre: next.isEmpty,
              ),
            );
          },
        ),
      );
    }

    // Tag
    if (currentFilter.tag != null) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.sell,
          label: 'Tag: ${currentFilter.tag}',
          onDeleted: () {
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(clearTag: true),
            );
          },
        ),
      );
    }

    // Format
    if (currentFilter.format != null) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.video_library,
          label: 'Format: ${currentFilter.format}',
          onDeleted: () {
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(clearFormat: true),
            );
          },
        ),
      );
    }

    // Status
    if (currentFilter.status != null) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.info,
          label: 'Status: ${currentFilter.status!.replaceAll('_', ' ')}',
          onDeleted: () {
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(clearStatus: true),
            );
          },
        ),
      );
    }

    // Season
    if (currentFilter.season != null) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.calendar_month,
          label: 'Season: ${currentFilter.season}',
          onDeleted: () {
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(clearSeason: true),
            );
          },
        ),
      );
    }

    // Sort
    if (currentFilter.sort != null && currentFilter.sort != 'popularity') {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.sort,
          label: 'Sort: ${currentFilter.sort}',
          onDeleted: () {
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(clearSort: true),
            );
          },
        ),
      );
    }

    // Min Score
    if (currentFilter.minScore != null) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.leaderboard,
          label: 'Min: ${(currentFilter.minScore! * 10).toInt()}%',
          onDeleted: () {
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(clearMinScore: true),
            );
          },
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => chips[index],
      ),
    );
  }

  Widget _buildQuickFilterRibbon(BuildContext context, SearchFilter currentFilter) {
    final quickChips = [
      (label: 'All', isSelected: !currentFilter.hasFilters, onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(const SearchFilter());
      }),
      (label: 'TV Series', isSelected: currentFilter.format == 'TV', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(format: currentFilter.format == 'TV' ? null : 'TV', clearFormat: currentFilter.format == 'TV'),
        );
      }),
      (label: 'Movies', isSelected: currentFilter.format == 'MOVIE', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(format: currentFilter.format == 'MOVIE' ? null : 'MOVIE', clearFormat: currentFilter.format == 'MOVIE'),
        );
      }),
      (label: 'Top Airing', isSelected: currentFilter.status == 'RELEASING', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(status: currentFilter.status == 'RELEASING' ? null : 'RELEASING', clearStatus: currentFilter.status == 'RELEASING'),
        );
      }),
      (label: 'Completed', isSelected: currentFilter.status == 'FINISHED', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(status: currentFilter.status == 'FINISHED' ? null : 'FINISHED', clearStatus: currentFilter.status == 'FINISHED'),
        );
      }),
    ];

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: quickChips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final chip = quickChips[index];
          return AniFilterChip(
            isSelected: chip.isSelected,
            label: chip.label,
            onSelected: (_) => chip.onSelect(),
          );
        },
      ),
    );
  }

  Widget _buildIdleDiscoveryHub(BuildContext context, List<String> recentSearches) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final trendingAsync = ref.watch(trendingAnimeProvider);
    final discoveryAsync = ref.watch(searchDiscoveryProvider);
    final discovery = discoveryAsync.valueOrNull;

    final trendingTerms = (discovery != null && discovery.trendingTerms.isNotEmpty)
        ? discovery.trendingTerms
        : (trendingAsync.valueOrNull?.map((a) => a.displayTitle).take(10).toList() ??
            const <String>[]);
    final genreNames = (discovery != null && discovery.genres.isNotEmpty)
        ? discovery.genres.take(12).toList()
        : (ref.watch(availableGenresProvider).valueOrNull?.map((e) => e.genre).take(12).toList() ??
            const <String>[]);
    final popularTags = (discovery != null && discovery.popularTags.isNotEmpty)
        ? discovery.popularTags
        : (ref.watch(availableTagsProvider).valueOrNull?.map((e) => e.tag).take(20).toList() ??
            const <String>[]);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Recent Searches (If Available)
          if (recentSearches.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Symbols.history, size: 18, color: colorScheme.primary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Recent Searches',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AniButton.ghost(
                  size: AniButtonSize.small,
                  label: 'Clear All',
                  onPressed: () => ref.read(recentSearchesProvider.notifier).clearAll(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: recentSearches.map((term) {
                return AniFilterChip(
                  icon: Symbols.search,
                  label: term,
                  onTap: () => _onSelectQuery(term),
                  onDeleted: () => ref.read(recentSearchesProvider.notifier).removeSearch(term),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),
          ],

          // 2. Trending Searches
          if (trendingTerms.isNotEmpty) ...[
            Row(
              children: [
                Icon(Symbols.trending_up, size: 18, color: colorScheme.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Trending Searches',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: trendingTerms.map((term) {
                return AniFilterChip(
                  icon: Symbols.bolt,
                  label: term,
                  customColor: Colors.amber.shade700,
                  onTap: () => _onSelectQuery(term),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
          ],

          // 3. Explore by Genre Visual Grid
          if (genreNames.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Symbols.category, size: 18, color: colorScheme.primary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Explore by Genre',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${genreNames.length} Categories',
                  style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount = constraints.maxWidth >= 950
                    ? 6
                    : (constraints.maxWidth >= 600
                        ? 4
                        : 3);
                final isCompact = constraints.maxWidth < 600;
                final mainAxisExtent = isCompact
                    ? 50.0
                    : (constraints.maxWidth < 950 ? 54.0 : 62.0);
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisExtent: mainAxisExtent,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: genreNames.length,
                  itemBuilder: (context, index) {
                    final genreName = genreNames[index];
                    final style = _genreStyle(genreName, colorScheme.primary);
                    return _GenreExploreTile(
                      name: genreName,
                      icon: style.icon,
                      color: style.color,
                      onTap: () {
                        context.push(
                          AppRoutes.category,
                          extra: CategoryArgs(
                            title: '$genreName Anime',
                            icon: style.icon,
                            categoryType: 'genre',
                            genre: genreName,
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 28),
          ],

          // 4. Explore by Popular Tropes & Tags Cloud
          if (popularTags.isNotEmpty) ...[
            Row(
              children: [
                Icon(Symbols.sell, size: 18, color: colorScheme.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Explore by Trope & Tag',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: popularTags.map((tag) {
                return AniFilterChip(
                  icon: Symbols.label,
                  label: tag,
                  onTap: () => _onSelectTag(tag),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),
          ],

          // 5. Popular Anime Inspiration Shelf
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Symbols.trending_up, size: 18, color: colorScheme.primary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Popular Right Now',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  context.push(
                    AppRoutes.category,
                    extra: const CategoryArgs(
                      title: 'Trending Anime',
                      icon: Symbols.trending_up,
                      categoryType: 'trending',
                    ),
                  );
                },
                child: Text(
                  'See All',
                  style: TextStyle(
                    color: colorScheme.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final screen = ScreenContext.of(context);
              final railSpacing = screen.horizontalCardSpacing;
              final railCardWidth = screen.horizontalCardWidth(spacing: railSpacing);
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final railHeight = AnimeCard.computeRailHeight(
                cardWidth: railCardWidth,
                textScale: textScale,
                verticalPadding: 16.0,
              );
              return trendingAsync.when(
                data: (animeList) => SizedBox(
                  height: railHeight,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
                    itemCount: animeList.take(8).length,
                    separatorBuilder: (_, _) => SizedBox(width: railSpacing),
                    itemBuilder: (context, index) {
                      final anime = animeList[index];
                      return SizedBox(
                        width: railCardWidth,
                        child: AnimeCard(
                          anime: anime,
                          onTap: () {
                            context.push(AppRoutes.animeDetailRoute(anime.id), extra: anime);
                          },
                        ),
                      );
                    },
                  ),
                ),
                loading: () => SizedBox(
                  height: railHeight,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
                    itemCount: 4,
                    separatorBuilder: (_, _) => SizedBox(width: railSpacing),
                    itemBuilder: (_, _) => ShimmerAnimeCard(width: railCardWidth),
                  ),
                ),
                error: (_, _) => const SizedBox.shrink(),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}

class _SearchHeaderBar extends StatefulWidget {
  final TextEditingController controller;
  final bool hasFilters;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClear;
  final VoidCallback onOpenFilters;

  const _SearchHeaderBar({
    required this.controller,
    required this.hasFilters,
    required this.onQueryChanged,
    required this.onClear,
    required this.onOpenFilters,
  });

  @override
  State<_SearchHeaderBar> createState() => _SearchHeaderBarState();
}

class _SearchHeaderBarState extends State<_SearchHeaderBar> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() => _focused = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isWide = MediaQuery.sizeOf(context).width >= 600;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 50,
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerHigh.withValues(alpha: 0.72) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _focused
              ? cs.primary
              : (isDark ? Colors.white.withValues(alpha: 0.10) : cs.outlineVariant),
          width: _focused ? 1.5 : 1,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: _focused ? 0.08 : 0.04),
              blurRadius: _focused ? 14 : 8,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Icon(
            Symbols.search,
            size: 20,
            color: _focused ? cs.primary : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focusNode,
              onChanged: widget.onQueryChanged,
              style: theme.textTheme.bodyLarge?.copyWith(fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Search anime by title, tag, genre...',
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                  fontSize: 13.5,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (widget.controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              icon: Icon(Symbols.close, size: 18, color: cs.onSurfaceVariant),
              onPressed: widget.onClear,
            ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: cs.outlineVariant.withValues(alpha: 0.6),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: widget.onOpenFilters,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: widget.hasFilters
                      ? cs.primary.withValues(alpha: 0.12)
                      : cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.45 : 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.hasFilters ? Symbols.filter_alt : Symbols.tune,
                      size: 17,
                      color: widget.hasFilters ? cs.primary : cs.onSurface,
                    ),
                    if (isWide) ...[
                      const SizedBox(width: 6),
                      Text(
                        widget.hasFilters ? 'Filtered' : 'Filters',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: widget.hasFilters ? cs.primary : cs.onSurface,
                        ),
                      ),
                    ],
                    if (widget.hasFilters) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GenreExploreTile extends StatefulWidget {
  final String name;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _GenreExploreTile({
    required this.name,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_GenreExploreTile> createState() => _GenreExploreTileState();
}

class _GenreExploreTileState extends State<_GenreExploreTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return RepaintBoundary(
      child: MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: isDark
                ? cs.surfaceContainerLow.withValues(alpha: _hovered ? 0.95 : 0.78)
                : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hovered
                  ? widget.color.withValues(alpha: 0.7)
                  : (isDark
                      ? widget.color.withValues(alpha: 0.28)
                      : widget.color.withValues(alpha: 0.24)),
              width: _hovered ? 1.4 : 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                widget.color.withValues(alpha: isDark ? (_hovered ? 0.18 : 0.11) : (_hovered ? 0.11 : 0.05)),
                isDark ? cs.surfaceContainerLow : Colors.white,
              ],
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: widget.color.withValues(alpha: _hovered ? 0.14 : 0.06),
                  blurRadius: _hovered ? 12 : 6,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, tileConstraints) {
              final isVeryNarrow = tileConstraints.maxWidth < 130;
              final showChevron = tileConstraints.maxWidth >= 180;
              final iconBoxSize = isVeryNarrow ? 28.0 : 32.0;
              final iconGlyphSize = isVeryNarrow ? 15.0 : 17.0;

              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isVeryNarrow ? 6 : 10,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Container(
                      width: iconBoxSize,
                      height: iconBoxSize,
                      decoration: BoxDecoration(
                        color: widget.color.withValues(alpha: isDark ? 0.22 : 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(widget.icon, size: iconGlyphSize, color: widget.color),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.name,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: isVeryNarrow ? 11.0 : 12.0,
                          height: 1.15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (showChevron) ...[
                      const SizedBox(width: 4),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: _hovered ? 0.9 : 0.35,
                        child: Icon(
                          Symbols.chevron_right,
                          size: 15,
                          color: _hovered ? widget.color : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          ),
        ),
      ),
    );
  }
}
