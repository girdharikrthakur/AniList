import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/features/upcoming/providers/upcoming_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_horizontal_scroll_arrows.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class UpcomingAnimeScreen extends ConsumerStatefulWidget {
  const UpcomingAnimeScreen({super.key});

  @override
  ConsumerState<UpcomingAnimeScreen> createState() =>
      _UpcomingAnimeScreenState();
}

class _UpcomingAnimeScreenState extends ConsumerState<UpcomingAnimeScreen> {
  late final TextEditingController _searchController;
  late final AniScrollController _scrollController;
  bool _isRefreshing = false;

  UpcomingBundleModel? _cachedBundle;
  List<AnimeModel> _cachedDistinctPool = const <AnimeModel>[];
  String? _cachedFilter;
  UpcomingReleaseWindow? _cachedWindow;
  String? _cachedQuery;
  UpcomingSortMode? _cachedSortMode;
  List<AnimeModel> _cachedGridItems = const <AnimeModel>[];

  @override
  void initState() {
    super.initState();
    _scrollController = AniScrollController();
    _searchController = TextEditingController(
      text: ref.read(upcomingSearchQueryProvider),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  static IconData _resolveIcon(String iconName) {
    switch (iconName.toLowerCase()) {
      case 'calendar_month':
      case 'event':
        return Symbols.calendar_month;
      case 'video_settings':
      case 'construction':
        return Symbols.video_settings;
      case 'campaign':
      case 'announcement':
        return Symbols.campaign;
      case 'theaters':
      case 'movie':
        return Symbols.theaters;
      case 'trending_up':
      default:
        return Symbols.trending_up;
    }
  }

  static String? _railIdForFilter(String filterKey) {
    return switch (filterKey) {
      'Scheduled' => 'scheduled_premieres',
      'In Production' => 'in_production',
      'Just Announced' => 'just_announced',
      'Movies' => 'upcoming_movies',
      _ => null,
    };
  }

  static String _filterKeyForRail(String railId) {
    return switch (railId) {
      'scheduled_premieres' => 'Scheduled',
      'in_production' => 'In Production',
      'just_announced' => 'Just Announced',
      'upcoming_movies' => 'Movies',
      'most_anticipated' => 'All',
      _ => 'All',
    };
  }

  static int _seasonRank(String? season) {
    return switch (season?.trim().toUpperCase()) {
      'WINTER' => 0,
      'SPRING' => 1,
      'SUMMER' => 2,
      'FALL' => 3,
      _ => 4,
    };
  }

  Future<void> _handleRefresh({bool showToast = true}) async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await forceRefreshUpcomingBundle(ref);
      if (mounted && showToast) {
        InAppNotification.success(
          context,
          'Upcoming catalog synced with latest releases.',
        );
      }
    } catch (_) {
      if (mounted && showToast) {
        InAppNotification.error(
          context,
          context.l10n.upcomingLoadError,
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.offset <= 0) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(0);
      } else {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 240),
          curve: AppMotion.enterCurve,
        );
      }
    });
  }

  void _resetFilters() {
    ref.read(selectedUpcomingFilterProvider.notifier).state = 'All';
    ref.read(selectedUpcomingWindowProvider.notifier).state =
        UpcomingReleaseWindow.all;
    ref.read(upcomingSortModeProvider.notifier).state =
        UpcomingSortMode.anticipated;
    ref.read(upcomingGridModeActiveProvider.notifier).state = false;
    _searchController.clear();
    ref.read(upcomingSearchQueryProvider.notifier).state = '';
  }

  void _returnToOverview() {
    _resetFilters();
    _scrollToTop();
  }

  void _exitUpcoming() {
    _resetFilters();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.discover);
    }
  }

  void _handleBackNavigation({required bool isGridMode}) {
    if (isGridMode) {
      _returnToOverview();
    } else {
      _exitUpcoming();
    }
  }

  void _openAllCatalogGrid() {
    ref.read(selectedUpcomingFilterProvider.notifier).state = 'All';
    ref.read(selectedUpcomingWindowProvider.notifier).state =
        UpcomingReleaseWindow.all;
    ref.read(upcomingGridModeActiveProvider.notifier).state = true;
    _scrollToTop();
  }

  void _openRailInGrid(String railId) {
    final filterKey = _filterKeyForRail(railId);
    ref.read(selectedUpcomingFilterProvider.notifier).state = filterKey;
    ref.read(selectedUpcomingWindowProvider.notifier).state =
        UpcomingReleaseWindow.all;
    if (railId == 'most_anticipated') {
      ref.read(upcomingSortModeProvider.notifier).state =
          UpcomingSortMode.anticipated;
    }
    ref.read(upcomingGridModeActiveProvider.notifier).state = true;
    _scrollToTop();
  }

  Widget _buildAppBarLeading(
    BuildContext context, {
    required dynamic l10n,
    required bool isGridMode,
  }) {
    return IconButton(
      tooltip: isGridMode ? l10n.upcomingBackToHome : l10n.back,
      icon: const Icon(Symbols.arrow_back),
      onPressed: () => _handleBackNavigation(isGridMode: isGridMode),
    );
  }

  List<AnimeModel> _collectDistinctCatalogPool(UpcomingBundleModel bundle) {
    if (identical(_cachedBundle, bundle) && _cachedDistinctPool.isNotEmpty) {
      return _cachedDistinctPool;
    }
    final seenIds = <int>{};
    final pool = <AnimeModel>[];
    for (final rail in bundle.rails) {
      for (final item in rail.items) {
        if (seenIds.add(item.id)) pool.add(item);
      }
    }
    _cachedDistinctPool = pool;
    return pool;
  }

  List<AnimeModel> _collectFilteredItems({
    required UpcomingBundleModel bundle,
    required String activeFilter,
    required UpcomingReleaseWindow activeWindow,
    required String query,
    required UpcomingSortMode sortMode,
  }) {
    final targetRailId = _railIdForFilter(activeFilter);
    final List<AnimeModel> pool;

    if (targetRailId != null) {
      final seenIds = <int>{};
      final scopedPool = <AnimeModel>[];
      for (final rail in bundle.rails) {
        if (rail.id == targetRailId) {
          for (final item in rail.items) {
            if (seenIds.add(item.id)) scopedPool.add(item);
          }
        }
      }
      pool = scopedPool;
    } else {
      pool = _collectDistinctCatalogPool(bundle);
    }

    final windowPool = activeWindow == UpcomingReleaseWindow.all
        ? pool
        : pool
            .where((a) => UpcomingReleaseWindowHelper.matchesWindow(a, activeWindow))
            .toList();

    final q = query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<AnimeModel>.from(windowPool)
        : windowPool.where((a) {
            if (a.displayTitle.toLowerCase().contains(q)) return true;
            if (a.titleRomaji.toLowerCase().contains(q)) return true;
            if ((a.titleNative ?? '').toLowerCase().contains(q)) return true;
            if ((a.format ?? '').toLowerCase().contains(q)) return true;
            if (a.computedReleaseTag.toLowerCase().contains(q)) return true;
            return a.genres.any((g) => g.toLowerCase().contains(q));
          }).toList();

    switch (sortMode) {
      case UpcomingSortMode.anticipated:
        filtered.sort((a, b) => (b.popularity ?? 0).compareTo(a.popularity ?? 0));
        break;
      case UpcomingSortMode.earliestWindow:
        filtered.sort((a, b) {
          final yearCmp =
              (a.seasonYear ?? 9999).compareTo(b.seasonYear ?? 9999);
          if (yearCmp != 0) return yearCmp;
          final seasonCmp =
              _seasonRank(a.season).compareTo(_seasonRank(b.season));
          if (seasonCmp != 0) return seasonCmp;
          return (b.popularity ?? 0).compareTo(a.popularity ?? 0);
        });
        break;
      case UpcomingSortMode.titleAz:
        filtered.sort(
          (a, b) => a.displayTitle
              .toLowerCase()
              .compareTo(b.displayTitle.toLowerCase()),
        );
        break;
    }

    return filtered;
  }

  void _openAnimeDetail(AnimeModel anime, String heroTag) {
    context.push(
      AppRoutes.animeDetailRoute(anime.id),
      extra: {'anime': anime, 'heroTag': heroTag},
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bundleAsync = ref.watch(upcomingBundleProvider);
    final activeFilter = ref.watch(selectedUpcomingFilterProvider);
    final activeWindow = ref.watch(selectedUpcomingWindowProvider);
    final searchQuery = ref.watch(upcomingSearchQueryProvider);
    final sortMode = ref.watch(upcomingSortModeProvider);
    final explicitGridMode = ref.watch(upcomingGridModeActiveProvider);
    final screen = ScreenContext.of(context);
    final cardSpacing = screen.horizontalCardSpacing;
    final cardWidth = screen.horizontalCardWidth(spacing: cardSpacing);

    if (bundleAsync.isLoading && !bundleAsync.hasValue) {
      return _buildLoadingScaffold(
        context,
        l10n: l10n,
        theme: theme,
        screen: screen,
        cardWidth: cardWidth,
        cardSpacing: cardSpacing,
      );
    }

    if (bundleAsync.hasError && !bundleAsync.hasValue) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          leading: _buildAppBarLeading(
            context,
            l10n: l10n,
            isGridMode: false,
          ),
          title: Text(l10n.upcomingTitle),
        ),
        body: Center(
          child: ErrorStateWidget(
            message: l10n.upcomingLoadError,
            onRetry: () => _handleRefresh(showToast: false),
          ),
        ),
      );
    }

    final bundle = bundleAsync.valueOrNull ??
        const UpcomingBundleModel(heroSlides: [], rails: [], totalUpcoming: 0);
    if (!identical(_cachedBundle, bundle)) {
      _cachedDistinctPool = const <AnimeModel>[];
    }
    final allCatalogPool = _collectDistinctCatalogPool(bundle);

    int countForRail(String railId) {
      for (final r in bundle.rails) {
        if (r.id == railId) return r.items.length;
      }
      return 0;
    }

    final filterOptions = [
      {
        'key': 'All',
        'label': '${l10n.upcomingFilterAll} (${bundle.totalUpcoming})',
        'icon': Symbols.grid_view,
      },
      {
        'key': 'Scheduled',
        'label':
            '${l10n.upcomingFilterScheduled} (${countForRail('scheduled_premieres')})',
        'icon': Symbols.calendar_month,
      },
      {
        'key': 'In Production',
        'label':
            '${l10n.upcomingFilterInProduction} (${countForRail('in_production')})',
        'icon': Symbols.video_settings,
      },
      {
        'key': 'Just Announced',
        'label':
            '${l10n.upcomingFilterJustAnnounced} (${countForRail('just_announced')})',
        'icon': Symbols.campaign,
      },
      {
        'key': 'Movies',
        'label':
            '${l10n.upcomingFilterMovies} (${countForRail('upcoming_movies')})',
        'icon': Symbols.theaters,
      },
    ];

    final activeFilterLabel = (filterOptions.firstWhere(
      (o) => o['key'] == activeFilter,
      orElse: () => filterOptions.first,
    )['label']) as String;

    // Build chronological horizon chips from populated windows in the loaded bundle.
    final windowCounts = <UpcomingReleaseWindow, int>{};
    for (final w in UpcomingReleaseWindow.values) {
      if (w == UpcomingReleaseWindow.all) continue;
      final cnt = allCatalogPool
          .where((a) => UpcomingReleaseWindowHelper.matchesWindow(a, w))
          .length;
      if (cnt > 0) {
        windowCounts[w] = cnt;
      }
    }
    final showWindowBar =
        windowCounts.length >= 2 || activeWindow != UpcomingReleaseWindow.all;

    final isGridMode = explicitGridMode ||
        activeFilter != 'All' ||
        activeWindow != UpcomingReleaseWindow.all ||
        searchQuery.trim().isNotEmpty ||
        sortMode != UpcomingSortMode.anticipated;

    final List<AnimeModel> gridItems;
    if (!isGridMode) {
      gridItems = const <AnimeModel>[];
    } else {
      if (!identical(_cachedBundle, bundle) ||
          _cachedFilter != activeFilter ||
          _cachedWindow != activeWindow ||
          _cachedQuery != searchQuery ||
          _cachedSortMode != sortMode) {
        _cachedBundle = bundle;
        _cachedFilter = activeFilter;
        _cachedWindow = activeWindow;
        _cachedQuery = searchQuery;
        _cachedSortMode = sortMode;
        _cachedGridItems = _collectFilteredItems(
          bundle: bundle,
          activeFilter: activeFilter,
          activeWindow: activeWindow,
          query: searchQuery,
          sortMode: sortMode,
        );
      }
      gridItems = _cachedGridItems;
    }

    final contextBadgeText = !isGridMode
        ? l10n.upcomingTitlesCount(bundle.totalUpcoming)
        : (activeWindow != UpcomingReleaseWindow.all
            ? UpcomingReleaseWindowHelper.labelForWindow(activeWindow)
            : (activeFilter == 'All'
                ? l10n.upcomingFilterAll
                : activeFilter));

    return PopScope(
      canPop: !isGridMode,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (isGridMode) {
          _returnToOverview();
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          leading: _buildAppBarLeading(
            context,
            l10n: l10n,
            isGridMode: isGridMode,
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  l10n.upcomingTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: AppSurfaces.cardDecoration(
                  context,
                  radius: 12,
                  borderColor: colorScheme.primary.withValues(alpha: 0.35),
                ),
                child: Text(
                  contextBadgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        actions: [
          if (screen.width >= 540)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: AniButton.tonal(
                size: AniButtonSize.small,
                icon: Symbols.calendar_month,
                label: l10n.discoverOpenCalendar,
                onPressed: () => context.push(AppRoutes.schedule),
              ),
            )
          else
            IconButton(
              tooltip: l10n.discoverOpenCalendar,
              icon: const Icon(Symbols.calendar_month, size: 20),
              onPressed: () => context.push(AppRoutes.schedule),
            ),
          IconButton(
            tooltip: l10n.upcomingRefreshTooltip,
            icon: _isRefreshing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.primary,
                    ),
                  )
                : const Icon(Symbols.refresh, size: 20),
            onPressed: _isRefreshing ? null : () => _handleRefresh(),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _handleRefresh(showToast: true),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
            ),
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: adaptiveScrollCacheExtent(),
              slivers: [
                // Hero Spotlight leads the Upcoming Home above the fold and collapses cleanly in Grid View
                SliverToBoxAdapter(
                  child: AniContentSwitcher(
                    child: !isGridMode && bundle.heroSlides.isNotEmpty
                        ? Padding(
                            key: const ValueKey('upcoming_hero_visible'),
                            padding: EdgeInsets.only(
                              top: screen.width >= AppBreakpoints.tablet ? 8 : 2,
                              bottom: 8,
                            ),
                            child: HeroSlideshow(slides: bundle.heroSlides),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('upcoming_hero_hidden'),
                          ),
                  ),
                ),

                // Streamlined Discovery, Release Horizon & Filter Toolbar
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      context.aniSpacing.pagePadH,
                      context.aniSpacing.xs + 2.0,
                      context.aniSpacing.pagePadH,
                      context.aniSpacing.sm,
                    ),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.aniSpacing.cardPad,
                        vertical: context.aniSpacing.sm + 2.0,
                      ),
                      decoration: AppSurfaces.cardDecoration(context, radius: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!isGridMode) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    screen.width >= 540
                                        ? l10n.upcomingSubtitle
                                        : l10n.upcomingTitlesCount(
                                            bundle.totalUpcoming,
                                          ),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                AniButton.tonal(
                                  size: AniButtonSize.small,
                                  icon: Symbols.grid_view,
                                  label: l10n.upcomingViewAll,
                                  onPressed: _openAllCatalogGrid,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          LayoutBuilder(
                            builder: (context, toolbarConstraints) {
                              final toolbarW = toolbarConstraints.maxWidth;
                              final isWideRow = toolbarW >= 880;
                              final isMediumRow = toolbarW >= 540;

                              final searchBox = Container(
                                height: AppDimensions.controlMd,
                                decoration: AppSurfaces.panelDecoration(
                                  context,
                                  radius: 10,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                child: Row(
                                  children: [
                                    Icon(
                                      Symbols.search,
                                      size: 18,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: AniInputScrollGuard(
                                        child: TextField(
                                          controller: _searchController,
                                          scrollPhysics: aniInputScrollPhysics,
                                          onChanged: (val) => ref
                                              .read(upcomingSearchQueryProvider
                                                  .notifier)
                                              .state = val,
                                          style:
                                              theme.textTheme.bodyMedium?.copyWith(
                                            fontSize: 13,
                                          ),
                                          decoration: aniBorderlessInputDecoration(
                                            hintText:
                                                'Filter upcoming titles, genres, or years...',
                                            hintStyle: TextStyle(
                                              fontSize: 12.5,
                                              color: colorScheme.onSurfaceVariant
                                                  .withValues(alpha: 0.72),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (searchQuery.isNotEmpty)
                                      InkWell(
                                        borderRadius: AniSurfaceStyle
                                            .badgeBorderRadiusOf(context),
                                        onTap: () {
                                          _searchController.clear();
                                          ref
                                              .read(upcomingSearchQueryProvider
                                                  .notifier)
                                              .state = '';
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Icon(
                                            Symbols.close,
                                            size: 16,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );

                              final filterDropdown = AniDropdown<String>(
                                key: const Key('upcoming_filter_dropdown'),
                                value: activeFilter,
                                width: isWideRow ? 182 : double.infinity,
                                menuMinWidth: 210,
                                prefixIcon: Symbols.filter_list,
                                onChanged: (next) {
                                  ref
                                      .read(selectedUpcomingFilterProvider
                                          .notifier)
                                      .state = next;
                                  if (next != 'All') {
                                    ref
                                        .read(upcomingGridModeActiveProvider
                                            .notifier)
                                        .state = true;
                                  }
                                },
                                items: filterOptions
                                    .map(
                                      (opt) => AniDropdownItem<String>(
                                        value: opt['key'] as String,
                                        label: opt['label'] as String,
                                        icon: opt['icon'] as IconData,
                                      ),
                                    )
                                    .toList(),
                              );

                              final windowDropdown = showWindowBar
                                  ? AniDropdown<UpcomingReleaseWindow>(
                                      key: const Key('upcoming_window_dropdown'),
                                      value: activeWindow,
                                      width: isWideRow ? 172 : double.infinity,
                                      menuMinWidth: 205,
                                      prefixIcon: Symbols.calendar_month,
                                      onChanged: (next) {
                                        ref
                                            .read(selectedUpcomingWindowProvider
                                                .notifier)
                                            .state = next;
                                        if (next != UpcomingReleaseWindow.all) {
                                          ref
                                              .read(
                                                  upcomingGridModeActiveProvider
                                                      .notifier)
                                              .state = true;
                                        }
                                      },
                                      items: [
                                        AniDropdownItem<UpcomingReleaseWindow>(
                                          value: UpcomingReleaseWindow.all,
                                          label: UpcomingReleaseWindowHelper
                                              .labelForWindow(
                                            UpcomingReleaseWindow.all,
                                          ),
                                          icon: Symbols.schedule,
                                        ),
                                        for (final entry in windowCounts.entries)
                                          AniDropdownItem<UpcomingReleaseWindow>(
                                            value: entry.key,
                                            label:
                                                '${UpcomingReleaseWindowHelper.labelForWindow(entry.key)} (${entry.value})',
                                            icon: entry.key ==
                                                    UpcomingReleaseWindow.tba
                                                ? Symbols.event_upcoming
                                                : Symbols.calendar_month,
                                          ),
                                      ],
                                    )
                                  : null;

                              final sortDropdown = AniDropdown<UpcomingSortMode>(
                                key: const Key('upcoming_sort_dropdown'),
                                value: sortMode,
                                width: isWideRow ? 176 : double.infinity,
                                menuMinWidth: 200,
                                prefixIcon: Symbols.sort,
                                onChanged: (next) {
                                  ref
                                      .read(upcomingSortModeProvider.notifier)
                                      .state = next;
                                },
                                items: const [
                                  AniDropdownItem(
                                    value: UpcomingSortMode.anticipated,
                                    label: 'Most Anticipated',
                                    icon: Symbols.trending_up,
                                  ),
                                  AniDropdownItem(
                                    value: UpcomingSortMode.earliestWindow,
                                    label: 'Earliest Release',
                                    icon: Symbols.calendar_month,
                                  ),
                                  AniDropdownItem(
                                    value: UpcomingSortMode.titleAz,
                                    label: 'Title (A-Z)',
                                    icon: Symbols.sort_by_alpha,
                                  ),
                                ],
                              );

                              if (isWideRow) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(child: searchBox),
                                    SizedBox(width: context.aniSpacing.buttonRowGap),
                                    filterDropdown,
                                    if (windowDropdown != null) ...[
                                      SizedBox(width: context.aniSpacing.buttonRowGap),
                                      windowDropdown,
                                    ],
                                    SizedBox(width: context.aniSpacing.buttonRowGap),
                                    sortDropdown,
                                  ],
                                );
                              }

                              if (isMediumRow) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    searchBox,
                                    SizedBox(height: context.aniSpacing.sm),
                                    Row(
                                      children: [
                                        Expanded(child: filterDropdown),
                                        if (windowDropdown != null) ...[
                                          SizedBox(width: context.aniSpacing.buttonRowGap),
                                          Expanded(child: windowDropdown),
                                        ],
                                        SizedBox(width: context.aniSpacing.buttonRowGap),
                                        Expanded(child: sortDropdown),
                                      ],
                                    ),
                                  ],
                                );
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  searchBox,
                                  SizedBox(height: context.aniSpacing.sm),
                                  Row(
                                    children: [
                                      Expanded(child: filterDropdown),
                                      if (windowDropdown != null) ...[
                                        SizedBox(width: context.aniSpacing.buttonRowGap),
                                        Expanded(child: windowDropdown),
                                      ],
                                    ],
                                  ),
                                  SizedBox(height: context.aniSpacing.sm),
                                  sortDropdown,
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                if (isGridMode) ...[
                  ..._buildGridSlivers(
                    key: ValueKey(
                      'grid_${activeFilter}_${activeWindow.name}_${sortMode.name}',
                    ),
                    context: context,
                    theme: theme,
                    colorScheme: colorScheme,
                    screen: screen,
                    items: gridItems,
                    activeFilterLabel: activeFilterLabel,
                    activeWindow: activeWindow,
                    searchQuery: searchQuery,
                    onReturnToOverview: _returnToOverview,
                  ),
                ] else ...[
                  SliverToBoxAdapter(
                    child: _buildOverviewSection(
                      key: const ValueKey('overview_all'),
                      context: context,
                      bundle: bundle,
                      theme: theme,
                      colorScheme: colorScheme,
                      cardWidth: cardWidth,
                      cardSpacing: cardSpacing,
                    ),
                  ),
                ],
                const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildLoadingScaffold(
    BuildContext context, {
    required dynamic l10n,
    required ThemeData theme,
    required ScreenContext screen,
    required double cardWidth,
    required double cardSpacing,
  }) {
    final heroHeight = screen.width >= AppBreakpoints.tablet ? 340.0 : 250.0;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: _buildAppBarLeading(
          context,
          l10n: l10n,
          isGridMode: false,
        ),
        title: Text(l10n.upcomingTitle),
      ),
      body: ShimmerTickerScope(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
            ),
            child: ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: EdgeInsets.only(
                    top: screen.width >= AppBreakpoints.tablet ? 8 : 2,
                    bottom: 8,
                  ),
                  child: ShimmerHeroSlideshow(height: heroHeight),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    6,
                    AppSpacing.lg,
                    8,
                  ),
                  child: SkeletonSurfaceCard(
                    borderRadius: BorderRadius.circular(14),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: ShimmerBox(
                                width: double.infinity,
                                height: AppDimensions.controlMd,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            if (screen.width >= 560) ...[
                              const SizedBox(width: 10),
                              ShimmerBox(
                                width: 178,
                                height: AppDimensions.controlMd,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          child: Row(
                            children: [
                              for (final w in const [76.0, 96.0, 108.0, 92.0]) ...[
                                ShimmerBox(
                                  width: w,
                                  height: AppDimensions.chipHeight,
                                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (var r = 0; r < 2; r++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        ShimmerBox(
                          width: 28,
                          height: 28,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const SizedBox(width: 10),
                        ShimmerBox(
                          width: 170,
                          height: 18,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ],
                    ),
                  ),
                  ShimmerCardRow(cardWidth: cardWidth, spacing: cardSpacing),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewSection({
    required Key key,
    required BuildContext context,
    required UpcomingBundleModel bundle,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required double cardWidth,
    required double cardSpacing,
  }) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (bundle.rails.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 24,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
              decoration: AppSurfaces.cardDecoration(context, radius: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.upcoming,
                    size: 40,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.l10n.upcomingNoTitlesForFilter(
                      context.l10n.upcomingFilterAll,
                    ),
                    style: theme.textTheme.titleSmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          ...bundle.rails.map((rail) {
            return _buildUpcomingRail(
              context: context,
              rail: rail,
              theme: theme,
              colorScheme: colorScheme,
              cardWidth: cardWidth,
              cardSpacing: cardSpacing,
            );
          }),
      ],
    );
  }

  List<Widget> _buildGridSlivers({
    required Key key,
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required ScreenContext screen,
    required List<AnimeModel> items,
    required String activeFilterLabel,
    required UpcomingReleaseWindow activeWindow,
    required String searchQuery,
    required VoidCallback onReturnToOverview,
  }) {
    final l10n = context.l10n;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final contentMaxWidth = AniSurfaceStyle.maxContentWidthOf(context);
    final fallbackGridWidth = contentMaxWidth.isFinite
        ? screen.width.clamp(240.0, contentMaxWidth)
        : screen.width.clamp(240.0, double.infinity);
    final windowLabel = activeWindow == UpcomingReleaseWindow.all
        ? null
        : UpcomingReleaseWindowHelper.labelForWindow(activeWindow);
    final headerText = searchQuery.trim().isNotEmpty
        ? 'Results for "${searchQuery.trim()}" (${items.length})'
        : windowLabel != null
            ? '$activeFilterLabel · $windowLabel · ${items.length}'
            : '$activeFilterLabel · ${items.length}';

    return [
      SliverToBoxAdapter(
        key: key,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 4, AppSpacing.lg, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  headerText,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AniButton.ghost(
                size: AniButtonSize.small,
                icon: Symbols.restart_alt,
                label: 'Reset',
                onPressed: onReturnToOverview,
              ),
            ],
          ),
        ),
      ),
      if (items.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 20,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
              decoration: AppSurfaces.cardDecoration(context, radius: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.search_off,
                    size: 40,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.upcomingNoTitlesForFilter(
                      windowLabel ?? activeFilterLabel,
                    ),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  AniButton.tonal(
                    size: AniButtonSize.small,
                    icon: Symbols.arrow_back,
                    label: l10n.upcomingBackToHome,
                    onPressed: onReturnToOverview,
                  ),
                ],
              ),
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.symmetric(
            horizontal: screen.isMobile ? 8.0 : context.aniSpacing.pagePadH,
          ),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final availableWidth =
                  constraints.crossAxisExtent.isFinite &&
                          constraints.crossAxisExtent > 0
                      ? constraints.crossAxisExtent
                      : fallbackGridWidth;
              final gridLayout = AnimeGridDelegate.computeLayout(
                context: context,
                maxWidth: availableWidth,
                horizontalPadding: 0,
              );
              return SliverGrid.builder(
                addAutomaticKeepAlives: false,
                addRepaintBoundaries: true,
                gridDelegate: AnimeGridDelegate.posterGrid(
                  context: context,
                  maxWidth: availableWidth,
                  horizontalPadding: 0,
                  textScale: textScale,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final anime = items[index];
                  final heroTag = 'upcoming_grid_${anime.id}';
                  return AniStaggeredItem(
                    index: index,
                    child: AnimeCard(
                      anime: anime,
                      cardWidth: gridLayout.cardWidth,
                      heroTag: heroTag,
                      onTap: () => _openAnimeDetail(anime, heroTag),
                    ),
                  );
                },
              );
            },
          ),
        ),
    ];
  }

  Widget _buildUpcomingRail({
    required BuildContext context,
    required UpcomingRailModel rail,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required double cardWidth,
    required double cardSpacing,
  }) {
    if (rail.items.isEmpty) return const SizedBox.shrink();

    final l10n = context.l10n;
    final railIcon = _resolveIcon(rail.icon);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: cardWidth,
      textScale: textScale,
      verticalPadding: 12.0,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: AppSurfaces.cardDecoration(
                    context,
                    radius: 8,
                    borderColor: colorScheme.primary.withValues(alpha: 0.28),
                  ),
                  child: Icon(railIcon, size: 17, color: colorScheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              rail.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.2,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: AppSurfaces.cardDecoration(
                              context,
                              radius: 10,
                            ),
                            child: Text(
                              '${rail.items.length}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (rail.subtitle != null) ...[
                        const SizedBox(height: 1),
                        Text(
                          rail.subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                AniButton.ghost(
                  size: AniButtonSize.small,
                  trailingIcon: Symbols.arrow_forward,
                  label: l10n.upcomingViewAllShort,
                  onPressed: () => _openRailInGrid(rail.id),
                ),
              ],
            ),
          ),

          const SizedBox(height: 6),

          // Horizontal Scrolling Rail
          SizedBox(
            height: rowHeight,
            child: AniHorizontalScrollArrows(
              arrowSize: 32,
              edgeInset: 8,
              builder: (context, scrollCtrl) => ListView.separated(
                key: PageStorageKey<String>('upcoming_rail_${rail.id}'),
                controller: scrollCtrl,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 6,
                ),
                itemCount: rail.items.length,
                separatorBuilder: (context, index) =>
                    SizedBox(width: cardSpacing),
                itemBuilder: (context, index) {
                  final anime = rail.items[index];
                  final heroTag = 'upcoming_${rail.id}_${anime.id}';
                  return SizedBox(
                    width: cardWidth,
                    child: AniStaggeredItem(
                      index: index,
                      child: AnimeCard(
                        anime: anime,
                        cardWidth: cardWidth,
                        heroTag: heroTag,
                        onTap: () => _openAnimeDetail(anime, heroTag),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
