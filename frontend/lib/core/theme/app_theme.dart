import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';

/// Theme extension carrying global surface & glassmorphism flags down to
/// [AppSurfaces], [GlassContainer], [GlassCard], and overlay sheets.
@immutable
class AniSurfaceStyle extends ThemeExtension<AniSurfaceStyle> {
  final bool glassmorphismEnabled;
  final double glassTransparency;

  const AniSurfaceStyle({
    this.glassmorphismEnabled = true,
    this.glassTransparency = 0.48,
  });

  static bool isGlassEnabled(BuildContext context) {
    return Theme.of(context).extension<AniSurfaceStyle>()?.glassmorphismEnabled ?? true;
  }

  static double transparency(BuildContext context) {
    return (Theme.of(context).extension<AniSurfaceStyle>()?.glassTransparency ?? 0.48)
        .clamp(0.15, 0.85)
        .toDouble();
  }

  @override
  AniSurfaceStyle copyWith({
    bool? glassmorphismEnabled,
    double? glassTransparency,
  }) {
    return AniSurfaceStyle(
      glassmorphismEnabled: glassmorphismEnabled ?? this.glassmorphismEnabled,
      glassTransparency: glassTransparency ?? this.glassTransparency,
    );
  }

  @override
  AniSurfaceStyle lerp(ThemeExtension<AniSurfaceStyle>? other, double t) {
    if (other is! AniSurfaceStyle) return this;
    return AniSurfaceStyle(
      glassmorphismEnabled: t < 0.5 ? glassmorphismEnabled : other.glassmorphismEnabled,
      glassTransparency:
          lerpDouble(glassTransparency, other.glassTransparency, t) ?? glassTransparency,
    );
  }
}

