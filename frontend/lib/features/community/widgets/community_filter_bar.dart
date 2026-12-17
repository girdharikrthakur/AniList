import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class CommunitySortOption {
  final String value;
  final String label;
  final IconData? icon;

  const CommunitySortOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Shared responsive search, sort, and topic filter toolbar for Social & Feed screens.
class CommunityFilterBar extends StatelessWidget {
  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
  final List<CommunitySortOption> sortOptions;
  final String selectedSort;
  final ValueChanged<String> onSortSelected;
  final List<String> tags;
  final String selectedTag;
  final ValueChanged<String> onTagSelected;

  const CommunityFilterBar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
    required this.sortOptions,
    required this.selectedSort,
    required this.onSortSelected,
    required this.tags,
    required this.selectedTag,
    required this.onTagSelected,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return GlassContainer(
      enableBlur: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final isWideToolbar = availableWidth >= 560.0;

          final searchField = AniTextField(
            controller: searchController,
            hintText: searchHint,
            prefixIcon: Symbols.search,
            showClearButton: true,
            onChanged: onSearchChanged,
            onSubmitted: onSearchSubmitted,
          );

          final sortDropdown = _buildLabeledDropdown(
            context,
            label: 'Sort',
            menuHeader: 'Sort By',
            value: selectedSort,
            items: sortOptions
                .map(
                  (opt) => AniDropdownItem<String>(
                    value: opt.value,
                    label: opt.label,
                    icon: opt.icon ?? Symbols.sort,
                  ),
                )
                .toList(),
            onChanged: onSortSelected,
          );

          final topicDropdown = _buildLabeledDropdown(
            context,
            label: 'Topic',
            menuHeader: 'Filter Topic',
            value: selectedTag,
            items: tags
                .map(
                  (t) => AniDropdownItem<String>(
                    value: t,
                    label: t,
                    icon: t == 'All' ? Symbols.apps : Symbols.sell,
                  ),
                )
                .toList(),
            onChanged: onTagSelected,
          );

          if (isWideToolbar) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 5, child: searchField),
                const SizedBox(width: AppSpacing.sm),
                Expanded(flex: 3, child: sortDropdown),
                const SizedBox(width: AppSpacing.sm),
                Expanded(flex: 3, child: topicDropdown),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              searchField,
              const SizedBox(height: AppSpacing.sm),
              Divider(
                height: 1,
                thickness: 0.5,
                color: cs.outlineVariant.withValues(alpha: 0.2),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(child: sortDropdown),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: topicDropdown),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLabeledDropdown(
    BuildContext context, {
    required String label,
    required String menuHeader,
    required String value,
    required List<AniDropdownItem<String>> items,
    required ValueChanged<String> onChanged,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AniDropdown<String>(
            value: value,
            items: items,
            menuHeader: menuHeader,
            height: AppDimensions.controlMd,
            menuMinWidth: 190,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// Responsive post grid with equal-height rows on tablet/desktop and single column on mobile.
class CommunityPostGrid extends StatelessWidget {
  final List<FeedPostCardModel> posts;
  final int columns;
  final bool showFollowButton;

  const CommunityPostGrid({
    super.key,
    required this.posts,
    required this.columns,
    this.showFollowButton = false,
  });

  @override
  Widget build(BuildContext context) {
    if (columns <= 1) {
      return Column(
        children: [
          for (int i = 0; i < posts.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            FeedPostCard(
              post: posts[i],
              showFollowButton: showFollowButton,
            ),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (int i = 0; i < posts.length; i += columns) {
      if (i > 0) rows.add(const SizedBox(height: AppSpacing.lg));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: i + c < posts.length
                      ? FeedPostCard(
                          post: posts[i + c],
                          showFollowButton: showFollowButton,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(children: rows);
  }
}

/// Sliver-based X-style single-column timeline that lazily builds visible post rows
/// separated by crisp hairline dividers instead of uneven multi-column boxes.
class SliverCommunityPostGrid extends StatelessWidget {
  final List<FeedPostCardModel> posts;
  final int columns;
  final bool showFollowButton;

  const SliverCommunityPostGrid({
    super.key,
    required this.posts,
    required this.columns,
    this.showFollowButton = false,
  });

  @override
  Widget build(BuildContext context) {
    return SliverList.separated(
      itemCount: posts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => RepaintBoundary(
        child: FeedPostCard(
          post: posts[index],
          showFollowButton: showFollowButton,
        ),
      ),
    );
  }
}

/// Centered, borderless empty/auth state for Social & Feed screens.
class CommunityStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const CommunityStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: cs.primary, fill: 1),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: AppSpacing.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating circular "+" post composer button anchored to the bottom-right corner
/// of Community screens (matching an X-style feed compose action).
class CommunityCreatePostFab extends ConsumerWidget {
  final bool isFeedTab;
  final bool standaloneFeedOnly;

  const CommunityCreatePostFab({
    super.key,
    required this.isFeedTab,
    this.standaloneFeedOnly = false,
  });

  void _openSocialComposer(BuildContext context, bool isAuthenticated) {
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

  Future<void> _showPublishChoiceSheet(
    BuildContext context, {
    required bool isAuthenticated,
    required bool allowNews,
    required bool allowSocial,
  }) async {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: cs.surface,
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create Community Post',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                if (allowSocial)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: cs.primaryContainer,
                      foregroundColor: cs.onPrimaryContainer,
                      child: const Icon(Symbols.edit_note),
                    ),
                    title: Text(l10n.socialWritePost),
                    subtitle: const Text(
                      'Share a discussion, review, poll, or recommendation.',
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      _openSocialComposer(context, isAuthenticated);
                    },
                  ),
                if (allowNews)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: cs.secondaryContainer,
                      foregroundColor: cs.onSecondaryContainer,
                      child: const Icon(Symbols.newspaper),
                    ),
                    title: Text(l10n.feedPublishNews),
                    subtitle: const Text(
                      'Publish an official editorial or seasonal news article.',
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      context.push('${AppRoutes.postEditor}?type=news');
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final user = ref.watch(currentUserProvider);
    final isAuthenticated = user != null;
    final canPublishNews = user?.canPublishPosts == true;

    final allowNews = canPublishNews && flags.isNewsPublishingEnabled;
    final allowSocial = !standaloneFeedOnly && flags.isCommunityPostsEnabled;

    if (standaloneFeedOnly && !allowNews) {
      return const SizedBox.shrink();
    }
    if (!allowNews && !allowSocial) {
      return const SizedBox.shrink();
    }

    final tooltip = isFeedTab && allowNews
        ? l10n.feedPublishNews
        : l10n.socialWritePost;

    return Tooltip(
      message: tooltip,
      child: FloatingActionButton(
        key: const Key('community_create_post_fab'),
        heroTag: 'community_create_post_fab',
        shape: const CircleBorder(),
        elevation: 4,
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        onPressed: () {
          if (isFeedTab && allowNews) {
            if (allowSocial) {
              _showPublishChoiceSheet(
                context,
                isAuthenticated: isAuthenticated,
                allowNews: true,
                allowSocial: true,
              );
            } else {
              context.push('${AppRoutes.postEditor}?type=news');
            }
            return;
          }
          _openSocialComposer(context, isAuthenticated);
        },
        child: const Icon(Symbols.add, size: 26, weight: 600),
      ),
    );
  }
}
