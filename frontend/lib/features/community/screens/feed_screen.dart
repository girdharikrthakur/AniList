import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/community_desktop_sidebars.dart';
import 'package:anitrack/features/community/widgets/community_filter_bar.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class FeedScreen extends ConsumerStatefulWidget {
  final bool embeddedInHub;

  const FeedScreen({
    super.key,
    this.embeddedInHub = false,
  });

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;
  String _sort = 'latest';
  String _tag = 'All';
  String _query = '';
  int _loadedPages = 1;
  bool _hasMore = false;
  bool _showBackToTop = false;

  static const _tags = ['All', 'News', 'Announcement', 'Showcase', 'Review', 'Episode'];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final shouldShow = pos.pixels > 420;
    if (shouldShow != _showBackToTop && mounted) {
      setState(() => _showBackToTop = shouldShow);
    }
    if (pos.pixels >= pos.maxScrollExtent - 280 && _hasMore) {
      setState(() {
        _hasMore = false;
        _loadedPages++;
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _resetAndReload(VoidCallback updater) {
    setState(() {
      updater();
      _loadedPages = 1;
      _hasMore = false;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _refreshFeed(FeedQueryParams params) async {
    await ref.read(communityActionsProvider.notifier).forceRefreshFeed();
    if (!mounted) return;
    _resetAndReload(() {});
    await ref.read(feedPostsProvider(params).future);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final params = (
      postType: 'news',
      sort: _sort,
      tag: _tag,
      query: _query,
      drafts: false,
      page: 1,
    );
    final pageAsyncs = List<AsyncValue<FeedPostPaginationModel>>.generate(
      _loadedPages,
      (i) => ref.watch(
        feedPostsProvider((
          postType: 'news',
          sort: _sort,
          tag: _tag,
          query: _query,
          drafts: false,
          page: i + 1,
        )),
      ),
    );
    final firstAsync = pageAsyncs.first;

    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < AppBreakpoints.mobile;
    final horizontalPad = isMobile ? AppSpacing.md : AppSpacing.lg;

    final sortOptions = [
      CommunitySortOption(value: 'latest', label: l10n.segmentLatest, icon: Symbols.schedule),
      CommunitySortOption(value: 'trending', label: l10n.segmentTrending, icon: Symbols.trending_up),
      CommunitySortOption(value: 'bookmarked', label: l10n.segmentSaved, icon: Symbols.bookmark),
    ];

    final bodyContent = SafeArea(
      top: !widget.embeddedInHub,
      bottom: false,
      child: CommunityThreeColumnShell(
        mobilePadding: EdgeInsets.symmetric(horizontal: horizontalPad),
        desktopPadding: EdgeInsets.symmetric(horizontal: horizontalPad),
        centerChild: Column(
          children: [
                // Unified Search, Sort & Category Toolbar
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.xs,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CommunityFilterBar(
                        searchController: _searchCtrl,
                        searchHint: l10n.feedSearchHint,
                        onSearchChanged: (v) {
                          _searchDebounce?.cancel();
                          final trimmed = v.trim();
                          if (trimmed.isEmpty) {
                            if (_query.isNotEmpty) {
                              _resetAndReload(() => _query = '');
                            }
                            return;
                          }
                          _searchDebounce = Timer(const Duration(milliseconds: 350), () {
                            if (!mounted || trimmed == _query) return;
                            _resetAndReload(() => _query = trimmed);
                          });
                        },
                        onSearchSubmitted: (v) {
                          _searchDebounce?.cancel();
                          _resetAndReload(() => _query = v.trim());
                        },
                        sortOptions: sortOptions,
                        selectedSort: _sort,
                        onSortSelected: (pick) => _resetAndReload(() => _sort = pick),
                        tags: _tags,
                        selectedTag: _tag,
                        onTagSelected: (t) => _resetAndReload(() => _tag = t),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: AniContentSwitcher(
                    duration: AppMotion.tabDuration,
                    animateSize: false,
                    child: KeyedSubtree(
                      key: ValueKey('$_sort|$_tag|$_query'),
                      child: (_sort == 'bookmarked' && authState is! Authenticated)
                          ? CommunityStateCard(
                              icon: Symbols.bookmark,
                              title: 'Sign in to view saved articles',
                              message: 'Save official news and spotlights across your devices.',
                              action: AniButton.primary(
                                icon: Symbols.login,
                                label: l10n.authSignIn,
                                onPressed: () => context.push(AppRoutes.login),
                              ),
                            )
                          : firstAsync.when(
                              loading: () => const ShimmerPostFeed(
                                columns: 1,
                                embedded: true,
                              ),
                              error: (err, _) => ErrorStateWidget.fromError(
                                error: err,
                                subject: 'news feed',
                                onRetry: () => _refreshFeed(params),
                              ),
                              data: (_) {
                                final seenIds = <int>{};
                                final combinedPosts = <FeedPostCardModel>[];
                                int totalPages = 1;
                                int currentMaxLoaded = 1;
                                bool loadingMore = false;
                                for (final pAsync in pageAsyncs) {
                                  if (pAsync.isLoading) {
                                    loadingMore = true;
                                  }
                                  final pageData = pAsync.valueOrNull;
                                  if (pageData != null) {
                                    totalPages = pageData.totalPages;
                                    currentMaxLoaded = pageData.page;
                                    for (final item in pageData.items) {
                                      if (seenIds.add(item.id)) {
                                        combinedPosts.add(item);
                                      }
                                    }
                                  }
                                }
                                _hasMore = !loadingMore && currentMaxLoaded < totalPages;

                                if (combinedPosts.isEmpty) {
                                  return CommunityStateCard(
                                    icon: Symbols.newspaper,
                                    title: l10n.feedNoPostsTitle,
                                    message: _sort == 'bookmarked'
                                        ? l10n.feedEmptySaved
                                        : l10n.feedEmptyDefault,
                                  );
                                }

                                return Stack(
                                  children: [
                                    RefreshIndicator(
                                      onRefresh: () => _refreshFeed(params),
                                      child: CustomScrollView(
                                        controller: _scrollController,
                                        scrollCacheExtent: adaptiveScrollCacheExtent(
                                          mobileViewportFactor: 0.75,
                                          desktopViewportFactor: 1.25,
                                        ),
                                        slivers: [
                                          SliverPadding(
                                            padding: const EdgeInsets.only(
                                              top: AppSpacing.md,
                                              bottom: AppSpacing.xl,
                                            ),
                                            sliver: SliverCommunityPostGrid(
                                              posts: combinedPosts,
                                              columns: 1,
                                            ),
                                          ),
                                          if (loadingMore)
                                            const SliverToBoxAdapter(
                                              child: Padding(
                                                padding: EdgeInsets.only(bottom: AppSpacing.xl),
                                                child: Center(
                                                  child: SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                    child: CircularProgressIndicator(strokeWidth: 2.2),
                                                  ),
                                                ),
                                              ),
                                            )
                                          else if (_hasMore)
                                            SliverToBoxAdapter(
                                              child: Padding(
                                                padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                                                child: Center(
                                                  child: AniButton.outline(
                                                    size: AniButtonSize.small,
                                                    icon: Symbols.expand_more,
                                                    label: 'Load More ($currentMaxLoaded/$totalPages)',
                                                    onPressed: () => setState(() => _loadedPages++),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (_showBackToTop)
                                      Positioned(
                                        right: AppSpacing.md,
                                        bottom: 84,
                                        child: AniButton.tonal(
                                          size: AniButtonSize.small,
                                          icon: Symbols.vertical_align_top,
                                          label: 'Top',
                                          onPressed: () => _scrollController.animateTo(
                                            0,
                                            duration: const Duration(milliseconds: 300),
                                            curve: Curves.easeOutCubic,
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ],
            ),
      ),
    );

    if (widget.embeddedInHub) {
      return Material(
        type: MaterialType.transparency,
        child: bodyContent,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Symbols.newspaper, color: cs.primary),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.feedTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.feedRefreshTooltip,
            icon: const Icon(Symbols.refresh),
            onPressed: () => _refreshFeed(params),
          ),
        ],
      ),
      floatingActionButton: const CommunityCreatePostFab(
        isFeedTab: true,
        standaloneFeedOnly: true,
      ),
      body: bodyContent,
    );
  }
}
