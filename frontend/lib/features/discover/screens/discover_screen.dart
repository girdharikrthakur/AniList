import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/on_screen_visibility.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/category_screen.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/discover/widgets/top_three_podium.dart';
import 'package:anitrack/features/discover/widgets/conversational_vibe_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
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
  final bool unlimited;

  const _ActiveDiscoverRail({
    required this.id,
    required this.title,
    required this.icon,
    required this.subject,
    required this.seeAllArgs,
    required this.items,
    this.unlimited = false,
  });
}

class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  static IconData _resolveRailIcon(String id, String? genre, String title, [String? customIcon]) {
    final lowerIcon = (customIcon ?? '').toLowerCase();
    if (lowerIcon == 'flame') return Symbols.local_fire_department;
    if (lowerIcon == 'swords') return Symbols.sports_martial_arts;
    if (lowerIcon == 'heart') return Symbols.favorite;
    if (lowerIcon == 'coffee') return Symbols.local_cafe;
    if (lowerIcon == 'rocket') return Symbols.rocket_launch;
    if (lowerIcon == 'portal') return Symbols.cyclone;
    if (lowerIcon == 'gamepad') return Symbols.sports_esports;
    if (lowerIcon == 'trophy') return Symbols.workspace_premium;
    if (lowerIcon == 'crown') return Symbols.military_tech;
    if (lowerIcon == 'tv') return Symbols.tv;
    if (lowerIcon == 'calendar') return Symbols.calendar_month;
    if (lowerIcon == 'music') return Symbols.music_note;
    if (lowerIcon == 'skull') return Symbols.skull;
    if (lowerIcon == 'brain') return Symbols.psychology;
    if (lowerIcon == 'book') return Symbols.menu_book;
    if (lowerIcon == 'ghost') return Symbols.sentiment_dissatisfied;
    if (lowerIcon == 'diamond') return Symbols.diamond;
    if (lowerIcon == 'target') return Symbols.track_changes;
    if (lowerIcon == 'palette') return Symbols.palette;
    if (lowerIcon == 'lightning') return Symbols.bolt;
    if (lowerIcon == 'globe') return Symbols.public;
    if (lowerIcon == 'spark') return Symbols.magic_button;
    if (lowerIcon == 'compass') return Symbols.explore;
    if (lowerIcon == 'film') return Symbols.movie;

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

  static String _resolveRailTitle(AppLocalizations l10n, DiscoverRailConfigItem rail) {
    return switch (rail.id) {
      'trending' => l10n.discoverTrendingNow,
      'seasonal' => l10n.discoverFall2024Popular,
      'top_rated' => l10n.discoverAllTimeMasterpieces,
      'action' => l10n.discoverTopActionAdventure,
      'romance' => l10n.discoverRomanceDramaHits,
      'slice_of_life' => l10n.discoverSliceOfLifeRelaxing,
      'psychological' => l10n.discoverPsychologicalMindGames,
      'sci_fi' => l10n.discoverSciFiCyberpunk,
      _ => rail.genre != null && rail.type == 'genre'
          ? AnimeL10nMapper.genre(l10n, rail.genre!)
          : rail.title,
    };
  }

  static CategoryArgs _resolveRailSeeAll(AppLocalizations l10n, DiscoverRailConfigItem rail, IconData icon) {
    if (rail.id == 'trending') {
      return CategoryArgs(
        title: l10n.discoverTrendingAnime,
        icon: Symbols.trending_up,
        categoryType: 'trending',
      );
    }
    if (rail.id == 'seasonal') {
      final current = currentAnimeSeasonAndYear();
      return CategoryArgs(
        title: l10n.discoverFall2024Anime,
        icon: Symbols.calendar_month,
        categoryType: 'seasonal',
        season: current.season,
        year: current.year,
      );
    }
    if (rail.id == 'top_rated') {
      return CategoryArgs(
        title: l10n.discoverAllTimeMasterpieces,
        icon: Symbols.workspace_premium,
        categoryType: 'top_rated',
      );
    }
    final targetGenre = rail.genre ?? (rail.type == 'genre' ? rail.title : 'Anime');
    return CategoryArgs(
      title: _resolveRailTitle(l10n, rail),
      icon: icon,
      categoryType: 'genre',
      genre: targetGenre,
      tags: rail.tags,
    );
  }

