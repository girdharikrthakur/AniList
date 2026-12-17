import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

enum AniButtonVariant {
  primary,
  tonal,
  glass,
  outline,
  ghost,
  destructive,
}

enum AniButtonSize {
  small,
  medium,
  large,
}

class AniButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final AniButtonVariant variant;
  final AniButtonSize size;
  final bool isLoading;
  final bool isFullWidth;
  final Color? customColor;
  final double? width;

  const AniButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.variant = AniButtonVariant.primary,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  });

  const AniButton.primary({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  }) : variant = AniButtonVariant.primary;

  const AniButton.tonal({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  }) : variant = AniButtonVariant.tonal;

  const AniButton.glass({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  }) : variant = AniButtonVariant.glass;

  const AniButton.outline({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  }) : variant = AniButtonVariant.outline;

  const AniButton.ghost({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  }) : variant = AniButtonVariant.ghost;

  const AniButton.destructive({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.size = AniButtonSize.medium,
    this.isLoading = false,
    this.isFullWidth = false,
    this.customColor,
    this.width,
  }) : variant = AniButtonVariant.destructive;

  @override
  State<AniButton> createState() => _AniButtonState();
}

class _AniButtonState extends State<AniButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final primary = widget.customColor ?? colorScheme.primary;
    final isEnabled = widget.onPressed != null && !widget.isLoading;

    final sp = context.aniSpacing;

    final (double height, double fontSize, double iconSize, EdgeInsets padding, double radius) = switch (widget.size) {
      AniButtonSize.small => (
          sp.controlHeightSm,
          11.5,
          AppDimensions.iconSm,
          EdgeInsets.symmetric(horizontal: sp.controlPadH - 2.0),
          AniSurfaceStyle.buttonRadiusOf(context, compact: true),
        ),
      AniButtonSize.medium => (
          sp.controlHeightMd,
          12.0,
          AppDimensions.iconMd,
          EdgeInsets.symmetric(horizontal: sp.controlPadH),
          AniSurfaceStyle.buttonRadiusOf(context),
        ),
      AniButtonSize.large => (
          sp.controlHeightLg,
          13.5,
          18.0,
          EdgeInsets.symmetric(horizontal: sp.controlPadH + 2.0),
          AniSurfaceStyle.buttonRadiusOf(context, large: true),
        ),
    };

    Color bgColor;
    Color fgColor;
    Border? border;
    List<BoxShadow>? shadows;

    switch (widget.variant) {
      case AniButtonVariant.primary:
        bgColor = isEnabled
            ? (_isHovered ? primary.withValues(alpha: 0.90) : primary)
            : primary.withValues(alpha: 0.40);
        fgColor = widget.customColor != null
            ? (primary.computeLuminance() > 0.45 ? const Color(0xFF0F172A) : const Color(0xFFFFFFFF))
            : colorScheme.onPrimary;
        border = null;
        if (isEnabled && _isHovered) {
          shadows = AppShadows.customGlow(
            context,
            color: primary,
            alpha: 0.35,
            blurRadius: 10,
            offset: const Offset(0, 3),
          );
        }
        break;

      case AniButtonVariant.tonal:
        bgColor = isEnabled
            ? (_isHovered ? primary.withValues(alpha: 0.22) : primary.withValues(alpha: 0.14))
            : primary.withValues(alpha: 0.06);
        fgColor = isDark
            ? primary
            : (primary.computeLuminance() > 0.22
                ? HSLColor.fromColor(primary).withLightness((HSLColor.fromColor(primary).lightness - 0.25).clamp(0.15, 0.42)).toColor()
                : primary);
        border = Border.all(
          color: primary.withValues(alpha: _isHovered ? 0.35 : 0.20),
          width: 1,
        );
        break;

      case AniButtonVariant.glass:
        bgColor = isEnabled
            ? (isDark
                ? (_isHovered ? Colors.white.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.08))
                : (_isHovered ? Colors.black.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.04)))
            : Colors.transparent;
        fgColor = colorScheme.onSurface;
        border = Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: _isHovered ? 0.45 : 0.25),
          width: 1,
        );
        if (isEnabled && _isHovered) {
          shadows = AppShadows.customGlow(
            context,
            color: Colors.black,
            alpha: isDark ? 0.30 : 0.05,
            blurRadius: 8,
            offset: const Offset(0, 2),
          );
        }
        break;

      case AniButtonVariant.outline:
        bgColor = _isHovered ? primary.withValues(alpha: 0.08) : Colors.transparent;
        fgColor = isEnabled
            ? (isDark
                ? primary
                : (primary.computeLuminance() > 0.22
                    ? HSLColor.fromColor(primary).withLightness((HSLColor.fromColor(primary).lightness - 0.25).clamp(0.15, 0.42)).toColor()
                    : primary))
            : colorScheme.onSurface.withValues(alpha: 0.38);
        border = Border.all(
          color: isEnabled
              ? primary.withValues(alpha: _isHovered ? 0.70 : 0.40)
              : colorScheme.outlineVariant.withValues(alpha: 0.25),
          width: 1,
        );
        break;

      case AniButtonVariant.ghost:
        bgColor = _isHovered
            ? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05))
            : Colors.transparent;
        fgColor = isEnabled ? colorScheme.onSurface : colorScheme.onSurface.withValues(alpha: 0.38);
        border = null;
        break;

      case AniButtonVariant.destructive:
        final err = widget.customColor ?? colorScheme.error;
        bgColor = isEnabled
            ? (_isHovered ? err.withValues(alpha: 0.90) : err)
            : err.withValues(alpha: 0.38);
        fgColor = colorScheme.onError;
        border = Border.all(
          color: isEnabled ? err.withValues(alpha: 0.35) : Colors.transparent,
          width: 1,
        );
        if (isEnabled && _isHovered) {
          shadows = AppShadows.customGlow(
            context,
            color: err,
            alpha: 0.30,
            blurRadius: 10,
            offset: const Offset(0, 3),
          );
        }
        break;
    }

    Widget content = Row(
      mainAxisSize: widget.isFullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: iconSize,
            height: iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(fgColor),
            ),
          ),
          const SizedBox(width: 8),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: iconSize, color: fgColor),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: fgColor,
              letterSpacing: 0.1,
            ),
          ),
        ),
        if (widget.trailingIcon != null && !widget.isLoading) ...[
          const SizedBox(width: 6),
          Icon(widget.trailingIcon, size: iconSize, color: fgColor),
        ],
      ],
    );

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: isEnabled,
        onShowHoverHighlight: (hovered) {
          if (isEnabled && mounted) setState(() => _isHovered = hovered);
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onPressed?.call(),
          ),
        },
        child: MouseRegion(
          cursor: isEnabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) {
              if (isEnabled) setState(() => _isPressed = true);
            },
            onTapUp: (_) {
              if (isEnabled) setState(() => _isPressed = false);
            },
            onTapCancel: () {
              if (isEnabled) setState(() => _isPressed = false);
            },
            onTap: isEnabled ? widget.onPressed : null,
            child: AnimatedScale(
              scale: _isPressed ? 0.97 : (_isHovered && isEnabled ? 1.01 : 1.0),
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: height,
                width: widget.width ?? (widget.isFullWidth ? double.infinity : null),
                padding: padding,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(radius),
                  border: border,
                  boxShadow: shadows,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
