import 'dart:ui';
import 'package:flutter/material.dart';

class AppShadows {
  /// Subtle dual-layer ambient + key light shadow for cards and surfaces
  static List<BoxShadow> elevation1(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: isDark ? Colors.black.withValues(alpha: 0.35) : Colors.black.withValues(alpha: 0.04),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
      BoxShadow(
        color: isDark ? Colors.black.withValues(alpha: 0.20) : Colors.black.withValues(alpha: 0.02),
        blurRadius: 3,
        offset: const Offset(0, 1),
      ),
    ];
  }

  /// Elevated shadow for popups, modals, and hovered items
  static List<BoxShadow> elevation2(BuildContext context, {Color? accentColor}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = accentColor ?? Theme.of(context).colorScheme.primary;
    return [
      BoxShadow(
        color: primary.withValues(alpha: isDark ? 0.20 : 0.12),
        blurRadius: 18,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: isDark ? Colors.black.withValues(alpha: 0.40) : Colors.black.withValues(alpha: 0.06),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double blur;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final Color? tintColor;
  final Border? customBorder;
  final List<BoxShadow>? shadows;
  final Clip clipBehavior;
  final bool enableBlur;

  const GlassContainer({
    super.key,
    required this.child,
    this.blur = 12.0,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius,
    this.tintColor,
    this.customBorder,
    this.shadows,
    this.clipBehavior = Clip.antiAlias,
    this.enableBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? BorderRadius.circular(16);

    final defaultTint = isDark
        ? const Color(0xFF131722).withValues(alpha: 0.65)
        : Colors.white.withValues(alpha: 0.75);

    final defaultBorder = Border.all(
      color: isDark
          ? Colors.white.withValues(alpha: 0.09)
          : const Color(0xFFE2E8F0),
      width: 1.0,
    );

    final innerContent = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tintColor ?? defaultTint,
        borderRadius: radius,
        border: customBorder ?? defaultBorder,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadows ?? AppShadows.elevation1(context),
      ),
      child: ClipRRect(
        borderRadius: radius,
        clipBehavior: clipBehavior,
        child: enableBlur && blur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: innerContent,
              )
            : innerContent,
      ),
    );
  }
}

class GlassCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double blur;
  final bool enableBlur;

  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.borderRadius,
    this.blur = 12.0,
    this.enableBlur = false,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = widget.borderRadius ?? BorderRadius.circular(16);

    final cardContent = Container(
      padding: widget.padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF131722).withValues(
                alpha: _isHovered ? 0.86 : (widget.enableBlur ? 0.65 : 0.78),
              )
            : Colors.white.withValues(
                alpha: _isHovered ? 0.92 : (widget.enableBlur ? 0.75 : 0.86),
              ),
        borderRadius: radius,
        border: Border.all(
          color: _isHovered
              ? colorScheme.primary.withValues(alpha: 0.5)
              : isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
          width: _isHovered ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: widget.child,
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isHovered ? 1.015 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: _isHovered
                  ? AppShadows.elevation2(context, accentColor: colorScheme.primary)
                  : AppShadows.elevation1(context),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: widget.enableBlur && widget.blur > 0
                  ? BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: widget.blur, sigmaY: widget.blur),
                      child: cardContent,
                    )
                  : cardContent,
            ),
          ),
        ),
      ),
    );
  }
}
