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

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  String _sort = 'latest';
  String _tag = 'All';
  String _query = '';
  bool _showDrafts = false;
  int _page = 1;

  static const _tags = ['All', 'Discussion', 'Review', 'Recommendation', 'Episode', 'Showcase'];

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshSocial(FeedQueryParams params) async {
    await ref.read(communityActionsProvider.notifier).forceRefreshFeed();
    if (!mounted) return;
    await ref.read(feedPostsProvider(params).future);
  }

  void _openComposer(bool isAuthenticated) {
    if (!isAuthenticated) {
      AniToast.info(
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
    final flags = ref.watch(featureFlagsProvider);
    final authState = ref.watch(authStateProvider);
    final isAuthenticated = authState is Authenticated;
    final effectiveShowDrafts = _showDrafts && isAuthenticated;
    final params = (
      postType: 'social',
      sort: _sort,
      tag: _tag,
      query: _query,
      drafts: effectiveShowDrafts,
      page: _page,
    );

    final socialAsync = ref.watch(feedPostsProvider(params));

    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < AppBreakpoints.mobile;
    final horizontalPad = isMobile ? AppSpacing.md : AppSpacing.lg;
    final columns = width >= AppBreakpoints.desktop
        ? 3
        : (width >= AppBreakpoints.mobile ? 2 : 1);

    final sortOptions = [
      CommunitySortOption(value: 'latest', label: l10n.segmentLatest, icon: Symbols.schedule),
      CommunitySortOption(value: 'trending', label: l10n.segmentTrending, icon: Symbols.trending_up),
      CommunitySortOption(value: 'following', label: l10n.segmentFollowing, icon: Symbols.group),
      CommunitySortOption(value: 'bookmarked', label: l10n.segmentSaved, icon: Symbols.bookmark),
      if (isAuthenticated)
        CommunitySortOption(value: 'drafts', label: l10n.segmentDrafts, icon: Symbols.edit_document),
    ];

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
          if (flags.isCommunityPostsEnabled)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: AniButton.primary(
                size: AniButtonSize.small,
                onPressed: () => _openComposer(isAuthenticated),
                icon: Symbols.edit_note,
                label: isMobile ? l10n.feedPublish : l10n.socialWritePost,
              ),
            ),
          IconButton(
            tooltip: l10n.socialRefreshTooltip,
            icon: const Icon(Symbols.refresh),
            onPressed: () => _refreshSocial(params),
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
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
                  child: CommunityFilterBar(
                    searchController: _searchCtrl,
                    searchHint: l10n.socialSearchHint,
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
                    selectedSort: effectiveShowDrafts ? 'drafts' : _sort,
                    onSortSelected: (pick) {
                      setState(() {
                        if (pick == 'drafts') {
                          _showDrafts = true;
                          _sort = 'latest';
                        } else {
                          _showDrafts = false;
                          _sort = pick;
                        }
                        _page = 1;
                      });
                    },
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
                      key: ValueKey('$_sort|$_tag|$effectiveShowDrafts|$_query|$_page'),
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
                          : socialAsync.when(
                              loading: () => const ShimmerPostFeed(),
                              error: (err, _) => ErrorStateWidget.fromError(
                                error: err,
                                subject: 'social feed',
                                onRetry: () => _refreshSocial(params),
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
                                        onPressed: () => setState(() => _page = 1),
                                        label: 'Back to Page 1',
                                      ),
                                    );
                                  }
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

                                return RefreshIndicator(
                                  onRefresh: () => _refreshSocial(params),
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
                                          showFollowButton: true,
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
