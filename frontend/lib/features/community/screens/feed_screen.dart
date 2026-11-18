import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _sort = 'latest';
  String _tag = 'All';
  String _query = '';
  int _page = 1;

  static const _tags = ['All', 'News', 'Announcement', 'Showcase', 'Review', 'Episode'];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final authState = ref.watch(authStateProvider);
    final isStaff = authState is Authenticated && authState.user.isAdmin;

    final feedAsync = ref.watch(
      feedPostsProvider((
        postType: 'news',
        sort: _sort,
        tag: _tag,
        query: _query,
        drafts: false,
        page: _page,
      )),
    );

    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= AppBreakpoints.desktop
        ? 3
        : (width >= AppBreakpoints.mobile ? 2 : 1);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Symbols.newspaper, color: cs.primary),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Anime Feed & News',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (isStaff && flags.isCommunityPostsEnabled)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AniButton.primary(
                size: AniButtonSize.small,
                onPressed: () => context.push('${AppRoutes.postEditor}?type=news'),
                icon: Symbols.edit_square,
                label: width >= 600 ? 'Publish News' : 'Publish',
              ),
            ),
          IconButton(
            tooltip: 'Refresh Feed',
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.invalidate(feedPostsProvider),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: Column(
            children: [
              // Search & Sort Controls
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AniTextField(
                      controller: _searchCtrl,
                      hintText: 'Search headlines, announcements...',
                      prefixIcon: Symbols.search,
                      showClearButton: true,
                      onChanged: (v) {
                        if (v.isEmpty && _query.isNotEmpty) {
                          setState(() {
                            _query = '';
                            _page = 1;
                          });
                        }
                      },
                      onSubmitted: (v) => setState(() {
                        _query = v.trim();
                        _page = 1;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'latest', label: Text('Latest'), icon: Icon(Symbols.schedule, size: 16)),
                          ButtonSegment(value: 'trending', label: Text('Trending'), icon: Icon(Symbols.trending_up, size: 16)),
                          ButtonSegment(value: 'bookmarked', label: Text('Saved'), icon: Icon(Symbols.bookmark, size: 16)),
                        ],
                        selected: {_sort},
                        onSelectionChanged: (s) => setState(() {
                          _sort = s.first;
                          _page = 1;
                        }),
                      ),
                    ),
                  ],
                ),
              ),

              // Category Chips
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
                  itemCount: _tags.length,
                  separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (_, idx) {
                    final t = _tags[idx];
                    return AniFilterChip(
                      label: t,
                      isSelected: _tag == t,
                      onTap: () => setState(() {
                        _tag = t;
                        _page = 1;
                      }),
                    );
                  },
                ),
              ),

              Expanded(
                child: AniContentSwitcher(
                  duration: AppMotion.tabDuration,
                  animateSize: false,
                  child: KeyedSubtree(
                    key: ValueKey('$_sort|$_tag|$_page'),
                    child: feedAsync.when(
                  loading: () => const ShimmerPostFeed(),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'news feed',
                    onRetry: () => ref.invalidate(feedPostsProvider),
                  ),
                  data: (data) {
                    if (data.items.isEmpty) {
                      return EmptyStateWidget(
                        icon: Symbols.newspaper,
                        title: 'No feed posts found',
                        message: _sort == 'bookmarked'
                            ? 'Bookmark articles or posts to keep them here.'
                            : 'Check back later or publish official news from the Admin Studio.',
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: () async => ref.invalidate(feedPostsProvider),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xl),
                        child: Column(
                          children: [
                            if (columns == 1)
                              Column(
                                children: [
                                  for (final p in data.items) ...[
                                    FeedPostCard(post: p),
                                    const SizedBox(height: AppSpacing.md),
                                  ],
                                ],
                              )
                            else
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final cardWidth = ((constraints.maxWidth -
                                              (columns - 1) * AppSpacing.lg) /
                                          columns)
                                      .clamp(260.0, 520.0);
                                  return Wrap(
                                    spacing: AppSpacing.lg,
                                    runSpacing: AppSpacing.lg,
                                    children: data.items
                                        .map((p) => SizedBox(
                                              width: cardWidth,
                                              child: FeedPostCard(post: p),
                                            ))
                                        .toList(),
                                  );
                                },
                              ),
                            if (data.totalPages > 1) ...[
                              const SizedBox(height: AppSpacing.lg),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AniButton.outline(
                                    size: AniButtonSize.small,
                                    onPressed: _page > 1 ? () => setState(() => _page--) : null,
                                    label: 'Previous',
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                                    child: Text('Page ${data.page} of ${data.totalPages}'),
                                  ),
                                  AniButton.outline(
                                    size: AniButtonSize.small,
                                    onPressed: _page < data.totalPages
                                        ? () => setState(() => _page++)
                                        : null,
                                    label: 'Next',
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
    );
  }
}