  static List<_DiscoverRailSpec> _buildDefaultRails(AppLocalizations l10n) => [
    _DiscoverRailSpec(
      icon: Symbols.trending_up,
      title: l10n.discoverTrendingNow,
      subject: 'trending anime',
      flagKey: 'trending',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverTrendingAnime,
        icon: Symbols.trending_up,
        categoryType: 'trending',
      ),
      selector: (b) => b.trending,
    ),
    _DiscoverRailSpec(
      icon: Symbols.calendar_month,
      title: l10n.discoverFall2024Popular,
      subject: 'seasonal anime',
      flagKey: 'seasonal',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverFall2024Anime,
        icon: Symbols.calendar_month,
        categoryType: 'seasonal',
        season: currentAnimeSeasonAndYear().season,
        year: currentAnimeSeasonAndYear().year,
      ),
      selector: (b) => b.seasonal,
    ),
    _DiscoverRailSpec(
      icon: Symbols.sports_martial_arts,
      title: l10n.discoverTopActionAdventure,
      subject: 'action anime',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverActionAdventure,
        icon: Symbols.sports_martial_arts,
        categoryType: 'genre',
        genre: 'Action',
      ),
      selector: (b) => b.action,
    ),
    _DiscoverRailSpec(
      icon: Symbols.favorite,
      title: l10n.discoverRomanceDramaHits,
      subject: 'romance anime',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverRomanceDrama,
        icon: Symbols.favorite,
        categoryType: 'genre',
        genre: 'Romance',
      ),
      selector: (b) => b.romance,
    ),
    _DiscoverRailSpec(
      icon: Symbols.workspace_premium,
      title: l10n.discoverAllTimeMasterpieces,
      subject: 'top rated anime',
      flagKey: 'top_rated',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverAllTimeMasterpieces,
        icon: Symbols.workspace_premium,
        categoryType: 'top_rated',
      ),
      selector: (b) => b.topRated,
    ),
    _DiscoverRailSpec(
      icon: Symbols.local_cafe,
      title: l10n.discoverSliceOfLifeRelaxing,
      subject: 'slice of life anime',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverSliceOfLifeAnime,
        icon: Symbols.local_cafe,
        categoryType: 'genre',
        genre: 'Slice of Life',
      ),
      selector: (b) => b.sliceOfLife,
    ),
    _DiscoverRailSpec(
      icon: Symbols.psychology,
      title: l10n.discoverPsychologicalMindGames,
      subject: 'psychological anime',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverPsychologicalAnime,
        icon: Symbols.psychology,
        categoryType: 'genre',
        genre: 'Psychological',
      ),
      selector: (b) => b.psychological,
    ),
    _DiscoverRailSpec(
      icon: Symbols.rocket_launch,
      title: l10n.discoverSciFiCyberpunk,
      subject: 'sci-fi anime',
      seeAllArgs: CategoryArgs(
        title: l10n.discoverSciFiAnime,
        icon: Symbols.rocket_launch,
        categoryType: 'genre',
        genre: 'Sci-Fi',
      ),
      selector: (b) => b.sciFi,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final defaultRails = _buildDefaultRails(l10n);
    final theme = Theme.of(context);
    final bundleAsync = ref.watch(discoverBundleProvider);
    final flags = ref.watch(featureFlagsProvider);
    final showTournamentsFlag = flags.isPageEnabled('tournaments');
    final tournamentsAsync = showTournamentsFlag
        ? ref.watch(communityTournamentsProvider)
        : null;
    final hasTournaments = showTournamentsFlag &&
        (tournamentsAsync?.valueOrNull?.any(
              (t) => t.status != 'empty' && t.matchups.isNotEmpty,
            ) ??
            false);
    final screen = ScreenContext.of(context);
    final isDesktop = screen.isDesktop;
    final cardSpacing = screen.horizontalCardSpacing;
    final cardWidth = screen.horizontalCardWidth(spacing: cardSpacing);

    // Initial cold boot loading: render minimalist theme-colored loading screen
    if (bundleAsync.isLoading && !bundleAsync.hasValue) {
      return MinimalistLoadingScreen(
        message: l10n.discoverLoadingCatalog,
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
                  const AniBrandMark(iconSize: 32, padding: 0),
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
                const NotificationInboxBellButton(),
                IconButton(
                  tooltip: l10n.discoverSearchTooltip,
                  icon: const Icon(Symbols.search),
                  onPressed: () => context.go(AppRoutes.search),
                ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: () async {
          final filter18Plus = ref.read(userPreferencesProvider).filter18Plus;
          await ref.read(dataCacheServiceProvider).deleteKey(
                CacheDomain.catalog,
                'discover_bundle_FALL_2024_f18_$filter18Plus',
              );
          await ref
              .read(dataSyncProvider.notifier)
              .checkAndSync(reason: 'discover_pull_refresh', force: true);
          ref.invalidate(discoverBundleProvider);
          if (flags.isPageEnabled('tournaments')) {
            ref.invalidate(communityTournamentsProvider);
          }
          await ref.read(discoverBundleProvider.future);
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
            child: CustomScrollView(
              key: const PageStorageKey<String>('discover_main_scroll_view'),
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.viewport(0.8),
              slivers: [
                if (flags.isSectionEnabled('spotlight'))
                  SliverPadding(
                    padding: EdgeInsets.only(top: isDesktop ? 12 : 0),
                    sliver: SliverToBoxAdapter(
                      child: bundleAsync.when(
                        data: (bundle) => HeroSlideshow(
                          slides: bundle.featured,
                          onActiveSlideChanged: (slide) {
                            final url = resolveMediaUrl(
                              slide.coverImage ?? slide.bannerImage,
                            );
                            if (ref.read(ambientDiscoverImageUrlProvider) != url) {
                              ref.read(ambientDiscoverImageUrlProvider.notifier).state = url;
                            }
                          },
                        ),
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
                      if (flags.isSectionEnabled('schedule_bar')) ...[
                        const SizedBox(height: 6),
                        _DiscoverScheduleUpcomingRow(
                          showSchedule: flags.isPageEnabled('schedule'),
                          upcomingItems: bundleAsync.valueOrNull?.upcomingPreview ??
                              const [],
                          fallbackItems: bundleAsync.valueOrNull?.seasonal ??
                              bundleAsync.valueOrNull?.trending ??
                              const [],
                          onOpenSchedule: () => context.push(AppRoutes.schedule),
                          onOpenUpcoming: () => context.push(AppRoutes.upcoming),
                        ),
                      ] else
                        const SizedBox(height: 4),
                      // Community & Discovery Quick Actions Bar (UI-DEF-02: Single-line horizontal scroll)
                      Builder(
                        builder: (context) {
                          final quickChips = <Widget>[
                            if (hasTournaments)
                              ActionChip(
                                avatar: const Icon(Symbols.emoji_events, size: 16),
                                label: Text(
                                  l10n.discoverTournaments,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                onPressed: () => context.push(AppRoutes.tournaments),
                              ),
                            if (flags.isPageEnabled('tier_list'))
                              ActionChip(
                                avatar: const Icon(Symbols.format_list_numbered, size: 16),
                                label: Text(
                                  l10n.discoverTierListStudio,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                onPressed: () => context.push(AppRoutes.tierList),
                              ),
                            if (flags.isPageEnabled('compare'))
                              ActionChip(
                                avatar: const Icon(Symbols.swords, size: 16),
                                label: Text(
                                  l10n.discoverVersusCompare,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                onPressed: () => context.push(AppRoutes.compare),
                              ),
                            if (flags.isVibeSearchEnabled)
                              ActionChip(
                                avatar: const Icon(Symbols.psychology, size: 16, color: Colors.amber),
                                label: Text(
                                  l10n.discoverVibeSearch,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                onPressed: () => ConversationalVibeSheet.show(context),
                              ),
                            if (flags.isPageEnabled('watch_party'))
                              ActionChip(
                                avatar: Icon(Symbols.group_work, size: 16, color: theme.colorScheme.primary),
                                label: Text(
                                  l10n.discoverWatchParty,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                onPressed: () => context.push(AppRoutes.watchParty),
                              ),
                          ];
                          if (quickChips.isEmpty) return const SizedBox.shrink();
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                            child: Row(
                              children: [
                                for (int i = 0; i < quickChips.length; i++) ...[
                                  quickChips[i],
                                  if (i < quickChips.length - 1) const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                      if (flags.isSectionEnabled('hall_of_fame')) ...[
                        const SizedBox(height: 4),
                        const TopThreePodium(),
                      ],
                      if (flags.isSectionEnabled('recommendations')) ...[
                        const SizedBox(height: 8),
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
                        if ((rail.type == 'genre' ||
                                (rail.genre != null && rail.genre!.isNotEmpty)) &&
                            !flags.isSectionEnabled('genre_rails')) {
                          continue;
                        }

                        final icon = _resolveRailIcon(rail.id, rail.genre, rail.title, rail.icon);
                        var items = bundle.getRailAnime(rail.id);
                        if (rail.limit > 0 && items.length > rail.limit) {
                          items = items.take(rail.limit).toList();
                        }
                        if (items.isEmpty) continue;

                        activeRails.add(
                          _ActiveDiscoverRail(
                            id: rail.id,
                            title: _resolveRailTitle(l10n, rail),
                            icon: icon,
                            subject: ' anime',
                            seeAllArgs: _resolveRailSeeAll(l10n, rail, icon),
                            items: items,
                            unlimited: rail.unlimited || rail.limit <= 0,
                          ),
                        );
                      }
                    } else {
                      final visibleDefaults = defaultRails
                          .where(
                            (r) =>
                                (r.flagKey == null ||
                                    flags.isSectionEnabled(r.flagKey!)) &&
                                (r.seeAllArgs.categoryType != 'genre' ||
                                    flags.isSectionEnabled('genre_rails')),
                          )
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
                                seeAllArgs: rail.unlimited ? rail.seeAllArgs : null,
                              ),
                              if (index < activeRails.length - 1) const SizedBox(height: 10),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  loading: () {
                    final visibleDefaults = defaultRails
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.l10n.discoverSeeAll),
                const SizedBox(width: 4),
                const Icon(Symbols.chevron_right, size: 16),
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
    CategoryArgs? seeAllArgs,
  }) {
    final seen = <String>{};
    final uniqueItems = items.where((a) {
      final key = _normalizeFranchise(a.displayTitle);
      return key.isNotEmpty && seen.add(key);
    }).toList();

    if (uniqueItems.isEmpty) {
      return SizedBox(
        height: 220,
        child: Center(child: Text(context.l10n.discoverNoAnimeFound)),
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: cardWidth,
      textScale: textScale,
      verticalPadding: 16.0,
    );

    if (seeAllArgs != null) {
      return _UnlimitedHorizontalRow(
        railKey: railKey ?? seeAllArgs.title,
        initialItems: uniqueItems,
        seeAllArgs: seeAllArgs,
        cardWidth: cardWidth,
        spacing: spacing,
        rowHeight: rowHeight,
      );
    }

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
          final heroTag = 'discover_${anime.id}';
          return RepaintBoundary(
            child: SizedBox(
              width: cardWidth,
              child: AniStaggeredItem(
                index: index,
                child: AnimeCard(
                  anime: anime,
                  heroTag: heroTag,
                  onTap: () {
                    context.push(
                      AppRoutes.animeDetailRoute(anime.id),
                      extra: {'anime': anime, 'heroTag': heroTag},
                    );
                  },
                ),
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
                        ? context.l10n.discoverPicksTonight
                        : context.l10n.discoverPickedForYou,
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
                      context.l10n.discoverSignalsCount(result.analyzedSignals),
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
                final heroTag = 'rec_${rec.anime.id}';
                return SizedBox(
                  width: widget.cardWidth,
                  child: AniStaggeredItem(
                    index: index,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      Expanded(
                        child: Stack(
                          children: [
                            AnimeCard(
                              anime: rec.anime,
                              heroTag: heroTag,
                              onTap: () {
                                ref
                                    .read(analyticsServiceProvider)
                                    .trackRecommendationClick(
                                      rec.anime.id,
                                      rank: index + 1,
                                    );
                                context.push(
                                  AppRoutes.animeDetailRoute(rec.anime.id),
                                  extra: {'anime': rec.anime, 'heroTag': heroTag},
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
                                    style: TextStyle(
                                      color: AppColors.adaptAccent(context, const Color(0xFF10B981)),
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

class _UnlimitedHorizontalRow extends ConsumerStatefulWidget {
  final String railKey;
  final List<AnimeModel> initialItems;
  final CategoryArgs seeAllArgs;
  final double cardWidth;
  final double spacing;
  final double rowHeight;

  const _UnlimitedHorizontalRow({
    required this.railKey,
    required this.initialItems,
    required this.seeAllArgs,
    required this.cardWidth,
    required this.spacing,
    required this.rowHeight,
  });

  @override
  ConsumerState<_UnlimitedHorizontalRow> createState() =>
      _UnlimitedHorizontalRowState();
}

class _UnlimitedHorizontalRowState
    extends ConsumerState<_UnlimitedHorizontalRow> {
  final ScrollController _scrollController = ScrollController();
  late List<AnimeModel> _items;
  late Set<int> _seenIds;
  late Set<String> _seenFranchises;
  int _nextPage = 1;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _syncFromInitial();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant _UnlimitedHorizontalRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initialItems, widget.initialItems)) {
      _syncFromInitial();
    }
  }

  void _syncFromInitial() {
    _items = List<AnimeModel>.from(widget.initialItems);
    _seenIds = _items.map((e) => e.id).toSet();
    _seenFranchises = _items
        .map((e) => _normalizeFranchise(e.displayTitle))
        .where((e) => e.isNotEmpty)
        .toSet();
    _nextPage = _items.length >= 30 ? (_items.length ~/ 30) + 1 : 1;
    _hasMore = true;
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _isLoadingMore || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - (widget.cardWidth * 2.5)) {
      _loadNextPage();
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    try {
      final dio = ref.read(dioProvider);
      final filter18Plus = ref.read(userPreferencesProvider).filter18Plus;
      const perPage = 30;
      List<dynamic> rawList = const [];
      var hasNext = false;

      switch (widget.seeAllArgs.categoryType) {
        case 'trending':
          final res = await dio.get(
            '/anime/trending',
            queryParameters: {
              'page': _nextPage,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            },
          );
          if (res.data is List) {
            rawList = res.data as List<dynamic>;
            hasNext = rawList.length >= perPage;
          }
          break;
        case 'seasonal':
          final current = currentAnimeSeasonAndYear();
          final res = await dio.get(
            '/anime/seasonal',
            queryParameters: {
              'season': widget.seeAllArgs.season ?? current.season,
              'year': widget.seeAllArgs.year ?? current.year,
              'page': _nextPage,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            },
          );
          if (res.data is List) {
            rawList = res.data as List<dynamic>;
            hasNext = rawList.length >= perPage;
          }
          break;
        case 'top_rated':
          final res = await dio.get(
            '/anime',
            queryParameters: {
              'sort': 'score',
              'page': _nextPage,
              'per_page': perPage,
              'filter_18_plus': filter18Plus,
            },
          );
          if (res.data is Map) {
            final data = Map<String, dynamic>.from(res.data as Map);
            rawList = (data['items'] as List<dynamic>?) ?? const [];
            hasNext = (data['has_next'] as bool?) ?? (rawList.length >= perPage);
          }
          break;
        default:
          final res = await dio.get(
            '/anime',
            queryParameters: {
              if (widget.seeAllArgs.genre != null && widget.seeAllArgs.genre!.isNotEmpty)
                'genre': widget.seeAllArgs.genre,
              if (widget.seeAllArgs.tags != null && widget.seeAllArgs.tags!.isNotEmpty)
                'tags': widget.seeAllArgs.tags!.join(','),
              'page': _nextPage,
              'per_page': perPage,
              'sort': 'popularity',
              'filter_18_plus': filter18Plus,
            },
          );
          if (res.data is Map) {
            final data = Map<String, dynamic>.from(res.data as Map);
            rawList = (data['items'] as List<dynamic>?) ?? const [];
            hasNext = (data['has_next'] as bool?) ?? (rawList.length >= perPage);
          }
      }

      if (!mounted) return;
      final added = <AnimeModel>[];
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final model = AnimeModel.fromJson(Map<String, dynamic>.from(raw));
        if (filter18Plus && model.is18Plus) continue;
        if (!_seenIds.add(model.id)) continue;
        final fKey = _normalizeFranchise(model.displayTitle);
        if (fKey.isNotEmpty && !_seenFranchises.add(fKey)) continue;
        added.add(model);
      }

      setState(() {
        _items.addAll(added);
        _nextPage += 1;
        _hasMore = hasNext && rawList.isNotEmpty;
        _isLoadingMore = false;
      });

      if (added.isEmpty && _hasMore && rawList.isNotEmpty) {
        await _loadNextPage();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalCount = _items.length + (_isLoadingMore ? 1 : 0);
    return SizedBox(
      height: widget.rowHeight,
      child: ListView.separated(
        key: PageStorageKey<String>('discover_rail_${widget.railKey}'),
        controller: _scrollController,
        clipBehavior: Clip.none,
        addAutomaticKeepAlives: false,
        addRepaintBoundaries: true,
        scrollCacheExtent: const ScrollCacheExtent.viewport(1.5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        scrollDirection: Axis.horizontal,
        itemCount: totalCount,
        separatorBuilder: (context, index) => SizedBox(width: widget.spacing),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return SizedBox(
              width: 56,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            );
          }
          final anime = _items[index];
          final heroTag = 'discover_${widget.railKey}_${anime.id}';
          return RepaintBoundary(
            child: SizedBox(
              width: widget.cardWidth,
              child: AniStaggeredItem(
                index: index,
                child: AnimeCard(
                  anime: anime,
                  heroTag: heroTag,
                  onTap: () {
                    context.push(
                      AppRoutes.animeDetailRoute(anime.id),
                      extra: {'anime': anime, 'heroTag': heroTag},
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DiscoverScheduleUpcomingRow extends StatelessWidget {
  final bool showSchedule;
  final List<AnimeModel> upcomingItems;
  final List<AnimeModel> fallbackItems;
  final VoidCallback onOpenSchedule;
  final VoidCallback onOpenUpcoming;

  const _DiscoverScheduleUpcomingRow({
    required this.showSchedule,
    required this.upcomingItems,
    required this.fallbackItems,
    required this.onOpenSchedule,
    required this.onOpenUpcoming,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);

    final previewList = upcomingItems.isNotEmpty ? upcomingItems : fallbackItems;
    final leadAnime = previewList.isNotEmpty ? previewList.first : null;
    final secondaryAnime = previewList.length > 1 ? previewList[1] : null;

    final leadPosterUrl =
        leadAnime?.coverImageLarge ?? leadAnime?.coverImageMedium;
    final leadBackdropUrl =
        leadAnime?.bannerImage ?? leadPosterUrl;
    final secondaryPosterUrl =
        secondaryAnime?.coverImageLarge ?? secondaryAnime?.coverImageMedium;

    final scheduleCard = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenSchedule,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppSurfaces.cardFill(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppSurfaces.borderColor(context, accentColor: colorScheme.primary),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: Icon(
                  Symbols.calendar_clock,
                  color: colorScheme.primary,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.discoverWeeklySchedule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.discoverWeeklyScheduleSub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AniButton.tonal(
                size: AniButtonSize.small,
                label: l10n.discoverOpenCalendar,
                trailingIcon: Symbols.arrow_forward,
                onPressed: onOpenSchedule,
              ),
            ],
          ),
        ),
      ),
    );

    final upcomingCard = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenUpcoming,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: AppSurfaces.cardFill(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppSurfaces.borderColor(context, accentColor: colorScheme.primary),
              width: 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Soft upcoming anime backdrop blended behind the card content
              if (leadBackdropUrl != null)
                Positioned.fill(
                  child: Opacity(
                    opacity: isDark ? 0.34 : 0.22,
                    child: CachedNetworkImage(
                      imageUrl: leadBackdropUrl,
                      memCacheWidth: 720,
                      memCacheHeight: 240,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        colorScheme.surfaceContainer.withValues(alpha: isDark ? 0.94 : 0.96),
                        colorScheme.surfaceContainer.withValues(alpha: isDark ? 0.80 : 0.86),
                        colorScheme.surfaceContainer.withValues(alpha: isDark ? 0.60 : 0.70),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(
                  children: [
                    // Upcoming anime cover thumbnail(s) or fallback icon badge
                    if (leadPosterUrl != null)
                      SizedBox(
                        width: secondaryPosterUrl != null ? 54 : 44,
                        height: 60,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (secondaryPosterUrl != null)
                              Positioned(
                                right: 0,
                                top: 5,
                                bottom: 1,
                                child: Transform.rotate(
                                  angle: 0.08,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(7),
                                    child: Container(
                                      width: 36,
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.22),
                                          width: 0.8,
                                        ),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: CachedNetworkImage(
                                        imageUrl: secondaryPosterUrl,
                                        memCacheWidth: 160,
                                        memCacheHeight: 220,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, _, _) =>
                                            Container(color: colorScheme.surfaceContainerHighest),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              child: Container(
                                width: 44,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: colorScheme.primary.withValues(alpha: 0.45),
                                    width: 1.1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.35),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: CachedNetworkImage(
                                  imageUrl: leadPosterUrl,
                                  memCacheWidth: 180,
                                  memCacheHeight: 260,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) =>
                                      Container(color: colorScheme.surfaceContainerHighest),
                                  errorWidget: (_, _, _) => Container(
                                    color: colorScheme.surfaceContainerHighest,
                                    child: Icon(
                                      Symbols.upcoming,
                                      size: 20,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colorScheme.primary.withValues(alpha: 0.25),
                            width: 0.8,
                          ),
                        ),
                        child: Icon(
                          Symbols.upcoming,
                          color: colorScheme.primary,
                          size: 21,
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Symbols.upcoming,
                                size: 15,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  l10n.discoverUpcomingAnime,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            leadAnime != null
                                ? 'Next up: ${leadAnime.displayTitle}'
                                : 'Explore upcoming seasons & announcements',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 11,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AniButton.tonal(
                      size: AniButtonSize.small,
                      label: l10n.discoverSeeAll,
                      trailingIcon: Symbols.arrow_forward,
                      onPressed: onOpenUpcoming,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 680;
          final modestHeight = (isWide ? 82.0 : 76.0) * textScale;

          if (!showSchedule) {
            return SizedBox(height: modestHeight, child: upcomingCard);
          }

          if (isWide) {
            return SizedBox(
              height: modestHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: scheduleCard),
                  const SizedBox(width: 10),
                  Expanded(child: upcomingCard),
                ],
              ),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: modestHeight, child: scheduleCard),
              const SizedBox(height: 8),
              SizedBox(height: modestHeight, child: upcomingCard),
            ],
          );
        },
      ),
    );
  }
}
