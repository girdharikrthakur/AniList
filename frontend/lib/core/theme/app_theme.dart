import 'dart:ui' show FontFeature, lerpDouble;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';

/// Immutable table of corner radii derived from a single `cornerStyle`
/// setting (`'sharp' | 'subtle' | 'standard' | 'soft' | 'pill'`).
@immutable
class AniCornerRadii {
  final double card;
  final double panel;
  final double dialog;
  final double sheet;
  final double menu;
  final double input;
  final double chip;
  final double button;
  final double buttonSmall;
  final double buttonLarge;
  final double media;
  final double mediaCompact;
  final double badge;
  final double nav;
  final double navIndicator;
  final double toast;
  final double tooltip;

  const AniCornerRadii({
    required this.card,
    required this.panel,
    required this.dialog,
    required this.sheet,
    required this.menu,
    required this.input,
    required this.chip,
    required this.button,
    required this.buttonSmall,
    required this.buttonLarge,
    required this.media,
    required this.mediaCompact,
    required this.badge,
    required this.nav,
    required this.navIndicator,
    required this.toast,
    required this.tooltip,
  });

  static const AniCornerRadii sharp = AniCornerRadii(
    card: 4.0,
    panel: 3.0,
    dialog: 4.0,
    sheet: 4.0,
    menu: 4.0,
    input: 3.0,
    chip: 3.0,
    button: 3.0,
    buttonSmall: 3.0,
    buttonLarge: 4.0,
    media: 4.0,
    mediaCompact: 2.0,
    badge: 2.0,
    nav: 4.0,
    navIndicator: 4.0,
    toast: 4.0,
    tooltip: 2.0,
  );

  static const AniCornerRadii subtle = AniCornerRadii(
    card: 10.0,
    panel: 8.0,
    dialog: 10.0,
    sheet: 12.0,
    menu: 8.0,
    input: 6.0,
    chip: 6.0,
    button: 6.0,
    buttonSmall: 5.0,
    buttonLarge: 8.0,
    media: 7.0,
    mediaCompact: 4.0,
    badge: 4.0,
    nav: 7.0,
    navIndicator: 8.0,
    toast: 8.0,
    tooltip: 4.0,
  );

  static const AniCornerRadii standard = AniCornerRadii(
    card: 18.0,
    panel: 14.0,
    dialog: 16.0,
    sheet: 20.0,
    menu: 14.0,
    input: AppRadius.input,
    chip: AppRadius.chip,
    button: AppRadius.input,
    buttonSmall: AppRadius.chip,
    buttonLarge: AppRadius.dialog,
    media: 12.0,
    mediaCompact: 8.0,
    badge: 6.0,
    nav: 12.0,
    navIndicator: 16.0,
    toast: 14.0,
    tooltip: 6.0,
  );

  static const AniCornerRadii soft = AniCornerRadii(
    card: 21.0,
    panel: 17.0,
    dialog: 20.0,
    sheet: 24.0,
    menu: 17.0,
    input: 16.0,
    chip: 20.0,
    button: 16.0,
    buttonSmall: 14.0,
    buttonLarge: 20.0,
    media: 16.0,
    mediaCompact: 11.0,
    badge: 10.0,
    nav: 17.0,
    navIndicator: 24.0,
    toast: 20.0,
    tooltip: 10.0,
  );

  static const AniCornerRadii pill = AniCornerRadii(
    card: 24.0,
    panel: 20.0,
    dialog: 24.0,
    sheet: 28.0,
    menu: 20.0,
    input: 22.0,
    chip: 999.0,
    button: 999.0,
    buttonSmall: 999.0,
    buttonLarge: 999.0,
    media: 20.0,
    mediaCompact: 14.0,
    badge: 999.0,
    nav: 22.0,
    navIndicator: 999.0,
    toast: 999.0,
    tooltip: 14.0,
  );

  static AniCornerRadii resolve(String style) => switch (style) {
    'sharp' => sharp,
    'subtle' => subtle,
    'soft' => soft,
    'pill' => pill,
    _ => standard,
  };
}

/// Theme extension carrying global surface, layout density, corner geometry,
/// accessibility, and glassmorphism flags down to [AppSurfaces] and UI widgets.
@immutable
class AniSurfaceStyle extends ThemeExtension<AniSurfaceStyle> {
  final bool glassmorphismEnabled;
  final double glassTransparency;
  final bool highContrastMode;
  final String densityMode; // 'compact' | 'comfortable' | 'spacious'
  final String gridCardSize; // 'compact' | 'default' | 'large'
  final String listCardSize; // 'compact' | 'default' | 'large'
  final String cornerStyle; // 'sharp' | 'subtle' | 'standard' | 'soft' | 'pill'
  final String shadowMode; // 'none' | 'subtle' | 'standard' | 'elevated'
  final String contentWidthMode; // 'contained' | 'full'
  final int fontWeightStep; // 0..3 (+0..+300)
  final bool tabularNumerals;
  final bool reducedMotion;
  final Color? customShadowColor;
  final Color? customBorderColor;
  final Color? customForegroundColor;
  final Color? customBackgroundColor;
  final Color? customTextColor;

  const AniSurfaceStyle({
    this.glassmorphismEnabled = false,
    this.glassTransparency = 0.48,
    this.highContrastMode = false,
    this.densityMode = 'comfortable',
    this.gridCardSize = 'default',
    this.listCardSize = 'default',
    this.cornerStyle = 'standard',
    this.shadowMode = 'standard',
    this.contentWidthMode = 'contained',
    this.fontWeightStep = 0,
    this.tabularNumerals = false,
    this.reducedMotion = false,
    this.customShadowColor,
    this.customBorderColor,
    this.customForegroundColor,
    this.customBackgroundColor,
    this.customTextColor,
  });

  static AniSurfaceStyle? maybeOf(BuildContext context) =>
      Theme.of(context).extension<AniSurfaceStyle>();

  static bool isGlassEnabled(BuildContext context) {
    return maybeOf(context)?.glassmorphismEnabled ?? false;
  }

  static double transparency(BuildContext context) {
    return (maybeOf(context)?.glassTransparency ?? 0.48)
        .clamp(0.15, 0.85)
        .toDouble();
  }

  static bool isHighContrast(BuildContext context) {
    return maybeOf(context)?.highContrastMode ?? false;
  }

  static bool isReducedMotion(BuildContext context) {
    return (maybeOf(context)?.reducedMotion ?? false) ||
        MediaQuery.disableAnimationsOf(context);
  }

  static bool useTabularNumerals(BuildContext context) {
    return maybeOf(context)?.tabularNumerals ?? false;
  }

