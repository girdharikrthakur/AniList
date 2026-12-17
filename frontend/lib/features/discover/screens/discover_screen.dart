import 'package:flutter/material.dart';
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
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/ani_horizontal_scroll_arrows.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/on_screen_visibility.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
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

final RegExp _franchiseSubtitleSuffixRegex = RegExp(
  r'[:\-–—]\s*(season\s*\d+|part\s*\d+|the final.*|shippuuden|shippuden|sennen kessen.*|2nd season|3rd season|4th season|second season|.*arc|.*stage|the movie.*|edgerunners.*)',
  caseSensitive: false,
);
final RegExp _franchiseTrailingSeasonRegex = RegExp(
  r'\s+(season\s*\d+|\d+(st|nd|rd|th)\s+season|second\s+season|\bii\b|\biii\b|\biv\b|\bv\b|\b\d+\b)$',
  caseSensitive: false,
);
final Expando<List<AnimeModel>> _dedupedFranchiseRailCache =
    Expando<List<AnimeModel>>();

String _normalizeFranchise(String title) {
  if (title.isEmpty) return '';
  final cached = _franchiseNormalizationCache[title];
  if (cached != null) return cached;

  var t = title.trim().toLowerCase();
  t = t.replaceAll(_franchiseSubtitleSuffixRegex, '');
  t = t.replaceAll(_franchiseTrailingSeasonRegex, '');
  final result = t.trim();
  if (_franchiseNormalizationCache.length > 500) {
    _franchiseNormalizationCache.clear();
  }
  _franchiseNormalizationCache[title] = result;
  return result;
}

