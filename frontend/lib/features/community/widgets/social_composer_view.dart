import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/services/social_draft_storage.dart';
import 'package:anitrack/features/community/widgets/mention_hashtag_autocomplete.dart';
import 'package:anitrack/features/community/widgets/og_link_preview_card.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/shared_anime_embed_card.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Twitter / X-inspired social post composer and live Feed-card preview for client users.
class SocialComposerView extends StatefulWidget {
  final UserModel? currentUser;
  final TextEditingController titleController;
  final TextEditingController bodyController;
  final TextEditingController youtubeController;
  final TextEditingController spoilerTitleController;
  final TextEditingController spoilerTextController;
  final TextEditingController spoilerLabelController;
  final String categoryTag;
  final List<String> tags;
  final ValueChanged<String> onCategoryChanged;
  final List<PostMediaSlide> mediaSlides;
  final VoidCallback onAddImagePressed;
  final bool showVideoButton;
  final VoidCallback onAddVideoPressed;
  final void Function(int index) onRemoveMediaSlide;
  final void Function(int from, int to) onMoveMediaSlide;
  final void Function(int index) onEditSlideCaption;
  final bool showYoutubeInput;
  final VoidCallback onToggleYoutubeInput;
  final VoidCallback onClearYoutube;
  final bool showLinkPreviewButton;
  final bool unfurlingLink;
  final List<OgLinkPreviewModel> ogEmbeds;
  final VoidCallback onAddLinkPressed;
  final ValueChanged<int> onRemoveOgEmbed;
  final String? detectedUrlCandidate;
  final VoidCallback? onAttachDetectedUrl;
  final VoidCallback? onDismissDetectedUrl;
  final bool spoilerEnabled;
  final VoidCallback onToggleSpoiler;
  final bool spoilerShieldEnabled;
  final ValueChanged<bool> onSpoilerShieldChanged;
  final bool showPollButton;
  final bool pollEnabled;
  final VoidCallback onTogglePoll;
  final TextEditingController pollQuestionController;
  final List<TextEditingController> pollOptionControllers;
  final VoidCallback onAddPollOption;
  final ValueChanged<int> onRemovePollOption;
  final bool pollAllowMultiple;
  final ValueChanged<bool> onPollAllowMultipleChanged;
  final bool pollBlindUntilVoted;
  final ValueChanged<bool> onPollBlindChanged;
  final LinkedAnimeSnippetModel? linkedAnime;
  final String? linkedAnimeTitle;
  final VoidCallback onPickAnime;
  final VoidCallback onClearAnime;
  final SocialComposerDraft? restorableDraft;
  final VoidCallback? onRestoreDraft;
  final VoidCallback? onDismissRestorableDraft;
  final VoidCallback onChanged;
  final bool isSplitDesktop;
  final bool showMobilePreview;

  const SocialComposerView({
    super.key,
    required this.currentUser,
    required this.titleController,
    required this.bodyController,
    required this.youtubeController,
    required this.spoilerTitleController,
    required this.spoilerTextController,
    required this.spoilerLabelController,
    required this.categoryTag,
    required this.tags,
    required this.onCategoryChanged,
    required this.mediaSlides,
    required this.onAddImagePressed,
    this.showVideoButton = true,
    required this.onAddVideoPressed,
    required this.onRemoveMediaSlide,
    required this.onMoveMediaSlide,
    required this.onEditSlideCaption,
    required this.showYoutubeInput,
    required this.onToggleYoutubeInput,
    required this.onClearYoutube,
    this.showLinkPreviewButton = true,
    this.unfurlingLink = false,
    this.ogEmbeds = const [],
    required this.onAddLinkPressed,
    required this.onRemoveOgEmbed,
    this.detectedUrlCandidate,
    this.onAttachDetectedUrl,
    this.onDismissDetectedUrl,
    required this.spoilerEnabled,
    required this.onToggleSpoiler,
    this.spoilerShieldEnabled = false,
    required this.onSpoilerShieldChanged,
    this.showPollButton = true,
    required this.pollEnabled,
    required this.onTogglePoll,
    required this.pollQuestionController,
    required this.pollOptionControllers,
    required this.onAddPollOption,
    required this.onRemovePollOption,
    required this.pollAllowMultiple,
    required this.onPollAllowMultipleChanged,
    required this.pollBlindUntilVoted,
    required this.onPollBlindChanged,
    this.linkedAnime,
    required this.linkedAnimeTitle,
    required this.onPickAnime,
    required this.onClearAnime,
    this.restorableDraft,
    this.onRestoreDraft,
    this.onDismissRestorableDraft,
    required this.onChanged,
    required this.isSplitDesktop,
    required this.showMobilePreview,
  });

