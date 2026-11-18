import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/shared/widgets/on_screen_visibility.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/category_screen.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/discover/widgets/top_three_podium.dart';
import 'package:anitrack/features/discover/widgets/conversational_vibe_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/minimalist_loading_screen.dart';

class _DiscoverRailSpec {
  final IconData icon;
  final String title;
  final String subject;
  final String? flagKey;
  final CategoryArgs seeAllArgs;
  final List<AnimeModel> Function(DiscoverBundleData bundle) selector;

  const _DiscoverRailSpec({
    required this.icon,
    required this.title,
    required this.subject,
    this.flagKey,
    required this.seeAllArgs,
    required this.selector,
  });
}

final Map<String, String> _franchiseNormalizationCache = {};

String _normalizeFranchise(String title) {
  if (title.isEmpty) return '';
  final cached = _franchiseNormalizationCache[title];
  if (cached != null) return cached;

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
  final result = t.trim();
  if (_franchiseNormalizationCache.length > 500) {
    _franchiseNormalizationCache.clear();
  }
  _franchiseNormalizationCache[title] = result;
  return result;
}

class _ActiveDiscoverRail {
  final String id;
  final String title;
  final IconData icon;
  final String subject;
  final CategoryArgs seeAllArgs;
  final List<AnimeModel> items;

  const _ActiveDiscoverRail({
    required this.id,
    required this.title,
    required this.icon,
    required this.subject,
    required this.seeAllArgs,
    required this.items,
  });
}

class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  static IconData _resolveRailIcon(String id, String? genre, String title) {
    final lowerId = id.toLowerCase();
    final lowerGenre = (genre ?? '').toLowerCase();
    final lowerTitle = title.toLowerCase();