List<AnimeModel> _dedupeFranchiseItems(List<AnimeModel> items) {
  final cached = _dedupedFranchiseRailCache[items];
  if (cached != null) return cached;
  final seen = <String>{};
  final unique = items.where((a) {
    final key = _normalizeFranchise(a.displayTitle);
    return key.isNotEmpty && seen.add(key);
  }).toList(growable: false);
  _dedupedFranchiseRailCache[items] = unique;
  return unique;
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
    final showScheduleBar = flags.isSectionEnabled('schedule_bar');
    final showSchedulePage = flags.isPageEnabled('schedule');
    final todaySchedule = (showScheduleBar && showSchedulePage)
        ? (ref.watch(airingScheduleProvider(0)).valueOrNull ??
            const <AiringScheduleItem>[])
        : const <AiringScheduleItem>[];
    AiringScheduleItem? nextAiring;
    if (todaySchedule.isNotEmpty) {
      final upcomingToday =
          todaySchedule.where((item) => item.timeUntilAiring > 0).toList();
      nextAiring =
          upcomingToday.isNotEmpty ? upcomingToday.first : todaySchedule.first;
    }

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
      appBar: null,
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
            constraints: BoxConstraints(maxWidth: AniSurfaceStyle.maxContentWidthOf(context)),
            child: AniScrollControllerBuilder(
              builder: (context, discoverScrollController) => CustomScrollView(
                key: const PageStorageKey<String>('discover_main_scroll_view'),
                controller: discoverScrollController,
                physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: adaptiveScrollCacheExtent(
                mobileViewportFactor: 0.65,
                desktopViewportFactor: 1.0,
              ),
              slivers: [
                if (AniShellTopBarScope.clearanceOf(context) > 0)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: AniShellTopBarScope.clearanceOf(context),
                    ),
                  ),
                if (flags.isSectionEnabled('spotlight'))
                  SliverPadding(
                    padding: EdgeInsets.only(top: isDesktop ? 8 : 0),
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
                              screen.width >= AppBreakpoints.tablet ? 340.0 : 250.0;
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
                      // Responsive Hub Band:
                      // Wide desktop (>=960px): Left 50% Calendar + Upcoming, Right 50% 2x2 Action Grid.
                      // Narrower viewports: Stacked banner row + adaptive action strip.
                      Builder(
                        builder: (context) {
                          final showScheduleBar = flags.isSectionEnabled('schedule_bar');
                          final quickActions = <_DiscoverQuickActionSpec>[
                            if (hasTournaments)
                              _DiscoverQuickActionSpec(
                                icon: Symbols.emoji_events,
                                label: l10n.discoverTournaments,
                                onPressed: () => context.push(AppRoutes.tournaments),
                              ),
                            if (flags.isPageEnabled('tier_list'))
                              _DiscoverQuickActionSpec(
                                icon: Symbols.format_list_numbered,
                                label: l10n.discoverTierListStudio,
                                onPressed: () => context.push(AppRoutes.tierList),
                              ),
                            if (flags.isPageEnabled('compare'))
                              _DiscoverQuickActionSpec(
                                icon: Symbols.swords,
                                label: l10n.discoverVersusCompare,
                                onPressed: () => context.push(AppRoutes.compare),
                              ),
                            if (flags.isVibeSearchEnabled)
                              _DiscoverQuickActionSpec(
                                icon: Symbols.psychology,
                                iconColor: Colors.amber,
                                label: l10n.discoverVibeSearch,
                                onPressed: () => ConversationalVibeSheet.show(context),
                              ),
                            if (flags.isPageEnabled('watch_party'))
                              _DiscoverQuickActionSpec(
                                icon: Symbols.group_work,
                                iconColor: theme.colorScheme.primary,
                                label: l10n.discoverWatchParty,
                                onPressed: () => context.push(AppRoutes.watchParty),
                              ),
                          ];

                          if (!showScheduleBar && quickActions.isEmpty) {
                            return const SizedBox(height: 4);
                          }

                          Widget buildQuickActionsGrid({
                            required int columns,
                            bool fillHeight = false,
                          }) {
                            final rows = <Widget>[];
                            for (int start = 0; start < quickActions.length; start += columns) {
                              if (start > 0) {
                                rows.add(const SizedBox(height: 8));
                              }
                              final slice = quickActions.skip(start).take(columns).toList();
                              final rowWidget = Row(
                                crossAxisAlignment: fillHeight
                                    ? CrossAxisAlignment.stretch
                                    : CrossAxisAlignment.center,
                                children: [
                                  for (int i = 0; i < columns; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    Expanded(
                                      child: i < slice.length
                                          ? _DiscoverQuickActionTile(
                                              spec: slice[i],
                                              height: fillHeight ? null : 38,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ],
                              );
                              rows.add(fillHeight ? Expanded(child: rowWidget) : rowWidget);
                            }
                            return Column(
                              mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: rows,
                            );
                          }

                          Widget buildScheduleUpcoming({
                            bool forceCompactCards = false,
                            EdgeInsetsGeometry outerPadding =
                                const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                            double? fixedHeight,
                          }) {
                            return _DiscoverScheduleUpcomingRow(
                              showSchedule: showSchedulePage,
                              nextAiring: nextAiring,
                              seasonalItems: bundleAsync.valueOrNull?.seasonal ?? const [],
                              upcomingItems:
                                  bundleAsync.valueOrNull?.upcomingPreview ?? const [],
                              fallbackItems: bundleAsync.valueOrNull?.seasonal ??
                                  bundleAsync.valueOrNull?.trending ??
                                  const [],
                              onOpenSchedule: () => context.push(AppRoutes.schedule),
                              onOpenUpcoming: () => context.push(AppRoutes.upcoming),
                              forceCompactCards: forceCompactCards,
                              outerPadding: outerPadding,
                              fixedHeight: fixedHeight,
                            );
                          }

                          return LayoutBuilder(
                            builder: (context, constraints) {
                              final canSplit5050 = constraints.maxWidth >= 960 &&
                                  showScheduleBar &&
                                  quickActions.isNotEmpty;

                              if (canSplit5050) {
                                final textScale =
                                    MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
                                final rowCount = (quickActions.length / 2).ceil();
                                final hubHeight =
                                    (rowCount > 2 ? 132.0 : 114.0) * textScale;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                  child: SizedBox(
                                    height: hubHeight,
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: buildScheduleUpcoming(
                                            forceCompactCards: true,
                                            outerPadding: EdgeInsets.zero,
                                            fixedHeight: hubHeight,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: buildQuickActionsGrid(
                                            columns: quickActions.length <= 1 ? 1 : 2,
                                            fillHeight: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showScheduleBar) ...[
                                    const SizedBox(height: 6),
                                    buildScheduleUpcoming(),
                                  ] else
                                    const SizedBox(height: 4),
                                  if (quickActions.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 6),
                                      child: buildQuickActionsGrid(
                                        columns: constraints.maxWidth >=
                                                (quickActions.length >= 5 ? 720.0 : 600.0)
                                            ? quickActions.length
                                            : (quickActions.length == 1 ? 1 : 2),
                                      ),
                                    ),
                                ],
                              );
                            },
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
                      if (flags.isNewEpisodesRailEnabled) ...[
                        const SizedBox(height: 8),
                        _NewEpisodesRail(
                          bundleAsync: bundleAsync,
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
                        if (rail.id == 'new_episodes') continue;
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
    final sp = context.aniSpacing;
    return Padding(
      padding: EdgeInsets.fromLTRB(sp.pagePadH, sp.sm, sp.pagePadH, sp.xs + 2.0),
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
    final uniqueItems = _dedupeFranchiseItems(items);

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
      child: AniHorizontalScrollArrows(
        arrowSize: 32,
        edgeInset: 8,
        builder: (context, scrollCtrl) => ListView.separated(
          key: railKey != null ? PageStorageKey<String>('discover_rail_$railKey') : null,
          controller: scrollCtrl,
          clipBehavior: Clip.none,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
          scrollCacheExtent: adaptiveScrollCacheExtent(
            mobileViewportFactor: 0.75,
            desktopViewportFactor: 1.5,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          scrollDirection: Axis.horizontal,
          itemCount: uniqueItems.length,
          separatorBuilder: (context, index) => SizedBox(width: spacing),
          itemBuilder: (context, index) {
            final anime = uniqueItems[index];
            final heroTag = 'discover_${anime.id}';
            return SizedBox(
              width: cardWidth,
              child: AnimeCard(
                anime: anime,
                heroTag: heroTag,
                cardWidth: cardWidth,
                onTap: () {
                  context.push(
                    AppRoutes.animeDetailRoute(anime.id),
                    extra: {'anime': anime, 'heroTag': heroTag},
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NewEpisodesRail extends StatelessWidget {
  final AsyncValue<DiscoverBundleData> bundleAsync;
  final double cardWidth;
  final double spacing;

  const _NewEpisodesRail({
    required this.bundleAsync,
    required this.cardWidth,
    required this.spacing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bundle = bundleAsync.valueOrNull;
    final isLoading = bundleAsync.isLoading && bundle == null;
    final items = bundle?.newEpisodes ?? const <AnimeModel>[];

    if (!isLoading && items.isEmpty) {
      return const SizedBox.shrink();
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: cardWidth,
      textScale: textScale,
    );

    return Column(
      key: const Key('discover_new_episodes_rail'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            context.aniSpacing.pagePadH,
            context.aniSpacing.xs,
            context.aniSpacing.pagePadH,
            context.aniSpacing.xs,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Symbols.fiber_new, color: cs.primary, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'New Episodes Dropped',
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
                key: const Key('discover_new_episodes_see_all'),
                onPressed: () => context.push(AppRoutes.newEpisodes),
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
        ),
        if (isLoading)
          ShimmerCardRow(cardWidth: cardWidth, spacing: spacing)
        else
          SizedBox(
            height: rowHeight,
            child: AniHorizontalScrollArrows(
              arrowSize: 32,
              edgeInset: 8,
              builder: (context, scrollCtrl) => ListView.separated(
                key: const PageStorageKey<String>('discover_rail_new_episodes'),
                controller: scrollCtrl,
                clipBehavior: Clip.none,
                addAutomaticKeepAlives: false,
                addRepaintBoundaries: true,
                scrollCacheExtent: adaptiveScrollCacheExtent(
                  mobileViewportFactor: 0.75,
                  desktopViewportFactor: 1.5,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, _) => SizedBox(width: spacing),
                itemBuilder: (context, index) {
                  final anime = items[index];
                  final heroTag = 'new_ep_rail_${anime.id}';
                  return SizedBox(
                    width: cardWidth,
                    child: AnimeCard(
                      anime: anime,
                      heroTag: heroTag,
                      cardWidth: cardWidth,
                      showNewEpisodeOverlay: true,
                      onTap: () {
                        context.push(
                          AppRoutes.animeDetailRoute(anime.id),
                          extra: {'anime': anime, 'heroTag': heroTag},
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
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
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: widget.cardWidth,
      textScale: textScale,
    );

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
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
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
            child: AniHorizontalScrollArrows(
              arrowSize: 32,
              edgeInset: 8,
              builder: (context, scrollCtrl) => ListView.separated(
                key: const PageStorageKey<String>('discover_rail_recommendations'),
                controller: scrollCtrl,
                clipBehavior: Clip.none,
                addAutomaticKeepAlives: false,
                scrollCacheExtent: adaptiveScrollCacheExtent(
                  mobileViewportFactor: 0.75,
                  desktopViewportFactor: 1.5,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, _) => SizedBox(width: widget.spacing),
                itemBuilder: (context, index) {
                  final rec = items[index];
                  final heroTag = 'rec_${rec.anime.id}';
                  return SizedBox(
                    width: widget.cardWidth,
                    child: Stack(
                      children: [
                        AnimeCard(
                          anime: rec.anime,
                          heroTag: heroTag,
                          cardWidth: widget.cardWidth,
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
                          right: 6,
                          child: Tooltip(
                            message: rec.reason,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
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
                      );
                    },
              ),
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
  final ScrollController _scrollController = AniScrollController();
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
      child: AniHorizontalScrollArrows(
        controller: _scrollController,
        arrowSize: 32,
        edgeInset: 8,
        builder: (context, scrollCtrl) => ListView.separated(
          key: PageStorageKey<String>('discover_rail_${widget.railKey}'),
          controller: scrollCtrl,
          clipBehavior: Clip.none,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
          scrollCacheExtent: adaptiveScrollCacheExtent(
            mobileViewportFactor: 0.75,
            desktopViewportFactor: 1.5,
          ),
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
            return SizedBox(
              width: widget.cardWidth,
              child: AnimeCard(
                anime: anime,
                heroTag: heroTag,
                cardWidth: widget.cardWidth,
                onTap: () {
                  context.push(
                    AppRoutes.animeDetailRoute(anime.id),
                    extra: {'anime': anime, 'heroTag': heroTag},
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DiscoverQuickActionSpec {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final VoidCallback onPressed;

  const _DiscoverQuickActionSpec({
    required this.icon,
    this.iconColor,
    required this.label,
    required this.onPressed,
  });
}

class _DiscoverQuickActionTile extends StatelessWidget {
  final _DiscoverQuickActionSpec spec;
  final double? height;

  const _DiscoverQuickActionTile({
    required this.spec,
    this.height = 38,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final buttonRadius = BorderRadius.circular(
      AniSurfaceStyle.buttonRadiusOf(context),
    );
    return Material(
      color: Colors.transparent,
      borderRadius: buttonRadius,
      clipBehavior: PlatformGuard.cardClipBehavior,
      child: InkWell(
        onTap: spec.onPressed,
        borderRadius: buttonRadius,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: AppSurfaces.panelDecoration(
            context,
            radius: AniSurfaceStyle.buttonRadiusOf(context),
            gradient: AppSurfaces.cardGradient(
              context,
              tier: GlassSurfaceTier.secondary,
            ),
            borderColor: cs.outlineVariant.withValues(alpha: 0.35),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                spec.icon,
                size: 16,
                color: spec.iconColor ?? cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterCardThumb extends StatelessWidget {
  final String imageUrl;
  final double width;
  final double height;
  final IconData fallbackIcon;
  final double? radius;
  final Color borderColor;
  final double borderWidth;

  const _PosterCardThumb({
    required this.imageUrl,
    required this.width,
    required this.height,
    required this.fallbackIcon,
    this.radius,
    required this.borderColor,
    this.borderWidth = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final resolvedRadius =
        radius ?? AniSurfaceStyle.mediaRadiusOf(context, compact: true);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(resolvedRadius),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: PlatformGuard.useLightweightShadows
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.30),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(resolvedRadius),
        clipBehavior: PlatformGuard.cardClipBehavior,
        child: SizedBox(
          width: width,
          height: height,
          child: AniNetworkImage(
            imageUrl: imageUrl,
            memCacheWidth: 200,
            fit: BoxFit.cover,
            showRetryOnError: false,
            placeholder: Container(color: cs.surfaceContainerHighest),
            errorWidget: Container(
              color: cs.surfaceContainerHighest,
              child: Icon(fallbackIcon, size: 18, color: cs.primary),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayingCardStack extends StatelessWidget {
  final List<String> posterUrls;
  final double width;
  final double height;
  final IconData fallbackIcon;

  const _PlayingCardStack({
    required this.posterUrls,
    required this.width,
    required this.height,
    required this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (posterUrls.isEmpty) {
      return Container(
        width: width * 0.72,
        height: width * 0.72,
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.16),
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
          border: Border.all(
            color: cs.primary.withValues(alpha: 0.25),
            width: 0.8,
          ),
        ),
        child: Icon(fallbackIcon, color: cs.primary, size: 22),
      );
    }

    final frontW = width * 0.66;
    final frontH = height * 0.90;
    final sideW = width * 0.56;
    final sideH = height * 0.80;

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (posterUrls.length >= 2)
            Positioned(
              left: 0,
              bottom: 2,
              child: Transform.rotate(
                angle: -0.17,
                child: _PosterCardThumb(
                  imageUrl: posterUrls[1],
                  width: sideW,
                  height: sideH,
                  fallbackIcon: fallbackIcon,
                  radius: 7,
                  borderColor: Colors.white.withValues(alpha: 0.30),
                  borderWidth: 0.9,
                ),
              ),
            ),
          if (posterUrls.length >= 3)
            Positioned(
              right: 0,
              bottom: 2,
              child: Transform.rotate(
                angle: 0.17,
                child: _PosterCardThumb(
                  imageUrl: posterUrls[2],
                  width: sideW,
                  height: sideH,
                  fallbackIcon: fallbackIcon,
                  radius: 7,
                  borderColor: Colors.white.withValues(alpha: 0.30),
                  borderWidth: 0.9,
                ),
              ),
            ),
          Positioned(
            top: 0,
            child: _PosterCardThumb(
              imageUrl: posterUrls.first,
              width: frontW,
              height: frontH,
              fallbackIcon: fallbackIcon,
              radius: 8,
              borderColor: cs.primary.withValues(alpha: 0.55),
              borderWidth: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverScheduleUpcomingRow extends StatelessWidget {
  final bool showSchedule;
  final AiringScheduleItem? nextAiring;
  final List<AnimeModel> seasonalItems;
  final List<AnimeModel> upcomingItems;
  final List<AnimeModel> fallbackItems;
  final VoidCallback onOpenSchedule;
  final VoidCallback onOpenUpcoming;
  final bool forceCompactCards;
  final EdgeInsetsGeometry outerPadding;
  final double? fixedHeight;

  const _DiscoverScheduleUpcomingRow({
    required this.showSchedule,
    this.nextAiring,
    this.seasonalItems = const [],
    required this.upcomingItems,
    required this.fallbackItems,
    required this.onOpenSchedule,
    required this.onOpenUpcoming,
    this.forceCompactCards = false,
    this.outerPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    this.fixedHeight,
  });

  static String _formatCountdown(int seconds) {
    if (seconds <= 0) return '';
    final mins = (seconds / 60).ceil();
    if (mins < 60) return ' • in ${mins}m';
    final hours = mins ~/ 60;
    final remMins = mins % 60;
    if (hours < 24) {
      return remMins > 0 ? ' • in ${hours}h ${remMins}m' : ' • in ${hours}h';
    }
    final days = hours ~/ 24;
    return ' • in ${days}d';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);

    // Resolve "Next anime about to stream" for Weekly Airing Schedule card
    final seasonalFallback = seasonalItems
            .where((a) => a.status?.trim().toUpperCase() == 'RELEASING')
            .firstOrNull ??
        seasonalItems.firstOrNull ??
        fallbackItems.firstOrNull;
    final scheduleCoverUrl = nextAiring?.coverImage ??
        seasonalFallback?.coverImageLarge ??
        seasonalFallback?.coverImageMedium;
    final scheduleBackdropUrl =
        nextAiring?.bannerImage ?? seasonalFallback?.bannerImage ?? scheduleCoverUrl;
    final scheduleSubtitle = nextAiring != null
        ? 'Next: ${nextAiring!.displayTitle} • Ep ${nextAiring!.episode}${_formatCountdown(nextAiring!.timeUntilAiring)}'
        : (seasonalFallback != null
            ? 'Next up: ${seasonalFallback.displayTitle}'
            : l10n.discoverWeeklyScheduleSub);

    // Resolve fanned playing-cards posters for Upcoming Anime card
    final previewList = upcomingItems.isNotEmpty ? upcomingItems : fallbackItems;
    final leadAnime = previewList.isNotEmpty ? previewList.first : null;
    final upcomingPosters = <String>[];
    for (final a in previewList) {
      final url = a.coverImageLarge ?? a.coverImageMedium;
      if (url != null && url.isNotEmpty && !upcomingPosters.contains(url)) {
        upcomingPosters.add(url);
        if (upcomingPosters.length >= 3) break;
      }
    }
    final upcomingBackdropUrl = leadAnime?.bannerImage ??
        (upcomingPosters.isNotEmpty ? upcomingPosters.first : null);
    final upcomingSubtitle = leadAnime != null
        ? 'Next up: ${leadAnime.displayTitle}'
        : 'Explore upcoming seasons & announcements';

    Widget buildFeatureCard({
      required bool isCompact,
      required bool isTightMobile,
      required VoidCallback onTap,
      required String title,
      required IconData titleIcon,
      required String subtitle,
      required String ctaLabel,
      required String? backdropUrl,
      required Widget leadingCover,
    }) {
      final panelBorderRadius = AniSurfaceStyle.panelBorderRadiusOf(context);
      return Material(
        color: Colors.transparent,
        borderRadius: panelBorderRadius,
        clipBehavior: PlatformGuard.cardClipBehavior,
        child: InkWell(
          onTap: onTap,
          borderRadius: panelBorderRadius,
          child: ClipRRect(
            borderRadius: panelBorderRadius,
            clipBehavior: PlatformGuard.cardClipBehavior,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppSurfaces.cardFill(context),
                borderRadius: panelBorderRadius,
                border: Border.all(
                  color: AppSurfaces.borderColor(
                    context,
                    accentColor: colorScheme.primary,
                  ),
                  width: 1,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (backdropUrl != null)
                    Positioned.fill(
                      child: AniNetworkImage(
                        imageUrl: backdropUrl,
                        memCacheWidth: 300,
                        fit: BoxFit.cover,
                        showRetryOnError: false,
                        errorWidget: const SizedBox.shrink(),
                      ),
                    ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          colorScheme.surfaceContainer.withValues(alpha: isDark ? 0.96 : 0.97),
                          colorScheme.surfaceContainer.withValues(alpha: isDark ? 0.86 : 0.91),
                          colorScheme.surfaceContainer.withValues(alpha: isDark ? 0.60 : 0.70),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? (isTightMobile ? 8 : 10) : 14,
                    vertical: isCompact ? 8 : 9,
                  ),
                  child: isCompact
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  leadingCover,
                                  SizedBox(width: isTightMobile ? 6 : 8),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            fontSize: isTightMobile ? 11.5 : 12,
                                            height: 1.15,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          subtitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontSize: isTightMobile ? 10 : 10.5,
                                            height: 1.2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    ctaLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Symbols.arrow_forward,
                                  size: 13,
                                  color: colorScheme.primary,
                                ),
                              ],
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            leadingCover,
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        titleIcon,
                                        size: 15,
                                        color: colorScheme.primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitle,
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
                              label: ctaLabel,
                              trailingIcon: Symbols.arrow_forward,
                              onPressed: onTap,
                            ),
                          ],
                        ),
                ),
              ],
            ),
            ),
          ),
        ),
      );
    }

    Widget buildScheduleCover(bool isCompact, bool isTightMobile) {
      final w = isCompact ? (isTightMobile ? 42.0 : 50.0) : 54.0;
      final h = isCompact ? (isTightMobile ? 62.0 : 72.0) : 76.0;
      if (scheduleCoverUrl != null) {
        return _PosterCardThumb(
          imageUrl: scheduleCoverUrl,
          width: w,
          height: h,
          fallbackIcon: Symbols.calendar_clock,
          borderColor: colorScheme.primary.withValues(alpha: 0.45),
          borderWidth: 1.1,
        );
      }
      return Container(
        width: isCompact ? 42 : 46,
        height: isCompact ? 42 : 46,
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.16),
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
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
      );
    }

    return Padding(
      padding: outerPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = !forceCompactCards && constraints.maxWidth >= 680;
          final isCompact = forceCompactCards || !isWide;
          final isTightMobile = constraints.maxWidth < 380;
          final modestHeight = fixedHeight ?? (isWide ? 98.0 : 122.0) * textScale;

          Widget upcomingWidget(bool compact) => buildFeatureCard(
                isCompact: compact,
                isTightMobile: isTightMobile,
                onTap: onOpenUpcoming,
                title: l10n.discoverUpcomingAnime,
                titleIcon: Symbols.upcoming,
                subtitle: upcomingSubtitle,
                ctaLabel: l10n.discoverSeeAll,
                backdropUrl: upcomingBackdropUrl,
                leadingCover: _PlayingCardStack(
                  posterUrls: upcomingPosters,
                  width: compact ? (isTightMobile ? 54.0 : 62.0) : 76.0,
                  height: compact ? (isTightMobile ? 64.0 : 74.0) : 78.0,
                  fallbackIcon: Symbols.upcoming,
                ),
              );

          if (!showSchedule) {
            return SizedBox(
              height: fixedHeight ?? 98.0 * textScale,
              child: upcomingWidget(forceCompactCards),
            );
          }

          return SizedBox(
            height: modestHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: buildFeatureCard(
                    isCompact: isCompact,
                    isTightMobile: isTightMobile,
                    onTap: onOpenSchedule,
                    title: l10n.discoverWeeklySchedule,
                    titleIcon: Symbols.calendar_clock,
                    subtitle: scheduleSubtitle,
                    ctaLabel: l10n.discoverOpenCalendar,
                    backdropUrl: scheduleBackdropUrl,
                    leadingCover: buildScheduleCover(isCompact, isTightMobile),
                  ),
                ),
                SizedBox(width: isWide ? 10 : 8),
                Expanded(child: upcomingWidget(isCompact)),
              ],
            ),
          );
        },
      ),
    );
  }
}
