import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/core/utils/scroll_activity_guard.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/category_screen.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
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
  final FocusNode _searchFocusNode = FocusNode();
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
  static const List<String> _audioLanguages = ['Hindi', 'Tamil', 'Telugu', 'English', 'Japanese'];
  static const List<String> _platforms = [
    'Crunchyroll',
    'Muse Asia',
    'Ani-One',
    'Netflix',
    'Amazon Prime Video',
  ];
  static const List<String> _excludeTagCandidates = [
    'Harem',
    'Male Harem',
    'Female Harem',
    'Love Triangle',
    'Gore',
    'Tragedy',
    'Isekai',
    'Ecchi',
  ];

  static final List<({String label, IconData icon, SearchFilter filter})> _tropePresets = [
    (
      label: 'Kingdom Building',
      icon: Symbols.castle,
      filter: const SearchFilter(
        includeTags: ['Politics', 'Economics', 'Military'],
        tagMode: 'or',
      ),
    ),
    (
      label: 'Slow Life / Farming',
      icon: Symbols.eco,
      filter: const SearchFilter(
        genres: ['Slice of Life'],
        includeTags: ['Agriculture', 'Iyashikei', 'Rural'],
        tagMode: 'or',
      ),
    ),
    (
      label: 'Single Romance / No Harem',
      icon: Symbols.favorite,
      filter: const SearchFilter(
        genres: ['Romance'],
        excludeTags: ['Harem', 'Male Harem', 'Female Harem', 'Love Triangle'],
      ),
    ),
    (
      label: 'Hidden OP Protagonist',
      icon: Symbols.bolt,
      filter: const SearchFilter(
        includeTags: ['Secret Identity', 'Anti-Hero', 'Super Power'],
        tagMode: 'or',
      ),
    ),
  ];

  String _sortLabel(AppLocalizations l10n, String value) => switch (value) {
        'score' => l10n.searchSortScore,
        'trending' => l10n.searchSortTrending,
        'year' => l10n.searchSortYear,
        'title' => l10n.searchSortTitle,
        _ => l10n.searchSortPopularity,
      };

  List<({String label, String value, IconData icon})> _buildSortOptions(AppLocalizations l10n) => [
        (label: l10n.searchSortPopularity, value: 'popularity', icon: Symbols.trending_up),
        (label: l10n.searchSortScore, value: 'score', icon: Symbols.leaderboard),
        (label: l10n.searchSortTrending, value: 'trending', icon: Symbols.bolt),
        (label: l10n.searchSortYear, value: 'year', icon: Symbols.calendar_month),
        (label: l10n.searchSortTitle, value: 'title', icon: Symbols.sort_by_alpha),
      ];

  @override
  void initState() {
    super.initState();
    _scrollController = AniScrollController();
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
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSelectQuery(String query) {
    final normalized = SearchNotifier.normalizeQuery(query);
    _searchController.text = normalized;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: normalized.length),
    );
    ref.read(searchProvider.notifier).onQueryChanged(normalized);
    setState(() {});
  }

  void _onSelectTag(String tag) {
    final current = ref.read(searchProvider.notifier).currentFilter;
    final next = List<String>.from(
      current.includeTags ?? (current.tag != null ? [current.tag!] : const <String>[]),
    );
    if (next.contains(tag)) {
      next.remove(tag);
    } else {
      next.add(tag);
    }
    ref.read(searchProvider.notifier).updateFilter(
      current.copyWith(
        clearTag: true,
        includeTags: next.isNotEmpty ? next : null,
        clearIncludeTags: next.isEmpty,
      ),
    );
  }

  void _applyTropePreset(SearchFilter presetFilter) {
    ref.read(searchProvider.notifier).updateFilter(presetFilter);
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
    final selectedIncludeTags = Set<String>.from(
      currentFilter.includeTags ?? (currentFilter.tag != null ? [currentFilter.tag!] : const <String>[]),
    );
    final selectedExcludeTags = Set<String>.from(currentFilter.excludeTags ?? const <String>[]);
    String selectedTagMode = currentFilter.tagMode ?? 'and';
    final selectedAudioLanguages = Set<String>.from(currentFilter.audioLanguages ?? const <String>[]);
    final selectedPlatforms = Set<String>.from(currentFilter.platforms ?? const <String>[]);
    String? selectedFormat = currentFilter.format;
    String? selectedStatus = currentFilter.status;
    String? selectedSeason = currentFilter.season;
    String selectedSort = currentFilter.sort ?? 'popularity';
    double? selectedMinScore = currentFilter.minScore;

    Widget buildFilterContent(BuildContext context, StateSetter setModalState, {ScrollController? scrollController}) {
      final l10n = context.l10n;
      final theme = Theme.of(context);
      final colorScheme = theme.colorScheme;
      final sortOptions = _buildSortOptions(l10n);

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
                    l10n.searchFilterModalTitle,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              AniButton.ghost(
                size: AniButtonSize.small,
                label: l10n.searchResetAll,
                onPressed: () {
                  setModalState(() {
                    selectedGenres.clear();
                    selectedIncludeTags.clear();
                    selectedExcludeTags.clear();
                    selectedTagMode = 'and';
                    selectedAudioLanguages.clear();
                    selectedPlatforms.clear();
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
          Text(l10n.searchSortOrder, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: sortOptions.map((opt) {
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
              Text(l10n.searchGenresLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              if (selectedGenres.isNotEmpty)
                Text(
                  l10n.searchSelectedCount(selectedGenres.length),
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
                label: AnimeL10nMapper.genre(l10n, genreName),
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

          // 3. Tropes & Tags (Multi-Tag Include / Exclude)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.searchTropesTagsLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AniFilterChip(
                    isSelected: selectedTagMode == 'and',
                    label: 'Match All',
                    onTap: () => setModalState(() => selectedTagMode = 'and'),
                  ),
                  const SizedBox(width: 6),
                  AniFilterChip(
                    isSelected: selectedTagMode == 'or',
                    label: 'Match Any',
                    onTap: () => setModalState(() => selectedTagMode = 'or'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: liveTags.map((tag) {
              final isSel = selectedIncludeTags.contains(tag);
              return AniFilterChip(
                isSelected: isSel,
                icon: Symbols.sell,
                label: tag,
                onTap: () {
                  setModalState(() {
                    if (isSel) {
                      selectedIncludeTags.remove(tag);
                    } else {
                      selectedIncludeTags.add(tag);
                      selectedExcludeTags.remove(tag);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          Text('Exclude Tropes', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <String>{
              ..._excludeTagCandidates,
              ...selectedExcludeTags,
            }.map((tag) {
              final isExcluded = selectedExcludeTags.contains(tag);
              return AniFilterChip(
                isSelected: isExcluded,
                icon: Symbols.block,
                label: tag,
                onTap: () {
                  setModalState(() {
                    if (isExcluded) {
                      selectedExcludeTags.remove(tag);
                    } else {
                      selectedExcludeTags.add(tag);
                      selectedIncludeTags.remove(tag);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 3b. Audio Language & Watch Platform
          Text('Audio Language', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _audioLanguages.map((lang) {
              final isSel = selectedAudioLanguages.contains(lang);
              return AniFilterChip(
                isSelected: isSel,
                icon: Symbols.record_voice_over,
                label: lang,
                onTap: () {
                  setModalState(() {
                    if (isSel) {
                      selectedAudioLanguages.remove(lang);
                    } else {
                      selectedAudioLanguages.add(lang);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          Text('Watch Platform', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _platforms.map((platform) {
              final isSel = selectedPlatforms.contains(platform);
              return AniFilterChip(
                isSelected: isSel,
                icon: Symbols.live_tv,
                label: platform,
                onTap: () {
                  setModalState(() {
                    if (isSel) {
                      selectedPlatforms.remove(platform);
                    } else {
                      selectedPlatforms.add(platform);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 4. Format
          Text(l10n.searchFormatLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _formats.map((fmt) {
              final isSel = selectedFormat == fmt;
              return AniFilterChip(
                label: AnimeL10nMapper.format(l10n, fmt),
                isSelected: isSel,
                onTap: () => setModalState(() => selectedFormat = isSel ? null : fmt),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 5. Airing Status
          Text(l10n.searchStatusLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _statuses.map((st) {
              final isSel = selectedStatus == st;
              return AniFilterChip(
                label: AnimeL10nMapper.airingStatus(l10n, st),
                isSelected: isSel,
                onTap: () => setModalState(() => selectedStatus = isSel ? null : st),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 6. Season
          Text(l10n.searchSeasonLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _seasons.map((season) {
              final isSel = selectedSeason == season;
              return AniFilterChip(
                label: AnimeL10nMapper.season(l10n, season),
                isSelected: isSel,
                onTap: () => setModalState(() => selectedSeason = isSel ? null : season),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 7. Minimum Score
          Text(l10n.searchMinScoreLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              (label: l10n.searchScoreAny, value: null),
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
            label: l10n.searchApplyFilters,
            onPressed: () {
              ref.read(searchProvider.notifier).updateFilter(
                SearchFilter(
                  genres: selectedGenres.isNotEmpty ? selectedGenres.toList() : null,
                  genre: selectedGenres.length == 1 ? selectedGenres.first : null,
                  includeTags: selectedIncludeTags.isNotEmpty ? selectedIncludeTags.toList() : null,
                  excludeTags: selectedExcludeTags.isNotEmpty ? selectedExcludeTags.toList() : null,
                  tagMode: selectedIncludeTags.length > 1 ? selectedTagMode : null,
                  audioLanguages: selectedAudioLanguages.isNotEmpty
                      ? selectedAudioLanguages.toList()
                      : null,
                  platforms: selectedPlatforms.isNotEmpty ? selectedPlatforms.toList() : null,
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

    final l10n = context.l10n;
    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;

    if (isWide) {
      AniDialog.show(
        context: context,
        icon: Symbols.tune,
        title: l10n.searchFilterModalTitle,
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
        title: l10n.searchFilterModalTitle,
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
    ref.listen<int>(searchFocusRequestProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocusNode.requestFocus();
        }
      });
    });

    final l10n = context.l10n;
    final searchState = ref.watch(searchProvider);
    final hasFilters = ref.watch(searchProvider.notifier).currentFilter.hasFilters;
    final currentFilter = ref.watch(searchProvider.notifier).currentFilter;
    final recentSearches = ref.watch(recentSearchesProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final topClearance = AniShellTopBarScope.clearanceOf(context);
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: AniSurfaceStyle.maxContentWidthOf(context)),
            child: Column(
              children: [
                // Unified Full-Width Aligned Search Header
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.aniSpacing.pagePadH,
                    context.aniSpacing.sm + 2.0 + topClearance,
                    context.aniSpacing.pagePadH,
                    context.aniSpacing.sm,
                  ),
                  child: _SearchHeaderBar(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    hasFilters: hasFilters,
                    onQueryChanged: (val) {
                      ref.read(searchProvider.notifier).onQueryChanged(val);
                      setState(() {});
                    },
                    onSubmitted: (val) {
                      ref.read(searchProvider.notifier).submitSearch(val, forceOnline: true);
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
                      child: ShimmerGrid(
                        count: 12,
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        targetExtent: 164.0,
                        minColumns: 3,
                        maxColumns: 14,
                        showResultHeader: true,
                      ),
                    ),
                  SearchError(:final message) => ErrorStateWidget(
                      message: message,
                      onRetry: () => ref.read(searchProvider.notifier).onQueryChanged(_searchController.text),
                    ),
                  SearchSuccess(:final items, :final query, :final total, :final hasMore, :final isLoadingMore, :final isRefining) => items.isEmpty
                      ? (isRefining
                          ? const SingleChildScrollView(
                              child: ShimmerGrid(
                                count: 12,
                                padding: EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.sm,
                                ),
                                targetExtent: 164.0,
                                minColumns: 3,
                                maxColumns: 14,
                                showResultHeader: true,
                              ),
                            )
                          : EmptyStateWidget(
                              icon: Symbols.search_off,
                              title: l10n.searchNoMatchesTitle,
                              message: l10n.searchNoMatchesMessage(query),
                            ))
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final availableWidth = constraints.maxWidth;
                            final textScale = MediaQuery.textScalerOf(context).scale(1.0);

                            return CustomScrollView(
                              key: const PageStorageKey<String>('search_results_scroll_view'),
                              controller: _scrollController,
                              scrollCacheExtent: adaptiveScrollCacheExtent(
                                mobileViewportFactor: 0.75,
                                desktopViewportFactor: 1.5,
                              ),
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                                  sliver: SliverToBoxAdapter(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            query.isNotEmpty
                                                ? l10n.searchFoundResults(total, query)
                                                : l10n.searchShowingFiltered(total),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (query.trim().length >= 3 && !isRefining) ...[
                                          const SizedBox(width: 8),
                                          InkWell(
                                            borderRadius: BorderRadius.circular(999),
                                            onTap: () {
                                              ref.read(searchProvider.notifier).submitSearch(
                                                    query,
                                                    forceOnline: true,
                                                  );
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Symbols.travel_explore,
                                                    size: 13,
                                                    color: colorScheme.primary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Sync online',
                                                    style: TextStyle(
                                                      color: colorScheme.primary,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (hasFilters) ...[
                                          const SizedBox(width: 8),
                                          InkWell(
                                            onTap: () {
                                              ref.read(searchProvider.notifier).updateFilter(const SearchFilter());
                                            },
                                            child: Text(
                                              l10n.searchClearFilters,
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
                                  padding: EdgeInsets.symmetric(
                                    horizontal: MediaQuery.sizeOf(context).width < 760.0
                                        ? 8.0
                                        : context.aniSpacing.pagePadH,
                                    vertical: context.aniSpacing.sm,
                                  ),
                                  sliver: Builder(
                                    builder: (context) {
                                      final padH = MediaQuery.sizeOf(context).width < 760.0
                                          ? 8.0
                                          : context.aniSpacing.pagePadH;
                                      final gridLayout = AnimeGridDelegate.computeLayout(
                                        context: context,
                                        maxWidth: availableWidth,
                                        horizontalPadding: padH * 2,
                                      );
                                      final cardWidth = gridLayout.cardWidth;
                                      final idToIndex = <int, int>{
                                        for (var i = 0; i < items.length; i++) items[i].id: i,
                                      };
                                      return SliverGrid(
                                        gridDelegate: AnimeGridDelegate.posterGrid(
                                          context: context,
                                          maxWidth: availableWidth,
                                          textScale: textScale,
                                          horizontalPadding: padH * 2,
                                        ),
                                        delegate: SliverChildBuilderDelegate(
                                          (context, index) {
                                            final anime = items[index];
                                            final heroTag = 'search_${anime.id}';
                                            return AnimeCard(
                                              key: ValueKey<int>(anime.id),
                                              anime: anime,
                                              cardWidth: cardWidth,
                                              heroTag: heroTag,
                                              onTap: () {
                                                ref.read(analyticsServiceProvider).trackSearchResultClick(
                                                      query: query,
                                                      animeId: anime.id,
                                                      rank: index + 1,
                                                    );
                                                context.push(
                                                  AppRoutes.animeDetailRoute(anime.id),
                                                  extra: {'anime': anime, 'heroTag': heroTag},
                                                );
                                              },
                                            );
                                          },
                                          childCount: items.length,
                                          findChildIndexCallback: (Key key) {
                                            if (key is ValueKey<int>) {
                                              return idToIndex[key.value];
                                            }
                                            return null;
                                          },
                                          addAutomaticKeepAlives: false,
                                          addRepaintBoundaries: true,
                                        ),
                                      );
                                    },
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
                                                  l10n.searchLoadingMore,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: colorScheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            )
                                          : (!hasMore && items.isNotEmpty
                                              ? Text(
                                                  l10n.searchAllLoaded(items.length),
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
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;

    final chips = <Widget>[];

    // Clear All Button
    chips.add(
      AniButton.ghost(
        size: AniButtonSize.small,
        icon: Symbols.close,
        label: l10n.searchClearAll,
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
          label: l10n.searchFilterPrefixGenre(AnimeL10nMapper.genre(l10n, g)),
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

    // Include Tags (multi-tag) & Legacy Single Tag
    final activeIncludeTags = currentFilter.includeTags ??
        (currentFilter.tag != null ? [currentFilter.tag!] : const <String>[]);
    for (final tag in activeIncludeTags) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.sell,
          label: l10n.searchFilterPrefixTag(tag),
          onDeleted: () {
            final next = List<String>.from(activeIncludeTags)..remove(tag);
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(
                clearTag: true,
                includeTags: next.isNotEmpty ? next : null,
                clearIncludeTags: next.isEmpty,
              ),
            );
          },
        ),
      );
    }

    // Exclude Tags
    for (final tag in currentFilter.excludeTags ?? const <String>[]) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.block,
          label: 'Exclude: $tag',
          onDeleted: () {
            final next = List<String>.from(currentFilter.excludeTags!)..remove(tag);
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(
                excludeTags: next.isNotEmpty ? next : null,
                clearExcludeTags: next.isEmpty,
              ),
            );
          },
        ),
      );
    }

    // Audio Languages
    for (final lang in currentFilter.audioLanguages ?? const <String>[]) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.record_voice_over,
          label: 'Audio: $lang',
          onDeleted: () {
            final next = List<String>.from(currentFilter.audioLanguages!)..remove(lang);
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(
                audioLanguages: next.isNotEmpty ? next : null,
                clearAudioLanguages: next.isEmpty,
              ),
            );
          },
        ),
      );
    }

    // Platforms
    for (final platform in currentFilter.platforms ?? const <String>[]) {
      chips.add(
        AniFilterChip(
          isSelected: true,
          icon: Symbols.live_tv,
          label: 'Platform: $platform',
          onDeleted: () {
            final next = List<String>.from(currentFilter.platforms!)..remove(platform);
            ref.read(searchProvider.notifier).updateFilter(
              currentFilter.copyWith(
                platforms: next.isNotEmpty ? next : null,
                clearPlatforms: next.isEmpty,
              ),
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
          label: l10n.searchFilterPrefixFormat(AnimeL10nMapper.format(l10n, currentFilter.format)),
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
          label: l10n.searchFilterPrefixStatus(AnimeL10nMapper.airingStatus(l10n, currentFilter.status)),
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
          label: l10n.searchFilterPrefixSeason(AnimeL10nMapper.season(l10n, currentFilter.season)),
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
          label: l10n.searchFilterPrefixSort(_sortLabel(l10n, currentFilter.sort!)),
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
          label: l10n.searchFilterPrefixMin((currentFilter.minScore! * 10).toInt()),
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
    final l10n = context.l10n;
    final quickChips = [
      (label: l10n.searchChipAll, isSelected: !currentFilter.hasFilters, onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(const SearchFilter());
      }),
      (label: l10n.searchChipTvSeries, isSelected: currentFilter.format == 'TV', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(format: currentFilter.format == 'TV' ? null : 'TV', clearFormat: currentFilter.format == 'TV'),
        );
      }),
      (label: l10n.searchChipMovies, isSelected: currentFilter.format == 'MOVIE', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(format: currentFilter.format == 'MOVIE' ? null : 'MOVIE', clearFormat: currentFilter.format == 'MOVIE'),
        );
      }),
      (label: l10n.searchChipTopAiring, isSelected: currentFilter.status == 'RELEASING', onSelect: () {
        ref.read(searchProvider.notifier).updateFilter(
          currentFilter.copyWith(status: currentFilter.status == 'RELEASING' ? null : 'RELEASING', clearStatus: currentFilter.status == 'RELEASING'),
        );
      }),
      (label: l10n.searchChipCompleted, isSelected: currentFilter.status == 'FINISHED', onSelect: () {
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
    final l10n = context.l10n;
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
                          l10n.searchRecentSearches,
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
                  label: l10n.searchClearAll,
                  onPressed: () => ref.read(recentSearchesProvider.notifier).clearAll(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Recent search history chips (UI-DEF-13: Swipe-to-dismiss support)
            _ExpandableChipGrid(
              targetMinWidth: 168,
              maxColumns: 6,
              items: recentSearches.map((term) {
                return Dismissible(
                  key: ValueKey('recent_$term'),
                  direction: DismissDirection.up,
                  onDismissed: (_) {
                    HapticFeedback.lightImpact();
                    ref.read(recentSearchesProvider.notifier).removeSearch(term);
                  },
                  child: AniFilterChip(
                    expand: true,
                    icon: Symbols.search,
                    label: term,
                    onTap: () => _onSelectQuery(term),
                    onDeleted: () {
                      HapticFeedback.lightImpact();
                      ref.read(recentSearchesProvider.notifier).removeSearch(term);
                    },
                  ),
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
                    l10n.searchTrendingSearches,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _ExpandableChipGrid(
              targetMinWidth: 168,
              maxColumns: 6,
              items: trendingTerms.map((term) {
                return AniFilterChip(
                  expand: true,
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
                          l10n.searchExploreByGenre,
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
                  l10n.searchCategoriesCount(genreNames.length),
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
                    final localizedGenre = AnimeL10nMapper.genre(l10n, genreName);
                    final style = _genreStyle(genreName, colorScheme.primary);
                    return _GenreExploreTile(
                      name: localizedGenre,
                      icon: style.icon,
                      color: AppColors.adaptAccent(context, style.color),
                      onTap: () {
                        context.push(
                          AppRoutes.category,
                          extra: CategoryArgs(
                            title: localizedGenre,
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

          // 3b. Quick Micro-Trope Presets
          Row(
            children: [
              Icon(Symbols.tune, size: 18, color: colorScheme.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Micro-Trope Presets',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ExpandableChipGrid(
            targetMinWidth: 210,
            maxColumns: 4,
            items: _tropePresets.map((preset) {
              return AniFilterChip(
                expand: true,
                icon: preset.icon,
                label: preset.label,
                onTap: () => _applyTropePreset(preset.filter),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),

          // 4. Explore by Popular Tropes & Tags Cloud
          if (popularTags.isNotEmpty) ...[
            Row(
              children: [
                Icon(Symbols.sell, size: 18, color: colorScheme.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n.searchExploreByTropeTag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _ExpandableChipGrid(
              targetMinWidth: 168,
              maxColumns: 6,
              items: popularTags.map((tag) {
                return AniFilterChip(
                  expand: true,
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
                        l10n.searchPopularRightNow,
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
                    extra: CategoryArgs(
                      title: l10n.discoverTrendingAnime,
                      icon: Symbols.trending_up,
                      categoryType: 'trending',
                    ),
                  );
                },
                child: Text(
                  l10n.discoverSeeAll,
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
                          cardWidth: railCardWidth,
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
  final FocusNode? focusNode;
  final bool hasFilters;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onOpenFilters;

  const _SearchHeaderBar({
    required this.controller,
    this.focusNode,
    required this.hasFilters,
    required this.onQueryChanged,
    this.onSubmitted,
    required this.onClear,
    required this.onOpenFilters,
  });

  @override
  State<_SearchHeaderBar> createState() => _SearchHeaderBarState();
}

class _SearchHeaderBarState extends State<_SearchHeaderBar> {
  FocusNode? _ownedFocusNode;
  bool _focused = false;

  FocusNode get _effectiveFocusNode => widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  void _handleFocusChange() {
    if (mounted) setState(() => _focused = _effectiveFocusNode.hasFocus);
  }

  @override
  void initState() {
    super.initState();
    _effectiveFocusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _effectiveFocusNode.removeListener(_handleFocusChange);
    _ownedFocusNode?.dispose();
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
      height: AppDimensions.controlLg + 2,
      decoration: AppSurfaces.cardDecoration(
        context,
        radius: AniSurfaceStyle.inputRadiusOf(context),
        tier: GlassSurfaceTier.primary,
        borderColor: _focused
            ? cs.primary
            : AppSurfaces.borderColor(context, tier: GlassSurfaceTier.primary),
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
            child: AniInputScrollGuard(
              child: TextField(
                controller: widget.controller,
                focusNode: _effectiveFocusNode,
                textInputAction: TextInputAction.search,
                scrollPhysics: aniInputScrollPhysics,
                onChanged: widget.onQueryChanged,
                onSubmitted: widget.onSubmitted,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(SearchNotifier.maxQueryLength),
                ],
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 13.5),
                decoration: aniBorderlessInputDecoration(
                  hintText: context.l10n.searchInputHint,
                  hintStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          ),
          if (widget.controller.text.isNotEmpty)
            IconButton(
              tooltip: context.l10n.searchClearTooltip,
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
              borderRadius: BorderRadius.circular(
                AniSurfaceStyle.buttonRadiusOf(context, compact: true),
              ),
              onTap: widget.onOpenFilters,
              child: Container(
                height: AppDimensions.controlSm,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                decoration: BoxDecoration(
                  color: widget.hasFilters
                      ? cs.primary.withValues(alpha: 0.12)
                      : cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.45 : 0.6),
                  borderRadius: BorderRadius.circular(
                    AniSurfaceStyle.buttonRadiusOf(context, compact: true),
                  ),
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
                        widget.hasFilters
                            ? context.l10n.searchFilteredLabel
                            : context.l10n.searchFiltersLabel,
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
    final enableHover = PlatformGuard.enableHoverEffects;
    final effectiveHovered = enableHover && _hovered;

    final lightBase = Color.lerp(Colors.white, widget.color, effectiveHovered ? 0.16 : 0.10)!;
    final lightLeft = Color.lerp(lightBase, widget.color, effectiveHovered ? 0.16 : 0.12)!;
    final darkRight = Color.lerp(cs.surfaceContainerLow, widget.color, effectiveHovered ? 0.22 : 0.14)!;
    final darkLeft = Color.lerp(darkRight, Colors.black, 0.18)!;

    final tileBody = InkWell(
      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
      onTap: widget.onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
          border: Border.all(
            color: effectiveHovered
                ? widget.color.withValues(alpha: 0.7)
                : (isDark
                    ? widget.color.withValues(alpha: 0.28)
                    : widget.color.withValues(alpha: 0.24)),
            width: effectiveHovered ? 1.4 : 1,
          ),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: isDark ? [darkLeft, darkRight] : [lightLeft, lightBase],
          ),
          boxShadow: [
            if (!isDark && !PlatformGuard.useLightweightShadows)
              BoxShadow(
                color: widget.color.withValues(alpha: effectiveHovered ? 0.14 : 0.06),
                blurRadius: effectiveHovered ? 12 : 6,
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
                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                        context,
                        compact: true,
                      ),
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
                    Icon(
                      Symbols.chevron_right,
                      size: 15,
                      color: effectiveHovered
                          ? widget.color.withValues(alpha: 0.9)
                          : cs.onSurfaceVariant.withValues(alpha: 0.35),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );

    if (!enableHover) return tileBody;

    return MouseRegion(
      onEnter: (_) {
        if (ScrollActivityGuard.isScrolling) return;
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: tileBody,
    );
  }
}

/// Responsive flexible-width chip grid that aligns items into uniform columns and
/// shows a Show more / Show less toggle whenever items exceed two horizontal lines.
class _ExpandableChipGrid extends StatefulWidget {
  final List<Widget> items;
  final double targetMinWidth;
  final int maxColumns;

  const _ExpandableChipGrid({
    required this.items,
    this.targetMinWidth = 168.0,
    this.maxColumns = 6,
  });

  @override
  State<_ExpandableChipGrid> createState() => _ExpandableChipGridState();
}

class _ExpandableChipGridState extends State<_ExpandableChipGrid> {
  static const int _minColumns = 2;
  static const double _spacing = 8.0;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = ((constraints.maxWidth + _spacing) /
                (widget.targetMinWidth + _spacing))
            .floor()
            .clamp(_minColumns, widget.maxColumns);

        final maxCollapsed = cols * 2;
        final hasMore = widget.items.length > maxCollapsed;
        final hiddenCount = widget.items.length - maxCollapsed;
        final visibleItems = (hasMore && !_expanded)
            ? widget.items.take(maxCollapsed).toList()
            : widget.items;

        final rows = <Widget>[];
        for (int i = 0; i < visibleItems.length; i += cols) {
          if (i > 0) rows.add(const SizedBox(height: _spacing));
          rows.add(
            Row(
              children: [
                for (int c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: _spacing),
                  Expanded(
                    child: i + c < visibleItems.length
                        ? visibleItems[i + c]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...rows,
            if (hasMore) ...[
              const SizedBox(height: 6),
              AniButton.ghost(
                size: AniButtonSize.small,
                icon: _expanded ? Symbols.expand_less : Symbols.expand_more,
                label: _expanded ? 'Show less' : 'Show more (+$hiddenCount)',
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            ],
          ],
        );
      },
    );
  }
}
