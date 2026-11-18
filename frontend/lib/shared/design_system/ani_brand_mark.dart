import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';

/// Shared AniTrack logo mark used consistently in app bars, tablet rails, and desktop sidebars.
class AniBrandMark extends StatelessWidget {
  final double iconSize;
  final double padding;

  const AniBrandMark({
    super.key,
    this.iconSize = AppDimensions.iconLg,
    this.padding = 7.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final gradientColors = isDark
        ? const [AppColors.primarySeed, Color(0xFFC04000)]
        : [cs.primary, cs.tertiary];

    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        boxShadow: [
          BoxShadow(
            color: (isDark ? AppColors.primarySeed : cs.primary).withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        Symbols.movie,
        color: Colors.white,
        size: iconSize,
      ),
    );
  }
}
