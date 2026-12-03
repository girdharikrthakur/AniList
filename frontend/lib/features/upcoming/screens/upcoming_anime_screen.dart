import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/features/upcoming/providers/upcoming_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/minimalist_loading_screen.dart';

class UpcomingAnimeScreen extends ConsumerStatefulWidget {
  const UpcomingAnimeScreen({super.key});

  @override
  ConsumerState<UpcomingAnimeScreen> createState() =>
      _UpcomingAnimeScreenState();
}

class _UpcomingAnimeScreenState extends ConsumerState<UpcomingAnimeScreen> {
  late final TextEditingController _searchController;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(upcomingSearchQueryProvider),
    );
  }

  @override
  void dispose() {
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

  static String? _filterKeyForRail(String railId) {
    return switch (railId) {
      'scheduled_premieres' => 'Scheduled',
      'in_production' => 'In Production',
      'just_announced' => 'Just Announced',
      'upcoming_movies' => 'Movies',
      'most_anticipated' => null,
      _ => null,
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

  void _resetFilters() {
    ref.read(selectedUpcomingFilterProvider.notifier).state = 'All';
    ref.read(upcomingSortModeProvider.notifier).state =
        UpcomingSortMode.anticipated;
    _searchController.clear();
    ref.read(upcomingSearchQueryProvider.notifier).state = '';
  }

  List<AnimeModel> _collectFilteredItems({
    required UpcomingBundleModel bundle,
    required String activeFilter,
    required String query,
    required UpcomingSortMode sortMode,
  }) {
    final targetRailId = _railIdForFilter(activeFilter);
    final seenIds = <int>{};
    final pool = <AnimeModel>[];

    if (targetRailId != null) {
      for (final rail in bundle.rails) {
        if (rail.id == targetRailId) {
          for (final item in rail.items) {
            if (seenIds.add(item.id)) pool.add(item);
          }
        }
      }
    } else {
      for (final rail in bundle.rails) {
        for (final item in rail.items) {
          if (seenIds.add(item.id)) pool.add(item);
        }
      }
    }

    final q = query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? pool
        : pool.where((a) {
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
    final searchQuery = ref.watch(upcomingSearchQueryProvider);
    final sortMode = ref.watch(upcomingSortModeProvider);
    final screen = ScreenContext.of(context);
    final cardSpacing = screen.horizontalCardSpacing;
    final cardWidth = screen.horizontalCardWidth(spacing: cardSpacing);

    if (bundleAsync.isLoading && !bundleAsync.hasValue) {
      return MinimalistLoadingScreen(
        message: l10n.upcomingLoading,
      );
    }

    if (bundleAsync.hasError && !bundleAsync.hasValue) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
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

    final isGridMode = activeFilter != 'All' ||
        searchQuery.trim().isNotEmpty ||
        sortMode != UpcomingSortMode.anticipated;

    final gridItems = isGridMode
        ? _collectFilteredItems(
            bundle: bundle,
            activeFilter: activeFilter,
            query: searchQuery,
            sortMode: sortMode,
          )
        : const <AnimeModel>[];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          tooltip: l10n.back,
          icon: const Icon(Symbols.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.discover);
            }
          },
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
                l10n.upcomingTitlesCount(bundle.totalUpcoming),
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
            constraints:
                const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                // Anchored Unified Filter, Quick Search & Sort Toolbar
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    6,
                    AppSpacing.lg,
                    8,
                  ),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: AppSurfaces.cardDecoration(context, radius: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Builder(
                          builder: (context) {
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
                                    child: TextField(
                                      controller: _searchController,
                                      onChanged: (val) => ref
                                          .read(upcomingSearchQueryProvider
                                              .notifier)
                                          .state = val,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontSize: 13,
                                      ),
                                      decoration: InputDecoration(
                                        hintText:
                                            'Filter upcoming titles, genres, or years...',
                                        hintStyle: TextStyle(
                                          fontSize: 12.5,
                                          color: colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.72),
                                        ),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        isDense: true,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ),
                                  if (searchQuery.isNotEmpty)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(12),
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

                            final sortDropdown = AniDropdown<UpcomingSortMode>(
                              value: sortMode,
                              width: screen.width >= 560 ? 178 : double.infinity,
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

                            if (screen.width < 560) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  searchBox,
                                  const SizedBox(height: 8),
                                  sortDropdown,
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: searchBox),
                                const SizedBox(width: 10),
                                sortDropdown,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: filterOptions.map((opt) {
                              final key = opt['key'] as String;
                              final label = opt['label'] as String;
                              final icon = opt['icon'] as IconData;
                              final isSelected = activeFilter == key;

                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: AniFilterChip(
                                  isSelected: isSelected,
                                  label: label,
                                  icon: icon,
                                  onTap: () {
                                    ref
                                        .read(selectedUpcomingFilterProvider
                                            .notifier)
                                        .state = key;
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Smoothly Transitioned Overview Rails vs Filtered / Search Grid
                AniContentSwitcher(
                  duration: AppMotion.tabDuration,
                  child: isGridMode
                      ? _buildGridSection(
                          key: ValueKey(
                            'grid_${activeFilter}_${sortMode.name}',
                          ),
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          screen: screen,
                          items: gridItems,
                          activeFilterLabel: activeFilterLabel,
                          searchQuery: searchQuery,
                          onReset: _resetFilters,
                        )
                      : _buildOverviewSection(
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
        if (bundle.heroSlides.isNotEmpty) ...[
          HeroSlideshow(slides: bundle.heroSlides),
          const SizedBox(height: 6),
        ],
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

  Widget _buildGridSection({
    required Key key,
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required ScreenContext screen,
    required List<AnimeModel> items,
    required String activeFilterLabel,
    required String searchQuery,
    required VoidCallback onReset,
  }) {
    final l10n = context.l10n;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final gridWidth =
        screen.width.clamp(240.0, AppBreakpoints.maxContentWidth);

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 4, AppSpacing.lg, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  searchQuery.trim().isNotEmpty
                      ? 'Results for "${searchQuery.trim()}" (${items.length})'
                      : '$activeFilterLabel · ${items.length}',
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
                onPressed: onReset,
              ),
            ],
          ),
        ),
        if (items.isEmpty)
          Padding(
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
                    l10n.upcomingNoTitlesForFilter(activeFilterLabel),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  AniButton.tonal(
                    size: AniButtonSize.small,
                    label: l10n.upcomingViewAll,
                    onPressed: onReset,
                  ),
                ],
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            gridDelegate: AnimeGridDelegate.posterGrid(
              maxWidth: gridWidth,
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
                  heroTag: heroTag,
                  onTap: () => _openAnimeDetail(anime, heroTag),
                ),
              );
            },
          ),
      ],
    );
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

    final railIcon = _resolveIcon(rail.icon);
    final filterJumpKey = _filterKeyForRail(rail.id);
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
                if (filterJumpKey != null)
                  AniButton.ghost(
                    size: AniButtonSize.small,
                    trailingIcon: Symbols.arrow_forward,
                    label: 'See Grid',
                    onPressed: () {
                      ref.read(selectedUpcomingFilterProvider.notifier).state =
                          filterJumpKey;
                    },
                  ),
              ],
            ),
          ),

          const SizedBox(height: 6),

          // Horizontal Scrolling Rail
          SizedBox(
            height: rowHeight,
            child: ListView.separated(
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
                      heroTag: heroTag,
                      onTap: () => _openAnimeDetail(anime, heroTag),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
