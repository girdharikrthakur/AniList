import 'package:flutter/material.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Floating navigation card shared across the desktop sidebar,
/// desktop settings rail, and mobile settings category list.
class AniNavCard extends StatefulWidget {
  final IconData icon;
  final Widget Function(BuildContext context, Color color, bool selected, double size)? iconBuilder;
  final String title;
  final String? subtitle;
  final String? tooltip;
  final bool isSelected;
  final bool isCollapsed;
  final double height;
  final double? borderRadius;
  final double iconSize;
  final double fontSize;
  final Widget? trailing;
  final int badgeCount;
  final VoidCallback onTap;

  const AniNavCard({
    super.key,
    required this.icon,
    this.iconBuilder,
    required this.title,
    this.subtitle,
    this.tooltip,
    this.isSelected = false,
    this.isCollapsed = false,
    this.height = 44.0,
    this.borderRadius,
    this.iconSize = 19.0,
    this.fontSize = 13.0,
    this.trailing,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  State<AniNavCard> createState() => _AniNavCardState();
}

class _AniNavCardState extends State<AniNavCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isMono = AppColors.isMonochromeColorScheme(cs);
    final isSelected = widget.isSelected;
    final hasSubtitle = widget.subtitle != null && widget.subtitle!.isNotEmpty;

    final Color bgColor;
    final Color borderColor;
    final double borderWidth;
    final List<BoxShadow> shadows;

    if (isSelected) {
      bgColor = isMono
          ? cs.primary.withValues(alpha: isDark ? 0.16 : 0.09)
          : cs.primary.withValues(alpha: isDark ? 0.20 : 0.13);
      borderColor = cs.primary.withValues(alpha: isDark ? 0.88 : 0.92);
      borderWidth = 1.5;
      shadows = AppShadows.customGlow(
        context,
        color: cs.primary,
        alpha: isDark ? 0.16 : 0.10,
        blurRadius: 8,
        spreadRadius: -2,
        offset: const Offset(0, 2),
      );
    } else {
      final baseCard = isDark ? cs.surfaceContainer : cs.surfaceContainerLowest;
      final hoverCard = isDark ? cs.surfaceContainerHigh : cs.surfaceContainerLowest;
      bgColor = _isHovered ? hoverCard : baseCard;
      borderColor = _isHovered
          ? cs.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.55)
          : cs.outlineVariant.withValues(alpha: isDark ? 0.24 : 0.18);
      borderWidth = 1.0;
      shadows = AppShadows.customGlow(
        context,
        color: isDark ? Colors.black : cs.shadow,
        alpha: isDark
            ? (_isHovered ? 0.28 : 0.18)
            : (_isHovered ? 0.07 : 0.04),
        blurRadius: _isHovered ? 10 : 6,
        spreadRadius: -2,
        offset: const Offset(0, 2),
      );
    }

    final Color iconColor;
    final Color titleColor;
    if (isSelected) {
      iconColor = cs.primary;
      titleColor = cs.primary;
    } else if (widget.badgeCount > 0) {
      iconColor = cs.primary;
      titleColor = cs.onSurface;
    } else {
      iconColor = isDark
          ? cs.onSurfaceVariant
          : cs.onSurface.withValues(alpha: 0.72);
      titleColor = cs.onSurface.withValues(alpha: 0.90);
    }

    final radius = BorderRadius.circular(
      widget.borderRadius ?? AniSurfaceStyle.navRadiusOf(context),
    );

    Widget content;
    if (widget.isCollapsed) {
      content = SizedBox(
        height: widget.height,
        child: Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              widget.iconBuilder != null
                  ? widget.iconBuilder!(context, iconColor, isSelected, widget.iconSize)
                  : Icon(
                      widget.icon,
                      size: widget.iconSize,
                      fill: isSelected ? 1 : 0,
                      color: iconColor,
                    ),
              if (widget.badgeCount > 0)
                Positioned(
                  right: -4,
                  top: -3,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: cs.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: bgColor,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    } else {
      final sp = context.aniSpacing;
      final resolvedMinHeight = widget.height == 44.0
          ? sp.navItemHeight
          : (widget.height + (sp.navItemHeight - 42.0)).clamp(30.0, 72.0);
      content = ConstrainedBox(
        constraints: BoxConstraints(minHeight: resolvedMinHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: hasSubtitle ? sp.navPadH + 2.0 : sp.navPadH,
            vertical: hasSubtitle ? sp.navPadV + 2.0 : sp.navPadV,
          ),
          child: Row(
            children: [
              widget.iconBuilder != null
                  ? widget.iconBuilder!(context, iconColor, isSelected, widget.iconSize)
                  : Icon(
                      widget.icon,
                      size: widget.iconSize,
                      fill: isSelected ? 1 : 0,
                      color: iconColor,
                    ),
              SizedBox(width: sp.sm + 2.0),
              Expanded(
                child: hasSubtitle
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: widget.fontSize,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                              color: titleColor,
                              letterSpacing: -0.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        widget.title,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: widget.fontSize,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: titleColor,
                          letterSpacing: -0.1,
                        ),
                      ),
              ),
              if (widget.badgeCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    widget.badgeCount > 99 ? '99+' : '${widget.badgeCount}',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
              if (widget.trailing != null) ...[
                const SizedBox(width: 8),
                widget.trailing!,
              ],
            ],
          ),
        ),
      );
    }

    final card = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: AppMotion.selectionDuration,
        curve: AppMotion.enterCurve,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: radius,
          border: Border.all(color: borderColor, width: borderWidth),
          boxShadow: shadows,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            splashColor: cs.primary.withValues(alpha: 0.10),
            highlightColor: cs.primary.withValues(alpha: 0.06),
            child: content,
          ),
        ),
      ),
    );

    if (widget.isCollapsed && widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 250),
        child: card,
      );
    }

    return card;
  }
}
