import 'package:flutter/material.dart';
import 'package:anitrack/core/theme/app_colors.dart';

class ScoreBadge extends StatelessWidget {
  final double? score;
  final double size;

  const ScoreBadge({
    super.key,
    required this.score,
    this.size = 32.0,
  });

  Color _getColor(double s, bool isDark) {
    if (s >= 8.0) return isDark ? AppColors.highRating : const Color(0xFF15803D);
    if (s >= 6.0) return isDark ? AppColors.midRating : const Color(0xFFB45309);
    return isDark ? AppColors.lowRating : const Color(0xFFB91C1C);
  }

  @override
  Widget build(BuildContext context) {
    if (score == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = AppColors.adaptAccent(context, _getColor(score!, isDark));
    final text = score!.toStringAsFixed(1);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.5),
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: size * 0.38,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }
}
