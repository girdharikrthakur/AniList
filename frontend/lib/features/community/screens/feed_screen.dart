import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/community_filter_bar.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  String _sort = 'latest';
  String _tag = 'All';
  String _query = '';
  int _page = 1;

  static const _tags = ['All', 'News', 'Announcement', 'Showcase', 'Review', 'Episode'];

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshFeed(FeedQueryParams params) async {
    await ref.read(communityActionsProvider.notifier).forceRefreshFeed();
    if (!mounted) return;
    await ref.read(feedPostsProvider(params).future);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final authState = ref.watch(authStateProvider);
    final canPublishNews = authState is Authenticated && authState.user.canPublishPosts;

    final params = (
      postType: 'news',
      sort: _sort,
      tag: _tag,
      query: _query,
      drafts: false,
      page: _page,
    );
    final feedAsync = ref.watch(feedPostsProvider(params));

    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < AppBreakpoints.mobile;
    final horizontalPad = isMobile ? AppSpacing.md : AppSpacing.lg;
    final columns = width >= AppBreakpoints.desktop
        ? 3
        : (width >= AppBreakpoints.mobile ? 2 : 1);

    final sortOptions = [
      CommunitySortOption(value: 'latest', label: l10n.segmentLatest, icon: Symbols.schedule),
      CommunitySortOption(value: 'trending', label: l10n.segmentTrending, icon: Symbols.trending_up),
      CommunitySortOption(value: 'bookmarked', label: l10n.segmentSaved, icon: Symbols.bookmark),
    ];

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
          if (canPublishNews && flags.isNewsPublishingEnabled)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AniButton.primary(
                size: AniButtonSize.small,
                onPressed: () => context.push('${AppRoutes.postEditor}?type=news'),
                icon: Symbols.edit_square,
                label: !isMobile ? l10n.feedPublishNews : l10n.feedPublish,
              ),
            ),
          IconButton(
            tooltip: l10n.feedRefreshTooltip,
            icon: const Icon(Symbols.refresh),
            onPressed: () => _refreshFeed(params),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPad),
            child: Column(
              children: [
                // Unified Search, Sort & Category Toolbar
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
                  child: CommunityFilterBar(
                    searchController: _searchCtrl,
                    searchHint: l10n.feedSearchHint,
                    onSearchChanged: (v) {
                      _searchDebounce?.cancel();
                      final trimmed = v.trim();
                      if (trimmed.isEmpty) {
                        if (_query.isNotEmpty) {
                          setState(() {
                            _query = '';
                            _page = 1;
                          });
                        }
                        return;
                      }
                      _searchDebounce = Timer(const Duration(milliseconds: 350), () {
                        if (!mounted || trimmed == _query) return;
                        setState(() {
                          _query = trimmed;
                          _page = 1;
                        });
                      });
                    },
                    onSearchSubmitted: (v) {
                      _searchDebounce?.cancel();
                      setState(() {
                        _query = v.trim();
                        _page = 1;
                      });
                    },
                    sortOptions: sortOptions,
                    selectedSort: _sort,
                    onSortSelected: (pick) => setState(() {
                      _sort = pick;
                      _page = 1;
                    }),
                    tags: _tags,
                    selectedTag: _tag,
                    onTagSelected: (t) => setState(() {
                      _tag = t;
                      _page = 1;
                    }),
                  ),
                ),

                Expanded(
                  child: AniContentSwitcher(
                    duration: AppMotion.tabDuration,
                    animateSize: false,
                    child: KeyedSubtree(
                      key: ValueKey('$_sort|$_tag|$_query|$_page'),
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
                          : feedAsync.when(
                              loading: () => const ShimmerPostFeed(),
                              error: (err, _) => ErrorStateWidget.fromError(
                                error: err,
                                subject: 'news feed',
                                onRetry: () => _refreshFeed(params),
                              ),
                              data: (data) {
                                if (data.items.isEmpty) {
                                  if (_page > 1 && data.totalPages < _page) {
                                    return CommunityStateCard(
                                      icon: Symbols.first_page,
                                      title: 'No posts on page $_page',
                                      message:
                                          'This filter currently has ${data.totalPages} page(s).',
                                      action: AniButton.tonal(
                                        label: 'Back to Page 1',
                                        onPressed: () => setState(() => _page = 1),
                                      ),
                                    );
                                  }
                                  return CommunityStateCard(
                                    icon: Symbols.newspaper,
                                    title: l10n.feedNoPostsTitle,
                                    message: _sort == 'bookmarked'
                                        ? l10n.feedEmptySaved
                                        : l10n.feedEmptyDefault,
                                  );
                                }

                                return RefreshIndicator(
                                  onRefresh: () => _refreshFeed(params),
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.only(
                                      top: AppSpacing.md,
                                      bottom: AppSpacing.xl,
                                    ),
                                    child: Column(
                                      children: [
                                        CommunityPostGrid(
                                          posts: data.items,
                                          columns: columns,
                                        ),
                                        if (data.totalPages > 1) ...[
                                          const SizedBox(height: AppSpacing.lg),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              AniButton.outline(
                                                size: AniButtonSize.small,
                                                onPressed: _page > 1
                                                    ? () => setState(() => _page--)
                                                    : null,
                                                label: l10n.paginationPrevious,
                                              ),
                                              Padding(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: AppSpacing.md,
                                                ),
                                                child: Text(
                                                  l10n.paginationPageOf(
                                                    data.page,
                                                    data.totalPages,
                                                  ),
                                                ),
                                              ),
                                              AniButton.outline(
                                                size: AniButtonSize.small,
                                                onPressed: _page < data.totalPages
                                                    ? () => setState(() => _page++)
                                                    : null,
                                                label: l10n.paginationNext,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