class AppTheme {
  static const PageTransitionsTheme _sharedPageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: AniPageTransitionsBuilder(),
      TargetPlatform.iOS: AniPageTransitionsBuilder(),
      TargetPlatform.windows: AniPageTransitionsBuilder(),
      TargetPlatform.linux: AniPageTransitionsBuilder(),
      TargetPlatform.macOS: AniPageTransitionsBuilder(),
      TargetPlatform.fuchsia: AniPageTransitionsBuilder(),
    },
  );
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

  static TextStyle? _withScriptFallback(TextStyle? style) {
    if (style == null) return null;
    final existing = style.fontFamilyFallback;
    if (existing == null || existing.isEmpty) {
      return style.copyWith(fontFamilyFallback: _multiScriptFallback);
    }
    return style.copyWith(
      fontFamilyFallback: [...existing, ..._multiScriptFallback],
    );
  }

  static TextTheme _applyScriptFallback(TextTheme theme) {
    return TextTheme(
      displayLarge: _withScriptFallback(theme.displayLarge),
      displayMedium: _withScriptFallback(theme.displayMedium),
      displaySmall: _withScriptFallback(theme.displaySmall),
      headlineLarge: _withScriptFallback(theme.headlineLarge),
      headlineMedium: _withScriptFallback(theme.headlineMedium),
      headlineSmall: _withScriptFallback(theme.headlineSmall),
      titleLarge: _withScriptFallback(theme.titleLarge),
      titleMedium: _withScriptFallback(theme.titleMedium),
      titleSmall: _withScriptFallback(theme.titleSmall),
      bodyLarge: _withScriptFallback(theme.bodyLarge),
      bodyMedium: _withScriptFallback(theme.bodyMedium),
      bodySmall: _withScriptFallback(theme.bodySmall),
      labelLarge: _withScriptFallback(theme.labelLarge),
      labelMedium: _withScriptFallback(theme.labelMedium),
      labelSmall: _withScriptFallback(theme.labelSmall),
    );
  }

  static TextTheme _buildTextTheme(
    TextTheme base, {
    required bool isDark,
    bool isMonochrome = false,
    String fontId = 'google_sans',
  }) {
    final textColor = isDark
        ? (isMonochrome ? const Color(0xFFF5F5F5) : const Color(0xFFF1F5F9))
        : (isMonochrome ? const Color(0xFF171717) : const Color(0xFF0F172A));
    final textMuted = isDark
        ? (isMonochrome ? const Color(0xFFA3A3A3) : const Color(0xFF94A3B8))
        : (isMonochrome ? const Color(0xFF525252) : const Color(0xFF475569));

    final customBase = base.copyWith(
      displayLarge: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: -0.5, color: textColor),
      displayMedium: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, letterSpacing: -0.5, color: textColor),
      displaySmall: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textColor),
      headlineLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: textColor),
      headlineMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
      headlineSmall: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textColor),
      titleLarge: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: textColor),
      titleMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textColor),
      titleSmall: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: textColor),
      bodyLarge: TextStyle(fontSize: 12.5, height: 1.4, color: textColor),
      bodyMedium: TextStyle(fontSize: 11.5, height: 1.4, color: textMuted),
      bodySmall: TextStyle(fontSize: 10, height: 1.3, color: textMuted),
      labelLarge: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: textColor),
      labelMedium: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: textColor),
      labelSmall: TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: textMuted),
    );

    final themed = switch (fontId) {
      'outfit' => GoogleFonts.outfitTextTheme(customBase),
      'poppins' => GoogleFonts.poppinsTextTheme(customBase),
      'inter' => GoogleFonts.interTextTheme(customBase),
      'jetbrains_mono' => GoogleFonts.jetBrainsMonoTextTheme(customBase),
      _ => GoogleFonts.googleSansFlexTextTheme(customBase),
    };
    return _applyScriptFallback(themed);
  }

  static ColorScheme _buildMonochromeColorScheme({
    required Brightness brightness,
    required bool isOled,
  }) {
    if (brightness == Brightness.dark) {
      final bgColor = isOled ? const Color(0xFF000000) : const Color(0xFF070707);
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
        onSurface: const Color(0xFFF5F5F5),
        onSurfaceVariant: const Color(0xFFA3A3A3),
        outline: const Color(0xFF525252),
        outlineVariant: const Color(0xFF333333),
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: const Color(0xFF000000),
        surfaceContainerLow: isOled ? const Color(0xFF0A0A0A) : const Color(0xFF0E0E0E),
        surfaceContainer: isOled ? const Color(0xFF121212) : const Color(0xFF141414),
        surfaceContainerHigh: isOled ? const Color(0xFF1A1A1A) : const Color(0xFF1D1D1D),
        surfaceContainerHighest: isOled ? const Color(0xFF222222) : const Color(0xFF262626),
      );
    }

    return const ColorScheme.light(
      primary: Color(0xFF171717),
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFE5E5E5),
      onPrimaryContainer: Color(0xFF171717),
      secondary: Color(0xFF525252),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFEBEBEB),
      onSecondaryContainer: Color(0xFF262626),
      tertiary: Color(0xFF737373),
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFF0F0F0),
      onTertiaryContainer: Color(0xFF262626),
      error: Color(0xFF404040),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFE5E5E5),
      onErrorContainer: Color(0xFF171717),
      surface: Color(0xFFF7F7F7),
      onSurface: Color(0xFF171717),
      onSurfaceVariant: Color(0xFF525252),
      outline: Color(0xFFA3A3A3),
      outlineVariant: Color(0xFFD4D4D4),
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFFAFAFA),
      surfaceContainer: Color(0xFFFFFFFF),
      surfaceContainerHigh: Color(0xFFF2F2F2),
      surfaceContainerHighest: Color(0xFFE5E5E5),
    );
  }

  static ThemeData darkTheme({
    Color? primaryColor,
    ThemePreset? preset,
    bool isOled = false,
    String fontId = 'google_sans',
    bool glassmorphismEnabled = true,
    double glassTransparency = 0.48,
  }) {
    final isMonochrome = preset?.isMonochrome ?? false;
    final seed = preset?.primary ?? primaryColor ?? AppColors.primarySeed;

    late final Color bgColor;
    late final Color cardBgColor;
    late final Color searchBgColor;
    late final ColorScheme colorScheme;

    if (isMonochrome) {
      bgColor = isOled ? const Color(0xFF000000) : const Color(0xFF070707);
      cardBgColor = isOled ? const Color(0xFF0D0D0D) : const Color(0xFF141414);
      searchBgColor = isOled ? const Color(0xFF101010) : const Color(0xFF161616);
      colorScheme = _buildMonochromeColorScheme(
        brightness: Brightness.dark,
        isOled: isOled,
      );
    } else {
      final presetDarkCanvas =
          preset?.preferredMode == ThemeMode.dark ? preset!.canvasColor : const Color(0xFF0B0E14);
      final presetDarkSurface =
          preset?.preferredMode == ThemeMode.dark ? preset!.surfaceColor : const Color(0xFF131823);

      bgColor = isOled ? const Color(0xFF000000) : presetDarkCanvas;
      cardBgColor = isOled
          ? Color.lerp(const Color(0xFF000000), presetDarkSurface, 0.62)!
          : presetDarkSurface;
      final lowSurface = Color.lerp(bgColor, cardBgColor, 0.50)!;
      final highSurface = Color.lerp(cardBgColor, Colors.white, isOled ? 0.06 : 0.05)!;
      final highestSurface = Color.lerp(cardBgColor, Colors.white, isOled ? 0.11 : 0.095)!;
      final lowestSurface = isOled
          ? const Color(0xFF000000)
          : Color.lerp(bgColor, Colors.black, 0.40)!;
      final outlineVar = Color.lerp(
        cardBgColor,
        const Color(0xFF94A3B8),
        isOled ? 0.28 : 0.24,
      )!;
      searchBgColor = lowSurface;

      final baseScheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
      );
      colorScheme = baseScheme.copyWith(
        secondary: preset?.secondary,
        surface: bgColor,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: lowestSurface,
        surfaceContainerLow: lowSurface,
        surfaceContainer: cardBgColor,
        surfaceContainerHigh: highSurface,
        surfaceContainerHighest: highestSurface,
        outlineVariant: outlineVar,
        onSurface: const Color(0xFFF1F5F9),
        onSurfaceVariant: const Color(0xFF94A3B8),
      );
    }

    final unselectedNavColor =
        isMonochrome ? const Color(0xFFA3A3A3) : const Color(0xFF94A3B8);
    final selectedNavLabelColor =
        isMonochrome ? const Color(0xFFF5F5F5) : const Color(0xFFF8FAFC);

    return ThemeData(
      useMaterial3: true,
      visualDensity: VisualDensity.compact,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bgColor,
      textTheme: _buildTextTheme(
        ThemeData.dark().textTheme,
        isDark: true,
        isMonochrome: isMonochrome,
        fontId: fontId,
      ),
      iconTheme: IconThemeData(size: 20, color: colorScheme.onSurface),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide.none,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide.none,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(searchBgColor),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
        hintStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 12.5,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        dense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      ),
      chipTheme: ChipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        backgroundColor: colorScheme.surfaceContainerHigh,
        selectedColor: colorScheme.primary.withValues(alpha: isMonochrome ? 0.18 : 0.22),
        secondarySelectedColor: colorScheme.primary.withValues(alpha: isMonochrome ? 0.18 : 0.22),
        checkmarkColor: colorScheme.primary,
        iconTheme: IconThemeData(
          size: AppDimensions.iconSm,
          color: colorScheme.onSurfaceVariant,
        ),
        labelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: selectedNavLabelColor,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: colorScheme.primary,
        ),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: isOled ? 0.45 : 0.25),
          width: 1,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
        brightness: Brightness.dark,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          visualDensity: VisualDensity.compact,
        ),
        selectedIcon: const SizedBox.shrink(),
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
        indicatorColor: colorScheme.primary.withValues(alpha: 0.22),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(
              size: 22,
              color: colorScheme.primary,
            );
          }
          return IconThemeData(
            size: 22,
            color: unselectedNavColor,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.1,
            color: isSelected ? selectedNavLabelColor : unselectedNavColor,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: colorScheme.primary.withValues(alpha: isMonochrome ? 0.18 : 0.22),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        selectedIconTheme: IconThemeData(
          size: 22,
          color: colorScheme.primary,
        ),
        unselectedIconTheme: IconThemeData(
          size: 22,
          color: unselectedNavColor,
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: selectedNavLabelColor,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
          color: unselectedNavColor,
        ),
      ),
      pageTransitionsTheme: _sharedPageTransitions,
      extensions: [
        AniSurfaceStyle(
          glassmorphismEnabled: glassmorphismEnabled,
          glassTransparency: glassTransparency,
        ),
      ],
    );
  }

  static ThemeData lightTheme({
    Color? primaryColor,
    ThemePreset? preset,
    String fontId = 'google_sans',
    bool glassmorphismEnabled = true,
    double glassTransparency = 0.48,
  }) {
    final isMonochrome = preset?.isMonochrome ?? false;
    final seed = preset?.primary ?? primaryColor ?? AppColors.primarySeed;

    late final Color bgColor;
    late final Color cardBgColor;
    late final ColorScheme colorScheme;
    if (isMonochrome) {
      bgColor = const Color(0xFFF7F7F7);
      cardBgColor = const Color(0xFFFFFFFF);
      colorScheme = _buildMonochromeColorScheme(
        brightness: Brightness.light,
        isOled: false,
      );
    } else {
      bgColor = preset?.preferredMode == ThemeMode.light
          ? preset!.canvasColor
          : const Color(0xFFF1F4F7);
      cardBgColor = preset?.preferredMode == ThemeMode.light
          ? preset!.surfaceColor
          : const Color(0xFFFFFFFF);
      final lowSurface = Color.lerp(bgColor, cardBgColor, 0.72)!;
      final highSurface = Color.lerp(bgColor, const Color(0xFF0F172A), 0.045)!;
      final highestSurface = Color.lerp(bgColor, const Color(0xFF0F172A), 0.085)!;
      final outlineVar = Color.lerp(bgColor, const Color(0xFF0F172A), 0.18)!;

      final baseScheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.light,
      );
      colorScheme = baseScheme.copyWith(
        secondary: preset?.secondary,
        surface: bgColor,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: lowSurface,
        surfaceContainer: cardBgColor,
        surfaceContainerHigh: highSurface,
        surfaceContainerHighest: highestSurface,
        outlineVariant: outlineVar,
        onSurface: const Color(0xFF0F172A),
        onSurfaceVariant: const Color(0xFF475569),
      );
    }

    final unselectedNavColor =
        isMonochrome ? const Color(0xFF525252) : const Color(0xFF64748B);

    return ThemeData(
      useMaterial3: true,
      visualDensity: VisualDensity.compact,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bgColor,
      textTheme: _buildTextTheme(
        ThemeData.light().textTheme,
        isDark: false,
        isMonochrome: isMonochrome,
        fontId: fontId,
      ),
      iconTheme: IconThemeData(size: 20, color: colorScheme.onSurface),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide.none,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide.none,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(colorScheme.surfaceContainer),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
        hintStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 12.5,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        dense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      ),
      chipTheme: ChipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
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
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: colorScheme.primary.computeLuminance() > 0.22
              ? HSLColor.fromColor(colorScheme.primary)
                  .withLightness((HSLColor.fromColor(colorScheme.primary).lightness - 0.25).clamp(0.15, 0.42))
                  .toColor()
              : colorScheme.primary,
        ),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.65),
          width: 1,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
        brightness: Brightness.light,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          visualDensity: VisualDensity.compact,
        ),
        selectedIcon: const SizedBox.shrink(),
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
        indicatorColor: colorScheme.primary.withValues(alpha: 0.16),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(
              size: 22,
              color: colorScheme.primary,
            );
          }
          return IconThemeData(
            size: 22,
            color: unselectedNavColor,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.1,
            color: isSelected ? colorScheme.primary : unselectedNavColor,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: colorScheme.primary.withValues(alpha: 0.16),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        selectedIconTheme: IconThemeData(
          size: 22,
          color: colorScheme.primary,
        ),
        unselectedIconTheme: IconThemeData(
          size: 22,
          color: unselectedNavColor,
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: colorScheme.primary,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
          color: unselectedNavColor,
        ),
      ),
      pageTransitionsTheme: _sharedPageTransitions,
      extensions: [
        AniSurfaceStyle(
          glassmorphismEnabled: glassmorphismEnabled,
          glassTransparency: glassTransparency,
        ),
      ],
    );
  }
}