  static String densityModeOf(BuildContext context) {
    return maybeOf(context)?.densityMode ?? 'comfortable';
  }

  static String gridCardSizeOf(BuildContext context) {
    return maybeOf(context)?.gridCardSize ?? 'default';
  }

  static String listCardSizeOf(BuildContext context) {
    return maybeOf(context)?.listCardSize ?? 'default';
  }

  static String cornerStyleOf(BuildContext context) {
    return maybeOf(context)?.cornerStyle ?? 'standard';
  }

  static String shadowModeOf(BuildContext context) {
    return maybeOf(context)?.shadowMode ?? 'standard';
  }

  static double shadowScaleOf(BuildContext context) {
    return switch (shadowModeOf(context)) {
      'none' => 0.0,
      'subtle' => 0.55,
      'elevated' => 1.55,
      _ => 1.0,
    };
  }

  static Color? customShadowColorOf(BuildContext context) =>
      maybeOf(context)?.customShadowColor;

  static Color? customBorderColorOf(BuildContext context) =>
      maybeOf(context)?.customBorderColor;

  static Color? customForegroundColorOf(BuildContext context) =>
      maybeOf(context)?.customForegroundColor;

  static Color? customBackgroundColorOf(BuildContext context) =>
      maybeOf(context)?.customBackgroundColor;

  static Color? customTextColorOf(BuildContext context) =>
      maybeOf(context)?.customTextColor;

  static int fontWeightStepOf(BuildContext context) {
    return (maybeOf(context)?.fontWeightStep ?? 0).clamp(0, 3);
  }

  static FontWeight shiftFontWeight(FontWeight base, int step) {
    if (step <= 0) return base;
    final currentIndex = FontWeight.values.indexOf(base);
    final nextIndex =
        (currentIndex + step).clamp(0, FontWeight.values.length - 1);
    return FontWeight.values[nextIndex];
  }

  static FontWeight fontWeightOf(BuildContext context, FontWeight base) {
    return shiftFontWeight(base, fontWeightStepOf(context));
  }

  static String contentWidthModeOf(BuildContext context) {
    return maybeOf(context)?.contentWidthMode ?? 'contained';
  }

  static double densityScaleOf(BuildContext context) {
    return switch (densityModeOf(context)) {
      'compact' => 0.82,
      'spacious' => 1.18,
      _ => 1.0,
    };
  }

  static AniDensityTokens spacingOf(BuildContext context) {
    return AniDensityTokens.resolve(densityModeOf(context));
  }

  static AniCornerRadii radiiOf(BuildContext context) {
    return AniCornerRadii.resolve(cornerStyleOf(context));
  }

  static double cardRadiusOf(BuildContext context) => radiiOf(context).card;

  static double panelRadiusOf(BuildContext context) => radiiOf(context).panel;

  static double dialogRadiusOf(BuildContext context) => radiiOf(context).dialog;

  static double sheetRadiusOf(BuildContext context) => radiiOf(context).sheet;

  static double menuRadiusOf(BuildContext context) => radiiOf(context).menu;

  static double inputRadiusOf(BuildContext context) => radiiOf(context).input;

  static double chipRadiusOf(BuildContext context) => radiiOf(context).chip;

  static double buttonRadiusOf(
    BuildContext context, {
    bool compact = false,
    bool large = false,
  }) {
    final r = radiiOf(context);
    if (compact) return r.buttonSmall;
    if (large) return r.buttonLarge;
    return r.button;
  }

  static double mediaRadiusOf(BuildContext context, {bool compact = false}) {
    final r = radiiOf(context);
    return compact ? r.mediaCompact : r.media;
  }

  static double badgeRadiusOf(BuildContext context) => radiiOf(context).badge;

  static double navRadiusOf(BuildContext context) => radiiOf(context).nav;

  static double navIndicatorRadiusOf(BuildContext context) =>
      radiiOf(context).navIndicator;

  static double toastRadiusOf(BuildContext context) => radiiOf(context).toast;

  static double tooltipRadiusOf(BuildContext context) =>
      radiiOf(context).tooltip;

  static double innerRadius(double outerRadius, {double inset = 1.0}) {
    if (outerRadius >= 900.0) return outerRadius;
    return (outerRadius - inset).clamp(0.0, outerRadius);
  }

  static BorderRadius cardBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(cardRadiusOf(context));

  static BorderRadius panelBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(panelRadiusOf(context));

  static BorderRadius dialogBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(dialogRadiusOf(context));

  static BorderRadius sheetBorderRadiusOf(BuildContext context) =>
      BorderRadius.vertical(top: Radius.circular(sheetRadiusOf(context)));

  static BorderRadius menuBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(menuRadiusOf(context));

  static BorderRadius inputBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(inputRadiusOf(context));

  static BorderRadius chipBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(chipRadiusOf(context));

  static BorderRadius buttonBorderRadiusOf(
    BuildContext context, {
    bool compact = false,
    bool large = false,
  }) => BorderRadius.circular(
    buttonRadiusOf(context, compact: compact, large: large),
  );

  static BorderRadius mediaBorderRadiusOf(
    BuildContext context, {
    bool compact = false,
  }) => BorderRadius.circular(mediaRadiusOf(context, compact: compact));

  static BorderRadius badgeBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(badgeRadiusOf(context));

  static BorderRadius navBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(navRadiusOf(context));

  static BorderRadius toastBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(toastRadiusOf(context));

  static BorderRadius tooltipBorderRadiusOf(BuildContext context) =>
      BorderRadius.circular(tooltipRadiusOf(context));

  static double maxContentWidthOf(BuildContext context) {
    return contentWidthModeOf(context) == 'full'
        ? double.infinity
        : AppBreakpoints.maxContentWidth;
  }

  @override
  AniSurfaceStyle copyWith({
    bool? glassmorphismEnabled,
    double? glassTransparency,
    bool? highContrastMode,
    String? densityMode,
    String? gridCardSize,
    String? listCardSize,
    String? cornerStyle,
    String? shadowMode,
    String? contentWidthMode,
    int? fontWeightStep,
    bool? tabularNumerals,
    bool? reducedMotion,
    Color? customShadowColor,
    Color? customBorderColor,
    Color? customForegroundColor,
    Color? customBackgroundColor,
    Color? customTextColor,
  }) {
    return AniSurfaceStyle(
      glassmorphismEnabled: glassmorphismEnabled ?? this.glassmorphismEnabled,
      glassTransparency: glassTransparency ?? this.glassTransparency,
      highContrastMode: highContrastMode ?? this.highContrastMode,
      densityMode: densityMode ?? this.densityMode,
      gridCardSize: gridCardSize ?? this.gridCardSize,
      listCardSize: listCardSize ?? this.listCardSize,
      cornerStyle: cornerStyle ?? this.cornerStyle,
      shadowMode: shadowMode ?? this.shadowMode,
      contentWidthMode: contentWidthMode ?? this.contentWidthMode,
      fontWeightStep: fontWeightStep ?? this.fontWeightStep,
      tabularNumerals: tabularNumerals ?? this.tabularNumerals,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      customShadowColor: customShadowColor ?? this.customShadowColor,
      customBorderColor: customBorderColor ?? this.customBorderColor,
      customForegroundColor:
          customForegroundColor ?? this.customForegroundColor,
      customBackgroundColor:
          customBackgroundColor ?? this.customBackgroundColor,
      customTextColor: customTextColor ?? this.customTextColor,
    );
  }

