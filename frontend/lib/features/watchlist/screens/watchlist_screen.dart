import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/discover/providers/category_paging_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class WatchlistScreen extends ConsumerStatefulWidget {
  const WatchlistScreen({super.key});

  @override
  ConsumerState<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends ConsumerState<WatchlistScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _listFilterController = TextEditingController();
  String _listFilterText = '';
  bool _isSearching = false;

  static const List<Map<String, String>> _statusTabs = [
    {'key': 'WATCHING', 'label': 'Watching'},
    {'key': 'PLAN_TO_WATCH', 'label': 'Plan to Watch'},
    {'key': 'COMPLETED', 'label': 'Completed'},
    {'key': 'PAUSED', 'label': 'Paused'},
    {'key': 'DROPPED', 'label': 'Dropped'},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _statusTabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _listFilterController.dispose();
    super.dispose();
  }

  Widget _buildStatItem(BuildContext context, String title, String value, IconData icon, Color iconColor) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: iconColor),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final watchlistState = ref.watch(watchlistProvider);

    Map<String, int> counts = {};
    List<WatchlistEntryModel> allItems = [];

    if (watchlistState is WatchlistLoaded) {
      counts = watchlistState.data.byStatus;
      allItems = watchlistState.data.items;
    } else if (watchlistState is WatchlistLoading && watchlistState.cachedData != null) {
      counts = watchlistState.cachedData!.byStatus;
      allItems = watchlistState.cachedData!.items;
    } else if (watchlistState is WatchlistError && watchlistState.cachedData != null) {
      counts = watchlistState.cachedData!.byStatus;
      allItems = watchlistState.cachedData!.items;
    }

    // Calculate User Statistics
    final totalAnime = allItems.length;
    final totalEpisodes = allItems.fold<int>(0, (sum, e) => sum + e.progress);
    final totalHours = ((totalEpisodes * 24) / 60).toStringAsFixed(1);
    final scoredItems = allItems.where((e) => (e.score != null && e.score! > 0) || (e.anime.avgScore != null));
    final meanScore = scoredItems.isEmpty
        ? '—'
        : (scoredItems.fold<double>(
                  0.0,
                  (sum, e) => sum + (e.score != null && e.score! > 0 ? e.score! : (e.anime.avgScore ?? 0.0)),
                ) /
                scoredItems.length)
            .toStringAsFixed(1);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Watchlist'),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Symbols.close : Symbols.search),
            tooltip: _isSearching ? 'Close search' : 'Filter in watchlist',
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _listFilterController.clear();
                  _listFilterText = '';
                }
              });
            },
          ),
          if (!isAuthenticated)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: AniButton.ghost(
                size: AniButtonSize.small,
                icon: Symbols.login,
                label: 'Sign In',
                onPressed: () => context.push(AppRoutes.login),
              ),
            )
          else
            IconButton(
              icon: const Icon(Symbols.refresh),
              tooltip: 'Refresh',
              onPressed: () => ref.read(watchlistProvider.notifier).fetchWatchlist(),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: Column(
            children: [
              // 1. Stats Bar Hero Card
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: GlassContainer(
                  padding: const EdgeInsets.all(12),
                  borderRadius: BorderRadius.circular(14),
                  child: Row(
                    children: [
                      _buildStatItem(context, 'Total', '$totalAnime', Symbols.movie, colorScheme.primary),
                      const SizedBox(width: 6),
                      _buildStatItem(context, 'Episodes', '$totalEpisodes', Symbols.play_circle, Colors.green),
                      const SizedBox(width: 6),
                      _buildStatItem(context, 'Hours', '$totalHours h', Symbols.schedule, Colors.blue),
                      const SizedBox(width: 6),
                      _buildStatItem(context, 'Rating', meanScore == '—' ? '—' : meanScore, Symbols.leaderboard, Colors.amber),
                    ],
                  ),
                ),
              ),

              if (_isSearching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: AniTextField(
                    controller: _listFilterController,
                    autofocus: true,
                    height: 36,
                    hintText: 'Filter current list by title...',
                    prefixIcon: Symbols.filter_list,
                    showClearButton: true,
                    onChanged: (val) => setState(() => _listFilterText = val),
                  ),
                ),

              // 2. Pill Tab Selector Bar
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  labelColor: colorScheme.onPrimary,
                  unselectedLabelColor: colorScheme.onSurfaceVariant,
                  labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                  unselectedLabelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
                  tabs: _statusTabs.map((tab) {
                    final key = tab['key']!;
                    final label = tab['label']!;
                    final count = counts[key] ?? allItems.where((e) => e.status == key).length;
                    return Tab(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text('$label ($count)'),
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 8),

              // 3. TabBarView for Content
              Expanded(
                child: watchlistState is WatchlistLoading && watchlistState.cachedData == null
                    ? const ShimmerCompactAnimeGrid()
                    : watchlistState is WatchlistError && watchlistState.cachedData == null
                        ? ErrorStateWidget(
                            message: watchlistState.message,
                            onRetry: () => ref.read(watchlistProvider.notifier).fetchWatchlist(),
                          )
                        : TabBarView(
                            controller: _tabController,
                            children: _statusTabs.map((tab) {
                              final statusKey = tab['key']!;
                              var filtered = allItems.where((e) => e.status == statusKey).toList();

                              if (_listFilterText.isNotEmpty) {
                                filtered = filtered
                                    .where((e) => e.anime.displayTitle.toLowerCase().contains(_listFilterText.toLowerCase()))
                                    .toList();
                              }

                              if (filtered.isEmpty) {
                                return _buildEmptyShelf(context, tab['label']!, statusKey, isAuthenticated);
                              }

                              final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);

                              return RefreshIndicator(
                                onRefresh: () => ref.read(watchlistProvider.notifier).fetchWatchlist(),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final w = constraints.maxWidth;
                                    // Mobile (< 640px): Full-width compact progress list
                                    if (w < 640) {
                                      return ListView.separated(
                                        key: PageStorageKey<String>('watchlist_list__mobile'),
                                        scrollCacheExtent: const ScrollCacheExtent.viewport(2.0),
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        itemCount: filtered.length,
                                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                                        itemBuilder: (context, index) {
                                          final entry = filtered[index];
                                          return AnimeCardCompact(
                                            anime: entry.anime,
                                            progress: entry.progress,
                                            onTap: () {
                                              context.push(AppRoutes.animeDetailRoute(entry.animeId), extra: entry.anime);
                                            },
                                            onIncrementProgress: () {
                                              ref.read(watchlistProvider.notifier).incrementProgress(entry.animeId);
                                            },
                                          );
                                        },
                                      );
                                    }

                                    // Tablet & desktop: 2 to 5 columns of compact progress tiles
                                    final cols = w < 1020 ? 2 : (w / 340).floor().clamp(3, 5);
                                    return GridView.builder(
                                      key: PageStorageKey<String>('watchlist_grid_'),
                                      scrollCacheExtent: const ScrollCacheExtent.viewport(2.0),
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        mainAxisExtent: 104 * textScale,
                                        mainAxisSpacing: 12,
                                        crossAxisSpacing: 12,
                                      ),
                                      itemCount: filtered.length,
                                      itemBuilder: (context, index) {
                                        final entry = filtered[index];
                                        return AnimeCardCompact(
                                          anime: entry.anime,
                                          progress: entry.progress,
                                          onTap: () {
                                            context.push(AppRoutes.animeDetailRoute(entry.animeId), extra: entry.anime);
                                          },
                                          onIncrementProgress: () {
                                            ref.read(watchlistProvider.notifier).incrementProgress(entry.animeId);
                                          },
                                        );
                                      },
                                    );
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
    );
  }

  Widget _buildEmptyShelf(BuildContext context, String tabLabel, String statusKey, bool isAuthenticated) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final trendingAsync = ref.watch(trendingAnimeProvider);
    final screen = ScreenContext.of(context);
    final cardSpacing = screen.horizontalCardSpacing;
    final cardWidth = screen.horizontalCardWidth(
      horizontalPadding: 32,
      spacing: cardSpacing,
    );
    final isCompactCard = cardWidth < 120.0;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
    final posterCardHeight = isCompactCard
        ? (cardWidth * 1.5) + 5 + (32 * textScale) + 2 + (14 * textScale)
        : (cardWidth * 1.5) + 8 + (38 * textScale) + 4 + (18 * textScale);
    final railHeight = posterCardHeight + 8 + 34 + 16;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Empty State Badge Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    statusKey == 'COMPLETED'
                        ? Symbols.check_circle
                        : statusKey == 'PLAN_TO_WATCH'
                            ? Symbols.bookmark
                            : Symbols.movie,
                    size: 32,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'No anime in $tabLabel',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  !isAuthenticated
                      ? 'Sign in to sync and manage your personal anime watchlist across all your devices.'
                      : 'Add titles to this list from Discover, Search, or the trending shelf below.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (!isAuthenticated) ...[
                  const SizedBox(height: 14),
                  AniButton.tonal(
                    icon: Symbols.login,
                    label: 'Sign In Now',
                    onPressed: () => context.push(AppRoutes.login),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 28),

          // "Need Inspiration?" Trending Shelf
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Symbols.insights, size: 18, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Need Inspiration? Trending Anime',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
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
                  'Explore More',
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

          trendingAsync.when(
            data: (items) => SizedBox(
              height: railHeight,
              child: ListView.separated(
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                scrollDirection: Axis.horizontal,
                itemCount: items.take(8).length,
                separatorBuilder: (_, _) => SizedBox(width: cardSpacing),
                itemBuilder: (context, index) {
                  final anime = items[index];
                  return SizedBox(
                    width: cardWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimeCard(
                          anime: anime,
                          onTap: () {
                            context.push(AppRoutes.animeDetailRoute(anime.id), extra: anime);
                          },
                        ),
                        const SizedBox(height: 6),
                        AniButton.tonal(
                          size: AniButtonSize.small,
                          isFullWidth: true,
                          icon: Symbols.add,
                          label: statusKey == 'WATCHING' ? 'Watch' : 'Add',
                          onPressed: () async {
                            final success = await ref
                                .read(watchlistProvider.notifier)
                                .addToWatchlist(
                                  animeId: anime.id,
                                  status: statusKey,
                                );
                            if (!context.mounted) return;
                            if (success) {
                              AniToast.success(
                                context,
                                'Added "${anime.displayTitle}" to $tabLabel',
                              );
                            } else {
                              AniToast.warning(
                                context,
                                isAuthenticated
                                    ? 'Could not add "${anime.displayTitle}" to $tabLabel'
                                    : 'Sign in to save anime to your cloud watchlist',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            loading: () => SizedBox(
              height: railHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 4,
                separatorBuilder: (_, _) => SizedBox(width: cardSpacing),
                itemBuilder: (_, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ShimmerAnimeCard(width: cardWidth),
                    const SizedBox(height: 6),
                    ShimmerBox(
                      width: cardWidth,
                      height: 30,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ],
                ),
              ),
            ),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

