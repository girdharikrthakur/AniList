import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Paints a smooth animated dual-arc gradient orbital halo and subtle glow ring
/// around the user's profile avatar on hover or avatar update.
class _AvatarOrbitalHaloPainter extends CustomPainter {
  final double progress;
  final double glowStrength;
  final Color primaryColor;
  final Color secondaryColor;

  const _AvatarOrbitalHaloPainter({
    required this.progress,
    required this.glowStrength,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (glowStrength <= 0.01) return;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) / 2) - 1.5;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final startAngle = progress * math.pi * 2;
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.0
      ..shader = ui.Gradient.sweep(
        center,
        [
          primaryColor.withValues(alpha: 0.0),
          primaryColor.withValues(alpha: 0.92 * glowStrength),
          secondaryColor.withValues(alpha: 0.92 * glowStrength),
          secondaryColor.withValues(alpha: 0.0),
        ],
        const [0.0, 0.32, 0.72, 1.0],
        TileMode.clamp,
        startAngle,
        startAngle + math.pi * 2,
      );

    canvas.drawArc(rect, startAngle, math.pi * 1.15, false, arcPaint);
    canvas.drawArc(
      rect,
      startAngle + math.pi,
      math.pi * 0.65,
      false,
      arcPaint..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _AvatarOrbitalHaloPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.glowStrength != glowStrength ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor;
}

/// Paints a subtle diagonal glass sheen across the profile card on hover or swap.
class _CardSheenPainter extends CustomPainter {
  final double progress;
  final Color tint;

  const _CardSheenPainter({
    required this.progress,
    required this.tint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.001 || progress >= 0.999) return;
    final dx = ui.lerpDouble(-size.width * 0.6, size.width * 1.6, progress)!;
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(dx - 36, 0),
        Offset(dx + 36, size.height),
        [
          tint.withValues(alpha: 0.0),
          tint.withValues(alpha: 0.14),
          tint.withValues(alpha: 0.0),
        ],
        const [0.0, 0.5, 1.0],
      );
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _CardSheenPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.tint != tint;
}

/// Animated profile avatar with orbital halo sweep, morph transition when
/// [avatarUrl] changes, and direct quick-change camera icon trigger.
class AnimatedProfileAvatar extends StatefulWidget {
  final String? avatarUrl;
  final String username;
  final double size;
  final bool isGuest;
  final bool isParentHovered;
  final VoidCallback? onEditAvatar;

  const AnimatedProfileAvatar({
    super.key,
    required this.avatarUrl,
    required this.username,
    this.size = 34,
    this.isGuest = false,
    this.isParentHovered = false,
    this.onEditAvatar,
  });

