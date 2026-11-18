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
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _sort = 'latest';
  String _tag = 'All';
  String _query = '';
  bool _showDrafts = false;
  int _page = 1;

  static const _tags = ['All', 'Discussion', 'Review', 'Recommendation', 'Episode', 'Showcase'];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final authState = ref.watch(authStateProvider);
    final isAuthenticated = authState is Authenticated;

    final socialAsync = ref.watch(
      feedPostsProvider((
        postType: 'social',
        sort: _sort,
        tag: _tag,
        query: _query,
        drafts: _showDrafts,
        page: _page,
      )),
    );

    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Symbols.forum, color: cs.primary),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Social Community',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (width >= AppBreakpoints.mobile && flags.isCommunityPostsEnabled)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: AniButton.primary(
                size: AniButtonSize.small,
                onPressed: () => _openComposer(isAuthenticated),
                icon: Symbols.edit_note,
                label: 'Write Post',
              ),
            ),
          IconButton(
            tooltip: 'Refresh Social Feed',
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.invalidate(feedPostsProvider),
          ),
        ],
      ),
      floatingActionButton: (flags.isCommunityPostsEnabled && width < AppBreakpoints.mobile)
          ? FloatingActionButton.extended(
              onPressed: () => _openComposer(isAuthenticated),
              icon: const Icon(Symbols.add),
              label: const Text('Write Post'),
            )
          : null,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppDimensions.readingMaxWidth),
          child: Column(
            children: [
              // Filter bar
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AniTextField(
                      controller: _searchCtrl,
                      hintText: 'Search community posts...',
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
                        segments: [
                          const ButtonSegment(value: 'latest', label: Text('Latest')),
                          const ButtonSegment(value: 'trending', label: Text('Trending')),
                          const ButtonSegment(value: 'following', label: Text('Following')),
                          const ButtonSegment(value: 'bookmarked', label: Text('Saved')),
                          if (isAuthenticated)
                            const ButtonSegment(value: 'drafts', label: Text('Drafts')),
                        ],
                        selected: {_showDrafts ? 'drafts' : _sort},
                        onSelectionChanged: (s) {
                          final pick = s.first;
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
                      ),
                    ),
                  ],
                ),
              ),

              // Topic chips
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
                    key: ValueKey('$_sort|$_tag|$_showDrafts|$_page'),
                    child: socialAsync.when(
                  loading: () => const ShimmerPostFeed(singleColumnConstrained: true),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'social feed',
                    onRetry: () => ref.invalidate(feedPostsProvider),
                  ),
                  data: (data) {
                    if (data.items.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Symbols.diversity_3, size: 52, color: cs.primary),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                _showDrafts ? 'No saved drafts yet' : 'Start the Conversation',
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                _sort == 'following'
                                    ? 'Follow creators on Social posts to build your personalized stream.'
                                    : 'Share rich reviews, YouTube AMVs/trailers, image galleries, or episode discussions!',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              AniButton.primary(
                                onPressed: () => _openComposer(isAuthenticated),
                                icon: Symbols.edit_note,
                                label: 'Open Rich Post Studio',
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: () async => ref.invalidate(feedPostsProvider),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 84),
                        itemCount: data.items.length + (data.totalPages > 1 ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
                        itemBuilder: (_, idx) {
                          if (idx == data.items.length) {
                            return Row(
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
                            );
                          }
                          return FeedPostCard(
                            post: data.items[idx],
                            showFollowButton: true,
                          );
                        },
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