  @override
  AniSurfaceStyle lerp(ThemeExtension<AniSurfaceStyle>? other, double t) {
    if (other is! AniSurfaceStyle) return this;
    return AniSurfaceStyle(
      glassmorphismEnabled: t < 0.5
          ? glassmorphismEnabled
          : other.glassmorphismEnabled,
      glassTransparency:
          lerpDouble(glassTransparency, other.glassTransparency, t) ??
          glassTransparency,
      highContrastMode: t < 0.5 ? highContrastMode : other.highContrastMode,
      densityMode: t < 0.5 ? densityMode : other.densityMode,
      gridCardSize: t < 0.5 ? gridCardSize : other.gridCardSize,
      listCardSize: t < 0.5 ? listCardSize : other.listCardSize,
      cornerStyle: t < 0.5 ? cornerStyle : other.cornerStyle,
      shadowMode: t < 0.5 ? shadowMode : other.shadowMode,
      contentWidthMode: t < 0.5 ? contentWidthMode : other.contentWidthMode,
      fontWeightStep: t < 0.5 ? fontWeightStep : other.fontWeightStep,
      tabularNumerals: t < 0.5 ? tabularNumerals : other.tabularNumerals,
      reducedMotion: t < 0.5 ? reducedMotion : other.reducedMotion,
      customShadowColor: Color.lerp(customShadowColor, other.customShadowColor, t),
      customBorderColor: Color.lerp(customBorderColor, other.customBorderColor, t),
      customForegroundColor: Color.lerp(
        customForegroundColor,
        other.customForegroundColor,
        t,
      ),
      customBackgroundColor: Color.lerp(
        customBackgroundColor,
        other.customBackgroundColor,
        t,
      ),
      customTextColor: Color.lerp(customTextColor, other.customTextColor, t),
    );
  }
}

