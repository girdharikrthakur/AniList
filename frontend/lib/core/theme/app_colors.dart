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

  // Curated Anime Theme Presets: 6 Dark (including pure Black & Gray monochrome) + 6 Light
  // Dark presets pair deep canvases with lighter lifted card foregrounds;
  // Light presets pair crisp bright canvases with slightly darker tinted card foregrounds for contrast.
  static const List<ThemePreset> themePresets = [
    // 6 Dark Presets
    ThemePreset(
      id: 'amber',
      name: 'Sunset Obsidian',
      primary: Color(0xFFE85D04),
      secondary: Color(0xFFF59E0B),
      canvasColor: Color(0xFF090C12),
      surfaceColor: Color(0xFF1E2636),
      preferredMode: ThemeMode.dark,
      icon: Symbols.wb_sunny,
    ),
    ThemePreset(
      id: 'cyan',
      name: 'Cyberpunk Midnight',
      primary: Color(0xFF06B6D4),
      secondary: Color(0xFF818CF8),
      canvasColor: Color(0xFF070B15),
      surfaceColor: Color(0xFF1B263B),
      preferredMode: ThemeMode.dark,
      icon: Symbols.terminal,
    ),
    ThemePreset(
      id: 'mono_black',
      name: 'Monochrome Noir',
      primary: Color(0xFFE5E5E5),
      secondary: Color(0xFFA3A3A3),
      canvasColor: Color(0xFF000000),
      surfaceColor: Color(0xFF222222),
      preferredMode: ThemeMode.dark,
      isMonochrome: true,
      icon: Symbols.contrast,
    ),
    ThemePreset(
      id: 'shonen_crimson',
      name: 'Shonen Crimson',
      primary: Color(0xFFF43F5E),
      secondary: Color(0xFFFB7185),
      canvasColor: Color(0xFF10090D),
      surfaceColor: Color(0xFF271A24),
      preferredMode: ThemeMode.dark,
      icon: Symbols.local_fire_department,
    ),
    ThemePreset(
      id: 'phantom_violet',
      name: 'Phantom Violet',
      primary: Color(0xFFA855F7),
      secondary: Color(0xFFC084FC),
      canvasColor: Color(0xFF0B0914),
      surfaceColor: Color(0xFF201B32),
      preferredMode: ThemeMode.dark,
      icon: Symbols.palette,
    ),
    ThemePreset(
      id: 'jade_ronin',
      name: 'Jade Ronin',
      primary: Color(0xFF10B981),
      secondary: Color(0xFF34D399),
      canvasColor: Color(0xFF07100D),
      surfaceColor: Color(0xFF172722),
      preferredMode: ThemeMode.dark,
      icon: Symbols.shield,
    ),
    // 6 Light Presets
    ThemePreset(
      id: 'sakura',
      name: 'Sakura Bloom',
      primary: Color(0xFFDB2777),
      secondary: Color(0xFFF472B6),
      canvasColor: Color(0xFFFDF8FA),
      surfaceColor: Color(0xFFF3E6EE),
      preferredMode: ThemeMode.light,
      icon: Symbols.spa,
    ),
    ThemePreset(
      id: 'emerald',
      name: 'Ghibli Matcha',
      primary: Color(0xFF059669),
      secondary: Color(0xFF34D399),
      canvasColor: Color(0xFFF6FBF9),
      surfaceColor: Color(0xFFE3EFEA),
      preferredMode: ThemeMode.light,
      icon: Symbols.forest,
    ),
    ThemePreset(
      id: 'violet',
      name: 'Nordic Indigo',
      primary: Color(0xFF6366F1),
      secondary: Color(0xFF8B5CF6),
      canvasColor: Color(0xFFF7F8FE),
      surfaceColor: Color(0xFFE6E9F7),
      preferredMode: ThemeMode.light,
      icon: Symbols.nightlight,
    ),
    ThemePreset(
      id: 'azure_sky',
      name: 'Azure Sky',
      primary: Color(0xFF0284C7),
      secondary: Color(0xFF38BDF8),
      canvasColor: Color(0xFFF5FAFE),
      surfaceColor: Color(0xFFE1EDF7),
      preferredMode: ThemeMode.light,
      icon: Symbols.water_drop,
    ),
    ThemePreset(
      id: 'solar_amber',
      name: 'Solar Amber',
      primary: Color(0xFFD97706),
      secondary: Color(0xFFFBBF24),
      canvasColor: Color(0xFFFEFBF4),
      surfaceColor: Color(0xFFF4EBD9),
      preferredMode: ThemeMode.light,
      icon: Symbols.light_mode,
    ),
    ThemePreset(
      id: 'coral_dawn',
      name: 'Coral Dawn',
      primary: Color(0xFFE11D48),
      secondary: Color(0xFFFB7185),
      canvasColor: Color(0xFFFEF8F9),
      surfaceColor: Color(0xFFF5E5E8),
      preferredMode: ThemeMode.light,
      icon: Symbols.palette,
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

  /// Normalizes a `#RRGGBB` / `RRGGBB` or `#AARRGGBB` / `AARRGGBB` color string
  /// into uppercase `#RRGGBB` or `#AARRGGBB`, or `null` if invalid.
  static String? normalizeHexColor(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final withHash = trimmed.startsWith('#') ? trimmed : '#$trimmed';
    final match = RegExp(r'^#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$').hasMatch(withHash);
    return match ? withHash.toUpperCase() : null;
  }

  static Color? tryParseHexColor(String? raw) {
    final normalized = normalizeHexColor(raw);
    if (normalized == null) return null;
    final hex = normalized.substring(1);
    final value = int.tryParse(hex, radix: 16);
    if (value == null) return null;
    return hex.length == 6 ? Color(0xFF000000 | value) : Color(value);
  }

  static String formatHexColor(Color color, {bool includeAlpha = false}) {
    final argb = color.toARGB32();
    final alpha = (argb >> 24) & 0xFF;
    if (includeAlpha || alpha != 0xFF) {
      return '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    }
    final rgb = argb & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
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