  @override
  State<AnimatedProfileAvatar> createState() => _AnimatedProfileAvatarState();
}

class _AnimatedProfileAvatarState extends State<AnimatedProfileAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _orbitCtrl;
  late final AnimationController _pulseCtrl;
  bool _isHovered = false;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _orbitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = AniSurfaceStyle.isReducedMotion(context);
    if (_reducedMotion) {
      _orbitCtrl.stop();
      _pulseCtrl.value = 1.0;
    } else if (_pulseCtrl.status == AnimationStatus.dismissed) {
      _pulseCtrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarUrl != widget.avatarUrl && !_reducedMotion) {
      _pulseCtrl.forward(from: 0.0);
    }
    if (oldWidget.isParentHovered != widget.isParentHovered) {
      _syncOrbitAnimation();
    }
  }

  void _syncOrbitAnimation() {
    if (_reducedMotion) {
      _orbitCtrl.stop();
      return;
    }
    final active = _isHovered || widget.isParentHovered;
    if (active) {
      if (!_orbitCtrl.isAnimating) {
        _orbitCtrl.repeat();
      }
    } else {
      if (_orbitCtrl.isAnimating) {
        _orbitCtrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _orbitCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = _isHovered || widget.isParentHovered;
    final outerSize = widget.size + 6;

    return MouseRegion(
      cursor: widget.onEditAvatar != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) {
        if (!_isHovered) {
          setState(() => _isHovered = true);
          _syncOrbitAnimation();
        }
      },
      onExit: (_) {
        if (_isHovered) {
          setState(() => _isHovered = false);
          _syncOrbitAnimation();
        }
      },
      child: Tooltip(
        message: widget.onEditAvatar != null
            ? 'Change profile picture'
            : widget.username,
        child: GestureDetector(
          onTap: widget.onEditAvatar,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: outerSize,
            height: outerSize,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_orbitCtrl, _pulseCtrl]),
                    builder: (context, child) {
                      final pulseWave = !_reducedMotion && _pulseCtrl.isAnimating
                          ? math.sin(_pulseCtrl.value * math.pi)
                          : 0.0;
                      final scale = active
                          ? 1.05
                          : (1.0 + 0.06 * pulseWave);
                      final glowStrength =
                          active ? 1.0 : pulseWave.clamp(0.0, 1.0);

                      return Transform.scale(
                        scale: scale,
                        child: CustomPaint(
                          painter: _AvatarOrbitalHaloPainter(
                            progress: _orbitCtrl.value,
                            glowStrength: glowStrength,
                            primaryColor: cs.primary,
                            secondaryColor: cs.tertiary,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: AnimatedSwitcher(
                      duration: _reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 360),
                      switchInCurve: Curves.easeOutBack,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                          child: child,
                        ),
                      ),
                      child: UserAvatarBadge(
                        key: ValueKey(
                          '${widget.avatarUrl ?? ""}_${widget.username}_${widget.isGuest}',
                        ),
                        avatarUrl: widget.avatarUrl,
                        username: widget.username,
                        size: widget.size,
                        isGuest: widget.isGuest,
                        borderColor: !widget.isGuest
                            ? cs.primary.withValues(alpha: active ? 0.85 : 0.45)
                            : null,
                      ),
                    ),
                  ),
                ),
                if (widget.onEditAvatar != null)
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: AnimatedScale(
                      scale: active ? 1.05 : 0.86,
                      duration: _reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: Container(
                        key: const Key('sidebar_avatar_edit_icon'),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: active ? cs.primary : cs.surfaceContainerHigh,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: cs.surface,
                            width: 1.5,
                          ),
                          boxShadow: AppShadows.customGlow(
                            context,
                            color: Colors.black,
                            alpha: 0.18,
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ),
                        child: Icon(
                          Symbols.photo_camera,
                          size: 9.5,
                          color: active ? cs.onPrimary : cs.onSurfaceVariant,
                        ),
                      ),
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

/// Compact floating sidebar profile tile displaying the persistent username,
/// animated profile avatar with quick picture-change icon, and account dropdown.
class DesktopSidebarProfileCard extends ConsumerStatefulWidget {
  final bool isCollapsed;

  const DesktopSidebarProfileCard({
    super.key,
    required this.isCollapsed,
  });

  @override
  ConsumerState<DesktopSidebarProfileCard> createState() =>
      _DesktopSidebarProfileCardState();
}

class _DesktopSidebarProfileCardState
    extends ConsumerState<DesktopSidebarProfileCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheenCtrl;
  bool _isHovered = false;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _sheenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = AniSurfaceStyle.isReducedMotion(context);
    if (_reducedMotion) {
      _sheenCtrl.stop();
      _sheenCtrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    _sheenCtrl.dispose();
    super.dispose();
  }

  void _triggerSheen() {
    if (_reducedMotion) return;
    _sheenCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final userSummary = ref.watch(
      currentUserProvider.select(
        (u) => (
          avatarUrl: u?.avatarUrl,
          username: u?.username ?? 'Guest',
          isAdmin: u?.isAdmin ?? false,
          isGuest: u == null,
        ),
      ),
    );

    final username = userSummary.username;
    final statusLabel = userSummary.isGuest
        ? 'Sign In'
        : (userSummary.isAdmin ? 'Admin' : 'Profile');

    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered) {
          setState(() => _isHovered = true);
          _triggerSheen();
        }
      },
      onExit: (_) {
        if (_isHovered) {
          setState(() => _isHovered = false);
        }
      },
      child: ShellAccountMenuButton(
        key: const Key('desktop_sidebar_profile_menu'),
        menuOffset: const Offset(0, -140),
        customChild: AnimatedContainer(
          duration: _reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: widget.isCollapsed ? 4 : 8,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: _isHovered
                ? cs.primary.withValues(alpha: isDark ? 0.14 : 0.08)
                : cs.surfaceContainerHighest.withValues(
                    alpha: isDark ? 0.34 : 0.50,
                  ),
            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
            border: Border.all(
              color: _isHovered
                  ? cs.primary.withValues(alpha: 0.38)
                  : cs.outlineVariant.withValues(alpha: 0.22),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              AniSurfaceStyle.innerRadius(AniSurfaceStyle.panelRadiusOf(context)),
            ),
            child: Stack(
              children: [
                if (!_reducedMotion)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _sheenCtrl,
                          builder: (context, _) => CustomPaint(
                            painter: _CardSheenPainter(
                              progress: _sheenCtrl.value,
                              tint: cs.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Row(
                  mainAxisAlignment: widget.isCollapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    AnimatedProfileAvatar(
                      avatarUrl: userSummary.avatarUrl,
                      username: username,
                      size: widget.isCollapsed ? 32 : 30,
                      isGuest: userSummary.isGuest,
                      isParentHovered: _isHovered,
                    ),
                    if (!widget.isCollapsed) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                letterSpacing: -0.2,
                                height: 1.15,
                              ),
                            ),
                            Text(
                              statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: cs.primary,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Symbols.unfold_more,
                        size: 14,
                        color: cs.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
