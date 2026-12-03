import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_transitions.dart';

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

    if (widget.isSelected) {
      bgColor = primary.withValues(alpha: _isHovered ? 0.28 : 0.20);
      fgColor = isDark
          ? primary
          : (primary.computeLuminance() > 0.22
              ? HSLColor.fromColor(primary).withLightness((HSLColor.fromColor(primary).lightness - 0.25).clamp(0.15, 0.42)).toColor()
              : primary);
      border = Border.all(color: primary.withValues(alpha: 0.55), width: 1);
    } else {
      bgColor = isDark
          ? (_isHovered ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.06))
          : (_isHovered ? colorScheme.surfaceContainerHighest : colorScheme.surfaceContainerHigh);
      fgColor = isDark
          ? colorScheme.onSurface.withValues(alpha: _isHovered ? 1.0 : 0.85)
          : (_isHovered ? colorScheme.onSurface : colorScheme.onSurfaceVariant);
      border = Border.all(
        color: isDark
            ? colorScheme.outlineVariant.withValues(alpha: _isHovered ? 0.45 : 0.22)
            : (_isHovered
                ? colorScheme.outlineVariant
                : colorScheme.outlineVariant.withValues(alpha: 0.65)),
        width: 1,
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () {
          if (widget.onTap != null) {
            widget.onTap!();
          } else if (widget.onSelected != null) {
            widget.onSelected!(!widget.isSelected);
          }
        },
        child: AnimatedContainer(
          duration: AppMotion.selectionDuration,
          curve: AppMotion.enterCurve,
          constraints: BoxConstraints(minHeight: widget.height),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: border,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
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
                child: AnimatedDefaultTextStyle(
                  duration: AppMotion.selectionDuration,
                  curve: AppMotion.enterCurve,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: widget.isSelected ? FontWeight.bold : FontWeight.w500,
                    color: fgColor,
                    letterSpacing: 0.1,
                  ),
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (widget.count != null) ...[
                const SizedBox(width: 6),
                AnimatedContainer(
                  duration: AppMotion.selectionDuration,
                  curve: AppMotion.enterCurve,
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: widget.isSelected
                        ? primary.withValues(alpha: 0.25)
                        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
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
      ),
    );
  }
}
