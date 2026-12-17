import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/watchlist/widgets/empty_watchlist_shelf.dart';
import 'package:anitrack/features/watchlist/widgets/watchlist_entry_editor_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

enum _WatchlistSort {
  defaultOrder('Default Order', Symbols.sort),
  progressDesc('Progress (%)', Symbols.trending_up),
  scoreDesc('Highest Score', Symbols.leaderboard),
  titleAsc('Title (A-Z)', Symbols.sort_by_alpha),
  yearDesc('Release Year', Symbols.calendar_today);

  final String label;
  final IconData icon;
  const _WatchlistSort(this.label, this.icon);
}

class WatchlistScreen extends ConsumerStatefulWidget {
  const WatchlistScreen({super.key});

  /// Runs bidirectional AniList watchlist sync with interactive conflict resolution.
  static Future<void> triggerAniListSync(
    BuildContext context,
    WidgetRef ref,
  ) async {
    InAppNotification.refreshing(context, 'Synchronizing with AniList...');
    try {
      final result = await ref
          .read(watchlistProvider.notifier)
          .syncWithAniList(policy: 'detect');
      if (!context.mounted) return;
      if (result.conflicts.isNotEmpty) {
        final conflict = result.conflicts.first;
        await showAniDialog<void>(
          context: context,
          builder: (dCtx) => Dialog(
            backgroundColor: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: GlassContainer(
                padding: const EdgeInsets.all(20),
                borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(dCtx),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'AniList Sync Conflict',
                      style: Theme.of(dCtx)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${conflict.title} was modified both locally (${conflict.localStatus}, Ep ${conflict.localProgress}) and on AniList (${conflict.remoteStatus}, Ep ${conflict.remoteProgress}).',
                      style: Theme.of(dCtx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AniButton.outline(
                          size: AniButtonSize.small,
                          label: 'Use AniList',
                          onPressed: () async {
                            Navigator.of(dCtx).pop();
                            await ref
                                .read(watchlistProvider.notifier)
                                .resolveAniListConflict(
                                    conflict.animeId, 'use_anilist');
                          },
                        ),
                        const SizedBox(width: 8),
                        AniButton.primary(
                          size: AniButtonSize.small,
                          label: 'Keep Local',
                          onPressed: () async {
                            Navigator.of(dCtx).pop();
                            await ref
                                .read(watchlistProvider.notifier)
                                .resolveAniListConflict(
                                    conflict.animeId, 'use_local');
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        return;
      }
      InAppNotification.success(
        context,
        'AniList sync done: ${result.pulledCount} pulled, ${result.pushedCount} pushed.',
      );
    } catch (e) {
      if (!context.mounted) return;
      InAppNotification.error(context, 'AniList sync failed: $e');
    }
  }

  @override
  ConsumerState<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends ConsumerState<WatchlistScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _listFilterController = TextEditingController();
  String _listFilterText = '';
  bool _isPosterGrid = false;
  _WatchlistSort _sortBy = _WatchlistSort.defaultOrder;
  int _activeTabIndex = 0;

  static const List<String> _statusKeys = [
    'ALL',
    'WATCHING',
    'REWATCHING',
    'PLAN_TO_WATCH',
    'COMPLETED',
    'PAUSED',
    'DROPPED',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _statusKeys.length, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (_tabController.index != _activeTabIndex) {
      setState(() => _activeTabIndex = _tabController.index);
      final key = _statusKeys[_activeTabIndex];
      final tint = key == 'ALL' ? null : _statusColor(key);
      if (ref.read(ambientWatchlistTintProvider) != tint) {
        ref.read(ambientWatchlistTintProvider.notifier).state = tint;
      }
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _listFilterController.dispose();
    super.dispose();
  }

  String _normalizeStatus(String raw) {
    final upper = raw.trim().toUpperCase();
    return upper == 'ON_HOLD' ? 'PAUSED' : upper;
  }

  Color _statusColor(String rawStatus) {
    return switch (_normalizeStatus(rawStatus)) {
      'WATCHING' => AppColors.watching,
      'REWATCHING' => AppColors.rewatching,
      'PLAN_TO_WATCH' => AppColors.planToWatch,
      'COMPLETED' => AppColors.completed,
      'PAUSED' => AppColors.paused,
      'DROPPED' => AppColors.dropped,
      _ => AppColors.planToWatch,
    };
  }

  String _tabLabelFor(BuildContext context, String statusKey) {
    if (statusKey == 'ALL') return context.l10n.searchChipAll;
    return AnimeL10nMapper.watchlistStatus(context.l10n, statusKey);
  }

  List<WatchlistEntryModel> _applySortAndFilter(
    List<WatchlistEntryModel> source,
    String queryLower,
  ) {
    Iterable<WatchlistEntryModel> result = source;
    if (queryLower.isNotEmpty) {
      result = result.where(
        (e) => e.anime.displayTitle.toLowerCase().contains(queryLower),
      );
    }

    final list = result.toList();
    if (list.length <= 1 || _sortBy == _WatchlistSort.defaultOrder) {
      return list;
    }

    list.sort((a, b) {
      switch (_sortBy) {
        case _WatchlistSort.defaultOrder:
          return 0;
        case _WatchlistSort.progressDesc:
          final aTotal = a.anime.episodes ?? 0;
          final bTotal = b.anime.episodes ?? 0;
          final aFrac = aTotal > 0 ? a.progress / aTotal : a.progress * 0.01;
          final bFrac = bTotal > 0 ? b.progress / bTotal : b.progress * 0.01;
          final cmp = bFrac.compareTo(aFrac);
          return cmp != 0 ? cmp : b.progress.compareTo(a.progress);
        case _WatchlistSort.scoreDesc:
          final aScore = (a.score != null && a.score! > 0)
              ? a.score!
              : (a.anime.avgScore ?? -1.0);
          final bScore = (b.score != null && b.score! > 0)
              ? b.score!
              : (b.anime.avgScore ?? -1.0);
          return bScore.compareTo(aScore);
        case _WatchlistSort.titleAsc:
          return a.anime.displayTitle
              .toLowerCase()
              .compareTo(b.anime.displayTitle.toLowerCase());
        case _WatchlistSort.yearDesc:
          return (b.anime.seasonYear ?? 0).compareTo(a.anime.seasonYear ?? 0);
      }
    });
    return list;
  }

  Widget _buildStatItem(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color iconColor,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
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
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final watchlistState = ref.watch(watchlistProvider);

    List<WatchlistEntryModel> allItems = const [];
    if (watchlistState is WatchlistLoaded) {
      allItems = watchlistState.data.items;
    } else if (watchlistState is WatchlistLoading &&
        watchlistState.cachedData != null) {
      allItems = watchlistState.cachedData!.items;
    } else if (watchlistState is WatchlistError &&
        watchlistState.cachedData != null) {
      allItems = watchlistState.cachedData!.items;
    }

    // Single-pass bucketing and user statistics calculation
    final buckets = <String, List<WatchlistEntryModel>>{
      for (final k in _statusKeys) k: <WatchlistEntryModel>[],
    };
    var totalEpisodes = 0;
    var userScoreSum = 0.0;
    var userScoreCount = 0;

    for (final entry in allItems) {
      final norm = _normalizeStatus(entry.status);
      buckets['ALL']!.add(entry);
      buckets[norm]?.add(entry);
      totalEpisodes += entry.progress;
      if (entry.score != null && entry.score! > 0) {
        userScoreSum += entry.score!;
        userScoreCount++;
      }
    }

    final totalAnime = allItems.length;
    final totalHours = ((totalEpisodes * 24) / 60).toStringAsFixed(1);
    final meanScore = userScoreCount == 0
        ? '—'
        : (userScoreSum / userScoreCount).toStringAsFixed(1);
    final isInlineSearching = ref.watch(watchlistInlineSearchVisibleProvider);
    ref.listen<bool>(watchlistInlineSearchVisibleProvider, (prev, next) {
      if (prev == true && !next && _listFilterText.isNotEmpty) {
        _listFilterController.clear();
        setState(() => _listFilterText = '');
      }
    });

    final queryLower = _listFilterText.trim().toLowerCase();
    final topClearance = AniShellTopBarScope.clearanceOf(context);

    return Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: AniSurfaceStyle.maxContentWidthOf(context)),
          child: Column(
            children: [
              // 1. Stats Bar Hero Card
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.aniSpacing.pagePadH,
                  context.aniSpacing.md + topClearance,
                  context.aniSpacing.pagePadH,
                  context.aniSpacing.sm + 2.0,
                ),
                child: GlassContainer(
                  enableBlur: PlatformGuard.allowInScrollBackdropBlur,
                  padding: EdgeInsets.all(context.aniSpacing.cardPad),
                  child: Row(
                    children: [
                      _buildStatItem(
                        context,
                        l10n.watchlistStatTotal,
                        '$totalAnime',
                        Symbols.movie,
                        colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      _buildStatItem(
                        context,
                        l10n.watchlistStatEpisodes,
                        '$totalEpisodes',
                        Symbols.play_circle,
                        AppColors.adaptAccent(context, Colors.green),
                      ),
                      const SizedBox(width: 6),
                      _buildStatItem(
                        context,
                        l10n.watchlistStatHours,
                        l10n.hoursShort(totalHours),
                        Symbols.schedule,
                        AppColors.adaptAccent(context, Colors.blue),
                      ),
                      const SizedBox(width: 6),
                      _buildStatItem(
                        context,
                        l10n.watchlistStatRating,
                        meanScore,
                        Symbols.leaderboard,
                        AppColors.adaptAccent(context, Colors.amber),
                      ),
                    ],
                  ),
                ),
              ),

              if (isInlineSearching)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.aniSpacing.pagePadH,
                    0,
                    context.aniSpacing.pagePadH,
                    context.aniSpacing.sm + 2.0,
                  ),
                  child: AniTextField(
                    controller: _listFilterController,
                    autofocus: true,
                    hintText: l10n.watchlistFilterHint,
                    prefixIcon: Symbols.filter_list,
                    showClearButton: true,
                    onChanged: (val) => setState(() => _listFilterText = val),
                  ),
                ),

              Builder(
                builder: (ctx) {
                  final offlinePending = ref.watch(offlinePendingCountProvider);
                  if (offlinePending <= 0) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.adaptAccent(ctx, Colors.amber).withValues(alpha: 0.14),
                        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(ctx),
                        border: Border.all(
                          color: AppColors.adaptAccent(ctx, Colors.amber).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Symbols.cloud_off,
                            size: 18,
                            color: AppColors.adaptAccent(ctx, Colors.amber),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$offlinePending offline watchlist change${offlinePending == 1 ? '' : 's'} queued for sync',
                              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          AniButton.tonal(
                            size: AniButtonSize.small,
                            label: 'Sync Now',
                            onPressed: () async {
                              final res = await ref
                                  .read(watchlistProvider.notifier)
                                  .replayPendingMutations();
                              if (!ctx.mounted) return;
                              if (res.replayedCount > 0 && res.remainingCount == 0) {
                                InAppNotification.success(
                                  ctx,
                                  'Synced ${res.replayedCount} queued update${res.replayedCount == 1 ? '' : 's'}.',
                                );
                              } else if (res.remainingCount > 0) {
                                InAppNotification.warning(
                                  ctx,
                                  'Still offline — ${res.remainingCount} update(s) remain queued.',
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

              // 2. Compact Button-Style Status Filters
              SizedBox(
                height: (32.0 * MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5)).clamp(32.0, 48.0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: _statusKeys.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final key = entry.value;
                      final isSelected = idx == _activeTabIndex;
                      final label = _tabLabelFor(context, key);
                      final count = buckets[key]?.length ?? 0;

                      return Padding(
                        padding: EdgeInsets.only(right: idx < _statusKeys.length - 1 ? 6 : 0),
                        child: Material(
                          key: Key('watchlist_status_btn_$key'),
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.5 : 0.7),
                          shape: RoundedRectangleBorder(
                            borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                            side: BorderSide(
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.6),
                              width: 1,
                            ),
                          ),
                          clipBehavior: PlatformGuard.cardClipBehavior,
                          child: InkWell(
                            onTap: () => _tabController.animateTo(idx),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                      color: isSelected
                                          ? colorScheme.onPrimary
                                          : colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colorScheme.onPrimary.withValues(alpha: 0.22)
                                          : colorScheme.surface.withValues(alpha: isDark ? 0.55 : 0.8),
                                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                    ),
                                    child: Text(
                                      '$count',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected
                                            ? colorScheme.onPrimary
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              // 2.5 Sort, View Mode Switcher & Count Row
              if (totalAnime > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: AniDropdown<_WatchlistSort>(
                                value: _sortBy,
                                height: 32,
                                menuHeader: 'Sort Watchlist',
                                menuMinWidth: 215,
                                triggerLabelBuilder: (selected) =>
                                    'Sort: ${selected?.label ?? _sortBy.label}',
                                items: _WatchlistSort.values
                                    .map(
                                      (s) => AniDropdownItem<_WatchlistSort>(
                                        value: s,
                                        label: s.label,
                                        icon: s.icon,
                                      ),
                                    )
                                    .toList(),
                                onChanged: (selected) {
                                  if (selected != _sortBy) {
                                    setState(() => _sortBy = selected);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              () {
                                final activeCount =
                                    buckets[_statusKeys[_activeTabIndex]]?.length ?? 0;
                                return '$activeCount ${activeCount == 1 ? 'title' : 'titles'}';
                              }(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.45),
                          borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                          border: Border.all(
                            color: colorScheme.outlineVariant
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        padding: const EdgeInsets.all(2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildViewModeSegment(
                              context,
                              key: const Key('watchlist_view_list'),
                              icon: Symbols.view_agenda,
                              label: 'List',
                              selected: !_isPosterGrid,
                              onTap: () {
                                if (_isPosterGrid) {
                                  setState(() => _isPosterGrid = false);
                                }
                              },
                            ),
                            const SizedBox(width: 2),
                            _buildViewModeSegment(
                              context,
                              key: const Key('watchlist_view_grid'),
                              icon: Symbols.grid_view,
                              label: 'Grid',
                              selected: _isPosterGrid,
                              onTap: () {
                                if (!_isPosterGrid) {
                                  setState(() => _isPosterGrid = true);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 6),

              // 3. TabBarView for Content
              Expanded(
                child: watchlistState is WatchlistLoading &&
                        watchlistState.cachedData == null
                    ? ShimmerCompactAnimeGrid(isPosterGrid: _isPosterGrid)
                    : watchlistState is WatchlistError &&
                            watchlistState.cachedData == null
                        ? ErrorStateWidget(
                            message: watchlistState.message,
                            onRetry: () => ref
                                .read(watchlistProvider.notifier)
                                .fetchWatchlist(force: true),
                          )
                        : TabBarView(
                            controller: _tabController,
                            children: _statusKeys.map((statusKey) {
                              final tabLabel = _tabLabelFor(context, statusKey);
                              final filtered = _applySortAndFilter(
                                buckets[statusKey] ?? const [],
                                queryLower,
                              );

                              if (filtered.isEmpty) {
                                return EmptyWatchlistShelf(
                                  tabLabel: tabLabel,
                                  statusKey: statusKey == 'ALL'
                                      ? 'PLAN_TO_WATCH'
                                      : statusKey,
                                  isAuthenticated: isAuthenticated,
                                  hasActiveSearch: queryLower.isNotEmpty,
                                  onClearSearch: () {
                                    setState(() {
                                      _listFilterController.clear();
                                      _listFilterText = '';
                                    });
                                  },
                                );
                              }

                              final textScale = MediaQuery.textScalerOf(context)
                                  .scale(1.0)
                                  .clamp(1.0, 1.6);

                              return RefreshIndicator(
                                onRefresh: () => ref
                                    .read(watchlistProvider.notifier)
                                    .fetchWatchlist(force: true),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final w = constraints.maxWidth;

                                    if (_isPosterGrid) {
                                      final sp = context.aniSpacing;
                                      final padH = MediaQuery.sizeOf(context).width < 760.0
                                          ? 8.0
                                          : sp.pagePadH;
                                      final gridLayout = AnimeGridDelegate.computeLayout(
                                        context: context,
                                        maxWidth: w,
                                        horizontalPadding: padH * 2,
                                      );
                                      final cardW = gridLayout.cardWidth;
                                      final isCompactCard = cardW < 145.0;
                                      final extraFooter = (isCompactCard ? 80.0 : 94.0) *
                                          textScale.clamp(1.0, 1.35);
                                      final posterTileHeight =
                                          AnimeCard.computeHeight(
                                            cardWidth: cardW,
                                            textScale: textScale,
                                            coverOnly: true,
                                          ) +
                                          extraFooter;

                                      return AniScrollControllerBuilder(
                                        builder: (context, gridController) =>
                                            GridView.builder(
                                        key: PageStorageKey<String>(
                                          'watchlist_${statusKey}_poster',
                                        ),
                                        controller: gridController,
                                        scrollCacheExtent: adaptiveScrollCacheExtent(
                                          mobileViewportFactor: 0.75,
                                          desktopViewportFactor: 1.5,
                                        ),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: padH,
                                          vertical: sp.md,
                                        ),
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: gridLayout.crossAxisCount,
                                          mainAxisExtent: posterTileHeight,
                                          mainAxisSpacing: gridLayout.mainAxisSpacing,
                                          crossAxisSpacing: gridLayout.crossAxisSpacing,
                                        ),
                                        itemCount: filtered.length,
                                        itemBuilder: (context, index) =>
                                            _buildPosterGridCard(
                                          context,
                                          filtered[index],
                                          compact: isCompactCard,
                                          showStatusBadge: statusKey == 'ALL',
                                        ),
                                      ),
                                      );
                                    }

                                    // Compact list on mobile (< 640px)
                                    final listSize = AniSurfaceStyle.listCardSizeOf(context);
                                    if (w < 640) {
                                      return AniScrollControllerBuilder(
                                        builder: (context, mobileListController) =>
                                            ListView.separated(
                                          key: PageStorageKey<String>(
                                            'watchlist_${statusKey}_mobile',
                                          ),
                                          controller: mobileListController,
                                          scrollCacheExtent: adaptiveScrollCacheExtent(
                                            mobileViewportFactor: 0.75,
                                            desktopViewportFactor: 1.5,
                                          ),
                                          padding: const EdgeInsets.fromLTRB(
                                            16,
                                            12,
                                            18,
                                            12,
                                          ),
                                          itemCount: filtered.length,
                                          separatorBuilder: (_, _) => SizedBox(
                                            height: listSize == 'compact'
                                                ? 8
                                                : (listSize == 'large' ? 12 : 10),
                                          ),
                                          itemBuilder: (context, index) =>
                                              _buildEntryCard(
                                            context,
                                            filtered[index],
                                            showStatusBadge: statusKey == 'ALL',
                                          ),
                                        ),
                                      );
                                    }

                                    // Tablet & desktop multi-column compact tiles
                                    final cols = switch (listSize) {
                                      'compact' =>
                                        w < 900 ? 2 : (w / 320).floor().clamp(3, 6),
                                      'large' =>
                                        w < 1060 ? 2 : (w / 420).floor().clamp(2, 4),
                                      _ => w < 1020 ? 2 : (w / 360).floor().clamp(3, 5),
                                    };
                                    final gridSpacing =
                                        listSize == 'compact' ? 10.0 : 12.0;
                                    final colWidth =
                                        (w - 32.0 - ((cols - 1) * gridSpacing)) /
                                            cols;
                                    final thumbReserve = switch (listSize) {
                                      'compact' => 88.0,
                                      'large' => 136.0,
                                      _ => 114.0,
                                    };
                                    final innerColW = colWidth - thumbReserve;
                                    final needsStackedExtent =
                                        innerColW < 290 ||
                                        (innerColW < 360 && textScale > 1.3);
                                    final stackExtra =
                                        needsStackedExtent ? 30.0 : 0.0;
                                    final listExtent = switch (listSize) {
                                      'compact' =>
                                        ((116 + stackExtra) * textScale)
                                            .clamp(116.0, 210.0),
                                      'large' =>
                                        ((174 + stackExtra) * textScale)
                                            .clamp(174.0, 296.0),
                                      _ =>
                                        ((144 + stackExtra) * textScale)
                                            .clamp(144.0, 252.0),
                                    };
                                    return AniScrollControllerBuilder(
                                      builder: (context, desktopGridController) =>
                                          GridView.builder(
                                        key: PageStorageKey<String>(
                                          'watchlist_${statusKey}_grid',
                                        ),
                                        controller: desktopGridController,
                                        scrollCacheExtent: adaptiveScrollCacheExtent(
                                          mobileViewportFactor: 0.75,
                                          desktopViewportFactor: 1.5,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: cols,
                                          mainAxisExtent: listExtent,
                                          mainAxisSpacing: gridSpacing,
                                          crossAxisSpacing: gridSpacing,
                                        ),
                                        itemCount: filtered.length,
                                        itemBuilder: (context, index) =>
                                            _buildEntryCard(
                                          context,
                                          filtered[index],
                                          showStatusBadge: statusKey == 'ALL',
                                        ),
                                      ),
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

  Widget _buildViewModeSegment(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final segmentRadius = AniSurfaceStyle.chipBorderRadiusOf(context);
    return Material(
      key: key,
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.18)
          : Colors.transparent,
      borderRadius: segmentRadius,
      child: InkWell(
        borderRadius: segmentRadius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPosterGridCard(
    BuildContext context,
    WatchlistEntryModel entry, {
    required bool compact,
    required bool showStatusBadge,
  }) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final anime = entry.anime;
    final totalEps = anime.episodes ?? 0;
    final availableEps = anime.effectiveAvailableEpisodes;
    final isCompletedFull = totalEps > 0 && entry.progress >= totalEps;
    final isAtMax = availableEps != null
        ? entry.progress >= availableEps
        : isCompletedFull;
    final frac =
        totalEps > 0 ? (entry.progress / totalEps).clamp(0.0, 1.0) : 0.0;
    final epText =
        totalEps > 0 ? '${entry.progress}/$totalEps ep' : '${entry.progress} ep';
    final displayScore =
        (entry.score != null && entry.score! > 0) ? entry.score : anime.avgScore;
    final normStatus = _normalizeStatus(entry.status);
    final statusAccent = AppColors.adaptAccent(context, _statusColor(normStatus));
    final subtitleParts = [
      if (anime.seasonYear != null) '${anime.seasonYear}',
      if (anime.genres.isNotEmpty) AnimeL10nMapper.genre(l10n, anime.genres.first),
    ].join(' • ');

    final coverUrl = anime.coverImageLarge ?? anime.coverImageMedium;
    final posterImage = coverUrl != null
        ? AniNetworkImage(
            imageUrl: coverUrl,
            memCacheWidth: 360,
            fit: BoxFit.cover,
            showRetryOnError: false,
            placeholder: Container(color: colorScheme.surfaceContainerHighest),
            errorWidget: Container(
              color: colorScheme.surfaceContainerHighest,
              child: const Icon(Symbols.movie, size: 26),
            ),
          )
        : Container(
            color: colorScheme.surfaceContainerHighest,
            child: const Icon(Symbols.movie, size: 26),
          );

    return AniPressable(
      onTap: () {
        context.push(
          AppRoutes.animeDetailRoute(entry.animeId),
          extra: entry.anime,
        );
      },
      onLongPress: () => AnimeQuickPeekModal.show(context, anime: anime),
      onSecondaryTap: () => AnimeQuickPeekModal.show(context, anime: anime),
      child: GlassContainer(
        padding: EdgeInsets.zero,
        enableBlur: false,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Edge-to-edge top cover framed inside the card
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    posterImage,
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.38),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.68),
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                    if (anime.format != null)
                      Positioned(
                        top: compact ? 5 : 7,
                        left: compact ? 5 : 7,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 5 : 6,
                            vertical: compact ? 1.5 : 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.6,
                            ),
                          ),
                          child: Text(
                            AnimeL10nMapper.format(l10n, anime.format!),
                            style: TextStyle(
                              fontSize: compact ? 8.5 : 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (showStatusBadge)
                      Positioned(
                        top: compact ? 5 : 7,
                        right: compact ? 5 : 7,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: compact ? 64 : 112,
                          ),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 4.5 : 6,
                              vertical: compact ? 1.5 : 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                              border: Border.all(
                                color: statusAccent.withValues(alpha: 0.55),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              _tabLabelFor(context, normStatus),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: compact ? 8 : 9.5,
                                fontWeight: FontWeight.w700,
                                color: statusAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (totalEps > 0 && !compact)
                      Positioned(
                        bottom: 7,
                        left: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          ),
                          child: Text(
                            '$totalEps eps',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (displayScore != null)
                      Positioned(
                        bottom: compact ? 5 : 6,
                        right: compact ? 5 : 6,
                        child: ScoreBadge(
                          score: displayScore,
                          size: compact ? 22 : 25,
                        ),
                      ),
                  ],
                ),
              ),

              // Hairline separator & compact card footer inside the same GlassContainer
              Divider(
                height: 1,
                thickness: 1,
                color: colorScheme.outlineVariant.withValues(alpha: 0.18),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 7 : 10,
                  compact ? 5 : 7,
                  compact ? 7 : 10,
                  compact ? 6 : 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      anime.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: compact ? 11 : 12.5,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.isNotEmpty ? subtitleParts : epText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: compact ? 9.5 : 11,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: compact ? 5 : 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: compact ? 3.5 : 4.5,
                        backgroundColor: colorScheme.surfaceContainerHighest,
                        color: isCompletedFull
                            ? AppColors.adaptAccent(context, Colors.green)
                            : colorScheme.primary,
                      ),
                    ),
                    SizedBox(height: compact ? 5 : 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            epText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: compact ? 9.5 : 11,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        WatchlistCardActionButtons(
                          title: anime.displayTitle,
                          isAtMax: isAtMax,
                          compact: compact,
                          showPlusOneLabel: !compact,
                          onEditEntry: () =>
                              WatchlistEntryEditorSheet.show(context, entry),
                          onIncrementProgress: () => ref
                              .read(watchlistProvider.notifier)
                              .incrementProgress(entry.animeId),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
      ),
    );
  }

  Widget _buildEntryCard(
    BuildContext context,
    WatchlistEntryModel entry, {
    required bool showStatusBadge,
  }) {
    final normStatus = _normalizeStatus(entry.status);
    return AnimeCardCompact(
      anime: entry.anime,
      progress: entry.progress,
      userScore: entry.score,
      statusLabel: showStatusBadge ? _tabLabelFor(context, normStatus) : null,
      statusColor: showStatusBadge ? AppColors.adaptAccent(context, _statusColor(normStatus)) : null,
      onTap: () {
        context.push(
          AppRoutes.animeDetailRoute(entry.animeId),
          extra: entry.anime,
        );
      },
      onIncrementProgress: () {
        ref.read(watchlistProvider.notifier).incrementProgress(entry.animeId);
      },
      onEditEntry: () => WatchlistEntryEditorSheet.show(context, entry),
    );
  }
}
