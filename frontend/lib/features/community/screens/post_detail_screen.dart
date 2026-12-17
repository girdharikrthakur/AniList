import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/chat_media_attachment_sheet.dart';
import 'package:anitrack/features/community/widgets/community_desktop_sidebars.dart';
import 'package:anitrack/features/community/widgets/community_report_sheet.dart';
import 'package:anitrack/features/community/widgets/mention_hashtag_autocomplete.dart';
import 'package:anitrack/features/community/widgets/poll_block_widget.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/features/community/widgets/rich_community_text.dart';
import 'package:anitrack/features/community/widgets/shared_anime_embed_card.dart';
import 'package:anitrack/features/community/widgets/spoiler_media_shield.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

/// Orders root comments deterministically:
/// 1. Pinned / marked comments stay first regardless of age.
/// 2. Viewing user's own comments appear on top next (newest first).
/// 3. Remaining comments sort by [sortMode] ('relevant' or 'latest') using UTC timestamps.
List<PostCommentModel> sortCommunityRootComments(
  List<PostCommentModel> items, {
  String sortMode = 'relevant',
  int? currentUserId,
}) {
  int compareUtcDesc(PostCommentModel a, PostCommentModel b) {
    final dtA = parseServerUtc(a.createdAt);
    final dtB = parseServerUtc(b.createdAt);
    if (dtA != null && dtB != null) {
      final byTime = dtB.compareTo(dtA);
      if (byTime != 0) return byTime;
    }
    final byRaw = b.createdAt.compareTo(a.createdAt);
    if (byRaw != 0) return byRaw;
    return b.id.compareTo(a.id);
  }

  final copy = List<PostCommentModel>.from(items);
  copy.sort((a, b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;

    final aOwn = currentUserId != null && a.author.id == currentUserId;
    final bOwn = currentUserId != null && b.author.id == currentUserId;
    if (aOwn != bOwn) return aOwn ? -1 : 1;
    if (aOwn && bOwn) {
      return compareUtcDesc(a, b);
    }

    if (sortMode == 'latest') {
      return compareUtcDesc(a, b);
    }

    final aMediaBonus =
        (a.mediaUrl != null || a.linkedAnime != null) ? 1 : 0;
    final bMediaBonus =
        (b.mediaUrl != null || b.linkedAnime != null) ? 1 : 0;
    final scoreA = a.likesCount * 2 + a.replies.length * 3 + aMediaBonus;
    final scoreB = b.likesCount * 2 + b.replies.length * 3 + bMediaBonus;
    final byScore = scoreB.compareTo(scoreA);
    if (byScore != 0) return byScore;
    return compareUtcDesc(a, b);
  });
  return copy;
}

class PostDetailScreen extends ConsumerStatefulWidget {
  final int postId;

  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  int? _replyingToId;
  String? _replyingToUsername;
  bool _submittingComment = false;
  String? _recentCommentStatus;
  Timer? _commentStatusTimer;
  final List<PostCommentModel> _extraComments = [];
  bool _loadingMoreComments = false;
  bool? _hasMoreOverride;
  int? _nextOffsetOverride;
  final Set<int> _collapsedCommentIds = <int>{};
  String _commentSort = 'relevant';
  String? _commentMediaUrl;
  String? _commentMediaType;
  LinkedAnimeSnippetModel? _commentAnime;

  Future<void> _loadMoreComments(int offset) async {
    if (_loadingMoreComments) return;
    setState(() => _loadingMoreComments = true);
    final notifier = ref.read(communityActionsProvider.notifier);
    final res = await notifier.loadMoreComments(widget.postId, limit: 50, offset: offset);
    if (!mounted) return;
    setState(() {
      _loadingMoreComments = false;
      if (res != null) {
        final existingIds = _extraComments.map((e) => e.id).toSet();
        for (final item in res.items) {
          if (!existingIds.contains(item.id)) {
            _extraComments.add(item);
          }
        }
        _hasMoreOverride = res.hasMore;
        _nextOffsetOverride = res.nextOffset;
      }
    });
    if (res == null && mounted) {
      InAppNotification.error(context, notifier.lastErrorMessage ?? 'Could not load more comments.');
    }
  }

