export 'package:anitrack/features/discover/providers/category_paging_provider.dart' show CategoryArgs;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/features/discover/providers/category_paging_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class CategoryScreen extends ConsumerStatefulWidget {
  final CategoryArgs args;

  const CategoryScreen({super.key, required this.args});

  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen>
    with AutomaticKeepAliveClientMixin {
  late final ScrollController _scrollController;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController = AniScrollController();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final current = ref.read(categoryPagingProvider(widget.args));
    if (current.error != null || current.isLoadingMore || !current.hasMore) {
      return;
    }
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (currentScroll >= maxScroll - 800) {
      ref.read(categoryPagingProvider(widget.args).notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pagingState = ref.watch(categoryPagingProvider(widget.args));

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.args.icon, size: 20, color: colorScheme.primary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.args.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(categoryPagingProvider(widget.args).notifier).loadInitial(forceRefresh: true);
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
            ),
            child: _buildBody(context, pagingState),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CategoryPagingState state) {
    final colorScheme = Theme.of(context).colorScheme;

    if (state.isInitialLoading && state.items.isEmpty) {
      return const SingleChildScrollView(
        child: ShimmerGrid(
          count: 12,
          padding: EdgeInsets.all(AppSpacing.lg),
        ),
      );
    }

    if (state.error != null && state.items.isEmpty) {
      return ErrorStateWidget.fromError(
        error: state.error!,
        subject: widget.args.title,
        onRetry: () => ref.read(categoryPagingProvider(widget.args).notifier).loadInitial(),
        secondaryLabel: context.canPop() ? context.l10n.goBack : null,
        onSecondaryAction: context.canPop()
            ? () => context.pop()
            : null,
      );
    }

    if (state.items.isEmpty) {
      return EmptyStateWidget(
        icon: widget.args.icon,
        title: 'No anime found',
        message: 'There are currently no anime listed in ${widget.args.title}.',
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
        final idToIndex = <int, int>{
          for (var i = 0; i < state.items.length; i++) state.items[i].id: i,
        };

        return CustomScrollView(
          key: PageStorageKey<String>(
            'category_scroll_${widget.args.categoryType}_${widget.args.genre ?? ""}_${widget.args.season ?? ""}_${widget.args.year ?? ""}',
          ),
          controller: _scrollController,
          scrollCacheExtent: adaptiveScrollCacheExtent(
            mobileViewportFactor: 1.25,
            desktopViewportFactor: 1.5,
          ),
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
                    final anime = state.items[index];
                    final heroTag = 'cat_${widget.args.categoryType}_${anime.id}';
                    return AnimeCard(
                      key: ValueKey<int>(anime.id),
                      anime: anime,
                      cardWidth: gridLayout.cardWidth,
                      heroTag: heroTag,
                      onTap: () {
                        context.push(
                          AppRoutes.animeDetailRoute(anime.id),
                          extra: {'anime': anime, 'heroTag': heroTag},
                        );
                      },
                    );
                  },
                  childCount: state.items.length,
                  findChildIndexCallback: (Key key) {
                    if (key is ValueKey<int>) {
                      return idToIndex[key.value];
                    }
                    return null;
                  },
                  addAutomaticKeepAlives: false,
                  addRepaintBoundaries: true,
                ),
              ),
            ),

        // Bottom Loading / End State indicator
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: state.isLoadingMore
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
                          'Loading more anime...',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    )
                  : state.error != null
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
                              onPressed: () => ref
                                  .read(categoryPagingProvider(widget.args).notifier)
                                  .loadMore(),
                            ),
                          ],
                        )
                      : (!state.hasMore
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                            borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Symbols.check_circle, size: 16, color: colorScheme.primary),
                              const SizedBox(width: 6),
                              Text(
                                "You've reached the end (${state.items.length} titles)",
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
