import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Shared palette mapping user-selected `profile_accent` tokens cleanly into UI tint colors.
Color resolveProfileAccentColor(String? accent, ColorScheme cs) {
  return switch ((accent ?? 'indigo').trim().toLowerCase()) {
    'cyan' => const Color(0xFF06B6D4),
    'amber' => const Color(0xFFF59E0B),
    'rose' => const Color(0xFFF43F5E),
    'emerald' => const Color(0xFF10B981),
    'indigo' => cs.primary,
    _ => cs.primary,
  };
}

/// X (Twitter)-style 3:1 cover banner with overlapping circular cutout avatar
/// and right-aligned primary actions (Edit profile / Follow / Overflow menu).
class ProfileHeaderBanner extends StatefulWidget {
  final FullUserProfileModel profile;
  final bool isAuthenticated;
  final bool bannersEnabled;
  final bool blockingEnabled;
  final bool reportingEnabled;
  final VoidCallback? onEditProfile;
  final VoidCallback? onEditAvatar;
  final VoidCallback? onEditBanner;
  final VoidCallback? onCreatePost;
  final VoidCallback? onToggleFollow;
  final VoidCallback? onToggleBlock;
  final VoidCallback? onReportUser;
  final VoidCallback? onCopyProfileLink;

  const ProfileHeaderBanner({
    super.key,
    required this.profile,
    required this.isAuthenticated,
    this.bannersEnabled = true,
    this.blockingEnabled = true,
    this.reportingEnabled = true,
    this.onEditProfile,
    this.onEditAvatar,
    this.onEditBanner,
    this.onCreatePost,
    this.onToggleFollow,
    this.onToggleBlock,
    this.onReportUser,
    this.onCopyProfileLink,
  });

  @override
  State<ProfileHeaderBanner> createState() => _ProfileHeaderBannerState();
}

