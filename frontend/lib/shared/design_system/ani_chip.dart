import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/scroll_activity_guard.dart';

class AniFilterChip extends StatefulWidget {
  final String label;
  final bool isSelected;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onTap;
  final VoidCallback? onDeleted;
  final IconData? icon;
  final int? count;
  final Color? customColor;
  final double height;
  final bool expand;

  const AniFilterChip({
    super.key,
    required this.label,
    this.isSelected = false,
    this.onSelected,
    this.onTap,
    this.onDeleted,
    this.icon,
    this.count,
    this.customColor,
    this.height = AppDimensions.chipHeight,
    this.expand = false,
  });

  @override
  State<AniFilterChip> createState() => _AniFilterChipState();
}

class _AniFilterChipState extends State<AniFilterChip> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final primary = widget.customColor ?? colorScheme.primary;

    Color bgColor;
    Color fgColor;
    Border border;

    final enableHover = PlatformGuard.enableHoverEffects;
    final effectiveHovered = enableHover && _isHovered;

    if (widget.isSelected) {
      bgColor = primary.withValues(alpha: effectiveHovered ? 0.28 : 0.20);
      fgColor = isDark
          ? primary
          : (primary.computeLuminance() > 0.22
              ? HSLColor.fromColor(primary).withLightness((HSLColor.fromColor(primary).lightness - 0.25).clamp(0.15, 0.42)).toColor()
              : primary);
      border = Border.all(color: primary.withValues(alpha: 0.55), width: 1);
    } else {
      bgColor = isDark
          ? (effectiveHovered ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.06))
          : (effectiveHovered ? colorScheme.surfaceContainerHighest : colorScheme.surfaceContainerHigh);
      fgColor = isDark
          ? colorScheme.onSurface.withValues(alpha: effectiveHovered ? 1.0 : 0.85)
          : (effectiveHovered ? colorScheme.onSurface : colorScheme.onSurfaceVariant);
      border = Border.all(
        color: isDark
            ? colorScheme.outlineVariant.withValues(alpha: effectiveHovered ? 0.45 : 0.22)
            : (effectiveHovered
                ? colorScheme.outlineVariant
                : colorScheme.outlineVariant.withValues(alpha: 0.65)),
        width: 1,
      );
    }

    final sp = context.aniSpacing;
    final effectiveMinHeight = widget.height == AppDimensions.chipHeight
        ? sp.chipHeight
        : (widget.height + (sp.chipHeight - AppDimensions.chipHeight))
            .clamp(22.0, 64.0);
    final chipBody = GestureDetector(
      onTap: () {
        if (widget.onTap != null) {
          widget.onTap!();
        } else if (widget.onSelected != null) {
          widget.onSelected!(!widget.isSelected);
        }
      },
      child: Container(
        width: widget.expand ? double.infinity : null,
        constraints: BoxConstraints(
          minHeight: effectiveMinHeight,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: sp.controlPadH - 1.0,
          vertical: sp.xs,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
          border: border,
        ),
        child: Row(
          mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment:
              widget.expand ? MainAxisAlignment.center : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.icon != null) ...[
              Icon(
                widget.icon,
                size: 13,
                color: fgColor,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                widget.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: widget.isSelected ? FontWeight.bold : FontWeight.w500,
                  color: fgColor,
                  letterSpacing: 0.1,
                ),
              ),
            ),
            if (widget.count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? primary.withValues(alpha: 0.25)
                      : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                ),
                child: Text(
                  '${widget.count}',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: fgColor,
                  ),
                ),
              ),
            ],
            if (widget.onDeleted != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: widget.onDeleted,
                child: Icon(
                  Symbols.close,
                  size: 13,
                  color: fgColor.withValues(alpha: 0.7),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (!enableHover) return chipBody;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (ScrollActivityGuard.isScrolling) return;
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      child: chipBody,
    );
  }
}
