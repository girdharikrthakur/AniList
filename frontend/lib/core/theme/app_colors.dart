import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

class ThemePreset {
  final String id;
  final String name;
  final Color primary;
  final Color secondary;
  final Color canvasColor;
  final Color surfaceColor;
  final ThemeMode preferredMode;
  final bool isMonochrome;
  final IconData icon;

  const ThemePreset({
    required this.id,
    required this.name,
    required this.primary,
    required this.secondary,
    required this.canvasColor,
    required this.surfaceColor,
    required this.preferredMode,
    this.isMonochrome = false,
    required this.icon,
  });
}

class AppColors {
  // Default primary brand seed (Sunset Obsidian)
  static const Color primarySeed = Color(0xFFE85D04);

  // Curated Anime Theme Presets: 3 Dark (including pure Black & Gray monochrome) + 3 Light
  static const List<ThemePreset> themePresets = [
    // 3 Dark Presets
    ThemePreset(
      id: 'amber',
      name: 'Sunset Obsidian',
      primary: Color(0xFFE85D04),
      secondary: Color(0xFFF59E0B),
      canvasColor: Color(0xFF0B0E14),
      surfaceColor: Color(0xFF131823),
      preferredMode: ThemeMode.dark,
      icon: Symbols.wb_sunny,
    ),
    ThemePreset(
      id: 'cyan',
      name: 'Cyberpunk Midnight',
      primary: Color(0xFF06B6D4),
      secondary: Color(0xFF818CF8),
      canvasColor: Color(0xFF080D18),
      surfaceColor: Color(0xFF101726),
      preferredMode: ThemeMode.dark,
      icon: Symbols.terminal,
    ),
    ThemePreset(
      id: 'mono_black',
      name: 'Monochrome Noir',
      primary: Color(0xFFE5E5E5),
      secondary: Color(0xFFA3A3A3),
      canvasColor: Color(0xFF000000),
      surfaceColor: Color(0xFF141414),
      preferredMode: ThemeMode.dark,
      isMonochrome: true,
      icon: Symbols.contrast,
    ),
    // 3 Light Presets
    ThemePreset(
      id: 'sakura',
      name: 'Sakura Bloom',
      primary: Color(0xFFDB2777),
      secondary: Color(0xFFF472B6),
      canvasColor: Color(0xFFFDF7FA),
      surfaceColor: Color(0xFFFFFFFF),
      preferredMode: ThemeMode.light,
      icon: Symbols.spa,
    ),
    ThemePreset(
      id: 'emerald',
      name: 'Ghibli Matcha',
      primary: Color(0xFF059669),
      secondary: Color(0xFF34D399),
      canvasColor: Color(0xFFF5FBF8),
      surfaceColor: Color(0xFFFFFFFF),
      preferredMode: ThemeMode.light,
      icon: Symbols.forest,
    ),
    ThemePreset(
      id: 'violet',
      name: 'Nordic Indigo',
      primary: Color(0xFF6366F1),
      secondary: Color(0xFF8B5CF6),
      canvasColor: Color(0xFFF6F8FF),
      surfaceColor: Color(0xFFFFFFFF),
      preferredMode: ThemeMode.light,
      icon: Symbols.nightlight,
    ),
  ];

  static List<ThemePreset> get darkThemePresets =>
      themePresets.where((p) => p.preferredMode == ThemeMode.dark).toList(growable: false);

  static List<ThemePreset> get lightThemePresets =>
      themePresets.where((p) => p.preferredMode == ThemeMode.light).toList(growable: false);

  static ThemePreset resolvePresetById(String? id) {
    final normalized = switch (id?.trim()) {
      'crimson' => 'amber',
      _ => id?.trim(),
    };
    return themePresets.firstWhere(
      (p) => p.id == normalized,
      orElse: () => themePresets.first,
    );
  }

  /// Returns true when the active [ColorScheme] is strictly achromatic (black/white/gray only).
  static bool isMonochromeColorScheme(ColorScheme cs) {
    return (cs.primary.r - cs.primary.g).abs() < 0.01 &&
        (cs.primary.g - cs.primary.b).abs() < 0.01 &&
        (cs.secondary.r - cs.secondary.g).abs() < 0.01 &&
        (cs.secondary.g - cs.secondary.b).abs() < 0.01;
  }

  /// Preserves semantic colors on colored themes and neutralizes them on Monochrome themes.
  static Color adaptAccent(BuildContext context, Color color) {
    final cs = Theme.of(context).colorScheme;
    if (!isMonochromeColorScheme(cs)) return color;
    final lum = color.computeLuminance();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final channel = isDark
        ? (0.62 + lum * 0.30).clamp(0.62, 0.92)
        : (0.20 + lum * 0.32).clamp(0.20, 0.52);
    final byte = (channel * 255).round();
    return Color.fromARGB((color.a * 255).round(), byte, byte, byte);
  }

  // Status Colors
  static const Color watching = Color(0xFF22C55E); // Green
  static const Color completed = Color(0xFF3B82F6); // Blue
  static const Color planToWatch = Color(0xFFF59E0B); // Amber
  static const Color dropped = Color(0xFFEF4444); // Red
  static const Color paused = Color(0xFF6B7280); // Gray
  static const Color rewatching = Color(0xFF8B5CF6); // Violet

  // Score badge indicators
  static const Color highRating = Color(0xFF10B981);
  static const Color midRating = Color(0xFFFBBF24);
  static const Color lowRating = Color(0xFFF87171);
}
