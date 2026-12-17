import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/scroll_activity_guard.dart';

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
  static bool get isWebPlatform => PlatformGuard.isWeb;

  /// Mobile and Web CanvasKit rasterizers benefit from single-pass shadows and
  /// lower blur sigmas compared with native desktop GPUs.
  static bool get _isLightweightRaster => PlatformGuard.useLightweightShadows;

  static BoxShadow _scaled(
    Color color,
    double alpha,
    double blurRadius,
    double spreadRadius,
    Offset offset,
    double scale,
  ) {
    return BoxShadow(
      color: color.withValues(alpha: (alpha * scale).clamp(0.0, 0.85)),
      blurRadius: (blurRadius * scale).clamp(1.0, 38.0),
      spreadRadius: spreadRadius,
      offset: offset * scale.clamp(0.5, 1.35),
    );
  }

  /// Restrained soft shadow for primary glass surfaces (lightweight depth without heaviness).
  static List<BoxShadow> elevation1(BuildContext context) {
    final scale = AniSurfaceStyle.shadowScaleOf(context);
    if (scale <= 0.0) return const [];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        AniSurfaceStyle.customShadowColorOf(context) ??
        (isDark ? Colors.black : const Color(0xFF0F172A));
    if (_isLightweightRaster) {
      return [
        _scaled(
          baseColor,
          isDark ? 0.22 : 0.045,
          10,
          -2,
          const Offset(0, 4),
          scale,
        ),
      ];
    }
    if (isDark) {
      return [
        _scaled(baseColor, 0.22, 14, -3, const Offset(0, 6), scale),
        _scaled(baseColor, 0.10, 5, -1, const Offset(0, 2), scale),
      ];
    }
    return [
      _scaled(baseColor, 0.042, 14, -3, const Offset(0, 5), scale),
      _scaled(baseColor, 0.022, 5, -1, const Offset(0, 1), scale),
    ];
  }

  /// Soft elevated shadow for floating overlays, popups, modals, and hovered cards.
  static List<BoxShadow> elevation2(BuildContext context, {Color? accentColor}) {
    final scale = AniSurfaceStyle.shadowScaleOf(context);
    if (scale <= 0.0) return const [];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final customShadow = AniSurfaceStyle.customShadowColorOf(context);
    final primary =
        customShadow ?? accentColor ?? Theme.of(context).colorScheme.primary;
    final neutralBase =
        customShadow ?? (isDark ? Colors.black : const Color(0xFF0F172A));
    if (_isLightweightRaster) {
      return [
        _scaled(
          neutralBase,
          isDark ? 0.28 : 0.065,
          12,
          -2,
          const Offset(0, 5),
          scale,
        ),
      ];
    }
    if (isDark) {
      return [
        _scaled(primary, 0.08, 16, -3, const Offset(0, 6), scale),
        _scaled(neutralBase, 0.28, 14, -2, const Offset(0, 6), scale),
      ];
    }
    return [
      _scaled(primary, 0.055, 16, -3, const Offset(0, 6), scale),
      _scaled(neutralBase, 0.05, 12, -2, const Offset(0, 4), scale),
    ];
  }

  /// Minimal edge separation shadow for persistent chrome (sidebars, navigation bars).
  static List<BoxShadow> chromeShadow(BuildContext context) {
    final scale = AniSurfaceStyle.shadowScaleOf(context);
    if (scale <= 0.0) return const [];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        AniSurfaceStyle.customShadowColorOf(context) ??
        (isDark ? Colors.black : const Color(0xFF0F172A));
    return [
      _scaled(
        baseColor,
        isDark ? 0.14 : 0.03,
        10,
        -2,
        const Offset(0, 2),
        scale,
      ),
    ];
  }

  /// Scaled accent/ambient shadow respecting global Shadow Depth & custom shadow tint.
  static List<BoxShadow> customGlow(
    BuildContext context, {
    required Color color,
    double alpha = 0.25,
    double blurRadius = 10,
    double spreadRadius = 0,
    Offset offset = Offset.zero,
  }) {
    final scale = AniSurfaceStyle.shadowScaleOf(context);
    if (scale <= 0.0) return const [];
    final effectiveColor = AniSurfaceStyle.customShadowColorOf(context) ?? color;
    return [
      _scaled(effectiveColor, alpha, blurRadius, spreadRadius, offset, scale),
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

  static const double minBlurSigma = 8.0;
  static const double maxBlurSigma = 12.0;
  static const double defaultBlurSigma = 10.0;
  static const double overlayBlurSigma = 12.0;
  static double get platformOverlayBlurSigma =>
      AppShadows._isLightweightRaster ? minBlurSigma : overlayBlurSigma;

  static final ImageFilter _blurFilter8 = ImageFilter.blur(
    sigmaX: 8.0,
    sigmaY: 8.0,
  );
  static final ImageFilter _blurFilter10 = ImageFilter.blur(
    sigmaX: 10.0,
    sigmaY: 10.0,
  );
  static final ImageFilter _blurFilter12 = ImageFilter.blur(
    sigmaX: 12.0,
    sigmaY: 12.0,
  );

  /// Returns a hoisted static [ImageFilter.blur] capped within `[8.0, 12.0]`.
  static ImageFilter cachedBlurFilter(double sigma) {
    final clamped = sigma.clamp(minBlurSigma, maxBlurSigma).toDouble();
    if (clamped <= 9.0) return _blurFilter8;
    if (clamped <= 11.0) return _blurFilter10;
    return _blurFilter12;
  }

  /// Uses [BackdropFilter.grouped] automatically when nested inside a
  /// [BackdropGroup], reusing hoisted static [ImageFilter] instances.
  static Widget buildBackdropFilter(
    BuildContext context, {
    required double sigma,
    required Widget child,
    bool enabled = true,
  }) {
    final filter = cachedBlurFilter(sigma);
    if (BackdropGroup.of(context) != null) {
      return BackdropFilter.grouped(
        enabled: enabled,
        filter: filter,
        child: child,
      );
    }
    return BackdropFilter(
      enabled: enabled,
      filter: filter,
      child: child,
    );
  }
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
        // Overlays stay firm and crisp so dense background posters/text never bleed through
        base = isDark
            ? (0.98 - t * 0.14).clamp(0.86, 0.98)
            : (0.99 - t * 0.12).clamp(0.89, 0.99);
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
      final startAlpha = (baseAlpha + 0.03).clamp(0.14, 0.99);
      final midAlpha = baseAlpha;
      final endAlpha = (baseAlpha - 0.02).clamp(0.12, 0.97);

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

    // Light theme: gentle cool-tinted frosted start fading cleanly to lighter surfaceContainer.
    final customFg = AniSurfaceStyle.customForegroundColorOf(context);
    final startAlpha = (baseAlpha + 0.03).clamp(0.18, 0.99);
    final midAlpha = baseAlpha;
    final endAlpha = (baseAlpha - 0.02).clamp(0.16, 0.98);

    final startBase = Color.lerp(cs.surfaceContainerHigh, cs.surfaceContainer, 0.55)!;
    final midBase = Color.lerp(cs.surfaceContainer, cs.surfaceContainerLow, 0.35)!;
    final endBase = customFg != null
        ? Color.lerp(cs.surfaceContainer, cs.surfaceContainerLow, 0.25)!
        : Color.lerp(cs.surfaceContainer, Colors.white, 0.72)!;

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
    final highContrast = AniSurfaceStyle.isHighContrast(context);
    final customBorder = AniSurfaceStyle.customBorderColorOf(context);
    if (accentColor != null) {
      return accentColor.withValues(
        alpha: highContrast ? (hovered ? 0.85 : 0.62) : (hovered ? 0.38 : 0.22),
      );
    }
    if (customBorder != null) {
      return switch (tier) {
        GlassSurfaceTier.primary =>
          customBorder.withValues(alpha: hovered ? 0.78 : 0.52),
        GlassSurfaceTier.secondary =>
          customBorder.withValues(alpha: hovered ? 0.65 : 0.42),
        GlassSurfaceTier.nested =>
          customBorder.withValues(alpha: 0.36),
        GlassSurfaceTier.overlay =>
          customBorder.withValues(alpha: 0.68),
      };
    }
    if (highContrast) {
      return switch (tier) {
        GlassSurfaceTier.primary => cs.outline.withValues(alpha: hovered ? 0.95 : 0.72),
        GlassSurfaceTier.secondary => cs.outline.withValues(alpha: hovered ? 0.82 : 0.60),
        GlassSurfaceTier.nested => cs.outlineVariant.withValues(alpha: 0.75),
        GlassSurfaceTier.overlay => cs.outline.withValues(alpha: 0.90),
      };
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
    double? radius,
    Color? color,
    Color? borderColor,
    bool withShadow = true,
    Gradient? gradient,
    GlassSurfaceTier tier = GlassSurfaceTier.primary,
  }) {
    final resolvedRadius = radius ?? AniSurfaceStyle.cardRadiusOf(context);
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
      borderRadius: BorderRadius.circular(resolvedRadius),
      border: resolvedBorder == Colors.transparent
          ? null
          : Border.all(
              color: resolvedBorder,
              width: AniSurfaceStyle.isHighContrast(context) ? 1.25 : 1,
            ),
      boxShadow: (withShadow && effectiveTier != GlassSurfaceTier.nested)
          ? (effectiveTier == GlassSurfaceTier.overlay
              ? AppShadows.elevation2(context)
              : AppShadows.elevation1(context))
          : null,
    );
  }

  static BoxDecoration panelDecoration(
    BuildContext context, {
    double? radius,
    Color? color,
    Color? borderColor,
    Gradient? gradient,
  }) {
    final resolvedRadius = radius ?? AniSurfaceStyle.panelRadiusOf(context);
    final resolvedBorder =
        borderColor ?? AppSurfaces.borderColor(context, tier: GlassSurfaceTier.nested);
    return BoxDecoration(
      color: color,
      gradient: color == null ? (gradient ?? panelGradient(context)) : null,
      borderRadius: BorderRadius.circular(resolvedRadius),
      border: resolvedBorder == Colors.transparent
          ? null
          : Border.all(
              color: resolvedBorder,
              width: AniSurfaceStyle.isHighContrast(context) ? 1.2 : 1,
            ),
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
  final Clip? clipBehavior;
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
    this.clipBehavior,
    this.enableBlur = true,
    this.tier,
  });

  @override
  Widget build(BuildContext context) {
    final radius =
        borderRadius ?? BorderRadius.circular(AniSurfaceStyle.cardRadiusOf(context));
    final glassEnabled = AppSurfaces.isGlassEnabled(context);
    final nestedInGlass = GlassSurfaceScope.isInsideGlass(context);
    final highContrast = AniSurfaceStyle.isHighContrast(context);

    // Automatically demote nested containers unless explicitly marked as an overlay.
    final effectiveTier = tier ??
        (nestedInGlass ? GlassSurfaceTier.nested : GlassSurfaceTier.primary);

    // Keep real-time BackdropFilter strictly on isolated overlay surfaces and
    // non-scrolling standalone primary panels; any card inside a Scrollable
    // uses lightweight faux-glass DecoratedBox.
    final bool mayCheckBlur = glassEnabled &&
        enableBlur &&
        blur > 0 &&
        (effectiveTier == GlassSurfaceTier.overlay ||
            effectiveTier == GlassSurfaceTier.primary);
    bool allowBlurLayer = false;
    if (mayCheckBlur) {
      if (effectiveTier == GlassSurfaceTier.overlay) {
        allowBlurLayer = true;
      } else {
        allowBlurLayer =
            Scrollable.maybeOf(context) == null ||
            PlatformGuard.allowInScrollBackdropBlur;
      }
    }
    final resolvedBlur = allowBlurLayer
        ? PlatformGuard.resolvedBlurSigma(
            blur,
            isOverlayOrChrome: true,
          )
        : 0.0;
    final effectiveBlurActive = allowBlurLayer && resolvedBlur > 0.1;
    final resolvedClip = clipBehavior ??
        PlatformGuard.resolvedBlurClipBehavior(
          hasBackdropBlur: effectiveBlurActive,
        );

    final resolvedBorder = customBorder ??
        Border.all(
          color: AppSurfaces.borderColor(context, tier: effectiveTier),
          width: highContrast ? 1.25 : 1,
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

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: resolvedShadows,
          ),
          child: ClipRRect(
            borderRadius: radius,
            clipBehavior: resolvedClip,
            child: effectiveBlurActive
                ? RepaintBoundary(
                    child: AppSurfaces.buildBackdropFilter(
                      context,
                      sigma: resolvedBlur,
                      child: innerContent,
                    ),
                  )
                : innerContent,
          ),
        ),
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
    final radius = widget.borderRadius ??
        BorderRadius.circular(AniSurfaceStyle.cardRadiusOf(context));
    final glassEnabled = AppSurfaces.isGlassEnabled(context);
    final nestedInGlass = GlassSurfaceScope.isInsideGlass(context);
    final effectiveTier = widget.tier ??
        (nestedInGlass ? GlassSurfaceTier.nested : GlassSurfaceTier.primary);
    // Keep real-time BackdropFilter strictly on isolated overlay cards;
    // primary/secondary/nested cards use lightweight faux-glass DecoratedBox.
    final bool allowCardBlur = glassEnabled &&
        widget.enableBlur &&
        widget.blur > 0 &&
        effectiveTier == GlassSurfaceTier.overlay;
    final resolvedBlur = allowCardBlur
        ? PlatformGuard.resolvedBlurSigma(
            widget.blur,
            isOverlayOrChrome: true,
          )
        : 0.0;
    final effectiveCardBlur = allowCardBlur && resolvedBlur > 0.1;
    final cardClip = PlatformGuard.resolvedBlurClipBehavior(
      hasBackdropBlur: effectiveCardBlur,
    );
    final enableHover = PlatformGuard.enableHoverEffects;
    final effectiveHovered = enableHover && _isHovered;
    final highContrast = AniSurfaceStyle.isHighContrast(context);
    final sp = context.aniSpacing;
    final innerPadding = widget.padding ?? EdgeInsets.all(sp.cardPad);
    final cardDecoration = BoxDecoration(
      gradient: AppSurfaces.cardGradient(
        context,
        hovered: effectiveHovered,
        tier: effectiveTier,
      ),
      borderRadius: radius,
      border: Border.all(
        color: AppSurfaces.borderColor(
          context,
          hovered: effectiveHovered,
          tier: effectiveTier,
        ),
        width: highContrast ? 1.25 : 1,
      ),
    );
    final innerMaterial = Material(
      type: MaterialType.transparency,
      child: GlassSurfaceScope(
        insideGlassSurface: true,
        child: widget.child,
      ),
    );

    final boxShadow = effectiveTier == GlassSurfaceTier.nested ||
            PlatformGuard.useLightweightShadows
        ? const <BoxShadow>[]
        : (effectiveHovered
            ? AppShadows.elevation2(context, accentColor: colorScheme.primary)
            : AppShadows.elevation1(context));

    if (!enableHover) {
      final staticCard = Container(
        padding: innerPadding,
        decoration: cardDecoration,
        child: innerMaterial,
      );
      return GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: boxShadow,
          ),
          child: ClipRRect(
            borderRadius: radius,
            clipBehavior: cardClip,
            child: effectiveCardBlur
                ? RepaintBoundary(
                    child: AppSurfaces.buildBackdropFilter(
                      context,
                      sigma: resolvedBlur,
                      child: staticCard,
                    ),
                  )
                : staticCard,
          ),
        ),
      );
    }

    final cardContent = DecoratedBox(
      decoration: cardDecoration,
      child: Padding(
        padding: innerPadding,
        child: innerMaterial,
      ),
    );

    return MouseRegion(
      onEnter: (_) {
        if (ScrollActivityGuard.isScrolling) return;
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: boxShadow,
          ),
          child: ClipRRect(
            borderRadius: radius,
            clipBehavior: cardClip,
            child: effectiveCardBlur
                ? RepaintBoundary(
                    child: AppSurfaces.buildBackdropFilter(
                      context,
                      sigma: resolvedBlur,
                      child: cardContent,
                    ),
                  )
                : cardContent,
          ),
        ),
      ),
    );
  }
}
