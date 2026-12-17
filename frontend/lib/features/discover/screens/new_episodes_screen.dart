import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class NewEpisodesScreen extends ConsumerStatefulWidget {
  const NewEpisodesScreen({super.key});

  @override
  ConsumerState<NewEpisodesScreen> createState() => _NewEpisodesScreenState();
}

class _NewEpisodesScreenState extends ConsumerState<NewEpisodesScreen> {
  static const int _perPage = 24;
  static const List<({String label, int windowHours})> _timeframes = [
    (label: 'Today', windowHours: 24),
    (label: 'Last 3 Days', windowHours: 72),
    (label: 'This Week', windowHours: 168),
  ];

  late final ScrollController _scrollController;
  int _windowHours = 168;
  int _page = 1;
  int _total = 0;
  bool _hasMore = true;
  bool _isInitialLoading = true;
  bool _isLoadingMore = false;
  Object? _error;
  Object? _loadMoreError;
  int _requestEpoch = 0;
  final List<AnimeModel> _items = <AnimeModel>[];
  final Set<int> _seenIds = <int>{};

  @override
  void initState() {
    super.initState();
    _scrollController = AniScrollController()..addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadInitial();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  NewEpisodesQuery _queryFor(int page) =>
      (page: page, perPage: _perPage, windowHours: _windowHours);

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_isInitialLoading || _isLoadingMore || !_hasMore || _loadMoreError != null) {
      return;
    }
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    final epoch = ++_requestEpoch;
    final query = _queryFor(1);
    if (forceRefresh) {
      ref.invalidate(newEpisodesProvider(query));
    }
    setState(() {
      _page = 1;
      _total = 0;
      _hasMore = true;
      _isInitialLoading = true;
      _isLoadingMore = false;
      _error = null;
      _loadMoreError = null;
      _items.clear();
      _seenIds.clear();
    });

    try {
      final data = await ref.read(newEpisodesProvider(query).future);
      if (!mounted || epoch != _requestEpoch) return;
      final added = <AnimeModel>[];
      for (final anime in data.items) {
        if (_seenIds.add(anime.id)) {
          added.add(anime);
        }
      }
      setState(() {
        _items
          ..clear()
          ..addAll(added);
        _page = data.page;
        _total = data.total;
        _hasMore = data.hasNext;
        _isInitialLoading = false;
      });
      _maybeAutoLoadIfShortViewport();
    } catch (err) {
      if (!mounted || epoch != _requestEpoch) return;
      setState(() {
        _error = err;
        _isInitialLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isInitialLoading || _isLoadingMore || !_hasMore) return;
    final epoch = _requestEpoch;
    final nextPage = _page + 1;
    final query = _queryFor(nextPage);

    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });

