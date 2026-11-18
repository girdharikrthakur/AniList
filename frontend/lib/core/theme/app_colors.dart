import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

class ThemePreset {
  final String id;
  final String name;
  final Color primary;
  final IconData icon;

  const ThemePreset({
    required this.id,
    required this.name,
    required this.primary,
    required this.icon,
  });
}

class AppColors {
  // Default primary brand seed (Sunset Amber)
  static const Color primarySeed = Color(0xFFE85D04);

  // Curated Anime Theme Presets
  static const List<ThemePreset> themePresets = [
    ThemePreset(
      id: 'amber',
      name: 'Sunset Amber',
      primary: Color(0xFFE85D04),
      icon: Symbols.wb_sunny,
    ),
    ThemePreset(
      id: 'sakura',
      name: 'Sakura Pink',
      primary: Color(0xFFEC4899),
      icon: Symbols.spa,
    ),
    ThemePreset(
      id: 'cyan',
      name: 'Cyberpunk Cyan',
      primary: Color(0xFF06B6D4),
      icon: Symbols.terminal,
    ),
    ThemePreset(
      id: 'violet',
      name: 'Midnight Violet',
      primary: Color(0xFF8B5CF6),
      icon: Symbols.nightlight,
    ),
    ThemePreset(
      id: 'emerald',
      name: 'Ghibli Emerald',
      primary: Color(0xFF10B981),
      icon: Symbols.forest,
    ),
    ThemePreset(
      id: 'crimson',
      name: 'Crimson Blade',
      primary: Color(0xFFEF4444),
      icon: Symbols.swords,
    ),
  ];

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
