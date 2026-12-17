import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/community_report_sheet.dart';
import 'package:anitrack/features/community/widgets/og_link_preview_card.dart';
import 'package:anitrack/features/community/widgets/poll_block_widget.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/post_video_player.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/features/community/widgets/rich_community_text.dart';
import 'package:anitrack/features/community/widgets/shared_anime_embed_card.dart';
import 'package:anitrack/features/community/widgets/spoiler_media_shield.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

class FeedPostCard extends ConsumerWidget {
  final FeedPostCardModel post;
  final bool showFollowButton;
  final bool showPinToProfileAction;
  final bool isPinnedToProfile;
  final VoidCallback? onPinToProfile;

  const FeedPostCard({
    super.key,
    required this.post,
    this.showFollowButton = false,
    this.showPinToProfileAction = false,
    this.isPinnedToProfile = false,
    this.onPinToProfile,
  });

  String _formatDate(String iso) {
    final dt = parseServerUtc(iso)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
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
    return '${dt.day} ${months[dt.month - 1]}';
  }

  String _formatCount(int count) {
    if (count <= 0) return '';
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '$count';
  }

  ContentBlockModel? _firstMediaBlock() {
    for (final b in post.contentBlocks) {
      if (b.type == 'youtube' || b.type == 'image' || b.type == 'video' || b.type == 'gallery') {
        return b;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patched = ref.watch(patchedPostsProvider.select((m) => m[post.id]));
    return _buildCard(context, ref, patched ?? post);
  }

  Widget _buildCard(BuildContext context, WidgetRef ref, FeedPostCardModel post) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final viewerAuth = ref.watch(
      authStateProvider.select(
        (s) => s is Authenticated
            ? (
                id: s.user.id,
                canModerate: s.user.canModerate,
                hasUnlimitedEdit: s.user.hasUnlimitedEdit,
              )
            : null,
      ),
    );
    final flags = ref.watch(featureFlagsProvider);
    final createdUtc = parseServerUtc(post.createdAt);
    final withinFreeEditWindow = createdUtc == null ||
        DateTime.now().toUtc().difference(createdUtc).inSeconds <= 60;
    final canEdit = viewerAuth != null &&
        (viewerAuth.canModerate ||
            (viewerAuth.id == post.author.id &&
                (viewerAuth.hasUnlimitedEdit ||
                    post.status != 'published' ||
                    withinFreeEditWindow)));
    void openPost() =>
        GuardedNavigation.openPostDetail(context, ref, postId: post.id);
    final isSelf = viewerAuth != null && viewerAuth.id == post.author.id;
    final accent = resolvePostAccentColor(post.style.accent, cs);
    final resolvedCover = resolveCommunityMediaUrl(post.coverImageUrl);
    final resolvedAvatar = resolveCommunityMediaUrl(post.author.avatarUrl);
    final mediaSlides = post.postType == 'social' && resolvedCover == null
        ? extractMediaSlidesFromBlocks(post.contentBlocks)
            .where((s) => flags.isCommunityVideoPostsEnabled || s.kind != 'video')
            .take(10)
            .toList()
        : const <PostMediaSlide>[];
    final ogEmbeds = flags.isCommunityLinkPreviewsEnabled
        ? extractOgEmbedsFromBlocks(post.contentBlocks)
        : const <OgLinkPreviewModel>[];
    final mediaBlock = resolvedCover == null ? _firstMediaBlock() : null;

    Future<void> handleInteract(String kind, [String reaction = 'heart']) async {
      if (viewerAuth == null) {
        InAppNotification.info(context, 'Please sign in to interact with posts.');
        return;
      }
      if (post.status != 'published') {
        InAppNotification.info(context, 'Publish this post first before reacting or saving.');
        return;
      }
      final notifier = ref.read(communityActionsProvider.notifier);
      final res = await notifier.toggleInteraction(post.id, kind: kind, reactionType: reaction);
      if (res == null && context.mounted) {
        InAppNotification.error(
          context,
          notifier.lastErrorMessage ?? 'Could not update interaction. Please try again.',
        );
      }
    }

    Widget? mediaAttachment;
    if (post.postType == 'social' && resolvedCover == null && mediaSlides.isNotEmpty) {
      mediaAttachment = PostMediaCarousel(
        slides: mediaSlides,
        accentColor: accent,
        spoilerShield: post.style.spoilerShield,
        spoilerLabel: post.style.spoilerLabel,
        compactCardPreview: true,
        onTapOverride: openPost,
      );
    } else if (resolvedCover != null) {
      mediaAttachment = _MediaFrame(
        child: SpoilerMediaShield(
          enabled: post.style.spoilerShield,
          label: post.style.spoilerLabel,
          accentColor: accent,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: AniNetworkImage(
              imageUrl: resolvedCover,
              semanticLabel: '${(post.title != null && post.title!.isNotEmpty) ? post.title! : post.author.username} post image',
              memCacheWidth: 960,
              fit: BoxFit.cover,
              showRetryOnError: false,
              errorWidget: const SizedBox.shrink(),
            ),
          ),
        ),
      );
    } else if (mediaBlock != null &&
        mediaBlock.type == 'gallery') {
      final gallerySlides = extractMediaSlidesFromBlocks([mediaBlock])
          .where((s) => flags.isCommunityVideoPostsEnabled || s.kind != 'video')
          .take(10)
          .toList();
      if (gallerySlides.isNotEmpty) {
        mediaAttachment = PostMediaCarousel(
          slides: gallerySlides,
          accentColor: accent,
          spoilerShield: post.style.spoilerShield,
          spoilerLabel: post.style.spoilerLabel,
          compactCardPreview: true,
          onTapOverride: openPost,
        );
      }
    } else if (mediaBlock != null &&
        mediaBlock.type == 'video' &&
        flags.isCommunityVideoPostsEnabled &&
        resolveCommunityMediaUrl(mediaBlock.url) != null) {
      mediaAttachment = _MediaFrame(
        child: SpoilerMediaShield(
          enabled: post.style.spoilerShield,
          label: post.style.spoilerLabel,
          accentColor: accent,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: openPost,
            child: AbsorbPointer(
              child: PostVideoPlayer(
                videoUrl: resolveCommunityMediaUrl(mediaBlock.url)!,
                posterUrl: resolveCommunityMediaUrl(mediaBlock.attributes?['poster']?.toString()),
                caption: mediaBlock.caption,
                compactCardPreview: true,
              ),
            ),
          ),
        ),
      );
    } else if (mediaBlock != null &&
        mediaBlock.type == 'image' &&
        resolveCommunityMediaUrl(mediaBlock.url) != null) {
      mediaAttachment = PostMediaCarousel(
        slides: [
          PostMediaSlide(
            id: mediaBlock.id,
            kind: PostMediaSlide.inferMediaKind(mediaBlock.url!),
            url: resolveCommunityMediaUrl(mediaBlock.url)!,
            caption: mediaBlock.caption,
          ),
        ],
        accentColor: accent,
        spoilerShield: post.style.spoilerShield,
        spoilerLabel: post.style.spoilerLabel,
        compactCardPreview: true,
        onTapOverride: openPost,
      );
    } else if (mediaBlock != null &&
        mediaBlock.type == 'youtube' &&
        mediaBlock.videoId != null) {
      mediaAttachment = _MediaFrame(
        child: SpoilerMediaShield(
          enabled: post.style.spoilerShield,
          label: post.style.spoilerLabel,
          accentColor: accent,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AniNetworkImage(
                  imageUrl: 'https://img.youtube.com/vi/${mediaBlock.videoId}/hqdefault.jpg',
                  semanticLabel: '${(post.title != null && post.title!.isNotEmpty) ? post.title! : post.author.username} video thumbnail',
                  memCacheWidth: 640,
                  fit: BoxFit.cover,
                  showRetryOnError: false,
                  errorWidget: Container(color: cs.surfaceContainerHighest),
                ),
                Container(color: Colors.black.withValues(alpha: 0.22)),
                Center(
                  child: Container(
                    width: 50,
                    height: 35,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF0000),
                      borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                    ),
                    child: const Icon(Symbols.play_arrow, color: Colors.white, fill: 1),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final displayName = post.sourceName?.isNotEmpty == true
        ? post.sourceName!
        : post.author.username;

    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: 0.34),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: openPost,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (post.isPinned)
                Padding(
                  padding: const EdgeInsets.only(left: 28, bottom: 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Symbols.push_pin, size: 13, color: cs.onSurfaceVariant, fill: 1),
                      const SizedBox(width: 6),
                      Text(
                        'Pinned',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left X-style avatar column
                  InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => GuardedNavigation.openUserProfile(
                      context,
                      ref,
                      identifier: post.author.username,
                    ),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: accent.withValues(alpha: 0.18),
                      backgroundImage: resolvedAvatar != null
                          ? CachedNetworkImageProvider(
                              resolvedAvatar,
                              cacheManager: AniMediaCacheManager.instance.cacheManager,
                            )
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
                                fontSize: 15,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Right content timeline column
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Author + Handle + Time + Edit / More menu
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => GuardedNavigation.openUserProfile(
                                  context,
                                  ref,
                                  identifier: post.author.username,
                                ),
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                    ),
                                    if (post.author.isStaff) ...[
                                      const SizedBox(width: 4),
                                      Icon(Symbols.verified, size: 15, color: accent, fill: 1),
                                    ],
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        '@${post.author.username} · ${_formatDate(post.createdAt)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (canEdit) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message: 'Edit Post',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => context.push(AppRoutes.postEditRoute(post.id)),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(Symbols.edit, size: 16, color: cs.onSurfaceVariant),
                                  ),
                                ),
                              ),
                            ],
                            if (viewerAuth != null &&
                                (flags.isCommunityReportingEnabled ||
                                    (!isSelf && flags.isCommunityUserBlockingEnabled) ||
                                    (isSelf && showPinToProfileAction && onPinToProfile != null)))
                              PopupMenuButton<String>(
                                tooltip: 'More Options',
                                icon: Icon(Symbols.more_vert, size: 17, color: cs.onSurfaceVariant),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                                onSelected: (choice) async {
                                  if (choice == 'pin_profile') {
                                    onPinToProfile?.call();
                                  } else if (choice == 'report') {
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
                                  if (isSelf && showPinToProfileAction && onPinToProfile != null)
                                    PopupMenuItem(
                                      value: 'pin_profile',
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          Symbols.push_pin,
                                          size: 18,
                                          fill: isPinnedToProfile ? 1 : 0,
                                        ),
                                        title: Text(
                                          isPinnedToProfile
                                              ? 'Unpin from profile'
                                              : 'Pin to profile',
                                        ),
                                      ),
                                    ),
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

                        if (post.categoryTag.isNotEmpty ||
                            (showFollowButton && viewerAuth != null && !isSelf) ||
                            post.statusBadgeLabel != null) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (post.categoryTag.isNotEmpty)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 168),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.12),
                                      borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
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
                              if (showFollowButton && viewerAuth != null && !isSelf)
                                InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () async {
                                    final notifier = ref.read(communityActionsProvider.notifier);
                                    final res = await notifier.toggleFollow(post.author.id, post.id);
                                    if (res == null && context.mounted) {
                                      InAppNotification.error(
                                        context,
                                        notifier.lastErrorMessage ?? 'Could not update follow status.',
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: post.viewerFollowingAuthor
                                          ? Colors.transparent
                                          : cs.onSurface,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: post.viewerFollowingAuthor
                                            ? cs.outlineVariant.withValues(alpha: 0.5)
                                            : cs.onSurface,
                                      ),
                                    ),
                                    child: Text(
                                      post.viewerFollowingAuthor ? 'Following' : 'Follow',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: post.viewerFollowingAuthor
                                            ? cs.onSurfaceVariant
                                            : cs.surface,
                                      ),
                                    ),
                                  ),
                                ),
                              if (post.statusBadgeLabel != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: (post.status == 'rejected' ? cs.error : cs.secondary)
                                        .withValues(alpha: 0.14),
                                    borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                  ),
                                  child: Text(
                                    post.statusBadgeLabel!,
                                    style: TextStyle(
                                      color: post.status == 'rejected' ? cs.error : cs.secondary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],

                        if (post.title != null && post.title!.trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            post.title!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: applyPostFontStyle(
                              theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                                height: 1.25,
                              ),
                              post.style.fontStyle,
                            ),
                          ),
                        ],

                        if (post.excerpt.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          RichCommunityText(
                            text: post.excerpt,
                            accentColor: accent,
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                            onLinkTapOverride: openPost,
                            style: applyPostFontStyle(
                              theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 14.5,
                                height: 1.42,
                              ),
                              post.style.fontStyle,
                            ),
                          ),
                        ],

                        if (mediaAttachment != null) ...[
                          const SizedBox(height: 10),
                          mediaAttachment,
                        ],

                        if (ogEmbeds.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          OgLinkPreviewCard(
                            preview: ogEmbeds.first,
                            accentColor: accent,
                            onTapOverride: openPost,
                          ),
                        ],

                        if (post.polls.isNotEmpty && flags.isCommunityPollsEnabled) ...[
                          const SizedBox(height: 10),
                          PollBlockWidget(
                            poll: post.polls.first,
                            accentColor: accent,
                          ),
                        ],

                        if (post.linkedAnime != null) ...[
                          const SizedBox(height: 10),
                          SharedAnimeEmbedCard(
                            anime: post.linkedAnime!,
                            accentColor: accent,
                            compact: false,
                            onTapOverride: openPost,
                          ),
                        ],

                        const SizedBox(height: 10),
                        // Evenly distributed X-style 5-action engagement bar
                        post.status == 'published'
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: _InteractionChip(
                                      icon: Symbols.chat_bubble_outline,
                                      filled: false,
                                      activeColor: cs.primary,
                                      label: _formatCount(post.commentsCount),
                                      tooltip: 'Reply (${post.commentsCount})',
                                      onTap: () => GuardedNavigation.openPostDetail(
                                        context,
                                        ref,
                                        postId: post.id,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: _InteractionChip(
                                      icon: Symbols.repeat,
                                      filled: post.viewerReposted,
                                      activeColor: AppColors.adaptAccent(
                                        context,
                                        const Color(0xFF10B981),
                                      ),
                                      label: _formatCount(post.repostsCount),
                                      tooltip: 'Boost / Repost (${post.repostsCount})',
                                      onTap: () => handleInteract('repost'),
                                    ),
                                  ),
                                  Flexible(
                                    child: _InteractionChip(
                                      icon: Symbols.favorite,
                                      filled: post.viewerLiked,
                                      activeColor: AppColors.adaptAccent(
                                        context,
                                        const Color(0xFFF43F5E),
                                      ),
                                      label: _formatCount(post.likesCount),
                                      tooltip: 'Like (${post.likesCount})',
                                      onTap: () => handleInteract(
                                        'like',
                                        post.viewerReaction ?? 'heart',
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: _InteractionChip(
                                      icon: Symbols.bookmark,
                                      filled: post.viewerBookmarked,
                                      activeColor: accent,
                                      label: _formatCount(post.bookmarksCount),
                                      tooltip: 'Bookmark (${post.bookmarksCount})',
                                      onTap: () => handleInteract('bookmark'),
                                    ),
                                  ),
                                  _InteractionChip(
                                    icon: Symbols.share,
                                    filled: false,
                                    activeColor: cs.onSurfaceVariant,
                                    label: '',
                                    tooltip: 'Copy Post Link',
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
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      post.status == 'pending_review'
                                          ? 'Awaiting moderator review'
                                          : (post.status == 'rejected'
                                              ? 'Rejected — edit to resubmit'
                                              : 'Draft — only visible to you'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: post.status == 'rejected'
                                            ? cs.error
                                            : cs.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  AniButton.ghost(
                                    size: AniButtonSize.small,
                                    customColor: accent,
                                    onPressed: () => GuardedNavigation.openPostDetail(
                                      context,
                                      ref,
                                      postId: post.id,
                                    ),
                                    icon: Symbols.open_in_full,
                                    label: 'Open',
                                  ),
                                ],
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaFrame extends StatelessWidget {
  final Widget child;

  const _MediaFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.28),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: child,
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
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: color, fill: filled ? 1 : 0),
                  if (label.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
