import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/scrobble/widgets/scrobble_activity_sheet.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/watchlist/widgets/empty_watchlist_shelf.dart';
import 'package:anitrack/features/watchlist/widgets/watchlist_entry_editor_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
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

  @override
  ConsumerState<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends ConsumerState<WatchlistScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _listFilterController = TextEditingController();
  String _listFilterText = '';
  bool _isSearching = false;
  bool _isPosterGrid = false;
  _WatchlistSort _sortBy = _WatchlistSort.defaultOrder;
  int _activeTabIndex = 0;

  static const List<String> _statusKeys = [
    'ALL',
    'WATCHING',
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

  Future<void> _triggerAniListSync(BuildContext context) async {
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
                borderRadius: BorderRadius.circular(16),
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
    final queryLower = _listFilterText.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.watchlistTitle),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Symbols.close : Symbols.search),
            tooltip: _isSearching
                ? l10n.watchlistCloseSearch
                : l10n.watchlistFilterTooltip,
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
                label: l10n.watchlistSignIn,
                onPressed: () => context.push(AppRoutes.login),
              ),
            )
          else ...[
            Builder(
              builder: (ctx) {
                final pendingCount = ref.watch(
                  scrobbleProvider.select((s) => s.pendingCount),
                );
                return IconButton(
                  icon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    child: const Icon(Symbols.podcasts),
                  ),
                  tooltip: 'Auto-Tracking Activity',
                  onPressed: () => ScrobbleActivitySheet.show(ctx),
                );
              },
            ),
            Consumer(
              builder: (ctx, innerRef, _) {
                final alLinked = innerRef.watch(anilistLinkStatusProvider).valueOrNull?.linked == true;
                if (!alLinked) return const SizedBox.shrink();
                return IconButton(
                  icon: const Icon(Symbols.cloud_sync),
                  tooltip: 'Two-Way Sync with AniList',
                  onPressed: () => _triggerAniListSync(ctx),
                );
              },
            ),
            const NotificationInboxBellButton(),
            IconButton(
              icon: const Icon(Symbols.refresh),
              tooltip: l10n.watchlistRefresh,
              onPressed: () =>
                  ref.read(watchlistProvider.notifier).fetchWatchlist(force: true),
            ),
          ],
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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: GlassContainer(
                  padding: const EdgeInsets.all(12),
                  borderRadius: BorderRadius.circular(14),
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

              if (_isSearching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: AniTextField(
                    controller: _listFilterController,
                    autofocus: true,
                    height: 36,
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
                        borderRadius: BorderRadius.circular(10),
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
                            borderRadius: BorderRadius.circular(9),
                            side: BorderSide(
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.6),
                              width: 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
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
                                      borderRadius: BorderRadius.circular(7),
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
                          borderRadius: BorderRadius.circular(8),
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
                    ? const ShimmerCompactAnimeGrid()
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
                                      final cols = w < 820
                                          ? 3
                                          : (w / 185).floor().clamp(4, 6);
                                      final spacing = w < 520 ? 8.0 : 12.0;
                                      final padH = w < 520 ? 12.0 : 16.0;
                                      final cardW = ((w -
                                                  (padH * 2) -
                                                  ((cols - 1) * spacing)) /
                                              cols)
                                          .clamp(72.0, 260.0);
                                      final isCompactCard = cardW < 130.0;
                                      final posterHeight = cardW * 1.38;
                                      final footerHeight = (isCompactCard ? 82.0 : 98.0) *
                                          textScale.clamp(1.0, 1.35);
                                      final posterTileHeight =
                                          posterHeight + footerHeight;

                                      return GridView.builder(
                                        key: PageStorageKey<String>(
                                          'watchlist_${statusKey}_poster',
                                        ),
                                        scrollCacheExtent:
                                            const ScrollCacheExtent.viewport(2.0),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: padH,
                                          vertical: 12,
                                        ),
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: cols,
                                          mainAxisExtent: posterTileHeight,
                                          mainAxisSpacing: w < 520 ? 12 : 14,
                                          crossAxisSpacing: spacing,
                                        ),
                                        itemCount: filtered.length,
                                        itemBuilder: (context, index) =>
                                            _buildPosterGridCard(
                                          context,
                                          filtered[index],
                                          compact: isCompactCard,
                                          showStatusBadge: statusKey == 'ALL',
                                        ),
                                      );
                                    }

                                    // Compact list on mobile (< 640px)
                                    if (w < 640) {
                                      return ListView.separated(
                                        key: PageStorageKey<String>(
                                          'watchlist_${statusKey}_mobile',
                                        ),
                                        scrollCacheExtent:
                                            const ScrollCacheExtent.viewport(2.0),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        itemCount: filtered.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (context, index) =>
                                            _buildEntryCard(
                                          context,
                                          filtered[index],
                                          showStatusBadge: statusKey == 'ALL',
                                        ),
                                      );
                                    }

                                    // Tablet & desktop multi-column compact tiles
                                    final cols = w < 1020
                                        ? 2
                                        : (w / 360).floor().clamp(3, 5);
                                    return GridView.builder(
                                      key: PageStorageKey<String>(
                                        'watchlist_${statusKey}_grid',
                                      ),
                                      scrollCacheExtent:
                                          const ScrollCacheExtent.viewport(2.0),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        mainAxisExtent: (144 * textScale).clamp(144.0, 232.0),
                                        mainAxisSpacing: 12,
                                        crossAxisSpacing: 12,
                                      ),
                                      itemCount: filtered.length,
                                      itemBuilder: (context, index) =>
                                          _buildEntryCard(
                                        context,
                                        filtered[index],
                                        showStatusBadge: statusKey == 'ALL',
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
    return Material(
      key: key,
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.18)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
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
        ? CachedNetworkImage(
            imageUrl: coverUrl,
            memCacheWidth: 360,
            memCacheHeight: 540,
            fit: BoxFit.cover,
            placeholder: (_, _) =>
                Container(color: colorScheme.surfaceContainerHighest),
            errorWidget: (_, _, _) => Container(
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
        borderRadius: AppRadius.cardRadius,
        padding: EdgeInsets.zero,
        enableBlur: false,
        child: ClipRRect(
          borderRadius: AppRadius.cardRadius,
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
                            borderRadius: BorderRadius.circular(5),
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
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 4.5 : 6,
                            vertical: compact ? 1.5 : 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: statusAccent.withValues(alpha: 0.55),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            _tabLabelFor(context, normStatus),
                            style: TextStyle(
                              fontSize: compact ? 8 : 9.5,
                              fontWeight: FontWeight.w700,
                              color: statusAccent,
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
                            borderRadius: BorderRadius.circular(5),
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