  Future<void> _openEditCommentDialog(PostCommentModel comment) async {
    final editCtrl = TextEditingController(text: comment.body);
    final savedText = await AniDialog.show<String>(
      context: context,
      icon: Symbols.edit,
      title: 'Edit Comment',
      actionsBuilder: (ctx) => [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: () => AniDialog.pop<String>(ctx),
        ),
        AniButton.primary(
          label: 'Save Changes',
          onPressed: () {
            final next = editCtrl.text.trim();
            if (next.isEmpty) return;
            AniDialog.pop<String>(ctx, next);
          },
        ),
      ],
      child: AniInputScrollGuard(
        child: TextField(
          controller: editCtrl,
          scrollPhysics: aniInputScrollPhysics,
          minLines: 2,
          maxLines: 6,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Update your comment...',
            border: OutlineInputBorder(),
          ),
        ),
      ),
    );
    editCtrl.dispose();
    if (savedText == null || savedText == comment.body.trim() || !mounted) return;
    final notifier = ref.read(communityActionsProvider.notifier);
    final updated = await notifier.editComment(widget.postId, comment.id, savedText);
    if (!mounted) return;
    if (updated != null) {
      InAppNotification.success(context, 'Comment updated.');
    } else {
      InAppNotification.error(context, notifier.lastErrorMessage ?? 'Unable to edit comment.');
    }
  }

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
    _commentStatusTimer?.cancel();
    _commentCtrl.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  String _formatTimestamp(String iso) {
    final dt = parseServerUtc(iso)?.toLocal();
    if (dt == null) return iso;
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatRelativeTimestamp(String iso) {
    final dt = parseServerUtc(iso)?.toLocal();
    if (dt == null) return iso;
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 45) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _formatXMetaTimestamp(String iso) {
    final dt = parseServerUtc(iso)?.toLocal();
    if (dt == null) return iso;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'pm' : 'am';
    final min = dt.minute.toString().padLeft(2, '0');
    final yr = (dt.year % 100).toString().padLeft(2, '0');
    return '$hour12:$min $period · ${dt.day} ${months[dt.month - 1]} $yr';
  }

  List<PostCommentModel> _sortRootComments(
    List<PostCommentModel> items, {
    int? currentUserId,
  }) {
    return sortCommunityRootComments(
      items,
      sortMode: _commentSort,
      currentUserId: currentUserId,
    );
  }

  Future<void> _submitComment(bool isAuthenticated) async {
    if (!isAuthenticated) {
      InAppNotification.info(context, 'Sign in to join the discussion.');
      return;
    }
    final text = _commentCtrl.text.trim();
    if (text.isEmpty && _commentMediaUrl == null && _commentAnime == null) return;

    final wasReply = _replyingToId != null;
    setState(() => _submittingComment = true);
    final notifier = ref.read(communityActionsProvider.notifier);
    final res = await notifier.addComment(
          widget.postId,
          body: text,
          parentId: _replyingToId,
          mediaUrl: _commentMediaUrl,
          mediaType: _commentMediaType,
          linkedAnimeId: _commentAnime?.id,
        );
    if (!mounted) return;
    setState(() => _submittingComment = false);
    if (res != null) {
      _commentCtrl.clear();
      _commentMediaUrl = null;
      _commentMediaType = null;
      _commentAnime = null;
      _commentStatusTimer?.cancel();
      final statusMsg = wasReply ? 'Reply posted' : 'Comment posted';
      setState(() {
        _replyingToId = null;
        _replyingToUsername = null;
        _recentCommentStatus = statusMsg;
      });
      InAppNotification.success(context, statusMsg);
      _commentStatusTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _recentCommentStatus = null);
      });
    } else {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Could not post comment. Please try again.',
      );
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
              tooltip: 'Back',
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
      data: (rawPost) {
        final patchedPost = ref.watch(
          patchedPostsProvider.select((m) => m[widget.postId]),
        );
        final post = patchedPost ?? rawPost;
        final accent = resolvePostAccentColor(post.style.accent, cs);
        final flags = ref.watch(featureFlagsProvider);
        final postCreatedUtc = parseServerUtc(post.createdAt);
        final postWithinFreeWindow = postCreatedUtc == null ||
            DateTime.now().toUtc().difference(postCreatedUtc).inSeconds <= 60;
        final canEdit = currentUser != null &&
            (currentUser.canModerate ||
                (currentUser.id == post.author.id &&
                    (currentUser.hasUnlimitedEdit ||
                        post.status != 'published' ||
                        postWithinFreeWindow)));
        final isSelf = currentUser != null && currentUser.id == post.author.id;
        final resolvedCover = resolveCommunityMediaUrl(post.coverImageUrl);
        final resolvedAuthorAvatar = resolveCommunityMediaUrl(post.author.avatarUrl);
        final embeddedPollIds = post.contentBlocks
            .where((b) => b.type == 'poll')
            .map((b) => b.pollId)
            .whereType<String>()
            .toSet();
        final unembeddedPolls = post.contentBlocks.any((b) => b.type == 'poll')
            ? post.polls.where((p) => !embeddedPollIds.contains(p.id) && p.id != post.polls.firstOrNull?.id).toList()
            : post.polls;
        final seenCommentIds = <int>{};
        final allRootComments = <PostCommentModel>[
          for (final c in post.comments)
            if (seenCommentIds.add(c.id)) c,
          for (final c in _extraComments)
            if (seenCommentIds.add(c.id)) c,
        ];
        final effectiveHasMoreComments = _hasMoreOverride ?? post.hasMoreComments;
        final effectiveNextOffset = _nextOffsetOverride ?? post.nextCommentOffset ?? allRootComments.length;

        Future<void> handleInteract(String kind, [String reaction = 'heart']) async {
          if (currentUser == null) {
            InAppNotification.info(context, 'Please sign in to interact.');
            return;
          }
          if (post.status != 'published') {
            InAppNotification.info(context, 'Publish this post before interacting.');
            return;
          }
          final notifier = ref.read(communityActionsProvider.notifier);
          final updated = await notifier.toggleInteraction(
            post.id,
            kind: kind,
            reactionType: reaction,
          );
          if (updated == null && context.mounted) {
            InAppNotification.error(
              context,
              notifier.lastErrorMessage ?? 'Could not update interaction. Please try again.',
            );
          }
        }

        final sortedRootComments = _sortRootComments(
          allRootComments,
          currentUserId: currentUser?.id,
        );
        final displayName = post.sourceName?.isNotEmpty == true
            ? post.sourceName!
            : post.author.username;

        final threadBodyColumn = Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.md,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Author Bar + Verified Badge + Follow pill (X-style header)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(24),
                                onTap: () => GuardedNavigation.openUserProfile(
                                  context,
                                  ref,
                                  identifier: post.author.username,
                                ),
                                child: CircleAvatar(
                                  radius: 21,
                                  backgroundColor: accent.withValues(alpha: 0.18),
                                  backgroundImage: resolvedAuthorAvatar != null
                                      ? CachedNetworkImageProvider(
                                          resolvedAuthorAvatar,
                                          cacheManager: AniMediaCacheManager.instance.cacheManager,
                                        )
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
                                            fontSize: 16,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => GuardedNavigation.openUserProfile(
                                    context,
                                    ref,
                                    identifier: post.author.username,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15.5,
                                              ),
                                            ),
                                          ),
                                          if (post.author.isStaff) ...[
                                            const SizedBox(width: 5),
                                            Icon(Symbols.verified, size: 16, color: accent, fill: 1),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        '@${post.author.username}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (currentUser != null && currentUser.id != post.author.id) ...[
                                const SizedBox(width: AppSpacing.sm),
                                InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () async {
                                    final res = await ref
                                        .read(communityActionsProvider.notifier)
                                        .toggleFollow(post.author.id, post.id);
                                    if (res == null && context.mounted) {
                                      InAppNotification.error(
                                        context,
                                        'Could not update follow status.',
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: post.viewerFollowingAuthor
                                          ? Colors.transparent
                                          : cs.onSurface,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: post.viewerFollowingAuthor
                                            ? cs.outlineVariant.withValues(alpha: 0.55)
                                            : cs.onSurface,
                                      ),
                                    ),
                                    child: Text(
                                      post.viewerFollowingAuthor ? 'Following' : 'Follow',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: post.viewerFollowingAuthor
                                            ? cs.onSurface
                                            : cs.surface,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),

                          const SizedBox(height: AppSpacing.sm + 2),
                          // Tags & Status strip
                          Wrap(
                            spacing: AppSpacing.xs + 2,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _DetailMetaPill(
                                label: post.categoryTag,
                                fg: accent,
                                bg: accent.withValues(alpha: 0.14),
                                bold: true,
                              ),
                              if (post.statusBadgeLabel != null)
                                _DetailMetaPill(
                                  label: post.statusBadgeLabel!,
                                  fg: post.status == 'rejected' ? cs.error : cs.secondary,
                                  bg: (post.status == 'rejected' ? cs.error : cs.secondary)
                                      .withValues(alpha: 0.14),
                                  bold: true,
                                ),
                              if (post.sourceName?.isNotEmpty == true)
                                _DetailMetaPill(
                                  icon: Symbols.article,
                                  label: 'Source: ${post.sourceName}',
                                  fg: cs.onSurfaceVariant,
                                  bg: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                                ),
                              if (post.sourceUrl?.isNotEmpty == true)
                                _DetailMetaPill(
                                  icon: Symbols.open_in_new,
                                  label: 'Original Link',
                                  fg: accent,
                                  bg: accent.withValues(alpha: 0.10),
                                  onTap: () => safeLaunchExternalUrl(
                                    post.sourceUrl,
                                    context: context,
                                  ),
                                ),
                            ],
                          ),

                          if (post.title != null && post.title!.trim().isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            SelectableText(
                              post.title!,
                              style: applyPostFontStyle(
                                theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.28,
                                ),
                                post.style.fontStyle,
                              ),
                            ),
                          ],

                          const SizedBox(height: AppSpacing.md),
                          // Full Rich Content Blocks & Body
                          RichBlockRenderer(
                            blocks: post.contentBlocks,
                            style: post.style,
                            fallbackBody: post.body,
                            polls: post.polls,
                          ),

                          if (resolvedCover != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: cs.outlineVariant.withValues(alpha: 0.28),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: SpoilerMediaShield(
                                  enabled: post.style.spoilerShield,
                                  label: post.style.spoilerLabel,
                                  accentColor: accent,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxHeight: 380),
                                    child: AniNetworkImage(
                                      imageUrl: resolvedCover,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorWidget: Container(
                                        height: 180,
                                        color: cs.surfaceContainerHighest,
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Symbols.broken_image,
                                          size: 36,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],

                          for (final poll in unembeddedPolls) ...[
                            const SizedBox(height: AppSpacing.md),
                            PollBlockWidget(poll: poll, accentColor: accent),
                          ],

                          if (post.linkedAnime != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            SharedAnimeEmbedCard(
                              anime: post.linkedAnime!,
                              accentColor: accent,
                              compact: false,
                            ),
                          ],

                          const SizedBox(height: AppSpacing.md),
                          // X-style Timestamp & Engagement Telemetry Row
                          Text(
                            '${_formatXMetaTimestamp(post.createdAt)}'
                            '${post.editedAt != null ? ' · Edited' : ''}'
                            ' · ${post.likesCount} Likes'
                            ' · ${post.bookmarksCount} Bookmarks',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),

                          if (post.status != 'published') ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: (post.status == 'rejected'
                                        ? cs.errorContainer
                                        : cs.surfaceContainerHighest)
                                    .withValues(alpha: 0.45),
                                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    post.status == 'rejected'
                                        ? Symbols.error_outline
                                        : Symbols.info,
                                    color: post.status == 'rejected' ? cs.error : cs.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      post.status == 'rejected'
                                          ? 'Not approved for public feed${post.reviewNotes?.isNotEmpty == true ? ': ${post.reviewNotes}' : '.'}'
                                          : (post.status == 'pending_review'
                                              ? 'Pending moderator review before appearing publicly.'
                                              : 'Saved as a private draft. Tap Edit Post to publish when ready.'),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                  if (canEdit) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    AniButton.tonal(
                                      size: AniButtonSize.small,
                                      icon: Symbols.edit,
                                      label: 'Edit',
                                      onPressed: () =>
                                          context.push(AppRoutes.postEditRoute(post.id)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: AppSpacing.sm),
                            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.3)),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Center(
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _PostBarIconAction(
                                      icon: Symbols.favorite,
                                      tooltip: 'Like (${post.likesCount})',
                                      count: post.likesCount,
                                      isSelected: post.viewerLiked,
                                      activeColor: AppColors.adaptAccent(
                                        context,
                                        const Color(0xFFF43F5E),
                                      ),
                                      onTap: () => handleInteract(
                                        'like',
                                        post.viewerReaction ?? 'heart',
                                      ),
                                    ),
                                    for (final rx in [
                                      (
                                        key: 'fire',
                                        tooltip: 'Fire',
                                        icon: Symbols.local_fire_department,
                                        color: AppColors.adaptAccent(
                                          context,
                                          const Color(0xFFF97316),
                                        ),
                                      ),
                                      (
                                        key: 'mindblown',
                                        tooltip: 'Mindblown',
                                        icon: Symbols.psychology,
                                        color: AppColors.adaptAccent(
                                          context,
                                          const Color(0xFFA855F7),
                                        ),
                                      ),
                                      (
                                        key: 'clap',
                                        tooltip: 'Bravo',
                                        icon: Symbols.thumb_up,
                                        color: AppColors.adaptAccent(
                                          context,
                                          const Color(0xFF3B82F6),
                                        ),
                                      ),
                                    ])
                                      _PostBarIconAction(
                                        icon: rx.icon,
                                        tooltip: rx.tooltip,
                                        isSelected:
                                            post.viewerLiked &&
                                            post.viewerReaction == rx.key,
                                        activeColor: rx.color,
                                        onTap: () => handleInteract('like', rx.key),
                                      ),
                                    _PostBarIconAction(
                                      icon: Symbols.repeat,
                                      tooltip: 'Boost (${post.repostsCount})',
                                      count: post.repostsCount,
                                      isSelected: post.viewerReposted,
                                      activeColor: AppColors.adaptAccent(
                                        context,
                                        const Color(0xFF10B981),
                                      ),
                                      onTap: () => handleInteract('repost'),
                                    ),
                                    _PostBarIconAction(
                                      icon: Symbols.bookmark,
                                      tooltip: 'Save (${post.bookmarksCount})',
                                      count: post.bookmarksCount,
                                      isSelected: post.viewerBookmarked,
                                      activeColor: accent,
                                      onTap: () => handleInteract('bookmark'),
                                    ),
                                    _PostBarIconAction(
                                      icon: Symbols.share,
                                      tooltip: 'Copy Post Link',
                                      isSelected: false,
                                      activeColor: accent,
                                      onTap: () {
                                        final url =
                                            '${AppConstants.effectiveOrigin}/#${AppRoutes.postDetailRoute(post.id)}';
                                        Clipboard.setData(ClipboardData(text: url));
                                        InAppNotification.success(
                                          context,
                                          'Post link copied to clipboard!',
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.3)),

                            const SizedBox(height: AppSpacing.md),
                            // Thread Discussion Header + Relevant/Latest Sort Toggle
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Icon(Symbols.chat_bubble_outline, color: accent, size: 17),
                                const SizedBox(width: 7),
                                Text(
                                  'Comments (${post.commentsCount})',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Spacer(),
                                if (_recentCommentStatus != null) ...[
                                  Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.adaptAccent(
                                        context,
                                        const Color(0xFF10B981),
                                      ).withValues(alpha: 0.16),
                                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                    ),
                                    child: Text(
                                      _recentCommentStatus!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.adaptAccent(
                                          context,
                                          const Color(0xFF10B981),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                PopupMenuButton<String>(
                                  tooltip: 'Sort replies',
                                  onSelected: (v) => setState(() => _commentSort = v),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'relevant',
                                      child: Text('Relevant'),
                                    ),
                                    PopupMenuItem(
                                      value: 'latest',
                                      child: Text('Latest'),
                                    ),
                                  ],
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _commentSort == 'latest' ? 'Latest' : 'Relevant',
                                          style: theme.textTheme.labelMedium?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(
                                          Symbols.keyboard_arrow_down,
                                          size: 16,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),

                            if (sortedRootComments.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.lg,
                                  horizontal: AppSpacing.md,
                                ),
                                child: Text(
                                  'No comments yet. Be the first to share your thoughts!',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              )
                            else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (int i = 0; i < sortedRootComments.length; i++) ...[
                                    if (i > 0)
                                      Divider(
                                        height: 16,
                                        thickness: 1,
                                        color: cs.outlineVariant.withValues(alpha: 0.2),
                                      ),
                                    _CommentThreadTile(
                                      comment: sortedRootComments[i],
                                      accent: accent,
                                      currentUserId: currentUser?.id,
                                      postAuthorId: post.author.id,
                                      canModerate: currentUser?.canModerate ?? false,
                                      hasUnlimitedEdit: currentUser?.hasUnlimitedEdit ?? false,
                                      allowLike: flags.isCommunityCommentLikesEnabled,
                                      allowEdit: flags.isCommunityCommentEditingEnabled,
                                      editWindowMinutes: flags.communityCommentEditWindowMinutes,
                                      allowPin: flags.isCommunityCommentPinningEnabled,
                                      allowReport: flags.isCommunityReportingEnabled,
                                      collapsedCommentIds: _collapsedCommentIds,
                                      onToggleCollapse: (cid) => setState(() {
                                        if (_collapsedCommentIds.contains(cid)) {
                                          _collapsedCommentIds.remove(cid);
                                        } else {
                                          _collapsedCommentIds.add(cid);
                                        }
                                      }),
                                      onOpenProfile: (username) =>
                                          GuardedNavigation.openUserProfile(
                                        context,
                                        ref,
                                        identifier: username,
                                      ),
                                      onLike: (cid) async {
                                        if (currentUser == null) {
                                          InAppNotification.info(context, 'Sign in to like comments.');
                                          return;
                                        }
                                        final notifier =
                                            ref.read(communityActionsProvider.notifier);
                                        final res =
                                            await notifier.toggleCommentLike(post.id, cid);
                                        if (res == null && context.mounted) {
                                          InAppNotification.error(
                                            context,
                                            notifier.lastErrorMessage ??
                                                'Could not update comment like.',
                                          );
                                        }
                                      },
                                      onEdit: _openEditCommentDialog,
                                      onPin: (cid) async {
                                        final notifier =
                                            ref.read(communityActionsProvider.notifier);
                                        final res =
                                            await notifier.togglePinComment(post.id, cid);
                                        if (context.mounted) {
                                          if (res != null) {
                                            if (_extraComments.isNotEmpty) {
                                              setState(() {
                                                for (int idx = 0; idx < _extraComments.length; idx++) {
                                                  final cur = _extraComments[idx];
                                                  if (cur.id == cid) {
                                                    _extraComments[idx] = cur.copyWith(isPinned: res.isPinned);
                                                  } else if (res.isPinned && cur.isPinned) {
                                                    _extraComments[idx] = cur.copyWith(isPinned: false);
                                                  }
                                                }
                                              });
                                            }
                                            InAppNotification.success(
                                              context,
                                              res.isPinned
                                                  ? 'Comment pinned to top.'
                                                  : 'Comment unpinned.',
                                            );
                                          } else {
                                            InAppNotification.error(
                                              context,
                                              notifier.lastErrorMessage ??
                                                  'Could not update pin state.',
                                            );
                                          }
                                        }
                                      },
                                      onReport: (c) => showCommunityReportSheet(
                                        context,
                                        ref,
                                        targetType: 'comment',
                                        targetId: '${c.id}',
                                        targetTitle:
                                            '@${c.author.username}: ${c.body}',
                                        activeRoute: AppRoutes.postDetailRoute(post.id),
                                      ),
                                      onReply: (c) {
                                        if (currentUser == null) {
                                          InAppNotification.info(context, 'Please sign in to reply.');
                                          return;
                                        }
                                        setState(() {
                                          _replyingToId = c.id;
                                          _replyingToUsername = c.author.username;
                                          final mentionPrefix = '@${c.author.username} ';
                                          if (!_commentCtrl.text.startsWith(mentionPrefix)) {
                                            _commentCtrl.text = '$mentionPrefix${_commentCtrl.text}';
                                            _commentCtrl.selection = TextSelection.collapsed(
                                              offset: _commentCtrl.text.length,
                                            );
                                          }
                                        });
                                        _commentFocusNode.requestFocus();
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
                                          InAppNotification.error(
                                            context,
                                            'Could not delete comment.',
                                          );
                                        }
                                      },
                                      formatDate: _formatRelativeTimestamp,
                                      fullDateTooltip: _formatTimestamp,
                                    ),
                                  ],
                                  if (effectiveHasMoreComments) ...[
                                    const SizedBox(height: AppSpacing.md),
                                    Center(
                                      child: AniButton.outline(
                                        size: AniButtonSize.small,
                                        isLoading: _loadingMoreComments,
                                        icon: Symbols.expand_more,
                                        label: _loadingMoreComments
                                            ? 'Loading comments...'
                                            : 'Load more comments (${sortedRootComments.length}/${post.totalRootComments > sortedRootComments.length ? post.totalRootComments : sortedRootComments.length + 1})',
                                        onPressed: _loadingMoreComments
                                            ? null
                                            : () => _loadMoreComments(effectiveNextOffset),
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
            ),
            if (post.status == 'published')
              Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  8,
                  AppSpacing.md,
                  10,
                ),
                decoration: BoxDecoration(
                  color: cs.surface,
                  border: Border(
                    top: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: _CommentPillComposer(
                    controller: _commentCtrl,
                    focusNode: _commentFocusNode,
                    accent: accent,
                    avatarUrl: resolveCommunityMediaUrl(currentUser?.avatarUrl),
                    username: currentUser?.username,
                    replyingToUsername: _replyingToUsername,
                    enabled: currentUser != null && !_submittingComment,
                    submitting: _submittingComment,
                    allowMediaAttachments: flags.isCommunityGifChatEnabled,
                    pendingMediaUrl: _commentMediaUrl,
                    pendingMediaType: _commentMediaType,
                    pendingAnime: _commentAnime,
                    onPickGif: currentUser != null && flags.isCommunityGifChatEnabled
                        ? () async {
                            final picked = await ChatMediaAttachmentSheet.pickGifOrImage(context, ref);
                            if (picked?.mediaUrl != null && mounted) {
                              setState(() {
                                _commentMediaUrl = picked!.mediaUrl;
                                _commentMediaType = picked.mediaType;
                              });
                            }
                          }
                        : null,
                    onPickAnime: currentUser != null && flags.isCommunityGifChatEnabled
                        ? () async {
                            final picked = await ChatMediaAttachmentSheet.pickAnimeSnippet(context, ref);
                            if (picked != null && mounted) {
                              setState(() => _commentAnime = picked);
                            }
                          }
                        : null,
                    onClearMedia: () => setState(() {
                      _commentMediaUrl = null;
                      _commentMediaType = null;
                    }),
                    onClearAnime: () => setState(() => _commentAnime = null),
                    onCancelReply: () => setState(() {
                      _replyingToId = null;
                      _replyingToUsername = null;
                    }),
                    onSubmit: () => _submitComment(currentUser != null),
                  ),
                ),
              ),
          ],
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Post'),
            leading: IconButton(
              icon: const Icon(Symbols.arrow_back),
              tooltip: 'Back',
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(post.postType == 'news' ? AppRoutes.feed : AppRoutes.social);
                }
              },
            ),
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
                        InAppNotification.success(context, 'Post deleted.');
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(post.postType == 'news' ? AppRoutes.feed : AppRoutes.social);
                        }
                      } else {
                        InAppNotification.error(context, 'Could not delete post.');
                      }
                    }
                  },
                ),
              ],
              if (currentUser != null && (flags.isCommunityReportingEnabled || (!isSelf && flags.isCommunityUserBlockingEnabled)))
                PopupMenuButton<String>(
                  tooltip: 'Post Options',
                  icon: const Icon(Symbols.more_vert),
                  onSelected: (choice) async {
                    if (choice == 'report') {
                      await showCommunityReportSheet(
                        context,
                        ref,
                        targetType: 'post',
                        targetId: '${post.id}',
                        targetTitle: post.title ?? post.excerpt,
                        activeRoute: AppRoutes.postDetailRoute(post.id),
                      );
                    } else if (choice == 'block') {
                      final blocked = await ref
                          .read(communityActionsProvider.notifier)
                          .toggleBlockUser(post.author.id);
                      if (blocked != null && context.mounted) {
                        InAppNotification.info(
                          context,
                          blocked
                              ? 'Muted @${post.author.username}. Posts hidden.'
                              : 'Unblocked @${post.author.username}.',
                        );
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    if (flags.isCommunityReportingEnabled)
                      const PopupMenuItem(
                        value: 'report',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Symbols.flag, size: 18),
                          title: Text('Report Post'),
                        ),
                      ),
                    if (!isSelf && flags.isCommunityUserBlockingEnabled)
                      PopupMenuItem(
                        value: 'block',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Symbols.block, size: 18),
                          title: Text('Mute @${post.author.username}'),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          body: CommunityThreeColumnShell(
            postId: widget.postId,
            centerChild: threadBodyColumn,
          ),
        );
      },
    );
  }
}

