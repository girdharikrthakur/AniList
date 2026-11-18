import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';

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
  static TextTheme _buildTextTheme(TextTheme base, {required bool isDark, String fontId = 'google_sans'}) {
    final textColor = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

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

    return switch (fontId) {
      'outfit' => GoogleFonts.outfitTextTheme(customBase),
      'poppins' => GoogleFonts.poppinsTextTheme(customBase),
      'inter' => GoogleFonts.interTextTheme(customBase),
      'jetbrains_mono' => GoogleFonts.jetBrainsMonoTextTheme(customBase),
      _ => GoogleFonts.googleSansFlexTextTheme(customBase),
    };
  }

  static ThemeData darkTheme({
    Color? primaryColor,
    bool isOled = false,
    String fontId = 'google_sans',
  }) {
    final seed = primaryColor ?? AppColors.primarySeed;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );

    final bgColor = isOled ? const Color(0xFF000000) : const Color(0xFF0B0E14);
    final cardBgColor = isOled ? const Color(0xFF080A0E) : const Color(0xFF131823);
    final searchBgColor = isOled ? const Color(0xFF0D0F15) : const Color(0xFF141924);

    final colorScheme = baseScheme.copyWith(
      surface: bgColor,
      surfaceContainerLowest: isOled ? const Color(0xFF000000) : const Color(0xFF070A0F),
      surfaceContainerLow: isOled ? const Color(0xFF05070B) : const Color(0xFF0E121B),
      surfaceContainer: cardBgColor,
      surfaceContainerHigh: isOled ? const Color(0xFF0F131C) : const Color(0xFF1A202E),
      surfaceContainerHighest: isOled ? const Color(0xFF151A26) : const Color(0xFF222A3B),
      outlineVariant: isOled ? const Color(0xFF242C3D) : const Color(0xFF2D3748),
      onSurface: const Color(0xFFF1F5F9),
      onSurfaceVariant: const Color(0xFF94A3B8),
    );

    return ThemeData(
      useMaterial3: true,
      visualDensity: VisualDensity.compact,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bgColor,
      textTheme: _buildTextTheme(ThemeData.dark().textTheme, isDark: true, fontId: fontId),
      iconTheme: const IconThemeData(size: 20),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: cardBgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: isOled ? 0.35 : 0.25),
            width: 1,
          ),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(searchBgColor),
        side: WidgetStatePropertyAll(
          BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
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
        backgroundColor: isOled ? const Color(0xFF10141D) : const Color(0xFF191F2C),
        selectedColor: colorScheme.primary.withValues(alpha: 0.22),
        secondarySelectedColor: colorScheme.primary.withValues(alpha: 0.22),
        checkmarkColor: colorScheme.primary,
        iconTheme: IconThemeData(
          size: AppDimensions.iconSm,
          color: colorScheme.onSurfaceVariant,
        ),
        labelStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: Color(0xFFF1F5F9),
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: colorScheme.primary,
        ),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: isOled ? 0.35 : 0.25),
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
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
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
          return const IconThemeData(
            size: 22,
            color: Color(0xFF94A3B8),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.1,
            color: isSelected ? const Color(0xFFF8FAFC) : const Color(0xFF94A3B8),
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: colorScheme.primary.withValues(alpha: 0.22),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        selectedIconTheme: IconThemeData(
          size: 22,
          color: colorScheme.primary,
        ),
        unselectedIconTheme: const IconThemeData(
          size: 22,
          color: Color(0xFF94A3B8),
        ),
        selectedLabelTextStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: Color(0xFFF8FAFC),
        ),
        unselectedLabelTextStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
          color: Color(0xFF94A3B8),
        ),
      ),
      pageTransitionsTheme: _sharedPageTransitions,
    );
  }

  static ThemeData lightTheme({
    Color? primaryColor,
    String fontId = 'google_sans',
  }) {
    final seed = primaryColor ?? AppColors.primarySeed;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );

    final colorScheme = baseScheme.copyWith(
      surface: const Color(0xFFF8FAFC),
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFFFFFFF),
      surfaceContainer: const Color(0xFFFFFFFF),
      surfaceContainerHigh: const Color(0xFFF1F5F9),
      surfaceContainerHighest: const Color(0xFFE2E8F0),
      outlineVariant: const Color(0xFFCBD5E1),
    );

    return ThemeData(
      useMaterial3: true,
      visualDensity: VisualDensity.compact,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      textTheme: _buildTextTheme(ThemeData.light().textTheme, isDark: false, fontId: fontId),
      iconTheme: const IconThemeData(size: 20),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(
            color: Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: const WidgetStatePropertyAll(Colors.white),
        side: const WidgetStatePropertyAll(
          BorderSide(
            color: Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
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
        backgroundColor: const Color(0xFFF1F5F9),
        selectedColor: colorScheme.primary.withValues(alpha: 0.16),
        secondarySelectedColor: colorScheme.primary.withValues(alpha: 0.16),
        checkmarkColor: colorScheme.primary,
        iconTheme: IconThemeData(
          size: AppDimensions.iconSm,
          color: colorScheme.onSurfaceVariant,
        ),
        labelStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: Color(0xFF0F172A),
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
        side: const BorderSide(
          color: Color(0xFFE2E8F0),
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
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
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
          return const IconThemeData(
            size: 22,
            color: Color(0xFF64748B),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.1,
            color: isSelected ? colorScheme.primary : const Color(0xFF64748B),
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
        unselectedIconTheme: const IconThemeData(
          size: 22,
          color: Color(0xFF64748B),
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: colorScheme.primary,
        ),
        unselectedLabelTextStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
          color: Color(0xFF64748B),
        ),
      ),
      pageTransitionsTheme: _sharedPageTransitions,
    );
  }
}
