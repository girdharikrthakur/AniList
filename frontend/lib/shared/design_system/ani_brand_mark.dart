import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';

/// Shared AniTrack logo mark used consistently in app bars, tablet rails, and desktop sidebars.
/// Renders the transparent AniTrack logo directly with customizable size and optional container.
class AniBrandMark extends StatelessWidget {
  final double iconSize;
  final double padding;
  final bool showBackground;

  const AniBrandMark({
    super.key,
    this.iconSize = 36.0,
    this.padding = 0.0,
    this.showBackground = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    Widget imageWidget = Image.asset(
      'assets/icons/app_logo.png',
      width: iconSize,
      height: iconSize,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => Icon(
        Symbols.movie,
        color: cs.primary,
        size: iconSize,
      ),
    );

    if (padding > 0) {
      imageWidget = Padding(
        padding: EdgeInsets.all(padding),
        child: imageWidget,
      );
    }

    if (!showBackground) {
      return SizedBox(
        width: iconSize + (padding * 2),
        height: iconSize + (padding * 2),
        child: Center(child: imageWidget),
      );
    }

    final gradientColors = isDark
        ? const [AppColors.primarySeed, Color(0xFFC04000)]
        : [cs.primary, cs.tertiary];

    return Container(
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
      child: imageWidget,
    );
  }
}