class _DetailMetaPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color fg;
  final Color bg;
  final bool bold;
  final VoidCallback? onTap;

  const _DetailMetaPill({
    required this.label,
    this.icon,
    required this.fg,
    required this.bg,
    this.bold = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = AniSurfaceStyle.chipBorderRadiusOf(context);
    final pill = Container(
      height: AppDimensions.chipHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: bg, borderRadius: radius),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13.5, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return InkWell(borderRadius: radius, onTap: onTap, child: pill);
  }
}

class _CommentThreadTile extends StatelessWidget {
  final PostCommentModel comment;
  final Color accent;
  final int? currentUserId;
  final int postAuthorId;
  final bool canModerate;
  final bool hasUnlimitedEdit;
  final bool allowLike;
  final bool allowEdit;
  final int editWindowMinutes;
  final bool allowPin;
  final bool allowReport;
  final Set<int> collapsedCommentIds;
  final ValueChanged<int> onToggleCollapse;
  final ValueChanged<String> onOpenProfile;
  final ValueChanged<int> onLike;
  final ValueChanged<PostCommentModel> onEdit;
  final ValueChanged<int> onPin;
  final ValueChanged<PostCommentModel> onReport;
  final ValueChanged<PostCommentModel> onReply;
  final ValueChanged<int> onDelete;
  final String Function(String) formatDate;
  final String Function(String) fullDateTooltip;
  final int depth;