class _ProfileHeaderBannerState extends State<ProfileHeaderBanner> {
  bool _hoveringFollow = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final profile = widget.profile;
    final accent = resolveProfileAccentColor(profile.profileAccent, cs);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppBreakpoints.tablet;
    final double avatarSize = isWide ? 112 : 84;
    final double avatarOverlap = avatarSize * 0.48;
    final isRestricted = profile.viewerBlocked || profile.isBlockedByTarget;
    final hasBanner = !isRestricted &&
        profile.bannerUrl != null &&
        profile.bannerUrl!.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            // Reserve space below banner so overlapping avatar stays 100% hit-testable
            Padding(
              padding: EdgeInsets.only(bottom: avatarOverlap),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth.isFinite && constraints.maxWidth > 0
                      ? constraints.maxWidth
                      : width;
                  final minH = isWide ? 150.0 : 108.0;
                  final maxH = isWide ? 220.0 : 148.0;
                  final h = (w / 3.0).clamp(minH, maxH);
                  return SizedBox(
                    width: w,
                    height: h,
                    child: _buildBannerSurface(context, cs, accent, hasBanner),
                  );
                },
              ),
            ),

            // Overlapping Circular Avatar with crisp surface border cutout + self camera trigger
            Positioned(
              left: AppSpacing.md,
              bottom: 0,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  GestureDetector(
                    key: const Key('profile_avatar_tap'),
                    onTap: () {
                      if (profile.avatarUrl != null &&
                          profile.avatarUrl!.isNotEmpty &&
                          !isRestricted) {
                        showPostMediaLightbox(
                          context,
                          slides: [
                            PostMediaSlide(
                              id: 'avatar_${profile.id}',
                              kind: 'image',
                              url: profile.avatarUrl!,
                              caption:
                                  '${profile.effectiveDisplayName} (@${profile.username})',
                            ),
                          ],
                        );
                      } else if (profile.isSelf && widget.onEditAvatar != null) {
                        widget.onEditAvatar!();
                      } else if (profile.isSelf && widget.onEditProfile != null) {
                        widget.onEditProfile!();
                      }
                    },
                    child: Container(
                      width: avatarSize,
                      height: avatarSize,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.surface,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: profile.avatarUrl != null &&
                                profile.avatarUrl!.isNotEmpty
                            ? AniNetworkImage(
                                imageUrl: profile.avatarUrl!,
                                semanticLabel: '${profile.displayName} avatar',
                                width: avatarSize - 8,
                                height: avatarSize - 8,
                                fit: BoxFit.cover,
                                errorWidget: _AvatarInitialFallback(
                                  username: profile.username,
                                  accent: accent,
                                  fontSize: isWide ? 36 : 26,
                                ),
                              )
                            : _AvatarInitialFallback(
                                username: profile.username,
                                accent: accent,
                                fontSize: isWide ? 36 : 26,
                              ),
                      ),
                    ),
                  ),
                  if (profile.isSelf && widget.onEditAvatar != null)
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Tooltip(
                        message: 'Change Profile Picture',
                        child: Material(
                          color: cs.surface,
                          shape: const CircleBorder(),
                          elevation: 2,
                          child: InkWell(
                            key: const Key('profile_avatar_edit_btn'),
                            customBorder: const CircleBorder(),
                            onTap: widget.onEditAvatar,
                            child: Container(
                              width: isWide ? 32 : 28,
                              height: isWide ? 32 : 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent,
                                border: Border.all(
                                  color: cs.surface,
                                  width: 2,
                                ),
                              ),
                              child: Icon(
                                Symbols.add_a_photo,
                                size: isWide ? 16 : 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Right-aligned X-style action bar tucked cleanly beside the avatar cutout
            Positioned(
              right: AppSpacing.md,
              bottom: 4,
              child: _buildActionsBar(context, cs, accent, isRestricted),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBannerSurface(
    BuildContext context,
    ColorScheme cs,
    Color accent,
    bool hasBanner,
  ) {
    final profile = widget.profile;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: hasBanner
            ? () => showPostMediaLightbox(
                  context,
                  slides: [
                    PostMediaSlide(
                      id: 'banner_${profile.id}',
                      kind: 'image',
                      url: profile.bannerUrl!,
                      caption: '${profile.effectiveDisplayName} Cover Banner',
                    ),
                  ],
                )
            : (profile.isSelf && widget.bannersEnabled
                ? widget.onEditBanner
                : null),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasBanner)
              AniNetworkImage(
                imageUrl: profile.bannerUrl!,
                semanticLabel: '${profile.displayName} profile banner',
                fit: BoxFit.cover,
                errorWidget: _BannerFallbackGradient(accent: accent),
              )
            else
              _BannerFallbackGradient(accent: accent),
            // Subtle bottom vignette for crisp separation above overlapping avatar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 44,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.28),
                    ],
                  ),
                ),
              ),
            ),
            if (profile.isSelf && widget.bannersEnabled && widget.onEditBanner != null)
              Positioned(
                right: 12,
                bottom: 10,
                child: Tooltip(
                  message: 'Customize cover banner',
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.56),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: widget.onEditBanner,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(
                          Symbols.add_a_photo,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsBar(
    BuildContext context,
    ColorScheme cs,
    Color accent,
    bool isRestricted,
  ) {
    final profile = widget.profile;
    if (profile.isSelf) {
      return Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.end,
        children: [
          if (widget.onCreatePost != null)
            AniButton.tonal(
              key: const Key('profile_new_post_button'),
              size: AniButtonSize.small,
              icon: Symbols.edit_square,
              label: 'New Post',
              onPressed: widget.onCreatePost,
            ),
          AniButton.outline(
            key: const Key('profile_edit_button'),
            size: AniButtonSize.small,
            icon: Symbols.edit,
            label: 'Edit profile',
            onPressed: widget.onEditProfile,
          ),
        ],
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PopupMenuButton<String>(
          key: const Key('profile_overflow_menu'),
          tooltip: 'Profile options',
          icon: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.surfaceContainerHighest.withValues(alpha: 0.72),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Icon(Symbols.more_horiz, size: 18, color: cs.onSurface),
          ),
          padding: EdgeInsets.zero,
          onSelected: (val) {
            if (val == 'copy') {
              widget.onCopyProfileLink?.call();
            } else if (val == 'block') {
              widget.onToggleBlock?.call();
            } else if (val == 'report') {
              widget.onReportUser?.call();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'copy',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Symbols.link, size: 18),
                title: Text('Copy profile link'),
              ),
            ),
            if (widget.isAuthenticated && widget.blockingEnabled)
              PopupMenuItem(
                value: 'block',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    profile.viewerBlocked ? Symbols.check_circle : Symbols.block,
                    size: 18,
                  ),
                  title: Text(
                    profile.viewerBlocked
                        ? 'Unblock @${profile.username}'
                        : 'Block @${profile.username}',
                  ),
                ),
              ),
            if (widget.isAuthenticated && widget.reportingEnabled)
              PopupMenuItem(
                value: 'report',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Symbols.flag, size: 18),
                  title: Text('Report @${profile.username}'),
                ),
              ),
          ],
        ),
        if (profile.viewerBlocked && widget.blockingEnabled)
          AniButton.tonal(
            key: const Key('profile_unblock_button'),
            size: AniButtonSize.small,
            icon: Symbols.block,
            label: 'Blocked',
            onPressed: widget.onToggleBlock,
          )
        else if (!isRestricted)
          MouseRegion(
            onEnter: (_) => setState(() => _hoveringFollow = true),
            onExit: (_) => setState(() => _hoveringFollow = false),
            child: profile.viewerFollowing
                ? AniButton.outline(
                    key: const Key('profile_follow_button'),
                    size: AniButtonSize.small,
                    icon: _hoveringFollow ? Symbols.person_remove : Symbols.check,
                    label: _hoveringFollow ? 'Unfollow' : 'Following',
                    customColor: _hoveringFollow ? cs.error : null,
                    onPressed: widget.onToggleFollow,
                  )
                : AniButton.primary(
                    key: const Key('profile_follow_button'),
                    size: AniButtonSize.small,
                    icon: Symbols.person_add,
                    label: profile.followsViewer ? 'Follow back' : 'Follow',
                    customColor: accent,
                    onPressed: widget.onToggleFollow,
                  ),
          ),
      ],
    );
  }
}

class _AvatarInitialFallback extends StatelessWidget {
  final String username;
  final Color accent;
  final double fontSize;

  const _AvatarInitialFallback({
    required this.username,
    required this.accent,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: accent.withValues(alpha: 0.18),
      alignment: Alignment.center,
      child: Text(
        username.isNotEmpty ? username[0].toUpperCase() : '?',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: accent,
        ),
      ),
    );
  }
}

class _BannerFallbackGradient extends StatelessWidget {
  final Color accent;

  const _BannerFallbackGradient({required this.accent});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: isDark ? 0.55 : 0.34),
            cs.surfaceContainerHighest,
            accent.withValues(alpha: isDark ? 0.25 : 0.16),
          ],
        ),
      ),
      child: CustomPaint(
        painter: _BannerGridPainter(
          lineColor: (isDark ? Colors.white : accent).withValues(alpha: 0.08),
        ),
      ),
    );
  }
}

class _BannerGridPainter extends CustomPainter {
  final Color lineColor;

  const _BannerGridPainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;
    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BannerGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}
