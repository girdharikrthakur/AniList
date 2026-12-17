import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/router/app_router.dart' show rootNavigatorKey;
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Notification status types supported by the Dynamic Pill notification system.
enum InAppNotificationType {
  success,
  error,
  warning,
  info,
  refreshing,
  custom,
}

/// Placement for the dynamic notification pill.
enum PillPosition {
  top,
  bottom,
}

/// Consolidated dynamic pill-style in-app notification manager.
///
/// Features:
/// - iOS Dynamic Island / capsule glassmorphic geometry
/// - Status-specific pulsing/glow accents
/// - Dedicated spinning refresh state
/// - Swipe-to-dismiss gesture support
/// - Press-and-hold pause timer
/// - Auto-adjusts for mobile notch/cutout and desktop viewports
class InAppNotification {
  static OverlayEntry? _activeEntry;
  static _PillNotificationState? _activeState;

  /// Dismisses any currently visible dynamic pill notification immediately.
  static void dismiss() {
    _activeState?.dismiss();
    _activeEntry?.remove();
    _activeEntry = null;
    _activeState = null;
  }

  /// Displays a dynamic pill notification overlay guaranteed to render
  /// at the top-most z-index above all screens, modals, and dialogs.
  static void show(
    BuildContext? context, {
    required String message,
    String? title,
    InAppNotificationType type = InAppNotificationType.info,
    IconData? customIcon,
    Widget? leading,
    Widget? trailing,
    String? actionLabel,
    VoidCallback? onAction,
    Color? customAccentColor,
    Duration duration = const Duration(milliseconds: 2800),
    PillPosition position = PillPosition.top,
    bool showProgress = true,
    bool enableHaptics = true,
  }) {
    if (enableHaptics) {
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
    }

    OverlayState? overlay;
    if (context != null && context.mounted) {
      try {
        overlay = Overlay.maybeOf(context, rootOverlay: true);
      } catch (_) {}
    }
    overlay ??= rootNavigatorKey.currentState?.overlay;
    if (overlay == null) return;

    dismiss();

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        return _PillNotificationOverlay(
          message: message,
          title: title,
          type: type,
          customIcon: customIcon,
          leading: leading,
          trailing: trailing,
          actionLabel: actionLabel,
          onAction: onAction,
          customAccentColor: customAccentColor,
          duration: duration,
          position: position,
          showProgress: showProgress,
          onDismiss: () {
            if (identical(_activeEntry, entry)) {
              _activeEntry?.remove();
              _activeEntry = null;
              _activeState = null;
            }
          },
          onCreated: (state) {
            _activeState = state;
          },
        );
      },
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }

  /// Specialized shorthand for quick "Refreshing..." notifications.
  static void refreshing(
    BuildContext? context, [
    String message = 'Refreshing...',
  ]) {
    show(
      context,
      message: message,
      type: InAppNotificationType.refreshing,
      duration: const Duration(milliseconds: 2000),
      showProgress: false,
    );
  }

  /// Shorthand for success notifications.
  static void success(
    BuildContext? context,
    String message, {
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    show(
      context,
      message: message,
      title: title,
      type: InAppNotificationType.success,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// Shorthand for error notifications.
  static void error(
    BuildContext? context,
    String message, {
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 3500),
  }) {
    show(
      context,
      message: message,
      title: title,
      type: InAppNotificationType.error,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// Shorthand for warning notifications.
  static void warning(
    BuildContext? context,
    String message, {
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 3000),
  }) {
    show(
      context,
      message: message,
      title: title,
      type: InAppNotificationType.warning,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// Shorthand for informational notifications.
  static void info(
    BuildContext? context,
    String message, {
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    show(
      context,
      message: message,
      title: title,
      type: InAppNotificationType.info,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }
}

class _PillNotificationOverlay extends StatefulWidget {
  final String message;
  final String? title;
  final InAppNotificationType type;
  final IconData? customIcon;
  final Widget? leading;
  final Widget? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? customAccentColor;
  final Duration duration;
  final PillPosition position;
  final bool showProgress;
  final VoidCallback onDismiss;
  final void Function(_PillNotificationState state) onCreated;

  const _PillNotificationOverlay({
    required this.message,
    this.title,
    required this.type,
    this.customIcon,
    this.leading,
    this.trailing,
    this.actionLabel,
    this.onAction,
    this.customAccentColor,
    required this.duration,
    required this.position,
    required this.showProgress,
    required this.onDismiss,
    required this.onCreated,
  });

  @override
  State<_PillNotificationOverlay> createState() => _PillNotificationState();
}

class _PillNotificationState extends State<_PillNotificationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final Animation<double> _scaleAnim;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  Timer? _dismissTimer;
  DateTime? _timerStartTime;
  Duration _remainingDuration = Duration.zero;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    widget.onCreated(this);

    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      reverseDuration: const Duration(milliseconds: 220),
    );

    _scaleAnim = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutBack),
    );

    final isTop = widget.position == PillPosition.top;
    _slideAnim = Tween<Offset>(
      begin: Offset(0, isTop ? -0.4 : 0.4),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic),
    );

    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);

    _remainingDuration = widget.duration;
    _startTimer();
    _animCtrl.forward();
  }

  void _startTimer() {
    if (widget.duration == Duration.zero) return;
    _timerStartTime = DateTime.now();
    _dismissTimer?.cancel();
    _dismissTimer = Timer(_remainingDuration, dismiss);
  }

  void _pauseTimer() {
    if (_timerStartTime != null) {
      final elapsed = DateTime.now().difference(_timerStartTime!);
      _remainingDuration = _remainingDuration - elapsed;
      if (_remainingDuration.isNegative) _remainingDuration = Duration.zero;
    }
    _dismissTimer?.cancel();
  }

  void _resumeTimer() {
    if (_remainingDuration > Duration.zero) {
      _startTimer();
    } else {
      dismiss();
    }
  }

  void dismiss() {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    _dismissTimer?.cancel();
    _animCtrl.reverse().then((_) {
      if (mounted) {
        widget.onDismiss();
      }
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screen = ScreenContext.of(context);

    final (IconData defaultIcon, Color statusColor) = switch (widget.type) {
      InAppNotificationType.success => (
          Symbols.check_circle,
          const Color(0xFF10B981)
        ),
      InAppNotificationType.error => (Symbols.error, colorScheme.error),
      InAppNotificationType.warning => (
          Symbols.warning,
          const Color(0xFFF59E0B)
        ),
      InAppNotificationType.refreshing => (
          Symbols.sync,
          const Color(0xFF06B6D4)
        ),
      InAppNotificationType.info => (Symbols.info, colorScheme.primary),
      InAppNotificationType.custom => (
          Symbols.notifications,
          widget.customAccentColor ?? colorScheme.primary
        ),
    };

    final accent = widget.customAccentColor ?? statusColor;
    final isTop = widget.position == PillPosition.top;

    final topInset = screen.topBarInset + (screen.isShortViewport ? 8 : 12);
    final bottomInset = 20.0 + screen.bottomBarInset + screen.keyboardHeight;

    final maxWidth = screen.isMobile
        ? (screen.width - 32).clamp(200.0, 440.0)
        : 440.0;

    return Positioned(
      left: 16 + screen.leftCutoutInset,
      right: 16 + screen.rightCutoutInset,
      top: isTop ? topInset : null,
      bottom: isTop ? null : bottomInset,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: GestureDetector(
            onVerticalDragUpdate: (details) {
              if (isTop && details.primaryDelta! < -6) {
                dismiss();
              } else if (!isTop && details.primaryDelta! > 6) {
                dismiss();
              }
            },
            onLongPressStart: (_) => _pauseTimer(),
            onLongPressEnd: (_) => _resumeTimer(),
            child: SlideTransition(
              position: _slideAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: Material(
                    type: MaterialType.transparency,
                    child: _buildPill(
                      context: context,
                      theme: theme,
                      colorScheme: colorScheme,
                      isDark: isDark,
                      accent: accent,
                      defaultIcon: defaultIcon,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPill({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required bool isDark,
    required Color accent,
    required IconData defaultIcon,
  }) {
    final hasAction = widget.actionLabel != null && widget.onAction != null;

    final adjustedAccent = isDark
        ? accent
        : (accent.computeLuminance() > 0.25
            ? HSLColor.fromColor(accent)
                .withLightness((HSLColor.fromColor(accent).lightness - 0.22).clamp(0.15, 0.45))
                .toColor()
            : accent);

    final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);

    final toastBorderRadius = AniSurfaceStyle.toastBorderRadiusOf(context);
    final pillBody = Semantics(
      liveRegion: true,
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        gradient: AppSurfaces.cardGradient(
          context,
          tier: GlassSurfaceTier.overlay,
          accentColor: accent,
        ),
        borderRadius: toastBorderRadius,
        border: Border.all(
          color: AppSurfaces.borderColor(
            context,
            tier: GlassSurfaceTier.overlay,
            accentColor: accent,
          ),
          width: 1,
        ),
        boxShadow: AppShadows.elevation2(context, accentColor: accent),
      ),
      child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Leading Icon / Spinner
              if (widget.leading != null)
                widget.leading!
              else if (widget.type == InAppNotificationType.refreshing)
                SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                )
              else
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    widget.customIcon ?? defaultIcon,
                    size: 15,
                    color: adjustedAccent,
                  ),
                ),
              const SizedBox(width: 10),

              // Notification Title and Message
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.title != null && widget.title!.isNotEmpty) ...[
                      Text(
                        widget.title!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: colorScheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                    ],
                    Text(
                      widget.message,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
                        color: colorScheme.onSurface.withValues(
                          alpha: widget.title != null ? 0.8 : 0.95,
                        ),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Action button or Trailing widget
              if (widget.trailing != null) ...[
                const SizedBox(width: 8),
                widget.trailing!,
              ] else if (hasAction) ...[
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: accent.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(
                      borderRadius: AniSurfaceStyle.buttonRadiusOf(context, compact: true) >= 900.0
                          ? BorderRadius.circular(50)
                          : BorderRadius.circular(
                              AniSurfaceStyle.buttonRadiusOf(context, compact: true),
                            ),
                    ),
                  ),
                  onPressed: () {
                    dismiss();
                    widget.onAction!();
                  },
                  child: Text(
                    widget.actionLabel!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: adjustedAccent,
                    ),
                  ),
                ),
              ],

              // Close / Dismiss 'X' Button
              const SizedBox(width: 2),
              IconButton(
                onPressed: dismiss,
                tooltip: 'Dismiss notification',
                icon: Icon(
                  Symbols.close,
                  size: 16,
                  color: colorScheme.onSurface.withValues(alpha: 0.65),
                ),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      );

    final hasBlur = glassEnabled && PlatformGuard.allowModalBackdropBlur;
    return ClipRRect(
      borderRadius: toastBorderRadius,
      clipBehavior: PlatformGuard.resolvedBlurClipBehavior(
        hasBackdropBlur: hasBlur,
      ),
      child: hasBlur
          ? RepaintBoundary(
              child: AppSurfaces.buildBackdropFilter(
                context,
                sigma: AppSurfaces.platformOverlayBlurSigma,
                child: pillBody,
              ),
            )
          : pillBody,
    );
  }
}
