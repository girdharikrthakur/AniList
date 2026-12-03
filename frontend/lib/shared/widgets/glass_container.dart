import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';

/// Explicit surface hierarchy for glassmorphism so parent containers own the main
/// glass effect while nested containers stay crisp, lightweight, and never double-blur.
enum GlassSurfaceTier {
  /// Main glass cards, sections, and content containers.
  primary,

  /// Reduced subtle glass for secondary tiles or inner standalone badges.
  secondary,

  /// Nested inner panels/tables/charts inside another glass surface: no blur, no shadow.
  nested,

  /// Independent floating surfaces (dialogs, bottom sheets, dropdowns, notifications).
  overlay,
}

/// Propagates whether an ancestor already owns a primary/overlay glass surface so
/// child containers automatically avoid redundant nested blur & stacked shadows.
class GlassSurfaceScope extends InheritedWidget {
  final bool insideGlassSurface;

  const GlassSurfaceScope({
    super.key,
    required this.insideGlassSurface,
    required super.child,
  });

  static bool isInsideGlass(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<GlassSurfaceScope>()?.insideGlassSurface ??
        false;
  }

  @override
  bool updateShouldNotify(GlassSurfaceScope oldWidget) =>
      oldWidget.insideGlassSurface != insideGlassSurface;
}

class AppShadows {
  /// Restrained soft shadow for primary glass surfaces (lightweight depth without heaviness).
  static List<BoxShadow> elevation1(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.22),
          blurRadius: 14,
          spreadRadius: -3,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.10),
          blurRadius: 5,
          spreadRadius: -1,
          offset: const Offset(0, 2),
        ),
      ];
    }
    return [
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.042),
        blurRadius: 14,
        spreadRadius: -3,
        offset: const Offset(0, 5),
      ),
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.022),
        blurRadius: 5,
        spreadRadius: -1,
        offset: const Offset(0, 1),
      ),
    ];
  }

  /// Soft elevated shadow for floating overlays, popups, modals, and hovered cards.
  static List<BoxShadow> elevation2(BuildContext context, {Color? accentColor}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = accentColor ?? Theme.of(context).colorScheme.primary;
    if (isDark) {
      return [
        BoxShadow(
          color: primary.withValues(alpha: 0.08),
          blurRadius: 16,
          spreadRadius: -3,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 14,
          spreadRadius: -2,
          offset: const Offset(0, 6),
        ),
      ];
    }
    return [
      BoxShadow(
        color: primary.withValues(alpha: 0.055),
        blurRadius: 16,
        spreadRadius: -3,
        offset: const Offset(0, 6),
      ),
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: 0.05),
        blurRadius: 12,
        spreadRadius: -2,
        offset: const Offset(0, 4),
      ),
    ];
  }

  /// Minimal edge separation shadow for persistent chrome (sidebars, navigation bars).
  static List<BoxShadow> chromeShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: (isDark ? Colors.black : const Color(0xFF0F172A))
            .withValues(alpha: isDark ? 0.14 : 0.03),
        blurRadius: 10,
        spreadRadius: -2,
        offset: const Offset(0, 2),
      ),
    ];
  }
}

/// Centralized glassmorphism design tokens:
/// - Background opacity derived dynamically from [AniSurfaceStyle.transparency]
/// - Smooth dark-to-light gradient progression (darker start -> lighter end)
/// - Restrained border & shadow tokens
/// - Tiered hierarchy ([GlassSurfaceTier])
class AppSurfaces {
  AppSurfaces._();

  static const double defaultBlurSigma = 12.0;
  static const double overlayBlurSigma = 14.0;
  static const Alignment gradientBegin = Alignment.topLeft;
  static const Alignment gradientEnd = Alignment.bottomRight;

  static bool isGlassEnabled(BuildContext context) {
    return AniSurfaceStyle.isGlassEnabled(context);
  }

  static double transparency(BuildContext context) {
    return AniSurfaceStyle.transparency(context);
  }