  const _CommentThreadTile({
    required this.comment,
    required this.accent,
    required this.currentUserId,
    required this.postAuthorId,
    required this.canModerate,
    this.hasUnlimitedEdit = false,
    required this.allowLike,
    required this.allowEdit,
    required this.editWindowMinutes,
    required this.allowPin,
    required this.allowReport,
    required this.collapsedCommentIds,
    required this.onToggleCollapse,
    required this.onOpenProfile,
    required this.onLike,
    required this.onEdit,
    required this.onPin,
    required this.onReport,
    required this.onReply,
    required this.onDelete,
    required this.formatDate,
    required this.fullDateTooltip,
    this.depth = 0,
  });

  bool get isReply => depth > 0;

  bool _canEditComment() {
    if (!allowEdit || comment.isDeleted || currentUserId == null) return false;
    if (canModerate) return true;
    if (currentUserId != comment.author.id) return false;
    if (hasUnlimitedEdit) return true;
    final created = parseServerUtc(comment.createdAt);
    if (created == null) return false;
    return DateTime.now().toUtc().difference(created).inSeconds <= 60;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final canDelete =
        !comment.isDeleted && currentUserId != null && (currentUserId == comment.author.id || canModerate);
    final canPin = !isReply &&
        !comment.isDeleted &&
        allowPin &&
        currentUserId != null &&
        (currentUserId == postAuthorId || canModerate);
    final canEdit = _canEditComment();
    final isSelf = currentUserId != null && currentUserId == comment.author.id;
    final isCollapsed = collapsedCommentIds.contains(comment.id);
    final resolvedCommentAvatar = resolveCommunityMediaUrl(comment.author.avatarUrl);
    final avatarRadius = isReply ? 12.0 : 14.0;
    final avatarDiameter = avatarRadius * 2;
    const textGap = 10.0;
    final bodyIndent = avatarDiameter + textGap;

    final hasVisibleReplies = comment.replies.isNotEmpty && !isCollapsed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: isReply ? 4 : 6),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(avatarRadius + 2),
                        onTap: () => onOpenProfile(comment.author.username),
                        child: CircleAvatar(
                          radius: avatarRadius,
                          backgroundColor: accent.withValues(alpha: 0.18),
                          backgroundImage: resolvedCommentAvatar != null
                              ? CachedNetworkImageProvider(
                                  resolvedCommentAvatar,
                                  cacheManager: AniMediaCacheManager.instance.cacheManager,
                                )
                              : null,
                          child: resolvedCommentAvatar != null
                              ? null
                              : Text(
                                  comment.author.username.isNotEmpty
                                      ? comment.author.username[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontSize: isReply ? 10 : 11.5,
                                    color: accent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    if (hasVisibleReplies) ...[
                      const SizedBox(height: 4),
                      Expanded(
                        child: Container(
                          width: 2,
                          color: cs.outlineVariant.withValues(alpha: 0.35),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(width: textGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (comment.isPinned) ...[
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.15),
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Symbols.keep, size: 11, color: accent, fill: 1),
                                const SizedBox(width: 3),
                                Text(
                                  'PINNED',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        Flexible(
                          child: InkWell(
                            onTap: () => onOpenProfile(comment.author.username),
                            child: Text(
                              isSelf ? 'You (@${comment.author.username})' : '@${comment.author.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isSelf ? accent : cs.onSurface,
                              ),
                            ),
                          ),
                        ),
                        if (comment.author.isStaff) ...[
                          const SizedBox(width: 4),
                          Icon(Symbols.verified, size: 13, color: accent, fill: 1),
                        ],
                        const SizedBox(width: 8),
                        Tooltip(
                          message: fullDateTooltip(comment.createdAt),
                          child: Text(
                            '${formatDate(comment.createdAt)}${comment.editedAt != null ? ' · Edited' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (comment.isDeleted || comment.body.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      comment.isDeleted
                          ? SelectableText(
                              '[Comment removed]',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                                height: 1.38,
                                fontSize: 13,
                              ),
                            )
                          : RichCommunityText(
                              text: comment.body,
                              accentColor: accent,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurface,
                                height: 1.38,
                                fontSize: 13,
                              ),
                            ),
                    ],
                    if (!comment.isDeleted && comment.mediaUrl != null) ...[
                      const SizedBox(height: 8),
                      InkWell(
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                        onTap: () => showPostMediaLightbox(
                          context,
                          slides: [
                            PostMediaSlide(
                              id: 'comment_media_${comment.id}',
                              kind: comment.mediaType ?? PostMediaSlide.inferMediaKind(comment.mediaUrl!),
                              url: comment.mediaUrl!,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260, maxHeight: 210),
                            child: Stack(
                              children: [
                                AniNetworkImage(
                                  imageUrl: comment.mediaUrl!,
                                  fit: BoxFit.contain,
                                  showRetryOnError: false,
                                ),
                                if (comment.mediaType == 'gif')
                                  Positioned(
                                    left: 6,
                                    bottom: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'GIF',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (!comment.isDeleted && comment.linkedAnime != null) ...[
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: SharedAnimeEmbedCard(
                          anime: comment.linkedAnime!,
                          accentColor: accent,
                          compact: true,
                          headerLabel: 'SHARED ANIME',
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (allowLike && !comment.isDeleted)
                          InkWell(
                            borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                            onTap: () => onLike(comment.id),
                            child: Container(
                              height: 22,
                              padding: const EdgeInsets.symmetric(horizontal: 7),
                              decoration: BoxDecoration(
                                color: comment.viewerLiked
                                    ? AppColors.adaptAccent(context, const Color(0xFFF43F5E))
                                        .withValues(alpha: 0.14)
                                    : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                                borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Symbols.favorite,
                                    size: 13,
                                    fill: comment.viewerLiked ? 1 : 0,
                                    color: comment.viewerLiked
                                        ? AppColors.adaptAccent(context, const Color(0xFFF43F5E))
                                        : cs.onSurfaceVariant,
                                  ),
                                  if (comment.likesCount > 0) ...[
                                    const SizedBox(width: 4),
                                    Text(
                                      '${comment.likesCount}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: comment.viewerLiked
                                            ? AppColors.adaptAccent(context, const Color(0xFFF43F5E))
                                            : cs.onSurfaceVariant,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        if (!comment.isDeleted)
                          InkWell(
                            borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                            onTap: () => onReply(comment),
                            child: Container(
                              height: 22,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                                borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Symbols.reply, size: 12.5, color: cs.onSurfaceVariant),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Reply',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (comment.replies.isNotEmpty)
                          InkWell(
                            borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                            onTap: () => onToggleCollapse(comment.id),
                            child: Container(
                              height: 22,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                                borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              ),
                              child: Text(
                                isCollapsed
                                    ? 'Show replies (${comment.replies.length})'
                                    : 'Hide replies',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        if (canEdit)
                          Tooltip(
                            message: 'Edit Comment',
                            child: InkWell(
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              onTap: () => onEdit(comment),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(Symbols.edit, size: 14.5, color: cs.onSurfaceVariant),
                              ),
                            ),
                          ),
                        if (canPin)
                          Tooltip(
                            message: comment.isPinned ? 'Unpin Comment' : 'Pin Comment',
                            child: InkWell(
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              onTap: () => onPin(comment.id),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(
                                  Symbols.keep,
                                  size: 14.5,
                                  fill: comment.isPinned ? 1 : 0,
                                  color: comment.isPinned ? accent : cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        if (allowReport && currentUserId != null && !comment.isDeleted)
                          Tooltip(
                            message: 'Report Comment',
                            child: InkWell(
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              onTap: () => onReport(comment),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(Symbols.flag, size: 14, color: cs.onSurfaceVariant),
                              ),
                            ),
                          ),
                        if (canDelete)
                          Tooltip(
                            message: 'Delete Comment',
                            child: InkWell(
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                              onTap: () => onDelete(comment.id),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(
                                  Symbols.delete_outline,
                                  size: 14.5,
                                  color: cs.error.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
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
        if (hasVisibleReplies)
          Container(
            margin: EdgeInsets.only(left: depth < 3 ? avatarRadius - 1 : 0),
            padding: EdgeInsets.only(left: depth < 3 ? bodyIndent - avatarRadius - 1 : 8, top: 2),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                  width: 2,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final reply in comment.replies)
                  _CommentThreadTile(
                    comment: reply,
                    accent: accent,
                    currentUserId: currentUserId,
                    postAuthorId: postAuthorId,
                    canModerate: canModerate,
                    hasUnlimitedEdit: hasUnlimitedEdit,
                    allowLike: allowLike,
                    allowEdit: allowEdit,
                    editWindowMinutes: editWindowMinutes,
                    allowPin: allowPin,
                    allowReport: allowReport,
                    collapsedCommentIds: collapsedCommentIds,
                    onToggleCollapse: onToggleCollapse,
                    onOpenProfile: onOpenProfile,
                    onLike: onLike,
                    onEdit: onEdit,
                    onPin: onPin,
                    onReport: onReport,
                    onReply: onReply,
                    onDelete: onDelete,
                    formatDate: formatDate,
                    fullDateTooltip: fullDateTooltip,
                    depth: depth + 1,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CommentPillComposer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final Color accent;
  final String? avatarUrl;
  final String? username;
  final String? replyingToUsername;
  final bool enabled;
  final bool submitting;
  final bool allowMediaAttachments;
  final String? pendingMediaUrl;
  final String? pendingMediaType;
  final LinkedAnimeSnippetModel? pendingAnime;
  final VoidCallback? onPickGif;
  final VoidCallback? onPickAnime;
  final VoidCallback? onClearMedia;
  final VoidCallback? onClearAnime;
  final VoidCallback onCancelReply;
  final VoidCallback onSubmit;

  const _CommentPillComposer({
    required this.controller,
    required this.focusNode,
    required this.accent,
    this.avatarUrl,
    this.username,
    this.replyingToUsername,
    required this.enabled,
    required this.submitting,
    this.allowMediaAttachments = false,
    this.pendingMediaUrl,
    this.pendingMediaType,
    this.pendingAnime,
    this.onPickGif,
    this.onPickAnime,
    this.onClearMedia,
    this.onClearAnime,
    required this.onCancelReply,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasReply = replyingToUsername != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.42),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(
          color: hasReply
              ? accent.withValues(alpha: 0.45)
              : cs.outlineVariant.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasReply) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Symbols.reply, size: 12, color: accent),
                        const SizedBox(width: 4),
                        Text(
                          '@$replyingToUsername',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Replying in thread',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontSize: 10.5,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                    onTap: onCancelReply,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Symbols.close, size: 14, color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ],
          ChatPendingAttachmentPreview(
            mediaUrl: pendingMediaUrl,
            mediaType: pendingMediaType,
            anime: pendingAnime,
            onClearMedia: onClearMedia,
            onClearAnime: onClearAnime,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: accent.withValues(alpha: 0.18),
                  backgroundImage: avatarUrl != null
                      ? CachedNetworkImageProvider(
                          avatarUrl!,
                          cacheManager: AniMediaCacheManager.instance.cacheManager,
                        )
                      : null,
                  child: avatarUrl != null
                      ? null
                      : Text(
                          (username != null && username!.isNotEmpty)
                              ? username![0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            fontSize: 11,
                            color: accent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MentionHashtagAutocomplete(
                  controller: controller,
                  showAbove: true,
                  accentColor: accent,
                  child: AniInputScrollGuard(
                    child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    scrollPhysics: aniInputScrollPhysics,
                    minLines: 1,
                    maxLines: 4,
                    enabled: enabled,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurface,
                      fontSize: 13,
                    ),
                    onSubmitted: enabled ? (_) => onSubmit() : null,
                    decoration: aniBorderlessInputDecoration(
                      contentPadding: const EdgeInsets.symmetric(vertical: 7),
                      hintText: enabled
                          ? (hasReply
                              ? 'Reply to @$replyingToUsername...'
                              : 'Post your reply... (@mention, #tag)')
                          : 'Sign in to reply...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  ),
                ),
              ),
              if (allowMediaAttachments) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Attach Animated GIF',
                  child: InkWell(
                    borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                    onTap: enabled ? onPickGif : null,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Symbols.gif_box,
                        size: 20,
                        color: pendingMediaUrl != null ? accent : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Share Anime Card',
                  child: InkWell(
                    borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                    onTap: enabled ? onPickAnime : null,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Symbols.movie,
                        size: 19,
                        color: pendingAnime != null ? accent : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Tooltip(
                message: submitting ? 'Posting...' : 'Send comment',
                child: Material(
                  color: enabled ? accent : cs.surfaceContainerHighest,
                  borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                  child: InkWell(
                    borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                    onTap: enabled ? onSubmit : null,
                    child: SizedBox(
                      width: AppDimensions.controlSm,
                      height: AppDimensions.controlSm,
                      child: Center(
                        child: submitting
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: accent.computeLuminance() > 0.45
                                      ? const Color(0xFF0F172A)
                                      : Colors.white,
                                ),
                              )
                            : Icon(
                                Symbols.send,
                                size: 16,
                                color: enabled
                                    ? (accent.computeLuminance() > 0.45
                                        ? const Color(0xFF0F172A)
                                        : Colors.white)
                                    : cs.onSurfaceVariant,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PostBarIconAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final int? count;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback onTap;

  const _PostBarIconAction({
    required this.icon,
    required this.tooltip,
    this.count,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = isSelected ? activeColor : cs.onSurfaceVariant;
    final bg = isSelected
        ? activeColor.withValues(alpha: 0.14)
        : cs.surfaceContainerHighest.withValues(alpha: 0.28);
    final border = isSelected
        ? activeColor.withValues(alpha: 0.48)
        : cs.outlineVariant.withValues(alpha: 0.28);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 34,
            constraints: const BoxConstraints(minWidth: 36),
            padding: EdgeInsets.symmetric(
              horizontal: count != null ? 10 : 8,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: fg,
                  fill: isSelected ? 1 : 0,
                  weight: isSelected ? 600 : 500,
                ),
                if (count != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: fg,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
