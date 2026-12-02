import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  final int postId;

  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final TextEditingController _commentCtrl = TextEditingController();
  int? _replyingToId;
  String? _replyingToUsername;
  bool _submittingComment = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(dataSyncProvider.notifier).checkAndSync(
            reason: 'post_detail_open',
            minInterval: const Duration(seconds: 3),
          );
    });
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  String _formatTimestamp(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _submitComment(bool isAuthenticated) async {
    if (!isAuthenticated) {
      AniToast.info(context, 'Sign in to join the discussion.');
      return;
    }
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;

    setState(() => _submittingComment = true);
    final res = await ref.read(communityActionsProvider.notifier).addComment(
          widget.postId,
          body: text,
          parentId: _replyingToId,
        );
    if (!mounted) return;
    setState(() => _submittingComment = false);
    if (res != null) {
      _commentCtrl.clear();
      setState(() {
        _replyingToId = null;
        _replyingToUsername = null;
      });
    } else {
      AniToast.error(context, 'Could not post comment. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final postAsync = ref.watch(postDetailProvider(widget.postId));
    final authState = ref.watch(authStateProvider);
    final currentUser = authState is Authenticated ? authState.user : null;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return postAsync.when(
      loading: () => const ShimmerPostDetailPage(title: 'Community Post'),
      error: (err, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(context.l10n.communityPostTitle),
            leading: IconButton(
              icon: const Icon(Symbols.arrow_back),
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(AppRoutes.feed);
                }
              },
            ),
          ),
          body: ErrorStateWidget.fromError(
            error: err,
            subject: 'post',
            onRetry: () {
              ref.invalidate(postDetailProvider(widget.postId));
            },
            secondaryLabel: 'Back to Feed',
            onSecondaryAction: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.feed);
              }
            },
          ),
        );
      },
      data: (post) {
        final accent = resolvePostAccentColor(post.style.accent, cs);
        final canEdit =
            currentUser != null && (currentUser.id == post.author.id || currentUser.canModerate);
        final resolvedCover = resolveCommunityMediaUrl(post.coverImageUrl);
        final resolvedAuthorAvatar = resolveCommunityMediaUrl(post.author.avatarUrl);

        Future<void> handleInteract(String kind, [String reaction = 'heart']) async {
          if (currentUser == null) {
            AniToast.info(context, 'Please sign in to interact.');
            return;
          }
          final updated = await ref
              .read(communityActionsProvider.notifier)
              .toggleInteraction(post.id, kind: kind, reactionType: reaction);
          if (updated == null && context.mounted) {
            AniToast.error(context, 'Could not update interaction. Please try again.');
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(post.postType == 'news' ? 'Article & Discussion' : 'Community Post'),
            actions: [
              if (canEdit) ...[
                IconButton(
                  tooltip: 'Edit Post',
                  icon: const Icon(Symbols.edit),
                  onPressed: () => context.push(AppRoutes.postEditRoute(post.id)),
                ),
                IconButton(
                  tooltip: 'Delete Post',
                  icon: Icon(Symbols.delete_outline, color: cs.error),
                  onPressed: () async {
                    final confirm = await AniDialog.confirm(
                      context: context,
                      icon: Symbols.delete_outline,
                      title: 'Delete Post?',
                      message: 'This removes the post and its comments permanently.',
                      confirmLabel: 'Delete',
                      isDestructive: true,
                    );
                    if (confirm) {
                      final ok =
                          await ref.read(communityActionsProvider.notifier).deletePost(post.id);
                      if (!context.mounted) return;
                      if (ok) {
                        AniToast.success(context, 'Post deleted.');
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(post.postType == 'news' ? AppRoutes.feed : AppRoutes.social);
                        }
                      } else {
                        AniToast.error(context, 'Could not delete post.');
                      }
                    }
                  },
                ),
              ],
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 48),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (resolvedCover != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 380),
                            child: CachedNetworkImage(
                              imageUrl: resolvedCover,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Container(
                                height: 180,
                                color: cs.surfaceContainerHighest,
                                alignment: Alignment.center,
                                child: Icon(Symbols.broken_image, size: 36, color: cs.onSurfaceVariant),
                              ),
                            ),
                          ),
                        ),
                      ),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Tags & Status strip
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  post.categoryTag,
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (post.status == 'draft')
                                const Chip(label: Text('DRAFT')),
                              if (post.sourceName?.isNotEmpty == true)
                                Chip(
                                  label: Text(
                                    'Source: ${post.sourceName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              if (post.sourceUrl?.isNotEmpty == true)
                                ActionChip(
                                  avatar: const Icon(Symbols.open_in_new, size: 15),
                                  label: const Text('Original Link'),
                                  onPressed: () => safeLaunchExternalUrl(
                                    post.sourceUrl,
                                    context: context,
                                  ),
                                ),
                            ],
                          ),

                          if (post.title != null && post.title!.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            SelectableText(
                              post.title!,
                              style: applyPostFontStyle(
                                theme.textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                ),
                                post.style.fontStyle,
                              ),
                            ),
                          ],

                          const SizedBox(height: 14),
                          // Author Bar + Follow
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 19,
                                backgroundColor: accent.withValues(alpha: 0.18),
                                backgroundImage: resolvedAuthorAvatar != null
                                    ? CachedNetworkImageProvider(resolvedAuthorAvatar)
                                    : null,
                                child: resolvedAuthorAvatar != null
                                    ? null
                                    : Text(
                                        post.author.username.isNotEmpty
                                            ? post.author.username[0].toUpperCase()
                                            : '?',
                                        style: TextStyle(
                                          color: accent,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            post.author.username,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        if (post.author.isStaff) ...[
                                          const SizedBox(width: 6),
                                          Icon(Symbols.verified, size: 15, color: accent, fill: 1),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      'Published ${_formatTimestamp(post.createdAt)}'
                                      '${post.editedAt != null ? ' · Edited' : ''}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (currentUser != null && currentUser.id != post.author.id)
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final res = await ref
                                        .read(communityActionsProvider.notifier)
                                        .toggleFollow(post.author.id, post.id);
                                    if (res == null && context.mounted) {
                                      AniToast.error(context, 'Could not update follow status.');
                                    }
                                  },
                                  icon: Icon(
                                    post.viewerFollowingAuthor
                                        ? Symbols.person_check
                                        : Symbols.person_add,
                                    size: 16,
                                  ),
                                  label: Text(post.viewerFollowingAuthor ? 'Following' : 'Follow'),
                                ),
                            ],
                          ),

                          const SizedBox(height: 20),
                          Divider(color: cs.outlineVariant.withValues(alpha: 0.5)),
                          const SizedBox(height: 18),

                          // Full Rich Content Blocks (Images, YouTube Player, Anime Cards, Scorecards, etc.)
                          RichBlockRenderer(
                            blocks: post.contentBlocks,
                            style: post.style,
                            fallbackBody: post.body,
                          ),

                          if (post.linkedAnime != null) ...[
                            const SizedBox(height: 22),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => GuardedNavigation.openAnimeDetail(
                                context,
                                ref,
                                animeId: post.linkedAnime!.id,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: AppSurfaces.panelDecoration(context, radius: 14),
                                child: Row(
                                  children: [
                                    if (resolveCommunityMediaUrl(post.linkedAnime!.coverImageLarge) != null)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: CachedNetworkImage(
                                          imageUrl: resolveCommunityMediaUrl(post.linkedAnime!.coverImageLarge)!,
                                          width: 46,
                                          height: 66,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'TAGGED ANIME',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: accent,
                                            ),
                                          ),
                                          Text(
                                            post.linkedAnime!.displayTitle,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(fontWeight: FontWeight.bold),
                                          ),
                                          if (post.linkedAnime!.avgScore != null)
                                            Text(
                                              '${post.linkedAnime!.format ?? 'ANIME'} · ${post.linkedAnime!.avgScore!.toStringAsFixed(0)}%',
                                              style: theme.textTheme.bodySmall,
                                            ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Symbols.chevron_right),
                                  ],
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 22),
                          // Full Interaction Strip
                          GlassContainer(
                            borderRadius: BorderRadius.circular(14),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                AniButton.tonal(
                                  size: AniButtonSize.small,
                                  customColor:
                                      post.viewerLiked ? const Color(0xFFF43F5E) : null,
                                  onPressed: () =>
                                      handleInteract('like', post.viewerReaction ?? 'heart'),
                                  icon: Symbols.favorite,
                                  label: 'Like (${post.likesCount})',
                                ),
                                for (final rx in const [
                                  ('fire', 'Fire'),
                                  ('mindblown', 'Mindblown'),
                                  ('clap', 'Bravo'),
                                ])
                                  AniFilterChip(
                                    label: rx.$2,
                                    isSelected:
                                        post.viewerLiked && post.viewerReaction == rx.$1,
                                    onTap: () => handleInteract('like', rx.$1),
                                  ),
                                AniButton.outline(
                                  size: AniButtonSize.small,
                                  customColor: post.viewerReposted
                                      ? AppColors.adaptAccent(context, const Color(0xFF10B981))
                                      : null,
                                  onPressed: () => handleInteract('repost'),
                                  icon: Symbols.repeat,
                                  label: 'Boost (${post.repostsCount})',
                                ),
                                AniButton.outline(
                                  size: AniButtonSize.small,
                                  customColor: post.viewerBookmarked ? accent : null,
                                  onPressed: () => handleInteract('bookmark'),
                                  icon: Symbols.bookmark,
                                  label: 'Save (${post.bookmarksCount})',
                                ),
                                IconButton(
                                  tooltip: 'Copy Post Text',
                                  icon: const Icon(Symbols.share, size: 19),
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(text: '${post.title ?? "AniTrack"}\n\n${post.body}'),
                                    );
                                    AniToast.success(context, 'Copied post text to clipboard!');
                                  },
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 28),
                          // FULL-PAGE COMMENTS SECTION (Not shown on Feed cards)
                          Row(
                            children: [
                              Icon(Symbols.chat_bubble, color: accent, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'Comments (${post.commentsCount})',
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          if (_replyingToId != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Replying to @${_replyingToUsername ?? 'user'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: accent, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Symbols.close, size: 16),
                                    onPressed: () => setState(() {
                                      _replyingToId = null;
                                      _replyingToUsername = null;
                                    }),
                                  ),
                                ],
                              ),
                            ),

                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _commentCtrl,
                                  minLines: 1,
                                  maxLines: 4,
                                  enabled: currentUser != null && !_submittingComment,
                                  decoration: InputDecoration(
                                    hintText: currentUser != null
                                        ? 'Write a thoughtful comment or reply...'
                                        : 'Sign in to post comments...',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              AniButton.primary(
                                onPressed: _submittingComment
                                    ? null
                                    : () => _submitComment(currentUser != null),
                                isLoading: _submittingComment,
                                icon: Symbols.send,
                                label: _submittingComment ? 'Posting' : 'Post',
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          if (post.comments.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Center(
                                child: Text('No comments yet. Be the first to share your thoughts!'),
                              ),
                            )
                          else
                            Column(
                              children: [
                                for (final comment in post.comments)
                                  _CommentThreadTile(
                                    comment: comment,
                                    accent: accent,
                                    currentUserId: currentUser?.id,
                                    isAdmin: currentUser?.isAdmin ?? false,
                                    onReply: (c) {
                                      if (currentUser == null) {
                                        AniToast.info(context, 'Please sign in to reply.');
                                        return;
                                      }
                                      setState(() {
                                        _replyingToId = c.id;
                                        _replyingToUsername = c.author.username;
                                      });
                                    },
                                    onDelete: (cid) async {
                                      final confirm = await AniDialog.confirm(
                                        context: context,
                                        icon: Symbols.delete_outline,
                                        title: 'Delete Comment?',
                                        message: 'Remove this comment permanently?',
                                        confirmLabel: 'Delete',
                                        isDestructive: true,
                                      );
                                      if (!confirm) return;
                                      final ok = await ref
                                          .read(communityActionsProvider.notifier)
                                          .deleteComment(post.id, cid);
                                      if (!ok && context.mounted) {
                                        AniToast.error(context, 'Could not delete comment.');
                                      }
                                    },
                                    formatDate: _formatTimestamp,
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CommentThreadTile extends StatelessWidget {
  final PostCommentModel comment;
  final Color accent;
  final int? currentUserId;
  final bool isAdmin;
  final ValueChanged<PostCommentModel> onReply;
  final ValueChanged<int> onDelete;
  final String Function(String) formatDate;
  final bool isReply;

  const _CommentThreadTile({
    required this.comment,
    required this.accent,
    required this.currentUserId,
    required this.isAdmin,
    required this.onReply,
    required this.onDelete,
    required this.formatDate,
    this.isReply = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final canDelete = currentUserId != null && (currentUserId == comment.author.id || isAdmin);
    final resolvedCommentAvatar = resolveCommunityMediaUrl(comment.author.avatarUrl);

    return Padding(
      padding: EdgeInsets.only(left: isReply ? 28 : 0, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassContainer(
            borderRadius: BorderRadius.circular(14),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: accent.withValues(alpha: 0.18),
                      backgroundImage: resolvedCommentAvatar != null
                          ? CachedNetworkImageProvider(resolvedCommentAvatar)
                          : null,
                      child: resolvedCommentAvatar != null
                          ? null
                          : Text(
                              comment.author.username.isNotEmpty
                                  ? comment.author.username[0].toUpperCase()
                                  : '?',
                              style: TextStyle(fontSize: 11, color: accent, fontWeight: FontWeight.bold),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        comment.author.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (comment.author.isStaff) ...[
                      const SizedBox(width: 4),
                      Icon(Symbols.verified, size: 13, color: accent, fill: 1),
                    ],
                    const SizedBox(width: 8),
                    const Spacer(),
                    Text(formatDate(comment.createdAt), style: theme.textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(comment.body, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (!isReply)
                      AniButton.ghost(
                        size: AniButtonSize.small,
                        onPressed: () => onReply(comment),
                        icon: Symbols.reply,
                        label: 'Reply',
                      ),
                    const Spacer(),
                    if (canDelete)
                      IconButton(
                        tooltip: 'Delete Comment',
                        icon: Icon(Symbols.delete_outline, size: 16, color: cs.error),
                        onPressed: () => onDelete(comment.id),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (comment.replies.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final reply in comment.replies)
              _CommentThreadTile(
                comment: reply,
                accent: accent,
                currentUserId: currentUserId,
                isAdmin: isAdmin,
                onReply: onReply,
                onDelete: onDelete,
                formatDate: formatDate,
                isReply: true,
              ),
          ],
        ],
      ),
    );
  }
}
