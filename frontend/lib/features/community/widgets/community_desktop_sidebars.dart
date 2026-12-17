import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Adaptive shell that centers the X-style Community timeline / Post Detail
/// thread on all screen sizes, and on wide desktop viewports (>= 980px available
/// content width) flanks it with personalized **Trending Anime** on the left
/// and **Suggested Posts** on the right.
class CommunityThreeColumnShell extends ConsumerWidget {
  final Widget centerChild;
  final int? postId;
  final double centerMaxWidth;
  final EdgeInsetsGeometry mobilePadding;
  final EdgeInsetsGeometry desktopPadding;

  const CommunityThreeColumnShell({
    super.key,
    required this.centerChild,
    this.postId,
    this.centerMaxWidth = 820,
    this.mobilePadding = EdgeInsets.zero,
    this.desktopPadding = const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final workspaceMaxWidth = AniSurfaceStyle.maxContentWidthOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        if (availableWidth < 980) {
          return Padding(
            padding: mobilePadding,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: centerMaxWidth),
                child: centerChild,
              ),
            ),
          );
        }

        final isWide = availableWidth >= 1320;
        final isMedium = availableWidth >= 1140;
        final leftWidth = isWide ? 280.0 : (isMedium ? 252.0 : 224.0);
        final rightWidth = isWide ? 300.0 : (isMedium ? 270.0 : 240.0);
        final sidebarMaxHeight = constraints.maxHeight.isFinite
            ? math.max(260.0, constraints.maxHeight - (AppSpacing.md * 2))
            : 680.0;
        final sidebarAsync = ref.watch(communityDiscoverSidebarProvider(postId));

        return Padding(
          padding: desktopPadding,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: workspaceMaxWidth),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: leftWidth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: SizedBox(
                        height: sidebarMaxHeight,
                        child: _TrendingAnimeSidebar(
                          sidebarAsync: sidebarAsync,
                          hasPostContext: postId != null,
                          onRefresh: () =>
                              ref.invalidate(communityDiscoverSidebarProvider(postId)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        constraints: BoxConstraints(maxWidth: centerMaxWidth),
                        width: double.infinity,
                        decoration: BoxDecoration(
                          border: Border.symmetric(
                            vertical: BorderSide(
                              color: cs.outlineVariant.withValues(alpha: 0.18),
                            ),
                          ),
                        ),
                        child: centerChild,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  SizedBox(
                    width: rightWidth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: SizedBox(
                        height: sidebarMaxHeight,
                        child: _SuggestedPostsSidebar(
                          sidebarAsync: sidebarAsync,
                          hasPostContext: postId != null,
                          onRefresh: () =>
                              ref.invalidate(communityDiscoverSidebarProvider(postId)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TrendingAnimeSidebar extends ConsumerWidget {
  final AsyncValue<CommunitySidebarModel> sidebarAsync;
  final bool hasPostContext;
  final VoidCallback onRefresh;

  const _TrendingAnimeSidebar({
    required this.sidebarAsync,
    required this.hasPostContext,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return _SidebarPanel(
      key: const Key('community_left_trending_anime_sidebar'),
      icon: Symbols.trending_up,
      title: 'Trending Anime',
      subtitle: hasPostContext
          ? 'Based on this post & your list'
          : 'Trending & picked for you',
      child: sidebarAsync.when(
        loading: () => const _SidebarStaticSkeleton(rows: 5),
        error: (_, _) => _SidebarEmptyMessage(
          icon: Symbols.trending_up,
          message: 'Recommendations temporarily unavailable.',
          onRetry: onRefresh,
        ),
        data: (data) {
          if (data.trendingAnime.isEmpty) {
            return const _SidebarEmptyMessage(
              icon: Symbols.movie,
              message: 'No trending anime matches yet.',
            );
          }
          return ListView.separated(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 6),
            itemCount: data.trendingAnime.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.18),
            ),
            itemBuilder: (context, index) {
              final item = data.trendingAnime[index];
              return _TrendingAnimeTile(
                rank: index + 1,
                item: item,
                onTap: () => GuardedNavigation.openAnimeDetail(
                  context,
                  ref,
                  animeId: item.id,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TrendingAnimeTile extends StatelessWidget {
  final int rank;
  final SidebarAnimeItemModel item;
  final VoidCallback onTap;

  const _TrendingAnimeTile({
    required this.rank,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final metaParts = <String>[
      if (item.format != null && item.format!.isNotEmpty) item.format!,
      if (item.genres.isNotEmpty) item.genres.take(2).join(' · '),
    ];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 18,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '$rank',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: rank <= 3 ? cs.primary : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 40,
                height: 54,
                child: item.coverUrl != null
                    ? AniNetworkImage(
                        imageUrl: item.coverUrl!,
                        memCacheWidth: 120,
                        fit: BoxFit.cover,
                        showRetryOnError: false,
                        errorWidget: Container(color: cs.surfaceContainerHighest),
                      )
                    : Container(
                        color: cs.surfaceContainerHighest,
                        child: Icon(Symbols.movie, size: 18, color: cs.onSurfaceVariant),
                      ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: cs.onSurface,
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                  if (item.reason != null && item.reason!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.reason!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ),
                        if (item.avgScore != null) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              item.avgScore!.toStringAsFixed(1),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: cs.onSurface,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestedPostsSidebar extends ConsumerWidget {
  final AsyncValue<CommunitySidebarModel> sidebarAsync;
  final bool hasPostContext;
  final VoidCallback onRefresh;

  const _SuggestedPostsSidebar({
    required this.sidebarAsync,
    required this.hasPostContext,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return _SidebarPanel(
      key: const Key('community_right_suggested_posts_sidebar'),
      icon: Symbols.forum,
      title: 'Suggested Posts',
      subtitle: hasPostContext
          ? 'Related discussions for you'
          : 'Curated from your interests',
      child: sidebarAsync.when(
        loading: () => const _SidebarStaticSkeleton(rows: 4),
        error: (_, _) => _SidebarEmptyMessage(
          icon: Symbols.forum,
          message: 'Suggested posts unavailable.',
          onRetry: onRefresh,
        ),
        data: (data) {
          if (data.suggestedPosts.isEmpty) {
            return const _SidebarEmptyMessage(
              icon: Symbols.chat_bubble_outline,
              message: 'No related discussions yet.',
            );
          }
          return ListView.separated(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 6),
            itemCount: data.suggestedPosts.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.18),
            ),
            itemBuilder: (context, index) {
              final post = data.suggestedPosts[index];
              return _SuggestedPostTile(
                post: post,
                onTap: () => GuardedNavigation.openPostDetail(
                  context,
                  ref,
                  postId: post.id,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SuggestedPostTile extends StatelessWidget {
  final FeedPostCardModel post;
  final VoidCallback onTap;

  const _SuggestedPostTile({
    required this.post,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = resolvePostAccentColor(post.style.accent, cs);
    final avatarUrl = resolveCommunityMediaUrl(post.author.avatarUrl);
    final displayText = (post.title != null && post.title!.trim().isNotEmpty)
        ? post.title!
        : post.excerpt;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: accent.withValues(alpha: 0.18),
                  backgroundImage: avatarUrl != null
                      ? CachedNetworkImageProvider(
                          avatarUrl,
                          cacheManager: AniMediaCacheManager.instance.cacheManager,
                        )
                      : null,
                  child: avatarUrl != null
                      ? null
                      : Text(
                          post.author.username.isNotEmpty
                              ? post.author.username[0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '@${post.author.username}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      if (post.author.isStaff) ...[
                        const SizedBox(width: 3),
                        Icon(Symbols.verified, size: 12, color: accent, fill: 1),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    post.categoryTag,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            if (displayText.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                displayText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurface,
                  height: 1.32,
                  fontSize: 12.5,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                if (post.linkedAnime != null)
                  Expanded(
                    child: Text(
                      post.linkedAnime!.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                Icon(Symbols.favorite, size: 12, color: cs.onSurfaceVariant),
                const SizedBox(width: 3),
                Text(
                  '${post.likesCount}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Symbols.chat_bubble_outline, size: 12, color: cs.onSurfaceVariant),
                const SizedBox(width: 3),
                Text(
                  '${post.commentsCount}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarPanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  const _SidebarPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      height: double.infinity,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow.withValues(alpha: 0.86),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 17, color: cs.primary),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.22)),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _SidebarStaticSkeleton extends StatelessWidget {
  final int rows;

  const _SidebarStaticSkeleton({required this.rows});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(10),
      itemCount: rows,
      itemBuilder: (_, _) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }
}

class _SidebarEmptyMessage extends StatelessWidget {
  final IconData icon;
  final String message;
  final VoidCallback? onRetry;

  const _SidebarEmptyMessage({
    required this.icon,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: cs.onSurfaceVariant.withValues(alpha: 0.7)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            AniButton.ghost(
              size: AniButtonSize.small,
              label: 'Retry',
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