    if (lowerId == 'trending') return Symbols.trending_up;
    if (lowerId == 'seasonal') return Symbols.calendar_month;
    if (lowerId == 'top_rated') return Symbols.workspace_premium;
    if (lowerId == 'action' || lowerGenre == 'action') return Symbols.sports_martial_arts;
    if (lowerId == 'romance' || lowerGenre == 'romance') return Symbols.favorite;
    if (lowerId == 'slice_of_life' || lowerGenre == 'slice of life') return Symbols.local_cafe;
    if (lowerId == 'psychological' || lowerGenre == 'psychological') return Symbols.psychology;
    if (lowerId == 'sci_fi' || lowerGenre == 'sci-fi') return Symbols.rocket_launch;
    if (lowerGenre.contains('isekai') || lowerTitle.contains('isekai')) return Symbols.cyclone;
    if (lowerGenre.contains('vampire') || lowerTitle.contains('vampire') || lowerTitle.contains('vempire')) return Symbols.bloodtype;
    if (lowerGenre.contains('demon') || lowerTitle.contains('demon')) return Symbols.local_fire_department;
    if (lowerGenre.contains('game') || lowerTitle.contains('game')) return Symbols.sports_esports;
    if (lowerGenre.contains('comedy') || lowerTitle.contains('comedy')) return Symbols.sentiment_very_satisfied;
    if (lowerGenre.contains('fantasy') || lowerTitle.contains('fantasy')) return Symbols.magic_button;
    if (lowerGenre.contains('horror') || lowerTitle.contains('horror')) return Symbols.skull;
    if (lowerGenre.contains('sports') || lowerTitle.contains('sports')) return Symbols.sports_soccer;
    if (lowerGenre.contains('music') || lowerTitle.contains('music')) return Symbols.music_note;
    return Symbols.explore;
  }

  static CategoryArgs _resolveRailSeeAll(DiscoverRailConfigItem rail, IconData icon) {
    if (rail.id == 'trending') {
      return const CategoryArgs(
        title: 'Trending Anime',
        icon: Symbols.trending_up,
        categoryType: 'trending',
      );
    }
    if (rail.id == 'seasonal') {
      return const CategoryArgs(
        title: 'Fall 2024 Anime',
        icon: Symbols.calendar_month,
        categoryType: 'seasonal',
        season: 'FALL',
        year: 2024,
      );
    }
    if (rail.id == 'top_rated') {
      return const CategoryArgs(
        title: 'All-Time Masterpieces',
        icon: Symbols.workspace_premium,
        categoryType: 'top_rated',
      );
    }
    final targetGenre = rail.genre ?? (rail.type == 'genre' ? rail.title : 'Anime');
    return CategoryArgs(
      title: rail.title,
      icon: icon,
      categoryType: 'genre',
      genre: targetGenre,
    );
  }


  static final List<_DiscoverRailSpec> _rails = [
    _DiscoverRailSpec(
      icon: Symbols.trending_up,
      title: 'Trending Now',
      subject: 'trending anime',
      flagKey: 'trending',
      seeAllArgs: const CategoryArgs(
        title: 'Trending Anime',
        icon: Symbols.trending_up,
        categoryType: 'trending',
      ),
      selector: (b) => b.trending,
    ),
    _DiscoverRailSpec(
      icon: Symbols.calendar_month,
      title: 'Fall 2024 Popular',
      subject: 'seasonal anime',
      flagKey: 'seasonal',
      seeAllArgs: const CategoryArgs(
        title: 'Fall 2024 Anime',
        icon: Symbols.calendar_month,
        categoryType: 'seasonal',
        season: 'FALL',
        year: 2024,
      ),
      selector: (b) => b.seasonal,
    ),
    _DiscoverRailSpec(
      icon: Symbols.sports_martial_arts,
      title: 'Top Action & Adventure',
      subject: 'action anime',
      seeAllArgs: const CategoryArgs(
        title: 'Action & Adventure',
        icon: Symbols.sports_martial_arts,
        categoryType: 'genre',
        genre: 'Action',
      ),
      selector: (b) => b.action,
    ),
    _DiscoverRailSpec(
      icon: Symbols.favorite,
      title: 'Romance & Drama Hits',
      subject: 'romance anime',
      seeAllArgs: const CategoryArgs(
        title: 'Romance & Drama',
        icon: Symbols.favorite,
        categoryType: 'genre',
        genre: 'Romance',
      ),
      selector: (b) => b.romance,
    ),
    _DiscoverRailSpec(
      icon: Symbols.workspace_premium,
      title: 'All-Time Masterpieces',
      subject: 'top rated anime',
      flagKey: 'top_rated',
      seeAllArgs: const CategoryArgs(
        title: 'All-Time Masterpieces',
        icon: Symbols.workspace_premium,
        categoryType: 'top_rated',
      ),
      selector: (b) => b.topRated,
    ),
    _DiscoverRailSpec(
      icon: Symbols.local_cafe,
      title: 'Slice of Life & Relaxing',
      subject: 'slice of life anime',
      seeAllArgs: const CategoryArgs(
        title: 'Slice of Life Anime',
        icon: Symbols.local_cafe,
        categoryType: 'genre',
        genre: 'Slice of Life',
      ),
      selector: (b) => b.sliceOfLife,
    ),
    _DiscoverRailSpec(
      icon: Symbols.psychology,
      title: 'Psychological & Mind Games',
      subject: 'psychological anime',
      seeAllArgs: const CategoryArgs(
        title: 'Psychological Anime',
        icon: Symbols.psychology,
        categoryType: 'genre',
        genre: 'Psychological',
      ),
      selector: (b) => b.psychological,
    ),
    _DiscoverRailSpec(
      icon: Symbols.rocket_launch,
      title: 'Sci-Fi & Cyberpunk',
      subject: 'sci-fi anime',
      seeAllArgs: const CategoryArgs(
        title: 'Sci-Fi Anime',
        icon: Symbols.rocket_launch,
        categoryType: 'genre',
        genre: 'Sci-Fi',
      ),
      selector: (b) => b.sciFi,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bundleAsync = ref.watch(discoverBundleProvider);
    final flags = ref.watch(featureFlagsProvider);
    final screen = ScreenContext.of(context);
    final isDesktop = screen.isDesktop;
    final cardSpacing = screen.horizontalCardSpacing;
    final cardWidth = screen.horizontalCardWidth(spacing: cardSpacing);

    // Initial cold boot loading: render minimalist theme-colored loading screen
    if (bundleAsync.isLoading && !bundleAsync.hasValue) {
      return const MinimalistLoadingScreen(
        message: 'Loading anime catalog...',
      );
    }

    if (bundleAsync.hasError && !bundleAsync.hasValue) {
      return Scaffold(
        appBar: isDesktop
            ? null
            : AppBar(
                title: const Text(AppConstants.appName),
              ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ErrorStateWidget.fromError(
              error: bundleAsync.error!,
              subject: 'discover feed',
              onRetry: () => ref.invalidate(discoverBundleProvider),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: isDesktop
          ? null
          : AppBar(
              toolbarHeight: screen.isShortViewport ? 48 : null,
              scrolledUnderElevation: 2,
              title: Row(
                children: [
                  const AniBrandMark(iconSize: 20, padding: 6),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppConstants.appName,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Search Anime',
                  icon: const Icon(Symbols.search),
                  onPressed: () => context.go(AppRoutes.search),
                ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(dataCacheServiceProvider).deleteKey(
                CacheDomain.catalog,
                'discover_bundle_FALL_2024',
              );
          await ref
              .read(dataSyncProvider.notifier)
              .checkAndSync(reason: 'discover_pull_refresh', force: true);
          ref.invalidate(discoverBundleProvider);
          await ref.read(discoverBundleProvider.future);
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
            child: CustomScrollView(
              key: const PageStorageKey<String>('discover_main_scroll_view'),
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.viewport(2.0),
              slivers: [
                if (flags.isSectionEnabled('spotlight'))
                  SliverPadding(
                    padding: EdgeInsets.only(top: isDesktop ? 12 : 0),
                    sliver: SliverToBoxAdapter(
                      child: bundleAsync.when(
                        data: (bundle) => HeroSlideshow(slides: bundle.featured),
                        loading: () {
                          final heroHeight =
                              screen.width >= AppBreakpoints.mobile ? 340.0 : 250.0;
                          return ShimmerHeroSlideshow(height: heroHeight);
                        },
                        error: (e, st) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (flags.isPageEnabled('schedule')) ...[
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          child: InkWell(
                            onTap: () => context.push(AppRoutes.schedule),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    theme.colorScheme.primary.withValues(alpha: 0.15),
                                    theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: theme.colorScheme.primary.withValues(alpha: 0.3),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(Symbols.calendar_clock, color: theme.colorScheme.primary, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Weekly Airing Schedule',
                                          style: theme.textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'Track simulcasts, release countdowns, and upcoming episodes today',
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: theme.colorScheme.onSurfaceVariant,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  AniButton.tonal(
                                    size: AniButtonSize.small,
                                    label: 'Open Calendar',
                                    trailingIcon: Symbols.arrow_forward,
                                    onPressed: () => context.push(AppRoutes.schedule),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      // Community & Discovery Quick Actions Bar
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: Row(
                          children: [
                            ActionChip(
                              avatar: Icon(Symbols.upcoming, size: 16, color: theme.colorScheme.primary),
                              label: const Text('Upcoming Anime', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              onPressed: () => context.push(AppRoutes.upcoming),
                            ),
                            const SizedBox(width: 8),
                            if (flags.isPageEnabled('tournaments')) ...[
                              ActionChip(
                                avatar: const Icon(Symbols.emoji_events, size: 16),
                                label: const Text('Tournaments', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: () => context.push(AppRoutes.tournaments),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (flags.isPageEnabled('tier_list')) ...[
                              ActionChip(
                                avatar: const Icon(Symbols.format_list_numbered, size: 16),
                                label: const Text('Tier List Studio', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: () => context.push(AppRoutes.tierList),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (flags.isPageEnabled('compare')) ...[
                              ActionChip(
                                avatar: const Icon(Symbols.swords, size: 16),
                                label: const Text('Versus Compare', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: () => context.push(AppRoutes.compare),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (flags.isVibeSearchEnabled) ...[
                              ActionChip(
                                avatar: const Icon(Symbols.psychology, size: 16, color: Colors.amber),
                                label: const Text('Vibe Search', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: () => ConversationalVibeSheet.show(context),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (flags.isPageEnabled('watch_party')) ...[
                              ActionChip(
                                avatar: const Icon(Symbols.group_work, size: 16, color: Colors.cyanAccent),
                                label: const Text('Watch Party', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: () => context.push(AppRoutes.watchParty),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      if (flags.isSectionEnabled('hall_of_fame')) ...[
                        const SizedBox(height: 12),
                        const TopThreePodium(),
                      ],
                      if (flags.isSectionEnabled('recommendations')) ...[
                        const SizedBox(height: 16),
                        _AdaptiveRecommendationsRail(
                          cardWidth: cardWidth,
                          spacing: cardSpacing,
                        ),
                      ],
                    ],
                  ),
                ),
                bundleAsync.when(
                  data: (bundle) {
                    final List<_ActiveDiscoverRail> activeRails = [];

                    if (bundle.railsConfig.isNotEmpty) {
                      for (final rail in bundle.railsConfig) {
                        if (!rail.enabled) continue;
                        if (rail.id == 'trending' && !flags.isSectionEnabled('trending')) continue;
                        if (rail.id == 'seasonal' && !flags.isSectionEnabled('seasonal')) continue;
                        if (rail.id == 'top_rated' && !flags.isSectionEnabled('top_rated')) continue;

                        final icon = _resolveRailIcon(rail.id, rail.genre, rail.title);
                        var items = bundle.getRailAnime(rail.id);
                        if (rail.limit > 0 && items.length > rail.limit) {
                          items = items.take(rail.limit).toList();
                        }
                        if (items.isEmpty) continue;

                        activeRails.add(
                          _ActiveDiscoverRail(
                            id: rail.id,
                            title: rail.title,
                            icon: icon,
                            subject: ' anime',
                            seeAllArgs: _resolveRailSeeAll(rail, icon),
                            items: items,
                          ),
                        );
                      }
                    } else {
                      final visibleDefaults = _rails
                          .where((r) => r.flagKey == null || flags.isSectionEnabled(r.flagKey!))
                          .toList();
                      for (final spec in visibleDefaults) {
                        final items = spec.selector(bundle);
                        if (items.isEmpty) continue;
                        activeRails.add(
                          _ActiveDiscoverRail(
                            id: spec.flagKey ?? spec.title,
                            title: spec.title,
                            icon: spec.icon,
                            subject: spec.subject,
                            seeAllArgs: spec.seeAllArgs,
                            items: items,
                          ),
                        );
                      }
                    }

                    return SliverPadding(
                      padding: const EdgeInsets.only(bottom: 24),
                      sliver: SliverList.builder(
                        itemCount: activeRails.length,
                        itemBuilder: (context, index) {
                          final rail = activeRails[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(
                                context,
                                icon: rail.icon,
                                title: rail.title,
                                onSeeAll: () => context.push(AppRoutes.category, extra: rail.seeAllArgs),
                              ),
                              _buildHorizontalRow(
                                context,
                                rail.items,
                                cardWidth,
                                cardSpacing,
                                railKey: rail.title,
                              ),
                              if (index < activeRails.length - 1) const SizedBox(height: 16),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  loading: () {
                    final visibleDefaults = _rails
                        .where((r) => r.flagKey == null || flags.isSectionEnabled(r.flagKey!))
                        .toList();
                    return SliverPadding(
                      padding: const EdgeInsets.only(bottom: 24),
                      sliver: SliverList.builder(
                        itemCount: visibleDefaults.length,
                        itemBuilder: (context, index) {
                          final spec = visibleDefaults[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(
                                context,
                                icon: spec.icon,
                                title: spec.title,
                                onSeeAll: () => context.push(AppRoutes.category, extra: spec.seeAllArgs),
                              ),
                              ShimmerCardRow(cardWidth: cardWidth, spacing: cardSpacing),
                              if (index < visibleDefaults.length - 1) const SizedBox(height: 16),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  error: (err, _) => SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ErrorStateWidget.fromError(
                        error: err,
                        subject: 'discover feed',
                        compact: false,
                        onRetry: () => ref.invalidate(discoverBundleProvider),
                      ),
                    ),
                  ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onSeeAll,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onSeeAll,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('See All'),
                SizedBox(width: 4),
                Icon(Symbols.chevron_right, size: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHorizontalRow(
    BuildContext context,
    List<AnimeModel> items,
    double cardWidth,
    double spacing, {
    String? railKey,
  }) {
    final seen = <String>{};
    final uniqueItems = items.where((a) {
      final key = _normalizeFranchise(a.displayTitle);
      return key.isNotEmpty && seen.add(key);
    }).toList();

    if (uniqueItems.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('No anime found')),
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: cardWidth,
      textScale: textScale,
      verticalPadding: 16.0,
    );

    return SizedBox(
      height: rowHeight,
      child: ListView.separated(
        key: railKey != null ? PageStorageKey<String>('discover_rail_$railKey') : null,
        clipBehavior: Clip.none,
        addAutomaticKeepAlives: false,
        addRepaintBoundaries: true,
        scrollCacheExtent: const ScrollCacheExtent.viewport(1.5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        scrollDirection: Axis.horizontal,
        itemCount: uniqueItems.length,
        separatorBuilder: (context, index) => SizedBox(width: spacing),
        itemBuilder: (context, index) {
          final anime = uniqueItems[index];
          return RepaintBoundary(
            child: SizedBox(
              width: cardWidth,
              child: AnimeCard(
                anime: anime,
                onTap: () {
                  context.push(AppRoutes.animeDetailRoute(anime.id), extra: anime);
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AdaptiveRecommendationsRail extends ConsumerStatefulWidget {
  final double cardWidth;
  final double spacing;

  const _AdaptiveRecommendationsRail({
    required this.cardWidth,
    required this.spacing,
  });

  @override
  ConsumerState<_AdaptiveRecommendationsRail> createState() =>
      _AdaptiveRecommendationsRailState();
}

class _AdaptiveRecommendationsRailState
    extends ConsumerState<_AdaptiveRecommendationsRail> {
  bool _loggedImpression = false;

  @override
  Widget build(BuildContext context) {
    final recsAsync = ref.watch(personalizedRecommendationsProvider);
    final result = recsAsync.valueOrNull;
    if (result == null || result.items.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final seen = <String>{};
    final items = result.items.where((e) {
      final key = _normalizeFranchise(e.anime.displayTitle);
      return key.isNotEmpty && seen.add(key);
    }).toList();
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    final isCompact = widget.cardWidth < 120.0;
    final rowHeight = isCompact
        ? (widget.cardWidth * 1.5) + 5 + 32 + 2 + 14 + 34
        : (widget.cardWidth * 1.5) + 8 + 38 + 4 + 18 + 34;

    return OnScreenVisibilityObserver(
      onVisibilityChanged: (visible) {
        if (visible && !_loggedImpression) {
          _loggedImpression = true;
          ref.read(analyticsServiceProvider).trackRecommendationImpression(
                items.map((e) => e.anime.id).toList(),
              );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Symbols.recommend, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    result.learningSource == 'popularity'
                        ? 'Standout Picks For Tonight'
                        : 'Picked For You · Learned Taste',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (result.analyzedSignals > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${result.analyzedSignals} signals',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: rowHeight,
            child: ListView.separated(
              key: const PageStorageKey<String>('discover_rail_recommendations'),
              clipBehavior: Clip.none,
              scrollCacheExtent: const ScrollCacheExtent.viewport(2.0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => SizedBox(width: widget.spacing),
              itemBuilder: (context, index) {
                final rec = items[index];
                return SizedBox(
                  width: widget.cardWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            AnimeCard(
                              anime: rec.anime,
                              onTap: () {
                                ref
                                    .read(analyticsServiceProvider)
                                    .trackRecommendationClick(
                                      rec.anime.id,
                                      rank: index + 1,
                                    );
                                context.push(
                                  AppRoutes.animeDetailRoute(rec.anime.id),
                                  extra: rec.anime,
                                );
                              },
                            ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Tooltip(
                                message: rec.reason,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${rec.matchPercent}%',
                                    style: const TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        rec.reason,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
