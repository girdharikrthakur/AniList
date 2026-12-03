import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/features/community/widgets/social_media_grid.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class FeedPostCard extends ConsumerWidget {
  final FeedPostCardModel post;
  final bool showFollowButton;

  const FeedPostCard({
    super.key,
    required this.post,
    this.showFollowButton = false,
  });

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  ContentBlockModel? _firstMediaBlock() {
    for (final b in post.contentBlocks) {
      if (b.type == 'youtube' || b.type == 'image') return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final currentUser = authState is Authenticated ? authState.user : null;
    final canEdit =
        currentUser != null && (currentUser.id == post.author.id || currentUser.canModerate);
    final accent = resolvePostAccentColor(post.style.accent, cs);
    final resolvedCover = resolveCommunityMediaUrl(post.coverImageUrl);
    final resolvedAvatar = resolveCommunityMediaUrl(post.author.avatarUrl);
    final socialImages = post.postType == 'social'
        ? post.contentBlocks
            .where((b) => b.type == 'image' && resolveCommunityMediaUrl(b.url) != null)
            .map((b) => b.url!)
            .take(4)
            .toList()
        : const <String>[];
    final mediaBlock = resolvedCover == null ? _firstMediaBlock() : null;

    Future<void> handleInteract(String kind, [String reaction = 'heart']) async {
      if (currentUser == null) {
        AniToast.info(context, 'Please sign in to interact with posts.');
        return;
      }
      await ref
          .read(communityActionsProvider.notifier)
          .toggleInteraction(post.id, kind: kind, reactionType: reaction);
    }

    return GlassContainer(
      borderRadius: BorderRadius.circular(AppRadius.card),
      gradient: AppSurfaces.cardGradient(
        context,
        accentColor: post.isPinned ? accent : null,
      ),
      child: InkWell(
        onTap: () => GuardedNavigation.openPostDetail(context, ref, postId: post.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Subtle accent bar on top for Showcase / Pinned posts
            if (post.style.layout == 'showcase' || post.isPinned)
              Container(height: 3.5, color: accent),

            // Cover banner OR non-social single media preview at top
            if (resolvedCover != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: resolvedCover,
                  memCacheWidth: 960,
                  memCacheHeight: 540,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              )
            else if (post.postType != 'social' &&
                mediaBlock != null &&
                mediaBlock.type == 'image' &&
                resolveCommunityMediaUrl(mediaBlock.url) != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: resolveCommunityMediaUrl(mediaBlock.url)!,
                  memCacheWidth: 960,
                  memCacheHeight: 540,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              )
            else if (post.postType != 'social' &&
                mediaBlock != null &&
                mediaBlock.type == 'youtube' &&
                mediaBlock.videoId != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: 'https://img.youtube.com/vi/${mediaBlock.videoId}/hqdefault.jpg',
                      memCacheWidth: 640,
                      memCacheHeight: 360,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(color: cs.surfaceContainerHighest),
                    ),
                    Container(color: Colors.black.withValues(alpha: 0.25)),
                    Center(
                      child: Container(
                        width: 48,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF0000),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Symbols.play_arrow, color: Colors.white, fill: 1),
                      ),
                    ),
                  ],
                ),
              ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Author / Source Header
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 15,
                        backgroundColor: accent.withValues(alpha: 0.18),
                        backgroundImage: resolvedAvatar != null
                            ? CachedNetworkImageProvider(resolvedAvatar)
                            : null,
                        child: resolvedAvatar != null
                            ? null
                            : Text(
                                post.author.username.isNotEmpty
                                    ? post.author.username[0].toUpperCase()
                                    : '?',
                                style: TextStyle(
                                  color: accent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    post.sourceName?.isNotEmpty == true
                                        ? post.sourceName!
                                        : post.author.username,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (post.author.isStaff) ...[
                                  const SizedBox(width: 5),
                                  Icon(Symbols.verified, size: 14, color: accent, fill: 1),
                                ],
                              ],
                            ),
                            Text(
                              '${_formatDate(post.createdAt)}${post.editedAt != null ? ' · Edited' : ''}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showFollowButton &&
                          currentUser != null &&
                          currentUser.id != post.author.id)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                              minimumSize: const Size(0, 28),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => ref
                                .read(communityActionsProvider.notifier)
                                .toggleFollow(post.author.id, post.id),
                            child: Text(
                              post.viewerFollowingAuthor ? 'Following' : 'Follow',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      Flexible(
                        fit: FlexFit.loose,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            post.categoryTag,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: accent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (canEdit)
                        IconButton(
                          tooltip: 'Edit Post',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Symbols.edit, size: 17),
                          onPressed: () => context.push(AppRoutes.postEditRoute(post.id)),
                        ),
                    ],
                  ),

                  if (post.title != null && post.title!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      post.title!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: applyPostFontStyle(
                        theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                        post.style.fontStyle,
                      ),
                    ),
                  ],

                  if (post.excerpt.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      post.excerpt,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: applyPostFontStyle(
                        theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                        post.style.fontStyle,
                      ),
                    ),
                  ],

                  // X / Twitter-style inline social media attachment below text
                  if (post.postType == 'social' && resolvedCover == null) ...[
                    if (socialImages.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SocialMediaGrid(imageUrls: socialImages, borderRadius: 12),
                    ] else if (mediaBlock != null &&
                        mediaBlock.type == 'youtube' &&
                        mediaBlock.videoId != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CachedNetworkImage(
                                imageUrl: 'https://img.youtube.com/vi/${mediaBlock.videoId}/hqdefault.jpg',
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(color: cs.surfaceContainerHighest),
                              ),
                              Container(color: Colors.black.withValues(alpha: 0.25)),
                              Center(
                                child: Container(
                                  width: 48,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFF0000),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Symbols.play_arrow, color: Colors.white, fill: 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],

                  if (post.linkedAnime != null) ...[
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => GuardedNavigation.openAnimeDetail(
                        context,
                        ref,
                        animeId: post.linkedAnime!.id,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Symbols.movie, size: 14, color: accent),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                post.linkedAnime!.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 10),
                  Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.4)),
                  const SizedBox(height: 6),

                  // INTERACTIONS ONLY BAR (No inline comments on feed cards)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _InteractionChip(
                              icon: Symbols.favorite,
                              filled: post.viewerLiked,
                              activeColor: AppColors.adaptAccent(context, const Color(0xFFF43F5E)),
                              label: '${post.likesCount}',
                              tooltip: 'Like',
                              onTap: () => handleInteract('like', post.viewerReaction ?? 'heart'),
                            ),
                            _InteractionChip(
                              icon: Symbols.repeat,
                              filled: post.viewerReposted,
                              activeColor: AppColors.adaptAccent(context, const Color(0xFF10B981)),
                              label: '${post.repostsCount}',
                              tooltip: 'Boost / Repost',
                              onTap: () => handleInteract('repost'),
                            ),
                            _InteractionChip(
                              icon: Symbols.bookmark,
                              filled: post.viewerBookmarked,
                              activeColor: accent,
                              label: '${post.bookmarksCount}',
                              tooltip: 'Save Bookmark',
                              onTap: () => handleInteract('bookmark'),
                            ),
                            _InteractionChip(
                              icon: Symbols.share,
                              filled: false,
                              activeColor: cs.onSurfaceVariant,
                              label: '',
                              tooltip: 'Copy Post Summary',
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(text: '${post.title ?? "AniTrack Post"} — ${post.excerpt}'),
                                );
                                AniToast.success(context, 'Post summary copied to clipboard!');
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AniButton.ghost(
                        size: AniButtonSize.small,
                        customColor: accent,
                        onPressed: () =>
                            GuardedNavigation.openPostDetail(context, ref, postId: post.id),
                        icon: Symbols.open_in_full,
                        label: 'Open Post',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InteractionChip extends StatelessWidget {
  final IconData icon;
  final bool filled;
  final Color activeColor;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  const _InteractionChip({
    required this.icon,
    required this.filled,
    required this.activeColor,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = filled ? activeColor : cs.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: filled,
      label: label.isNotEmpty ? '$tooltip ($label)' : tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: filled ? activeColor.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: color, fill: filled ? 1 : 0),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    );
  }
}