class _InstantPageTransitionsBuilder extends PageTransitionsBuilder {
  const _InstantPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

extension AniDensityContext on BuildContext {
  /// Density-aware, alignment-safe spacing and sizing tokens matching the
  /// user's `Compact` / `Comfortable` / `Spacious` preference.
  AniDensityTokens get aniSpacing => AniSurfaceStyle.spacingOf(this);
}

class AppTheme {
  static const PageTransitionsTheme _sharedPageTransitions =
      PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AniPageTransitionsBuilder(),
          TargetPlatform.iOS: AniPageTransitionsBuilder(),
          TargetPlatform.windows: AniPageTransitionsBuilder(),
          TargetPlatform.linux: AniPageTransitionsBuilder(),
          TargetPlatform.macOS: AniPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AniPageTransitionsBuilder(),
        },
      );

  static const PageTransitionsTheme _instantPageTransitions =
      PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _InstantPageTransitionsBuilder(),
          TargetPlatform.iOS: _InstantPageTransitionsBuilder(),
          TargetPlatform.windows: _InstantPageTransitionsBuilder(),
          TargetPlatform.linux: _InstantPageTransitionsBuilder(),
          TargetPlatform.macOS: _InstantPageTransitionsBuilder(),
          TargetPlatform.fuchsia: _InstantPageTransitionsBuilder(),
        },
      );

  static VisualDensity _visualDensityFor(String mode) => switch (mode) {
    'compact' => const VisualDensity(horizontal: -2.0, vertical: -2.0),
    'spacious' => VisualDensity.standard,
    _ => VisualDensity.compact,
  };

  static double _densityScaleFor(String mode) => switch (mode) {
    'compact' => 0.82,
    'spacious' => 1.18,
    _ => 1.0,
  };

  static ThemeData _assembleThemeData({
    required ColorScheme colorScheme,
    required Color bgColor,
    required Color searchBgColor,
    required TextTheme textTheme,
    required ChipThemeData chipTheme,
    required Color unselectedNavColor,
    required Color selectedNavLabelColor,
    required double navIndicatorAlpha,
    required bool highContrast,
    required String densityMode,
    String gridCardSize = 'default',
    String listCardSize = 'default',
    required String cornerStyle,
    required String shadowMode,
    required String contentWidthMode,
    required bool glassmorphismEnabled,
    required double glassTransparency,
    required int fontWeightStep,
    required bool tabularNumerals,
    required bool reducedMotion,
    Color? customShadowColor,
    Color? customBorderColor,
    Color? customForegroundColor,
    Color? customBackgroundColor,
    Color? customTextColor,
  }) {
    final radii = AniCornerRadii.resolve(cornerStyle);
    final densityScale = _densityScaleFor(densityMode);
    final visualDensity = _visualDensityFor(densityMode);
    final shadowScale = switch (shadowMode) {
      'none' => 0.0,
      'subtle' => 0.55,
      'elevated' => 1.55,
      _ => 1.0,
    };
    final effectiveShadowColor = (customShadowColor ?? Colors.black).withValues(
      alpha: shadowScale == 0.0 ? 0.0 : (0.28 * shadowScale).clamp(0.0, 0.7),
    );
    final buttonShape = WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radii.button)),
    );
    final inputBorderSide = BorderSide(
      color: colorScheme.outlineVariant.withValues(
        alpha: highContrast ? 0.85 : 0.45,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      visualDensity: visualDensity,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bgColor,
      canvasColor: bgColor,
      cardColor: colorScheme.surfaceContainer,
      shadowColor: effectiveShadowColor,
      dividerColor: colorScheme.outlineVariant.withValues(
        alpha: highContrast ? 0.85 : 0.42,
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(
          alpha: highContrast ? 0.85 : 0.42,
        ),
      ),
      textTheme: textTheme,
      iconTheme: IconThemeData(size: 20, color: colorScheme.onSurface),
      cardTheme: CardThemeData(
        elevation: shadowScale == 0.0 ? 0 : (1.5 * shadowScale),
        shadowColor: effectiveShadowColor,
        margin: EdgeInsets.zero,
        color: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.card),
          side: highContrast || customBorderColor != null
              ? BorderSide(color: colorScheme.outlineVariant, width: 1.2)
              : BorderSide.none,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.dialog),
          side: highContrast
              ? BorderSide(color: colorScheme.outlineVariant, width: 1.2)
              : BorderSide.none,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radii.sheet),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.menu),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.menu),
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        inputDecorationTheme: InputDecorationTheme(
          isDense: densityMode != 'spacious',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radii.input),
          ),
        ),
        menuStyle: MenuStyle(
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.menu),
            ),
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colorScheme.inverseSurface,
          borderRadius: BorderRadius.circular(radii.tooltip),
        ),
        textStyle: TextStyle(
          fontSize: 11.5,
          color: colorScheme.onInverseSurface,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.toast),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(searchBgColor),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radii.input),
          ),
        ),
        hintStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 12.5,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        dense: densityMode != 'spacious',
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.nav),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpacing.md * densityScale,
          vertical: AppSpacing.xs * densityScale,
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.panel),
        ),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.panel),
        ),
      ),
      chipTheme: chipTheme,
      inputDecorationTheme: InputDecorationTheme(
        isDense: densityMode != 'spacious',
        contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpacing.md * densityScale,
          vertical: 10 * densityScale,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.input),
          borderSide: inputBorderSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.input),
          borderSide: inputBorderSide,
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.input),
          borderSide: BorderSide(
            color: colorScheme.onSurface.withValues(alpha: 0.12),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.input),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.input),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.input),
          borderSide: BorderSide(color: colorScheme.error, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(shape: buttonShape, visualDensity: visualDensity),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(shape: buttonShape, visualDensity: visualDensity),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(shape: buttonShape, visualDensity: visualDensity),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(shape: buttonShape, visualDensity: visualDensity),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.dialog),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.input),
            ),
          ),
          visualDensity: visualDensity,
        ),
        selectedIcon: const SizedBox.shrink(),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            cornerStyle == 'sharp' ? 2.0 : (cornerStyle == 'pill' ? 6.0 : 4.0),
          ),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.dialog),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.dialog),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 58,
        indicatorColor: colorScheme.primary.withValues(
          alpha: navIndicatorAlpha,
        ),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.navIndicator),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(size: 22, color: colorScheme.primary);
          }
          return IconThemeData(size: 22, color: unselectedNavColor);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: AniSurfaceStyle.shiftFontWeight(
              isSelected ? FontWeight.w700 : FontWeight.w500,
              fontWeightStep,
            ),
            letterSpacing: 0.1,
            color: isSelected ? selectedNavLabelColor : unselectedNavColor,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: colorScheme.primary.withValues(
          alpha: navIndicatorAlpha,
        ),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.navIndicator),
        ),
        selectedIconTheme: IconThemeData(size: 22, color: colorScheme.primary),
        unselectedIconTheme: IconThemeData(size: 22, color: unselectedNavColor),
        selectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: AniSurfaceStyle.shiftFontWeight(
            FontWeight.w700,
            fontWeightStep,
          ),
          letterSpacing: 0.1,
          color: selectedNavLabelColor,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: AniSurfaceStyle.shiftFontWeight(
            FontWeight.w500,
            fontWeightStep,
          ),
          letterSpacing: 0.1,
          color: unselectedNavColor,
        ),
      ),
      pageTransitionsTheme: reducedMotion
          ? _instantPageTransitions
          : _sharedPageTransitions,
      extensions: [
        AniSurfaceStyle(
          glassmorphismEnabled: glassmorphismEnabled,
          glassTransparency: glassTransparency,
          highContrastMode: highContrast,
          densityMode: densityMode,
          gridCardSize: gridCardSize,
          listCardSize: listCardSize,
          cornerStyle: cornerStyle,
          shadowMode: shadowMode,
          contentWidthMode: contentWidthMode,
          fontWeightStep: fontWeightStep,
          tabularNumerals: tabularNumerals,
          reducedMotion: reducedMotion,
          customShadowColor: customShadowColor,
          customBorderColor: customBorderColor,
          customForegroundColor: customForegroundColor,
          customBackgroundColor: customBackgroundColor,
          customTextColor: customTextColor,
        ),
      ],
    );
  }

  static Color _contrastForeground(Color bg) {
    return bg.computeLuminance() > 0.44
        ? const Color(0xFF0A0A0A)
        : const Color(0xFFFFFFFF);
  }

  static Color _deriveSecondary(Color primary) {
    final hsl = HSLColor.fromColor(primary);
    return hsl.withHue((hsl.hue + 22) % 360).toColor();
  }

  static const List<String> _multiScriptFallback = [
    'Noto Sans JP',
    'Noto Sans Devanagari',
    'Noto Sans',
    'Hiragino Sans',
    'Yu Gothic UI',
    'Meiryo',
    'Nirmala UI',
    'Roboto',
    'Segoe UI',
    'sans-serif',
  ];

  static TextStyle? _withScriptFallback(
    TextStyle? style, {
    bool tabularNumerals = false,
    int fontWeightStep = 0,
  }) {
    if (style == null) return null;
    final existing = style.fontFamilyFallback;
    final mergedFallback = (existing == null || existing.isEmpty)
        ? _multiScriptFallback
        : [...existing, ..._multiScriptFallback];
    final nextWeight = fontWeightStep > 0
        ? AniSurfaceStyle.shiftFontWeight(
            style.fontWeight ?? FontWeight.w400,
            fontWeightStep,
          )
        : style.fontWeight;
    return style.copyWith(
      fontWeight: nextWeight,
      fontFamilyFallback: mergedFallback,
      fontFeatures: tabularNumerals
          ? const [FontFeature.tabularFigures()]
          : null,
    );
  }

  static TextTheme _applyScriptFallback(
    TextTheme theme, {
    bool tabularNumerals = false,
    int fontWeightStep = 0,
  }) {
    TextStyle? apply(TextStyle? style) => _withScriptFallback(
      style,
      tabularNumerals: tabularNumerals,
      fontWeightStep: fontWeightStep,
    );
    return TextTheme(
      displayLarge: apply(theme.displayLarge),
      displayMedium: apply(theme.displayMedium),
      displaySmall: apply(theme.displaySmall),
      headlineLarge: apply(theme.headlineLarge),
      headlineMedium: apply(theme.headlineMedium),
      headlineSmall: apply(theme.headlineSmall),
      titleLarge: apply(theme.titleLarge),
      titleMedium: apply(theme.titleMedium),
      titleSmall: apply(theme.titleSmall),
      bodyLarge: apply(theme.bodyLarge),
      bodyMedium: apply(theme.bodyMedium),
      bodySmall: apply(theme.bodySmall),
      labelLarge: apply(theme.labelLarge),
      labelMedium: apply(theme.labelMedium),
      labelSmall: apply(theme.labelSmall),
    );
  }

  static TextTheme applyFontFamilyToTextTheme(
    String fontId,
    TextTheme base,
  ) {
    return switch (fontId) {
      'system' => base,
      'outfit' => GoogleFonts.outfitTextTheme(base),
      'poppins' => GoogleFonts.poppinsTextTheme(base),
      'inter' => GoogleFonts.interTextTheme(base),
      'jetbrains_mono' => GoogleFonts.jetBrainsMonoTextTheme(base),
      'plus_jakarta_sans' => GoogleFonts.plusJakartaSansTextTheme(base),
      'dm_sans' => GoogleFonts.dmSansTextTheme(base),
      'manrope' => GoogleFonts.manropeTextTheme(base),
      'space_grotesk' => GoogleFonts.spaceGroteskTextTheme(base),
      'nunito' => GoogleFonts.nunitoTextTheme(base),
      'sora' => GoogleFonts.soraTextTheme(base),
      'rubik' => GoogleFonts.rubikTextTheme(base),
      'figtree' => GoogleFonts.figtreeTextTheme(base),
      'urbanist' => GoogleFonts.urbanistTextTheme(base),
      'noto_sans_jp' => GoogleFonts.notoSansJpTextTheme(base),
      _ => GoogleFonts.googleSansFlexTextTheme(base),
    };
  }

  static TextStyle previewStyleForFont(String fontId, TextStyle base) {
    return switch (fontId) {
      'system' => base,
      'outfit' => GoogleFonts.outfit(textStyle: base),
      'poppins' => GoogleFonts.poppins(textStyle: base),
      'inter' => GoogleFonts.inter(textStyle: base),
      'jetbrains_mono' => GoogleFonts.jetBrainsMono(textStyle: base),
      'plus_jakarta_sans' => GoogleFonts.plusJakartaSans(textStyle: base),
      'dm_sans' => GoogleFonts.dmSans(textStyle: base),
      'manrope' => GoogleFonts.manrope(textStyle: base),
      'space_grotesk' => GoogleFonts.spaceGrotesk(textStyle: base),
      'nunito' => GoogleFonts.nunito(textStyle: base),
      'sora' => GoogleFonts.sora(textStyle: base),
      'rubik' => GoogleFonts.rubik(textStyle: base),
      'figtree' => GoogleFonts.figtree(textStyle: base),
      'urbanist' => GoogleFonts.urbanist(textStyle: base),
      'noto_sans_jp' => GoogleFonts.notoSansJp(textStyle: base),
      _ => GoogleFonts.googleSansFlex(textStyle: base),
    };
  }

  static TextTheme _buildTextTheme(
    TextTheme base, {
    required bool isDark,
    bool isMonochrome = false,
    String fontId = 'google_sans',
    bool tabularNumerals = false,
    int fontWeightStep = 0,
    Color? customTextColor,
    Color? surfaceReferenceColor,
  }) {
    final textColor =
        customTextColor ??
        (isDark
            ? (isMonochrome ? const Color(0xFFF5F5F5) : const Color(0xFFF1F5F9))
            : (isMonochrome
                  ? const Color(0xFF171717)
                  : const Color(0xFF0F172A)));
    final textMuted = customTextColor != null
        ? Color.lerp(
            customTextColor,
            surfaceReferenceColor ??
                (isDark ? const Color(0xFF1E2636) : const Color(0xFFE8EDF5)),
            0.28,
          )!
        : (isDark
              ? (isMonochrome
                    ? const Color(0xFFA3A3A3)
                    : const Color(0xFF94A3B8))
              : (isMonochrome
                    ? const Color(0xFF525252)
                    : const Color(0xFF475569)));

    final customBase = base.copyWith(
      displayLarge: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        letterSpacing: -0.5,
        color: textColor,
      ),
      displayMedium: TextStyle(
        fontSize: 23,
        fontWeight: FontWeight.bold,
        letterSpacing: -0.5,
        color: textColor,
      ),
      displaySmall: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: textColor,
      ),
      headlineLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: textColor,
      ),
      headlineMedium: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: textColor,
      ),
      headlineSmall: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: textColor,
      ),
      titleLarge: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: textColor,
      ),
      titleMedium: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
      titleSmall: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
      bodyLarge: TextStyle(fontSize: 12.5, height: 1.4, color: textColor),
      bodyMedium: TextStyle(fontSize: 11.5, height: 1.4, color: textMuted),
      bodySmall: TextStyle(fontSize: 10, height: 1.3, color: textMuted),
      labelLarge: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
      labelMedium: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
      labelSmall: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w500,
        color: textMuted,
      ),
    );

    final themed = applyFontFamilyToTextTheme(fontId, customBase);
    return _applyScriptFallback(
      themed,
      tabularNumerals: tabularNumerals,
      fontWeightStep: fontWeightStep,
    );
  }

  static ColorScheme _buildMonochromeColorScheme({
    required Brightness brightness,
    required bool isOled,
  }) {
    if (brightness == Brightness.dark) {
      final bgColor = isOled
          ? const Color(0xFF000000)
          : const Color(0xFF070707);
      return ColorScheme.dark(
        primary: const Color(0xFFE5E5E5),
        onPrimary: const Color(0xFF0A0A0A),
        primaryContainer: const Color(0xFF262626),
        onPrimaryContainer: const Color(0xFFF5F5F5),
        secondary: const Color(0xFFA3A3A3),
        onSecondary: const Color(0xFF0F0F0F),
        secondaryContainer: const Color(0xFF1F1F1F),
        onSecondaryContainer: const Color(0xFFE5E5E5),
        tertiary: const Color(0xFF737373),
        onTertiary: const Color(0xFF0A0A0A),
        tertiaryContainer: const Color(0xFF1A1A1A),
        onTertiaryContainer: const Color(0xFFD4D4D4),
        error: const Color(0xFFD4D4D4),
        onError: const Color(0xFF0A0A0A),
        errorContainer: const Color(0xFF262626),
        onErrorContainer: const Color(0xFFF5F5F5),
        surface: bgColor,
        onSurface: const Color(0xFFF8F8F8),
        onSurfaceVariant: const Color(0xFFB8B8B8),
        outline: const Color(0xFF5E5E5E),
        outlineVariant: const Color(0xFF3A3A3A),
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: const Color(0xFF000000),
        surfaceContainerLow: isOled
            ? const Color(0xFF0C0C0C)
            : const Color(0xFF141414),
        surfaceContainer: isOled
            ? const Color(0xFF161616)
            : const Color(0xFF1E1E1E),
        surfaceContainerHigh: isOled
            ? const Color(0xFF202020)
            : const Color(0xFF272727),
        surfaceContainerHighest: isOled
            ? const Color(0xFF2A2A2A)
            : const Color(0xFF303030),
      );
    }

    return const ColorScheme.light(
      primary: Color(0xFF171717),
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFDCDCDC),
      onPrimaryContainer: Color(0xFF111111),
      secondary: Color(0xFF525252),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFE4E4E4),
      onSecondaryContainer: Color(0xFF1E1E1E),
      tertiary: Color(0xFF737373),
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFE8E8E8),
      onTertiaryContainer: Color(0xFF1E1E1E),
      error: Color(0xFF404040),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFE0E0E0),
      onErrorContainer: Color(0xFF171717),
      surface: Color(0xFFFAFAFA),
      onSurface: Color(0xFF0F0F0F),
      onSurfaceVariant: Color(0xFF444444),
      outline: Color(0xFF8C8C8C),
      outlineVariant: Color(0xFFC4C4C4),
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFF2F2F2),
      surfaceContainer: Color(0xFFEAEAEA),
      surfaceContainerHigh: Color(0xFFE0E0E0),
      surfaceContainerHighest: Color(0xFFD5D5D5),
    );
  }

  static ({ColorScheme scheme, Color bgColor, Color cardBgColor})
      _applyCustomColorOverrides({
    required ColorScheme baseScheme,
    required Color baseBgColor,
    required Color baseCardBgColor,
    required bool isDark,
    required bool highContrast,
    Color? customAccentColor,
    Color? customSecondaryColor,
    Color? customBackgroundColor,
    Color? customForegroundColor,
    Color? customTextColor,
    Color? customBorderColor,
  }) {
    final bgColor = customBackgroundColor ?? baseBgColor;
    final cardBgColor = customForegroundColor ?? baseCardBgColor;
    final hasSurfaceOverride =
        customBackgroundColor != null || customForegroundColor != null;

    final lowSurface = hasSurfaceOverride
        ? Color.lerp(bgColor, cardBgColor, 0.56)!
        : baseScheme.surfaceContainerLow;
    final highSurface = hasSurfaceOverride
        ? Color.lerp(
            cardBgColor,
            isDark ? Colors.white : Colors.black,
            0.07,
          )!
        : baseScheme.surfaceContainerHigh;
    final highestSurface = hasSurfaceOverride
        ? Color.lerp(
            cardBgColor,
            isDark ? Colors.white : Colors.black,
            0.13,
          )!
        : baseScheme.surfaceContainerHighest;
    final lowestSurface = customBackgroundColor != null
        ? Color.lerp(
            bgColor,
            isDark ? Colors.black : Colors.white,
            isDark ? 0.36 : 0.45,
          )!
        : baseScheme.surfaceContainerLowest;

    final primary = customAccentColor ?? baseScheme.primary;
    final onPrimary = customAccentColor != null
        ? _contrastForeground(primary)
        : baseScheme.onPrimary;
    final primaryContainer = customAccentColor != null
        ? Color.lerp(cardBgColor, primary, isDark ? 0.28 : 0.22)!
        : baseScheme.primaryContainer;
    final onPrimaryContainer = customAccentColor != null
        ? _contrastForeground(primaryContainer)
        : baseScheme.onPrimaryContainer;

    final secondary =
        customSecondaryColor ??
        (customAccentColor != null
            ? _deriveSecondary(customAccentColor)
            : baseScheme.secondary);
    final onSecondary = customSecondaryColor != null
        ? _contrastForeground(secondary)
        : baseScheme.onSecondary;

    final onSurface = customTextColor ?? baseScheme.onSurface;
    final onSurfaceVariant = customTextColor != null
        ? Color.lerp(customTextColor, cardBgColor, 0.28)!
        : baseScheme.onSurfaceVariant;

    final outline = customBorderColor ?? baseScheme.outline;
    final outlineVariant = customBorderColor != null
        ? customBorderColor.withValues(alpha: highContrast ? 0.90 : 0.55)
        : (hasSurfaceOverride
              ? Color.lerp(
                  cardBgColor,
                  onSurface,
                  highContrast ? 0.50 : 0.26,
                )!
              : baseScheme.outlineVariant);

    return (
      bgColor: bgColor,
      cardBgColor: cardBgColor,
      scheme: baseScheme.copyWith(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: onPrimaryContainer,
        secondary: secondary,
        onSecondary: onSecondary,
        surface: bgColor,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: lowestSurface,
        surfaceContainerLow: lowSurface,
        surfaceContainer: cardBgColor,
        surfaceContainerHigh: highSurface,
        surfaceContainerHighest: highestSurface,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
        outline: outline,
        outlineVariant: outlineVariant,
      ),
    );
  }

  static ThemeData darkTheme({
    Color? primaryColor,
    ThemePreset? preset,
    Color? customAccentColor,
    Color? customSecondaryColor,
    Color? customBackgroundColor,
    Color? customForegroundColor,
    Color? customTextColor,
    Color? customBorderColor,
    Color? customShadowColor,
    bool isOled = false,
    bool highContrast = false,
    String densityMode = 'comfortable',
    String gridCardSize = 'default',
    String listCardSize = 'default',
    String cornerStyle = 'standard',
    String shadowMode = 'standard',
    String contentWidthMode = 'contained',
    String fontId = 'google_sans',
    int fontWeightStep = 0,
    bool glassmorphismEnabled = false,
    double glassTransparency = 0.48,
    bool tabularNumerals = false,
    bool reducedMotion = false,
  }) {
    final hasCustomColors =
        customAccentColor != null ||
        customSecondaryColor != null ||
        customBackgroundColor != null ||
        customForegroundColor != null ||
        customTextColor != null ||
        customBorderColor != null;
    final isMonochrome =
        !hasCustomColors && (preset?.isMonochrome ?? false);
    final seed =
        customAccentColor ??
        preset?.primary ??
        primaryColor ??
        AppColors.primarySeed;
    final secondaryAccent =
        customSecondaryColor ??
        (customAccentColor != null
            ? _deriveSecondary(customAccentColor)
            : preset?.secondary);
    final radii = AniCornerRadii.resolve(cornerStyle);
    final densityScale = _densityScaleFor(densityMode);

    late final Color rawBgColor;
    late final Color rawCardBgColor;
    late final ColorScheme rawColorScheme;

    if (isMonochrome) {
      rawBgColor = isOled ? const Color(0xFF000000) : const Color(0xFF070707);
      rawCardBgColor =
          isOled ? const Color(0xFF161616) : const Color(0xFF1E1E1E);
      final baseMono = _buildMonochromeColorScheme(
        brightness: Brightness.dark,
        isOled: isOled,
      );
      rawColorScheme = highContrast
          ? baseMono.copyWith(
              outline: const Color(0xFFA3A3A3),
              outlineVariant: const Color(0xFF737373),
            )
          : baseMono;
    } else {
      final presetDarkCanvas = preset?.preferredMode == ThemeMode.dark
          ? preset!.canvasColor
          : const Color(0xFF090C12);
      final presetDarkSurface = preset?.preferredMode == ThemeMode.dark
          ? preset!.surfaceColor
          : const Color(0xFF1E2636);

      rawBgColor = isOled ? const Color(0xFF000000) : presetDarkCanvas;
      rawCardBgColor = isOled
          ? Color.lerp(const Color(0xFF000000), presetDarkSurface, 0.72)!
          : presetDarkSurface;
      final lowSurface = Color.lerp(rawBgColor, rawCardBgColor, 0.62)!;
      final highSurface = Color.lerp(
        rawCardBgColor,
        Colors.white,
        isOled ? 0.08 : 0.07,
      )!;
      final highestSurface = Color.lerp(
        rawCardBgColor,
        Colors.white,
        isOled ? 0.14 : 0.12,
      )!;
      final lowestSurface = isOled
          ? const Color(0xFF000000)
          : Color.lerp(rawBgColor, Colors.black, 0.40)!;
      final outlineVar = Color.lerp(
        rawCardBgColor,
        const Color(0xFF94A3B8),
        highContrast ? 0.65 : (isOled ? 0.34 : 0.30),
      )!;

      final baseScheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
      );
      rawColorScheme = baseScheme.copyWith(
        primary: customAccentColor ?? baseScheme.primary,
        secondary: secondaryAccent,
        surface: rawBgColor,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: lowestSurface,
        surfaceContainerLow: lowSurface,
        surfaceContainer: rawCardBgColor,
        surfaceContainerHigh: highSurface,
        surfaceContainerHighest: highestSurface,
        outlineVariant: outlineVar,
        onSurface: highContrast
            ? const Color(0xFFFFFFFF)
            : const Color(0xFFF8FAFC),
        onSurfaceVariant: highContrast
            ? const Color(0xFFE2E8F0)
            : const Color(0xFFB6C2D4),
      );
    }

    final resolved = _applyCustomColorOverrides(
      baseScheme: rawColorScheme,
      baseBgColor: rawBgColor,
      baseCardBgColor: rawCardBgColor,
      isDark: true,
      highContrast: highContrast,
      customAccentColor: customAccentColor,
      customSecondaryColor: customSecondaryColor,
      customBackgroundColor: customBackgroundColor,
      customForegroundColor: customForegroundColor,
      customTextColor: customTextColor,
      customBorderColor: customBorderColor,
    );
    final bgColor = resolved.bgColor;
    final cardBgColor = resolved.cardBgColor;
    final colorScheme = resolved.scheme;
    final searchBgColor = colorScheme.surfaceContainerLow;

    final unselectedNavColor = customTextColor != null
        ? colorScheme.onSurfaceVariant
        : (isMonochrome
              ? const Color(0xFFA3A3A3)
              : const Color(0xFF94A3B8));
    final selectedNavLabelColor = customTextColor ??
        (isMonochrome ? const Color(0xFFF5F5F5) : const Color(0xFFF8FAFC));

    return _assembleThemeData(
      colorScheme: colorScheme,
      bgColor: bgColor,
      searchBgColor: searchBgColor,
      textTheme: _buildTextTheme(
        ThemeData.dark().textTheme,
        isDark: true,
        isMonochrome: isMonochrome,
        fontId: fontId,
        tabularNumerals: tabularNumerals,
        fontWeightStep: fontWeightStep,
        customTextColor: customTextColor,
        surfaceReferenceColor: cardBgColor,
      ),
      chipTheme: ChipThemeData(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.md * densityScale,
          vertical: AppSpacing.xs * densityScale,
        ),
        backgroundColor: colorScheme.surfaceContainerHigh,
        selectedColor: colorScheme.primary.withValues(
          alpha: isMonochrome ? 0.18 : 0.22,
        ),
        secondarySelectedColor: colorScheme.primary.withValues(
          alpha: isMonochrome ? 0.18 : 0.22,
        ),
        checkmarkColor: colorScheme.primary,
        iconTheme: IconThemeData(
          size: AppDimensions.iconSm,
          color: colorScheme.onSurfaceVariant,
        ),
        labelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: AniSurfaceStyle.shiftFontWeight(
            FontWeight.w500,
            fontWeightStep,
          ),
          color: selectedNavLabelColor,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: AniSurfaceStyle.shiftFontWeight(
            FontWeight.bold,
            fontWeightStep,
          ),
          color: colorScheme.primary,
        ),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(
            alpha: highContrast ? 0.85 : (isOled ? 0.45 : 0.25),
          ),
          width: highContrast ? 1.25 : 1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.chip),
        ),
        brightness: Brightness.dark,
      ),
      unselectedNavColor: unselectedNavColor,
      selectedNavLabelColor: selectedNavLabelColor,
      navIndicatorAlpha: isMonochrome ? 0.18 : 0.22,
      highContrast: highContrast,
      densityMode: densityMode,
      gridCardSize: gridCardSize,
      listCardSize: listCardSize,
      cornerStyle: cornerStyle,
      shadowMode: shadowMode,
      contentWidthMode: contentWidthMode,
      glassmorphismEnabled: glassmorphismEnabled,
      glassTransparency: glassTransparency,
      fontWeightStep: fontWeightStep,
      tabularNumerals: tabularNumerals,
      reducedMotion: reducedMotion,
      customShadowColor: customShadowColor,
      customBorderColor: customBorderColor,
      customForegroundColor: customForegroundColor,
      customBackgroundColor: customBackgroundColor,
      customTextColor: customTextColor,
    );
  }

  static ThemeData lightTheme({
    Color? primaryColor,
    ThemePreset? preset,
    Color? customAccentColor,
    Color? customSecondaryColor,
    Color? customBackgroundColor,
    Color? customForegroundColor,
    Color? customTextColor,
    Color? customBorderColor,
    Color? customShadowColor,
    bool highContrast = false,
    String densityMode = 'comfortable',
    String gridCardSize = 'default',
    String listCardSize = 'default',
    String cornerStyle = 'standard',
    String shadowMode = 'standard',
    String contentWidthMode = 'contained',
    String fontId = 'google_sans',
    int fontWeightStep = 0,
    bool glassmorphismEnabled = false,
    double glassTransparency = 0.48,
    bool tabularNumerals = false,
    bool reducedMotion = false,
  }) {
    final hasCustomColors =
        customAccentColor != null ||
        customSecondaryColor != null ||
        customBackgroundColor != null ||
        customForegroundColor != null ||
        customTextColor != null ||
        customBorderColor != null;
    final isMonochrome =
        !hasCustomColors && (preset?.isMonochrome ?? false);
    final seed =
        customAccentColor ??
        preset?.primary ??
        primaryColor ??
        AppColors.primarySeed;
    final secondaryAccent =
        customSecondaryColor ??
        (customAccentColor != null
            ? _deriveSecondary(customAccentColor)
            : preset?.secondary);
    final radii = AniCornerRadii.resolve(cornerStyle);
    final densityScale = _densityScaleFor(densityMode);

    late final Color rawBgColor;
    late final Color rawCardBgColor;
    late final ColorScheme rawColorScheme;
    if (isMonochrome) {
      rawBgColor = const Color(0xFFFAFAFA);
      rawCardBgColor = const Color(0xFFEAEAEA);
      final baseMono = _buildMonochromeColorScheme(
        brightness: Brightness.light,
        isOled: false,
      );
      rawColorScheme = highContrast
          ? baseMono.copyWith(
              outline: const Color(0xFF525252),
              outlineVariant: const Color(0xFF737373),
            )
          : baseMono;
    } else {
      rawBgColor = preset?.preferredMode == ThemeMode.light
          ? preset!.canvasColor
          : const Color(0xFFF7F9FC);
      rawCardBgColor = preset?.preferredMode == ThemeMode.light
          ? preset!.surfaceColor
          : const Color(0xFFE8EDF5);
      final lowSurface = Color.lerp(rawBgColor, rawCardBgColor, 0.72)!;
      final highSurface = Color.lerp(
        rawCardBgColor,
        const Color(0xFF0F172A),
        0.055,
      )!;
      final highestSurface = Color.lerp(
        rawCardBgColor,
        const Color(0xFF0F172A),
        0.095,
      )!;
      final outlineVar = Color.lerp(
        rawCardBgColor,
        const Color(0xFF0F172A),
        highContrast ? 0.50 : 0.24,
      )!;

      final baseScheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.light,
      );
      rawColorScheme = baseScheme.copyWith(
        primary: customAccentColor ?? baseScheme.primary,
        secondary: secondaryAccent,
        surface: rawBgColor,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: lowSurface,
        surfaceContainer: rawCardBgColor,
        surfaceContainerHigh: highSurface,
        surfaceContainerHighest: highestSurface,
        outlineVariant: outlineVar,
        onSurface: highContrast
            ? const Color(0xFF020617)
            : const Color(0xFF090F1D),
        onSurfaceVariant: highContrast
            ? const Color(0xFF1E293B)
            : const Color(0xFF334155),
      );
    }

    final resolved = _applyCustomColorOverrides(
      baseScheme: rawColorScheme,
      baseBgColor: rawBgColor,
      baseCardBgColor: rawCardBgColor,
      isDark: false,
      highContrast: highContrast,
      customAccentColor: customAccentColor,
      customSecondaryColor: customSecondaryColor,
      customBackgroundColor: customBackgroundColor,
      customForegroundColor: customForegroundColor,
      customTextColor: customTextColor,
      customBorderColor: customBorderColor,
    );
    final bgColor = resolved.bgColor;
    final cardBgColor = resolved.cardBgColor;
    final colorScheme = resolved.scheme;

    final unselectedNavColor = customTextColor != null
        ? colorScheme.onSurfaceVariant
        : (isMonochrome
              ? const Color(0xFF525252)
              : const Color(0xFF64748B));

    return _assembleThemeData(
      colorScheme: colorScheme,
      bgColor: bgColor,
      searchBgColor: colorScheme.surfaceContainer,
      textTheme: _buildTextTheme(
        ThemeData.light().textTheme,
        isDark: false,
        isMonochrome: isMonochrome,
        fontId: fontId,
        tabularNumerals: tabularNumerals,
        fontWeightStep: fontWeightStep,
        customTextColor: customTextColor,
        surfaceReferenceColor: cardBgColor,
      ),
      chipTheme: ChipThemeData(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.md * densityScale,
          vertical: AppSpacing.xs * densityScale,
        ),
        backgroundColor: colorScheme.surfaceContainerHigh,
        selectedColor: colorScheme.primary.withValues(alpha: 0.16),
        secondarySelectedColor: colorScheme.primary.withValues(alpha: 0.16),
        checkmarkColor: colorScheme.primary,
        iconTheme: IconThemeData(
          size: AppDimensions.iconSm,
          color: colorScheme.onSurfaceVariant,
        ),
        labelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: AniSurfaceStyle.shiftFontWeight(
            FontWeight.w500,
            fontWeightStep,
          ),
          color: colorScheme.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: AniSurfaceStyle.shiftFontWeight(
            FontWeight.bold,
            fontWeightStep,
          ),
          color: colorScheme.primary.computeLuminance() > 0.22
              ? HSLColor.fromColor(colorScheme.primary)
                    .withLightness(
                      (HSLColor.fromColor(colorScheme.primary).lightness - 0.25)
                          .clamp(0.15, 0.42),
                    )
                    .toColor()
              : colorScheme.primary,
        ),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(
            alpha: highContrast ? 0.9 : 0.65,
          ),
          width: highContrast ? 1.25 : 1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.chip),
        ),
        brightness: Brightness.light,
      ),
      unselectedNavColor: unselectedNavColor,
      selectedNavLabelColor: customTextColor ?? colorScheme.primary,
      navIndicatorAlpha: 0.16,
      highContrast: highContrast,
      densityMode: densityMode,
      gridCardSize: gridCardSize,
      listCardSize: listCardSize,
      cornerStyle: cornerStyle,
      shadowMode: shadowMode,
      contentWidthMode: contentWidthMode,
      glassmorphismEnabled: glassmorphismEnabled,
      glassTransparency: glassTransparency,
      fontWeightStep: fontWeightStep,
      tabularNumerals: tabularNumerals,
      reducedMotion: reducedMotion,
      customShadowColor: customShadowColor,
      customBorderColor: customBorderColor,
      customForegroundColor: customForegroundColor,
      customBackgroundColor: customBackgroundColor,
      customTextColor: customTextColor,
    );
  }
}
