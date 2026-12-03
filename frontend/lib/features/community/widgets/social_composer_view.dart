import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/social_media_grid.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Twitter / X-inspired social post composer and live Feed-card preview for client users.
class SocialComposerView extends StatefulWidget {
  final UserModel? currentUser;
  final TextEditingController titleController;
  final TextEditingController bodyController;
  final TextEditingController youtubeController;
  final TextEditingController spoilerTitleController;
  final TextEditingController spoilerTextController;
  final String categoryTag;
  final List<String> tags;
  final ValueChanged<String> onCategoryChanged;
  final List<String> imageUrls;
  final VoidCallback onAddImagePressed;
  final ValueChanged<int> onRemoveImage;
  final bool showYoutubeInput;
  final VoidCallback onToggleYoutubeInput;
  final VoidCallback onClearYoutube;
  final bool spoilerEnabled;
  final VoidCallback onToggleSpoiler;
  final String? linkedAnimeTitle;
  final VoidCallback onPickAnime;
  final VoidCallback onClearAnime;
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
    required this.categoryTag,
    required this.tags,
    required this.onCategoryChanged,
    required this.imageUrls,
    required this.onAddImagePressed,
    required this.onRemoveImage,
    required this.showYoutubeInput,
    required this.onToggleYoutubeInput,
    required this.onClearYoutube,
    required this.spoilerEnabled,
    required this.onToggleSpoiler,
    required this.linkedAnimeTitle,
    required this.onPickAnime,
    required this.onClearAnime,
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
          Expanded(
            flex: 6,
            child: _buildComposerPane(theme, cs),
          ),
          VerticalDivider(
            width: 1,
            thickness: 0.5,
            color: cs.outlineVariant.withValues(alpha: 0.25),
          ),
          Expanded(
            flex: 5,
            child: _buildPreviewPane(theme, cs),
          ),
        ],
      );
    }

    return widget.showMobilePreview
        ? _buildPreviewPane(theme, cs)
        : _buildComposerPane(theme, cs);
  }

  Widget _buildComposerPane(ThemeData theme, ColorScheme cs) {
    final isMobile = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final outerPad = isMobile ? AppSpacing.md : AppSpacing.xl;
    final user = widget.currentUser;
    final username = user?.username ?? 'AniTrackMember';
    final avatarUrl = resolveCommunityMediaUrl(user?.avatarUrl);
    final charCount = widget.bodyController.text.length;
    final progress = (charCount / _recommendedCharLimit).clamp(0.0, 1.0);
    final remaining = _recommendedCharLimit - charCount;
    final ringColor = charCount > _recommendedCharLimit
        ? cs.error
        : (remaining <= 150 ? AppColors.adaptAccent(context, Colors.amber) : cs.primary);
    final ytId = extractYouTubeId(widget.youtubeController.text);

    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(outerPad),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: GlassContainer(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Author Header + Category Tag Selector (Flex space-between)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: cs.primary.withValues(alpha: 0.16),
                            backgroundImage: avatarUrl != null
                                ? CachedNetworkImageProvider(avatarUrl)
                                : null,
                            child: avatarUrl != null
                                ? null
                                : Text(
                                    username.isNotEmpty ? username[0].toUpperCase() : '?',
                                    style: TextStyle(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w800,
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

                // 2. Single-Canvas Headline & Post Body (X / Twitter-style clean borderless flow)
                TextField(
                  controller: widget.titleController,
                  onChanged: (_) => widget.onChanged(),
                  maxLength: 140,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Add a short headline (optional)',
                    hintStyle: TextStyle(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w600,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  ),
                ),
                Divider(
                  height: 12,
                  thickness: 0.5,
                  color: cs.outlineVariant.withValues(alpha: 0.2),
                ),
                TextField(
                  controller: widget.bodyController,
                  onChanged: (_) => widget.onChanged(),
                  minLines: isMobile ? 4 : 5,
                  maxLines: 14,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.45, fontSize: 15),
                  decoration: InputDecoration(
                    hintText: "What's happening in anime?",
                    hintStyle: TextStyle(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                      fontSize: 15,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),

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
                            borderRadius: BorderRadius.circular(12),
                            onTap: widget.onClearAnime,
                            child: Icon(Symbols.close, size: 14, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // 4. Inline Attached Media Grid (up to 4 images, X-style)
                if (widget.imageUrls.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SocialMediaGrid(
                    imageUrls: widget.imageUrls,
                    onRemove: widget.onRemoveImage,
                  ),
                ],

                // 5. Inline YouTube Attachment Box (when toggled or set)
                if (widget.showYoutubeInput || widget.youtubeController.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: AppSurfaces.panelDecoration(context, radius: 12),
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
                            borderRadius: BorderRadius.circular(10),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CachedNetworkImage(
                                    imageUrl: 'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) =>
                                        Container(color: cs.surfaceContainerHighest),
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

                // 6. Inline Spoiler Note Box (when toggled)
                if (widget.spoilerEnabled) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: AppSurfaces.panelDecoration(
                      context,
                      radius: 12,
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

                const SizedBox(height: 14),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: cs.outlineVariant.withValues(alpha: 0.25),
                ),
                const SizedBox(height: 10),

                // 7. Docked X / Twitter Bottom Action Toolbar (Flex space-between)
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
                            icon: Symbols.image,
                            tooltip: widget.imageUrls.length >= 4
                                ? 'Maximum 4 images attached'
                                : 'Add Photo (up to 4)',
                            active: widget.imageUrls.isNotEmpty,
                            onTap: widget.imageUrls.length >= 4 ? null : widget.onAddImagePressed,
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
                        'Social Card',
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

                // Authentic FeedPostCard / X Post Preview
                GlassContainer(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Author Header + Category Tag Pill
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: cs.primary.withValues(alpha: 0.18),
                                  backgroundImage: avatarUrl != null
                                      ? CachedNetworkImageProvider(avatarUrl)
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
                                const SizedBox(width: 9),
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
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (user?.canPublishPosts == true) ...[
                                            const SizedBox(width: 5),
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
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              widget.categoryTag,
                              style: TextStyle(
                                color: cs.primary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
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
                          borderRadius: BorderRadius.circular(10),
                          onTap: () =>
                              setState(() => _previewSpoilerRevealed = !_previewSpoilerRevealed),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: AppSurfaces.panelDecoration(
                              context,
                              radius: 10,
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

                      if (widget.imageUrls.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SocialMediaGrid(imageUrls: widget.imageUrls, borderRadius: 12),
                      ] else if (ytId != null) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: 'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      Container(color: cs.surfaceContainerHighest),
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
                                    child: const Icon(Symbols.play_arrow,
                                        color: Colors.white, fill: 1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      if (widget.linkedAnimeTitle != null) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Symbols.movie, size: 14, color: cs.primary),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    widget.linkedAnimeTitle!,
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
                      const SizedBox(height: 8),

                      // Preview Engagement Row (matches FeedPostCard)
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
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: active ? cs.primary.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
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