  /// Resolves background fill alpha for the glass layer only (never text/icon alpha).
  static double backgroundAlpha(
    BuildContext context, {
    GlassSurfaceTier tier = GlassSurfaceTier.primary,
    bool hovered = false,
  }) {
    final glass = isGlassEnabled(context);
    if (!glass) {
      return tier == GlassSurfaceTier.nested ? 0.45 : 1.0;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = transparency(context); // 0.15 (more solid) -> 0.85 (more transparent)

    double base;
    switch (tier) {
      case GlassSurfaceTier.primary:
        base = isDark
            ? (0.96 - t * 0.80).clamp(0.18, 0.90)
            : (0.98 - t * 0.72).clamp(0.24, 0.92);
      case GlassSurfaceTier.secondary:
        base = isDark
            ? (0.86 - t * 0.76).clamp(0.12, 0.82)
            : (0.90 - t * 0.70).clamp(0.18, 0.85);
      case GlassSurfaceTier.nested:
        // Subtle transparent wash so nested items never stack dark/white clouds
        return isDark ? 0.05 : 0.24;
      case GlassSurfaceTier.overlay:
        // Overlays stay slightly firmer for legibility above dense backgrounds
        base = isDark
            ? (0.97 - t * 0.42).clamp(0.56, 0.94)
            : (0.98 - t * 0.36).clamp(0.64, 0.96);
    }

    if (hovered) {
      base = (base + 0.06).clamp(0.16, 0.96);
    }
    return base.toDouble();
  }

  static Color cardFill(
    BuildContext context, {
    bool hovered = false,
    GlassSurfaceTier tier = GlassSurfaceTier.primary,
  }) {
    final cs = Theme.of(context).colorScheme;
    final alpha = backgroundAlpha(context, tier: tier, hovered: hovered);
    return cs.surfaceContainer.withValues(alpha: alpha);
  }

  static Color panelFill(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final alpha = backgroundAlpha(context, tier: GlassSurfaceTier.nested);
    return cs.surfaceContainerHigh.withValues(alpha: alpha);
  }

  /// Smooth dark-to-light gradient: darker at top/starting edge, lighter toward bottom/ending edge,
  /// with soft tonal separation and subtle brand tint.
  static Gradient cardGradient(
    BuildContext context, {
    bool hovered = false,
    Color? accentColor,
    GlassSurfaceTier tier = GlassSurfaceTier.primary,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isMono = AppColors.isMonochromeColorScheme(cs);
    final accent = accentColor ?? cs.primary;
    final baseAlpha = backgroundAlpha(context, tier: tier, hovered: hovered);

    if (tier == GlassSurfaceTier.nested) {
      final start = (isDark ? cs.surfaceContainerLow : cs.surfaceContainerHigh)
          .withValues(alpha: baseAlpha);
      final end = (isDark ? cs.surfaceContainer : cs.surfaceContainerLowest)
          .withValues(alpha: (baseAlpha + 0.03).clamp(0.04, 0.32));
      return LinearGradient(
        begin: gradientBegin,
        end: gradientEnd,
        colors: [start, end],
      );
    }

    if (isDark) {
      final startAlpha = (baseAlpha + 0.03).clamp(0.14, 0.96);
      final midAlpha = baseAlpha;
      final endAlpha = (baseAlpha - 0.03).clamp(0.12, 0.94);

      final darkStartBase = Color.lerp(cs.surfaceContainerLow, cs.surfaceContainer, 0.40)!;
      final lightEndBase = Color.lerp(cs.surfaceContainer, cs.surfaceContainerHigh, 0.45)!;

      final start = (isMono
              ? darkStartBase
              : Color.lerp(darkStartBase, accent, hovered ? 0.035 : 0.018)!)
          .withValues(alpha: startAlpha);
      final mid = (isMono
              ? cs.surfaceContainer
              : Color.lerp(cs.surfaceContainer, accent, hovered ? 0.025 : 0.012)!)
          .withValues(alpha: midAlpha);
      final end = (isMono
              ? lightEndBase
              : Color.lerp(lightEndBase, accent, 0.01)!)
          .withValues(alpha: endAlpha);

      return LinearGradient(
        begin: gradientBegin,
        end: gradientEnd,
        colors: [start, mid, end],
        stops: const [0.0, 0.52, 1.0],
      );
    }

    // Light theme: gentle cool-tinted frosted start (darker) fading cleanly to bright frosted end (lighter).
    final startAlpha = (baseAlpha + 0.03).clamp(0.18, 0.97);
    final midAlpha = baseAlpha;
    final endAlpha = (baseAlpha - 0.02).clamp(0.16, 0.95);

    final startBase = Color.lerp(cs.surfaceContainerHigh, cs.surfaceContainer, 0.55)!;
    final midBase = Color.lerp(cs.surfaceContainer, cs.surfaceContainerLow, 0.35)!;
    final endBase = Color.lerp(cs.surfaceContainer, Colors.white, 0.72)!;

    final start = (isMono
            ? startBase
            : Color.lerp(startBase, accent, hovered ? 0.03 : 0.015)!)
        .withValues(alpha: startAlpha);
    final mid = (isMono
            ? midBase
            : Color.lerp(midBase, accent, 0.01)!)
        .withValues(alpha: midAlpha);
    final end = endBase.withValues(alpha: endAlpha);

    return LinearGradient(
      begin: gradientBegin,
      end: gradientEnd,
      colors: [start, mid, end],
      stops: const [0.0, 0.52, 1.0],
    );
  }

  /// Restrained dark-to-light gradient for nested/secondary inner panels.
  static Gradient panelGradient(
    BuildContext context, {
    Color? accentColor,
  }) {
    return cardGradient(
      context,
      accentColor: accentColor,
      tier: GlassSurfaceTier.nested,
    );
  }

  static Color borderColor(
    BuildContext context, {
    Color? accentColor,
    bool hovered = false,
    GlassSurfaceTier tier = GlassSurfaceTier.primary,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    if (accentColor != null) {
      return accentColor.withValues(alpha: hovered ? 0.38 : 0.22);
    }
    if (!isGlassEnabled(context)) {
      return cs.outlineVariant.withValues(alpha: isDark ? 0.24 : 0.34);
    }
    return switch (tier) {
      GlassSurfaceTier.primary => isDark
          ? Colors.white.withValues(alpha: hovered ? 0.14 : 0.08)
          : cs.outlineVariant.withValues(alpha: hovered ? 0.42 : 0.28),
      GlassSurfaceTier.secondary => isDark
          ? Colors.white.withValues(alpha: hovered ? 0.11 : 0.06)
          : cs.outlineVariant.withValues(alpha: hovered ? 0.34 : 0.22),
      GlassSurfaceTier.nested => isDark
          ? Colors.white.withValues(alpha: 0.06)
          : cs.outlineVariant.withValues(alpha: 0.20),
      GlassSurfaceTier.overlay => isDark
          ? Colors.white.withValues(alpha: 0.12)
          : cs.outlineVariant.withValues(alpha: 0.32),
    };
  }

  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = 18,
    Color? color,
    Color? borderColor,
    bool withShadow = true,
    Gradient? gradient,
    GlassSurfaceTier tier = GlassSurfaceTier.primary,
  }) {
    final effectiveTier =
        (tier == GlassSurfaceTier.primary && GlassSurfaceScope.isInsideGlass(context))
            ? GlassSurfaceTier.nested
            : tier;
    final resolvedBorder =
        borderColor ?? AppSurfaces.borderColor(context, tier: effectiveTier);

    return BoxDecoration(
      color: color,
      gradient: color == null
          ? (gradient ?? cardGradient(context, tier: effectiveTier))
          : null,
      borderRadius: BorderRadius.circular(radius),
      border: resolvedBorder == Colors.transparent
          ? null
          : Border.all(color: resolvedBorder, width: 1),
      boxShadow: (withShadow && effectiveTier != GlassSurfaceTier.nested)
          ? (effectiveTier == GlassSurfaceTier.overlay
              ? AppShadows.elevation2(context)
              : AppShadows.elevation1(context))
          : null,
    );
  }

  static BoxDecoration panelDecoration(
    BuildContext context, {
    double radius = 14,
    Color? color,
    Color? borderColor,
    Gradient? gradient,
  }) {
    final resolvedBorder =
        borderColor ?? AppSurfaces.borderColor(context, tier: GlassSurfaceTier.nested);
    return BoxDecoration(
      color: color,
      gradient: color == null ? (gradient ?? panelGradient(context)) : null,
      borderRadius: BorderRadius.circular(radius),
      border: resolvedBorder == Colors.transparent
          ? null
          : Border.all(color: resolvedBorder, width: 1),
    );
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
  final Gradient? gradient;
  final Border? customBorder;
  final List<BoxShadow>? shadows;
  final Clip clipBehavior;
  final bool enableBlur;
  final GlassSurfaceTier? tier;

  const GlassContainer({
    super.key,
    required this.child,
    this.blur = AppSurfaces.defaultBlurSigma,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius,
    this.tintColor,
    this.gradient,
    this.customBorder,
    this.shadows,
    this.clipBehavior = Clip.antiAlias,
    this.enableBlur = true,
    this.tier,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(18);
    final glassEnabled = AppSurfaces.isGlassEnabled(context);
    final nestedInGlass = GlassSurfaceScope.isInsideGlass(context);

    // Automatically demote nested containers unless explicitly marked as an overlay.
    final effectiveTier = tier ??
        (nestedInGlass ? GlassSurfaceTier.nested : GlassSurfaceTier.primary);

    final allowBlurLayer = effectiveTier == GlassSurfaceTier.primary ||
        effectiveTier == GlassSurfaceTier.overlay;
    final shouldBlur = glassEnabled && enableBlur && blur > 0 && allowBlurLayer;

    final resolvedBorder = customBorder ??
        Border.all(
          color: AppSurfaces.borderColor(context, tier: effectiveTier),
          width: 1,
        );

    final resolvedShadows = shadows ??
        switch (effectiveTier) {
          GlassSurfaceTier.primary => AppShadows.elevation1(context),
          GlassSurfaceTier.overlay => AppShadows.elevation2(context),
          GlassSurfaceTier.secondary || GlassSurfaceTier.nested => const <BoxShadow>[],
        };

    final innerContent = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tintColor,
        gradient: tintColor == null
            ? (gradient ?? AppSurfaces.cardGradient(context, tier: effectiveTier))
            : null,
        borderRadius: radius,
        border: resolvedBorder,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: GlassSurfaceScope(
          insideGlassSurface: true,
          child: child,
        ),
      ),
    );

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: resolvedShadows,
      ),
      child: ClipRRect(
        borderRadius: radius,
        clipBehavior: clipBehavior,
        child: shouldBlur
            ? RepaintBoundary(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: innerContent,
                ),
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
  final GlassSurfaceTier? tier;

  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.borderRadius,
    this.blur = AppSurfaces.defaultBlurSigma,
    this.enableBlur = false,
    this.tier,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = widget.borderRadius ?? BorderRadius.circular(18);
    final glassEnabled = AppSurfaces.isGlassEnabled(context);
    final nestedInGlass = GlassSurfaceScope.isInsideGlass(context);
    final effectiveTier = widget.tier ??
        (nestedInGlass ? GlassSurfaceTier.nested : GlassSurfaceTier.primary);
    final shouldBlur = glassEnabled &&
        widget.enableBlur &&
        widget.blur > 0 &&
        effectiveTier != GlassSurfaceTier.nested;

    final cardContent = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: widget.padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppSurfaces.cardGradient(
          context,
          hovered: _isHovered,
          tier: effectiveTier,
        ),
        borderRadius: radius,
        border: Border.all(
          color: AppSurfaces.borderColor(
            context,
            hovered: _isHovered,
            tier: effectiveTier,
          ),
          width: 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: GlassSurfaceScope(
          insideGlassSurface: true,
          child: widget.child,
        ),
      ),
    );

    final boxShadow = effectiveTier == GlassSurfaceTier.nested
        ? const <BoxShadow>[]
        : (_isHovered
            ? AppShadows.elevation2(context, accentColor: colorScheme.primary)
            : AppShadows.elevation1(context));

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isHovered ? 1.01 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: boxShadow,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: shouldBlur
                  ? RepaintBoundary(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: widget.blur, sigmaY: widget.blur),
                        child: cardContent,
                      ),
                    )
                  : cardContent,
            ),
          ),
        ),
      ),
    );
  }
}