  @override
  State<SocialComposerView> createState() => _SocialComposerViewState();
}

class _SocialComposerViewState extends State<SocialComposerView> {
  static const int _recommendedCharLimit = 1000;
  bool _previewSpoilerRevealed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (widget.isSplitDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 6, child: _buildComposePane(theme, cs)),
          const VerticalDivider(width: 1),
          Expanded(flex: 5, child: _buildPreviewPane(theme, cs)),
        ],
      );
    }

    return widget.showMobilePreview
        ? _buildPreviewPane(theme, cs)
        : _buildComposePane(theme, cs);
  }

  Widget _buildComposePane(ThemeData theme, ColorScheme cs) {
    final isMobile = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final outerPad = isMobile ? AppSpacing.md : AppSpacing.lg;
    final user = widget.currentUser;
    final username = user?.username ?? 'Member';
    final avatarUrl = resolveCommunityMediaUrl(user?.avatarUrl);
    final charCount = widget.bodyController.text.length;
    final progress = (charCount / _recommendedCharLimit).clamp(0.0, 1.0);
    final remaining = _recommendedCharLimit - charCount;
    final ringColor = charCount > _recommendedCharLimit
        ? cs.error
        : (remaining < 100
            ? AppColors.adaptAccent(context, const Color(0xFFF59E0B))
            : cs.primary);
    final ytId = extractYouTubeId(widget.youtubeController.text);

    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(outerPad),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: GlassContainer(
            enableBlur: false,
            padding: EdgeInsets.fromLTRB(
              isMobile ? AppSpacing.md : AppSpacing.lg,
              AppSpacing.md,
              isMobile ? AppSpacing.md : AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.restorableDraft != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: AppSurfaces.panelDecoration(
                      context,
                      borderColor: cs.primary.withValues(alpha: 0.35),
                    ),
                    child: Row(
                      children: [
                        Icon(Symbols.restore, size: 17, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Saved local draft found on this device.',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        AniButton.tonal(
                          size: AniButtonSize.small,
                          label: 'Restore',
                          onPressed: widget.onRestoreDraft,
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Discard local draft',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Symbols.close, size: 16),
                          onPressed: widget.onDismissRestorableDraft,
                        ),
                      ],
                    ),
                  ),
                ],

                // 1. Composer Header Row (User identity left + Category selector right)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: cs.primary.withValues(alpha: 0.16),
                            backgroundImage: avatarUrl != null
                                ? CachedNetworkImageProvider(
                                    avatarUrl,
                                    cacheManager: AniMediaCacheManager.instance.cacheManager,
                                  )
                                : null,
                            child: avatarUrl != null
                                ? null
                                : Text(
                                    username.isNotEmpty ? username[0].toUpperCase() : '?',
                                    style: TextStyle(
                                      color: cs.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        username,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (user?.canPublishPosts == true) ...[
                                      const SizedBox(width: 4),
                                      Icon(Symbols.verified, size: 14, color: cs.primary, fill: 1),
                                    ],
                                  ],
                                ),
                                Text(
                                  '@$username',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AniDropdown<String>(
                      width: isMobile ? 138 : 156,
                      height: 34,
                      isDense: true,
                      value: widget.tags.contains(widget.categoryTag)
                          ? widget.categoryTag
                          : widget.tags.first,
                      prefixIcon: Symbols.label,
                      items: widget.tags
                          .map((t) => AniDropdownItem(value: t, label: t))
                          .toList(),
                      onChanged: widget.onCategoryChanged,
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // 2. Single-Canvas Headline & Post Body
                AniInputScrollGuard(
                  child: TextField(
                    controller: widget.titleController,
                    scrollPhysics: aniInputScrollPhysics,
                    onChanged: (_) => widget.onChanged(),
                    maxLength: 140,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                    decoration: aniBorderlessInputDecoration(
                      hintText: 'Add a short headline (optional)',
                      hintStyle: TextStyle(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                        fontWeight: FontWeight.w600,
                      ),
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    ),
                  ),
                ),
                Divider(
                  height: 12,
                  thickness: 0.5,
                  color: cs.outlineVariant.withValues(alpha: 0.2),
                ),
                MentionHashtagAutocomplete(
                  controller: widget.bodyController,
                  child: AniInputScrollGuard(
                    child: TextField(
                      controller: widget.bodyController,
                      scrollPhysics: aniInputScrollPhysics,
                      onChanged: (_) => widget.onChanged(),
                      minLines: isMobile ? 4 : 5,
                      maxLines: 14,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(height: 1.45, fontSize: 15),
                      decoration: aniBorderlessInputDecoration(
                        isDense: false,
                        hintText: "What's happening in anime? Use @ to mention or # for tags",
                        hintStyle: TextStyle(
                          color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                          fontSize: 15,
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      ),
                    ),
                  ),
                ),

                if (widget.detectedUrlCandidate != null && widget.showLinkPreviewButton) ...[
                  const SizedBox(height: 8),
                  DetectedLinkBanner(
                    url: widget.detectedUrlCandidate!,
                    isLoading: widget.unfurlingLink,
                    onAttach: widget.onAttachDetectedUrl,
                    onDismiss: widget.onDismissDetectedUrl,
                  ),
                ],

                // 3. Linked Anime Chip (if tagged)
                if (widget.linkedAnimeTitle != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: AppSurfaces.panelDecoration(
                        context,
                        radius: 10,
                        borderColor: cs.primary.withValues(alpha: 0.28),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.movie, size: 15, color: cs.primary),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.linkedAnimeTitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: cs.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            onTap: widget.onClearAnime,
                            child: Icon(Symbols.close, size: 14, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // 4. Instagram-Style Media Carousel (up to 10 slides with reorder, caption, remove)
                if (widget.mediaSlides.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  PostMediaCarousel(
                    slides: widget.mediaSlides,
                    accentColor: cs.primary,
                    compactCardPreview: true,
                    onRemove: widget.onRemoveMediaSlide,
                    onMove: widget.onMoveMediaSlide,
                    onEditCaption: widget.onEditSlideCaption,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: AppSurfaces.panelDecoration(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    Symbols.visibility_off,
                                    size: 16,
                                    color: widget.spoilerShieldEnabled
                                        ? cs.primary
                                        : cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'Episode Spoiler Shield (Blur media until tapped)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: widget.spoilerShieldEnabled,
                              onChanged: widget.onSpoilerShieldChanged,
                            ),
                          ],
                        ),
                        if (widget.spoilerShieldEnabled) ...[
                          const SizedBox(height: 6),
                          AniTextField(
                            controller: widget.spoilerLabelController,
                            hintText: 'Shield label (e.g. Episode 12 Final Scene)',
                            onChanged: (_) => widget.onChanged(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // 4b. Open Graph Site Link Previews
                for (int i = 0; i < widget.ogEmbeds.length; i++) ...[
                  const SizedBox(height: 12),
                  OgLinkPreviewCard(
                    preview: widget.ogEmbeds[i],
                    compact: true,
                    onRemove: () => widget.onRemoveOgEmbed(i),
                  ),
                ],

                // 5. Inline YouTube Attachment Box
                if (widget.showYoutubeInput || widget.youtubeController.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: AppSurfaces.panelDecoration(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Symbols.smart_display, size: 16, color: cs.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'YouTube Video Attachment',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Remove YouTube attachment',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Symbols.close, size: 16),
                              onPressed: widget.onClearYoutube,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AniTextField(
                          controller: widget.youtubeController,
                          hintText: 'Paste YouTube watch, shorts, or youtu.be URL...',
                          prefixIcon: Symbols.link,
                          onChanged: (_) => widget.onChanged(),
                        ),
                        if (ytId != null) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  AniNetworkImage(
                                    imageUrl: 'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                                    memCacheWidth: 640,
                                    fit: BoxFit.cover,
                                    showRetryOnError: false,
                                    errorWidget: Container(color: cs.surfaceContainerHighest),
                                  ),
                                  Container(color: Colors.black.withValues(alpha: 0.24)),
                                  Center(
                                    child: Container(
                                      width: 44,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFF0000),
                                        borderRadius: BorderRadius.circular(8),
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
                    ),
                  ),
                ],

                // 6. Inline Spoiler Note Box
                if (widget.spoilerEnabled) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: AppSurfaces.panelDecoration(
                      context,
                      borderColor: cs.primary.withValues(alpha: 0.25),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Symbols.visibility_off, size: 16, color: cs.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'Spoiler Warning Note',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Remove spoiler note',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Symbols.close, size: 16),
                              onPressed: widget.onToggleSpoiler,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AniTextField(
                          controller: widget.spoilerTitleController,
                          hintText: 'Warning label (e.g. Episode 12 Ending Spoiler)',
                          onChanged: (_) => widget.onChanged(),
                        ),
                        const SizedBox(height: 8),
                        AniTextField(
                          controller: widget.spoilerTextController,
                          hintText: 'Hidden spoiler details...',
                          maxLines: 3,
                          onChanged: (_) => widget.onChanged(),
                        ),
                      ],
                    ),
                  ),
                ],

                // 6b. Inline Interactive Poll Builder
                if (widget.pollEnabled) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: AppSurfaces.panelDecoration(
                      context,
                      borderColor: cs.primary.withValues(alpha: 0.28),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Symbols.poll, size: 17, color: cs.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'Interactive Community Poll',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Remove poll',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Symbols.close, size: 16),
                              onPressed: widget.onTogglePoll,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AniTextField(
                          controller: widget.pollQuestionController,
                          hintText: 'Ask the community a question...',
                          onChanged: (_) => widget.onChanged(),
                        ),
                        const SizedBox(height: 10),
                        for (int i = 0; i < widget.pollOptionControllers.length; i++) ...[
                          Row(
                            children: [
                              Expanded(
                                child: AniTextField(
                                  controller: widget.pollOptionControllers[i],
                                  hintText: 'Option ${i + 1}',
                                  onChanged: (_) => widget.onChanged(),
                                ),
                              ),
                              if (widget.pollOptionControllers.length > 2) ...[
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Remove option',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Symbols.remove_circle_outline, size: 18, color: cs.error),
                                  onPressed: () => widget.onRemovePollOption(i),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (widget.pollOptionControllers.length < 6)
                              AniButton.tonal(
                                size: AniButtonSize.small,
                                icon: Symbols.add,
                                label: 'Add Option',
                                onPressed: widget.onAddPollOption,
                              ),
                            FilterChip(
                              label: const Text('Multiple choice', style: TextStyle(fontSize: 12)),
                              selected: widget.pollAllowMultiple,
                              onSelected: widget.onPollAllowMultipleChanged,
                            ),
                            FilterChip(
                              label: const Text('Hide results until voted', style: TextStyle(fontSize: 12)),
                              selected: widget.pollBlindUntilVoted,
                              onSelected: widget.onPollBlindChanged,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: cs.outlineVariant.withValues(alpha: 0.25),
                ),
                const SizedBox(height: 10),

                // 7. Docked X / Instagram Bottom Action Toolbar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _ComposerToolIcon(
                            icon: Symbols.photo_library,
                            tooltip: widget.mediaSlides.length >= 10
                                ? 'Maximum 10 carousel slides'
                                : 'Add Photos / GIFs (${widget.mediaSlides.length}/10)',
                            active: widget.mediaSlides.any((s) => s.kind != 'video'),
                            onTap: widget.mediaSlides.length >= 10 ? null : widget.onAddImagePressed,
                          ),
                          if (widget.showVideoButton)
                            _ComposerToolIcon(
                              icon: Symbols.videocam,
                              tooltip: widget.mediaSlides.length >= 10
                                  ? 'Maximum 10 carousel slides'
                                  : 'Upload Video (.mp4 / .webm)',
                              active: widget.mediaSlides.any((s) => s.kind == 'video'),
                              onTap:
                                  widget.mediaSlides.length >= 10 ? null : widget.onAddVideoPressed,
                            ),
                          if (widget.showLinkPreviewButton)
                            _ComposerToolIcon(
                              icon: Symbols.link,
                              tooltip: widget.ogEmbeds.length >= 3
                                  ? 'Maximum 3 site previews'
                                  : 'Attach Site Link Card (Open Graph)',
                              active: widget.ogEmbeds.isNotEmpty,
                              onTap: (widget.ogEmbeds.length >= 3 || widget.unfurlingLink)
                                  ? null
                                  : widget.onAddLinkPressed,
                            ),
                          _ComposerToolIcon(
                            icon: Symbols.smart_display,
                            tooltip: 'Attach YouTube Video',
                            active: widget.showYoutubeInput ||
                                widget.youtubeController.text.trim().isNotEmpty,
                            onTap: widget.onToggleYoutubeInput,
                          ),
                          _ComposerToolIcon(
                            icon: Symbols.movie,
                            tooltip: 'Tag Anime',
                            active: widget.linkedAnimeTitle != null,
                            onTap: widget.onPickAnime,
                          ),
                          _ComposerToolIcon(
                            icon: Symbols.visibility_off,
                            tooltip: 'Add Spoiler Note',
                            active: widget.spoilerEnabled,
                            onTap: widget.onToggleSpoiler,
                          ),
                          if (widget.showPollButton)
                            _ComposerToolIcon(
                              icon: Symbols.poll,
                              tooltip: 'Attach Poll',
                              active: widget.pollEnabled,
                              onTap: widget.onTogglePoll,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (charCount > 0) ...[
                          Text(
                            remaining < 100 ? '$remaining' : '$charCount/$_recommendedCharLimit',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: charCount > _recommendedCharLimit
                                  ? cs.error
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 2.5,
                            backgroundColor: cs.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewPane(ThemeData theme, ColorScheme cs) {
    final isMobile = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final outerPad = isMobile ? AppSpacing.md : AppSpacing.xl;
    final user = widget.currentUser;
    final username = user?.username ?? 'AniTrackMember';
    final avatarUrl = resolveCommunityMediaUrl(user?.avatarUrl);
    final title = widget.titleController.text.trim();
    final body = widget.bodyController.text.trim();
    final ytId = extractYouTubeId(widget.youtubeController.text);
    final spoilerText = widget.spoilerTextController.text.trim();
    final spoilerTitle = widget.spoilerTitleController.text.trim().isEmpty
        ? 'Spoiler Warning'
        : widget.spoilerTitleController.text.trim();

    final previewSlides = <PostMediaSlide>[
      ...widget.mediaSlides,
      if (ytId != null && !widget.mediaSlides.any((s) => s.videoId == ytId))
        PostMediaSlide(
          id: 'preview_yt_$ytId',
          kind: 'youtube',
          url: widget.youtubeController.text.trim(),
          videoId: ytId,
        ),
    ];

    return Container(
      decoration: AppSurfaces.panelDecoration(context, radius: 0),
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(outerPad),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(Symbols.visibility, size: 16, color: cs.primary),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'LIVE POST PREVIEW',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: AppSurfaces.panelDecoration(context, radius: 8),
                      child: Text(
                        previewSlides.length > 1 ? 'Carousel Card' : 'Social Card',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Authentic FeedPostCard Preview
                GlassContainer(
                  enableBlur: false,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    14,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: cs.primary.withValues(alpha: 0.18),
                                  backgroundImage: avatarUrl != null
                                      ? CachedNetworkImageProvider(
                                          avatarUrl,
                                          cacheManager: AniMediaCacheManager.instance.cacheManager,
                                        )
                                      : null,
                                  child: avatarUrl != null
                                      ? null
                                      : Text(
                                          username.isNotEmpty ? username[0].toUpperCase() : '?',
                                          style: TextStyle(
                                            color: cs.primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              username,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelLarge?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (user?.canPublishPosts == true) ...[
                                            const SizedBox(width: 4),
                                            Icon(Symbols.verified,
                                                size: 14, color: cs.primary, fill: 1),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        'just now',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                            ),
                            child: Text(
                              widget.categoryTag,
                              style: TextStyle(
                                color: cs.primary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ],
                      ),

                      if (title.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],

                      const SizedBox(height: 6),
                      Text(
                        body.isEmpty
                            ? 'Your social post preview will appear here as you type...'
                            : body,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          color: body.isEmpty
                              ? cs.onSurfaceVariant.withValues(alpha: 0.6)
                              : cs.onSurface,
                        ),
                      ),

                      if (widget.spoilerEnabled && spoilerText.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        InkWell(
                          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                          onTap: () =>
                              setState(() => _previewSpoilerRevealed = !_previewSpoilerRevealed),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: AppSurfaces.panelDecoration(
                              context,
                              borderColor: cs.primary.withValues(alpha: 0.25),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Icon(
                                            _previewSpoilerRevealed
                                                ? Symbols.visibility
                                                : Symbols.visibility_off,
                                            size: 15,
                                            color: cs.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              spoilerTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelMedium?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: cs.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _previewSpoilerRevealed ? 'Hide' : 'Tap to reveal',
                                      style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                                if (_previewSpoilerRevealed) ...[
                                  const SizedBox(height: 6),
                                  Text(spoilerText, style: theme.textTheme.bodySmall),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],

                      if (widget.pollEnabled) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: AppSurfaces.panelDecoration(
                            context,
                            borderColor: cs.primary.withValues(alpha: 0.25),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Symbols.poll, size: 15, color: cs.primary),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      widget.pollQuestionController.text.trim().isEmpty
                                          ? 'Poll question preview...'
                                          : widget.pollQuestionController.text.trim(),
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              for (int i = 0; i < widget.pollOptionControllers.length; i++)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.35)),
                                  ),
                                  child: Text(
                                    widget.pollOptionControllers[i].text.trim().isEmpty
                                        ? 'Option ${i + 1}'
                                        : widget.pollOptionControllers[i].text.trim(),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],

                      if (previewSlides.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        PostMediaCarousel(
                          slides: previewSlides,
                          accentColor: cs.primary,
                          spoilerShield: widget.spoilerShieldEnabled,
                          spoilerLabel: widget.spoilerLabelController.text.trim(),
                          compactCardPreview: true,
                        ),
                      ],

                      if (widget.ogEmbeds.isNotEmpty)
                        for (final og in widget.ogEmbeds) ...[
                          const SizedBox(height: 10),
                          OgLinkPreviewCard(
                            preview: og,
                            accentColor: cs.primary,
                          ),
                        ],

                      if (widget.linkedAnime != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        SharedAnimeEmbedCard(
                          anime: widget.linkedAnime!,
                          accentColor: cs.primary,
                          compact: false,
                          onTapOverride: () {},
                        ),
                      ] else if (widget.linkedAnimeTitle != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                            border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Symbols.movie, size: 14, color: cs.primary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  widget.linkedAnimeTitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(Symbols.chevron_right, size: 14, color: cs.onSurfaceVariant),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 10),
                      Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.4)),
                      const SizedBox(height: 8),

                      // Preview Engagement Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Wrap(
                              spacing: 14,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _PreviewStat(icon: Symbols.favorite, label: '0', cs: cs),
                                _PreviewStat(icon: Symbols.repeat, label: '0', cs: cs),
                                _PreviewStat(icon: Symbols.bookmark, label: '0', cs: cs),
                                Icon(Symbols.share, size: 16, color: cs.onSurfaceVariant),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Symbols.open_in_full, size: 14, color: cs.primary),
                              const SizedBox(width: 4),
                              Text(
                                'Open Post',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: cs.primary,
                                ),
                              ),
                            ],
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
  }
}

class _ComposerToolIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback? onTap;

  const _ComposerToolIcon({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final btnRadius = AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: btnRadius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: active ? cs.primary.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: btnRadius,
          ),
          child: Icon(
            icon,
            size: 19,
            color: onTap == null
                ? cs.onSurface.withValues(alpha: 0.35)
                : (active ? cs.primary : cs.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _PreviewStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final ColorScheme cs;

  const _PreviewStat({
    required this.icon,
    required this.label,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: cs.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
