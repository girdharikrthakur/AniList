import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/discover/providers/category_paging_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

/// Empty-state shelf and quick-add trending inspiration rail for [WatchlistScreen].
class EmptyWatchlistShelf extends ConsumerWidget {
  final String tabLabel;
  final String statusKey;
  final bool isAuthenticated;
  final bool hasActiveSearch;
  final VoidCallback onClearSearch;

  const EmptyWatchlistShelf({
    super.key,
    required this.tabLabel,
    required this.statusKey,
    required this.isAuthenticated,
    required this.hasActiveSearch,
    required this.onClearSearch,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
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
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
    final posterCardHeight = isCompactCard
        ? (cardWidth * 1.5) + 5 + (32 * textScale) + 2 + (14 * textScale)
        : (cardWidth * 1.5) + 8 + (38 * textScale) + 4 + (18 * textScale);
    final railHeight = posterCardHeight + 8 + 34 + 16;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: AppSurfaces.cardDecoration(context, radius: 16),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hasActiveSearch
                        ? Symbols.search_off
                        : (statusKey == 'COMPLETED'
                            ? Symbols.check_circle
                            : statusKey == 'PLAN_TO_WATCH'
                                ? Symbols.bookmark
                                : Symbols.movie),
                    size: 32,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  hasActiveSearch
                      ? 'No matching titles in $tabLabel'
                      : l10n.watchlistEmptyTitle(tabLabel),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  hasActiveSearch
                      ? 'Clear your search filter to view all entries in this list.'
                      : (!isAuthenticated
                          ? l10n.watchlistEmptyGuest
                          : l10n.watchlistEmptyAuth),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (hasActiveSearch) ...[
                  const SizedBox(height: 14),
                  AniButton.tonal(
                    icon: Symbols.clear,
                    label: 'Clear Filter',
                    onPressed: onClearSearch,
                  ),
                ] else if (!isAuthenticated) ...[
                  const SizedBox(height: 14),
                  AniButton.tonal(
                    icon: Symbols.login,
                    label: l10n.watchlistSignInNow,
                    onPressed: () => context.push(AppRoutes.login),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Symbols.insights, size: 18, color: colorScheme.primary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n.watchlistInspirationHeader,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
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
                  l10n.watchlistExploreMore,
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
                    child: AniStaggeredItem(
                      index: index,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimeCard(
                            anime: anime,
                            onTap: () {
                              context.push(
                                AppRoutes.animeDetailRoute(anime.id),
                                extra: anime,
                              );
                            },
                          ),
                          const SizedBox(height: 6),
                          AniButton.tonal(
                            size: AniButtonSize.small,
                            isFullWidth: true,
                            icon: Symbols.add,
                            label: statusKey == 'WATCHING'
                                ? l10n.watchlistWatchAction
                                : l10n.watchlistAddAction,
                            onPressed: () async {
                              final success = await ref
                                  .read(watchlistProvider.notifier)
                                  .addToWatchlist(
                                    animeId: anime.id,
                                    status: statusKey,
                                  );
                              if (!context.mounted) return;
                              if (success) {
                                InAppNotification.success(
                                  context,
                                  l10n.watchlistAddedToast(
                                    anime.displayTitle,
                                    tabLabel,
                                  ),
                                );
                              } else {
                                InAppNotification.warning(
                                  context,
                                  isAuthenticated
                                      ? l10n.watchlistAddFailedToast(
                                          anime.displayTitle,
                                          tabLabel,
                                        )
                                      : l10n.watchlistSignInToSaveToast,
                                );
                              }
                            },
                          ),
                        ],
                      ),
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
                      borderRadius: BorderRadius.circular(
                        AniSurfaceStyle.buttonRadiusOf(context, compact: true),
                      ),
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
