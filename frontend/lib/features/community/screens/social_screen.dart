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

class SocialScreen extends ConsumerStatefulWidget {
  final bool embeddedInHub;
  final String? initialHashtag;

  const SocialScreen({
    super.key,
    this.embeddedInHub = false,
    this.initialHashtag,
  });

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;
  String _sort = 'latest';
  String _tag = 'All';
  String _query = '';
  String _hashtag = '';
  bool _showDrafts = false;
  int _loadedPages = 1;
  bool _hasMore = false;
  bool _showBackToTop = false;

  static const _tags = ['All', 'Discussion', 'Review', 'Recommendation', 'Episode', 'Showcase'];

  String _normalizeHashtag(String? raw) =>
      (raw ?? '').trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();

  @override
  void initState() {
    super.initState();
    _hashtag = _normalizeHashtag(widget.initialHashtag);
    _scrollController.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant SocialScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextTag = _normalizeHashtag(widget.initialHashtag);
    if (nextTag != _normalizeHashtag(oldWidget.initialHashtag) &&
        nextTag != _hashtag) {
      _resetAndReload(() => _hashtag = nextTag);
    }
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

  Future<void> _refreshSocial(FeedQueryParams params) async {
    await ref.read(communityActionsProvider.notifier).forceRefreshFeed();
    if (!mounted) return;
    _resetAndReload(() {});
    if (_hashtag.isNotEmpty) {
      await ref.read(
        hashtagFeedPostsProvider((
          postType: 'social',
          sort: _sort,
          tag: _tag,
          query: _query,
          hashtag: _hashtag,
          page: 1,
        )).future,
      );
    } else {
      await ref.read(feedPostsProvider(params).future);
    }
  }

  void _openComposer(bool isAuthenticated) {
    if (!isAuthenticated) {
      InAppNotification.info(
        context,
        'Sign in to write and publish community posts.',
      );
      context.push(AppRoutes.login);
      return;
    }
    context.push('${AppRoutes.postEditor}?type=social');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final isAuthenticated = authState is Authenticated;
    final effectiveShowDrafts = _showDrafts && isAuthenticated;
    final params = (
      postType: 'social',
      sort: _sort,
      tag: _tag,
      query: _query,
      drafts: effectiveShowDrafts,
      page: 1,
    );

    final pageAsyncs = List<AsyncValue<FeedPostPaginationModel>>.generate(
      _loadedPages,
      (i) => _hashtag.isNotEmpty && !effectiveShowDrafts
          ? ref.watch(
              hashtagFeedPostsProvider((
                postType: 'social',
                sort: _sort,
                tag: _tag,
                query: _query,
                hashtag: _hashtag,
                page: i + 1,
              )),
            )
          : ref.watch(
              feedPostsProvider((
                postType: 'social',
                sort: _sort,
                tag: _tag,
                query: _query,
                drafts: effectiveShowDrafts,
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
      CommunitySortOption(value: 'following', label: l10n.segmentFollowing, icon: Symbols.group),
      CommunitySortOption(value: 'bookmarked', label: l10n.segmentSaved, icon: Symbols.bookmark),
      if (isAuthenticated)
        CommunitySortOption(value: 'drafts', label: l10n.segmentDrafts, icon: Symbols.edit_document),
    ];

    final bodyContent = SafeArea(
      top: !widget.embeddedInHub,
      bottom: false,
      child: CommunityThreeColumnShell(
        mobilePadding: EdgeInsets.symmetric(horizontal: horizontalPad),
        desktopPadding: EdgeInsets.symmetric(horizontal: horizontalPad),
        centerChild: Column(
          children: [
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
                        searchHint: l10n.socialSearchHint,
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
                        selectedSort: effectiveShowDrafts ? 'drafts' : _sort,
                        onSortSelected: (pick) {
                          _resetAndReload(() {
                            if (pick == 'drafts') {
                              _showDrafts = true;
                              _sort = 'latest';
                            } else {
                              _showDrafts = false;
                              _sort = pick;
                            }
                          });
                        },
                        tags: _tags,
                        selectedTag: _tag,
                        onTagSelected: (t) => _resetAndReload(() => _tag = t),
                      ),
                      if (_hashtag.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            key: const Key('social_active_hashtag_chip'),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              border: Border.all(
                                color: cs.primary.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Symbols.tag, size: 15, color: cs.primary),
                                const SizedBox(width: 4),
                                Text(
                                  _hashtag,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () {
                                    _resetAndReload(() => _hashtag = '');
                                    if (widget.initialHashtag != null &&
                                        widget.initialHashtag!.isNotEmpty) {
                                      context.go('${AppRoutes.community}?tab=social');
                                    }
                                  },
                                  child: Icon(Symbols.close, size: 15, color: cs.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                Expanded(
                  child: AniContentSwitcher(
                    duration: AppMotion.tabDuration,
                    animateSize: false,
                    child: KeyedSubtree(
                      key: ValueKey('$_sort|$_tag|$effectiveShowDrafts|$_query|$_hashtag'),
                      child: ((_sort == 'following' || _sort == 'bookmarked') &&
                              !effectiveShowDrafts &&
                              !isAuthenticated)
                          ? CommunityStateCard(
                              icon: _sort == 'following' ? Symbols.group : Symbols.bookmark,
                              title: _sort == 'following'
                                  ? 'Sign in to see posts from creators you follow'
                                  : 'Sign in to view your saved posts',
                              message:
                                  'Follow community creators and bookmark standout reviews across all your devices.',
                              action: AniButton.primary(
                                onPressed: () => context.push(AppRoutes.login),
                                icon: Symbols.login,
                                label: l10n.authSignIn,
                              ),
                            )
                          : firstAsync.when(
                              loading: () => const ShimmerPostFeed(
                                columns: 1,
                                embedded: true,
                              ),
                              error: (err, _) => ErrorStateWidget.fromError(
                                error: err,
                                subject: 'social feed',
                                onRetry: () => _refreshSocial(params),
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
                                    icon: Symbols.diversity_3,
                                    title: effectiveShowDrafts
                                        ? l10n.socialNoDrafts
                                        : l10n.socialStartConversation,
                                    message: _sort == 'following'
                                        ? l10n.socialFollowingEmpty
                                        : l10n.socialDefaultEmpty,
                                    action: AniButton.primary(
                                      onPressed: () => _openComposer(isAuthenticated),
                                      icon: Symbols.edit_note,
                                      label: l10n.socialOpenStudio,
                                    ),
                                  );
                                }

                                return Stack(
                                  children: [
                                    RefreshIndicator(
                                      onRefresh: () => _refreshSocial(params),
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
                                              showFollowButton: true,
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
            Icon(Symbols.forum, color: cs.primary),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.socialTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.socialRefreshTooltip,
            icon: const Icon(Symbols.refresh),
            onPressed: () => _refreshSocial(params),
          ),
        ],
      ),
      floatingActionButton: const CommunityCreatePostFab(isFeedTab: false),
      body: bodyContent,
    );
  }
}