    try {
      final data = await ref.read(newEpisodesProvider(query).future);
      if (!mounted || epoch != _requestEpoch) return;
      final appended = <AnimeModel>[];
      for (final anime in data.items) {
        if (_seenIds.add(anime.id)) {
          appended.add(anime);
        }
      }
      setState(() {
        _items.addAll(appended);
        _page = data.page;
        _total = data.total;
        _hasMore = data.hasNext && data.items.isNotEmpty;
        _isLoadingMore = false;
      });
    } catch (err) {
      if (!mounted || epoch != _requestEpoch) return;
      setState(() {
        _loadMoreError = err;
        _isLoadingMore = false;
      });
    }
  }

  void _maybeAutoLoadIfShortViewport() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_isInitialLoading || _isLoadingMore || !_hasMore || _loadMoreError != null) {
        return;
      }
      if (_scrollController.position.maxScrollExtent <= 120) {
        _loadMore();
      }
    });
  }

  void _selectTimeframe(int hours) {
    if (_windowHours == hours) return;
    _windowHours = hours;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _loadInitial();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    String labelForWindow(int hours) => switch (hours) {
          24 => l10n.newEpisodesToday,
          72 => l10n.newEpisodesLast3Days,
          _ => l10n.newEpisodesThisWeek,
        };

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.fiber_new, size: 22, color: colorScheme.primary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.newEpisodesTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.watchlistRefresh,
            icon: const Icon(Symbols.refresh),
            onPressed: () => _loadInitial(forceRefresh: true),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.aniSpacing.pagePadH,
                  context.aniSpacing.sm,
                  context.aniSpacing.pagePadH,
                  context.aniSpacing.xs,
                ),
                child: Wrap(
                  spacing: context.aniSpacing.buttonRowGap,
                  runSpacing: context.aniSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final option in _timeframes)
                      ChoiceChip(
                        key: ValueKey<String>('new_ep_filter_${option.windowHours}'),
                        label: Text(labelForWindow(option.windowHours)),
                        selected: _windowHours == option.windowHours,
                        onSelected: (_) => _selectTimeframe(option.windowHours),
                      ),
                    if (!_isInitialLoading && _error == null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.55),
                          borderRadius:
                              AniSurfaceStyle.badgeBorderRadiusOf(context),
                        ),
                        child: Text(
                          '$_total titles',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => _loadInitial(forceRefresh: true),
                  child: _buildBody(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_isInitialLoading && _items.isEmpty) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        child: ShimmerGrid(
          count: 12,
          padding: EdgeInsets.all(AppSpacing.lg),
        ),
      );
    }

    if (_error != null && _items.isEmpty) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ErrorStateWidget.fromError(
            error: _error!,
            subject: 'new episodes',
            onRetry: () => _loadInitial(forceRefresh: true),
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 64),
          EmptyStateWidget(
            icon: Symbols.schedule,
            title: 'No episodes dropped yet',
            message:
                'No anime episodes aired in the selected window. Try switching to This Week.',
            action: _windowHours != 168
                ? AniButton.tonal(
                    size: AniButtonSize.small,
                    label: 'Show This Week',
                    onPressed: () => _selectTimeframe(168),
                  )
                : null,
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final sp = context.aniSpacing;
        final isMobileViewport = MediaQuery.sizeOf(context).width < 760.0;
        final padH = isMobileViewport ? 8.0 : sp.pagePadH;
        final gridLayout = AnimeGridDelegate.computeLayout(
          context: context,
          maxWidth: availableWidth,
          horizontalPadding: padH * 2,
        );

        return CustomScrollView(
          controller: _scrollController,
          physics: PlatformGuard.scrollPhysics(
            parent: const AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: padH,
                vertical: sp.pagePadV,
              ),
              sliver: SliverGrid(
                gridDelegate: AnimeGridDelegate.posterGrid(
                  context: context,
                  maxWidth: availableWidth,
                  textScale: textScale,
                  horizontalPadding: padH * 2,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final anime = _items[index];
                    final heroTag = 'new_ep_${anime.id}';
                    return AnimeCard(
                      key: ValueKey<int>(anime.id),
                      anime: anime,
                      cardWidth: gridLayout.cardWidth,
                      heroTag: heroTag,
                      showNewEpisodeOverlay: true,
                      onTap: () {
                        context.push(
                          AppRoutes.animeDetailRoute(anime.id),
                          extra: {'anime': anime, 'heroTag': heroTag},
                        );
                      },
                    );
                  },
                  childCount: _items.length,
                  addAutomaticKeepAlives: false,
                  addRepaintBoundaries: true,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: _isLoadingMore
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Loading more episodes...',
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        )
                      : _loadMoreError != null
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Could not load more titles.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                AniButton.tonal(
                                  size: AniButtonSize.small,
                                  label: 'Retry',
                                  icon: Symbols.refresh,
                                  onPressed: _loadMore,
                                ),
                              ],
                            )
                          : (!_hasMore
                              ? Container(
                                  key: const Key('new_ep_end_of_list'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.4),
                                    borderRadius:
                                        AniSurfaceStyle.chipBorderRadiusOf(
                                            context),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Symbols.check_circle,
                                        size: 16,
                                        color: colorScheme.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        "You've reached the end (${_items.length} titles)",
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink()),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
