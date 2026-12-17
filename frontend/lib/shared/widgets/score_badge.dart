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

  Color _getSolidColor(BuildContext context, double s) {
    final cs = Theme.of(context).colorScheme;
    if (AppColors.isMonochromeColorScheme(cs)) {
      if (s >= 8.0) return const Color(0xFF262626);
      if (s >= 6.0) return const Color(0xFF404040);
      return const Color(0xFF525252);
    }
    if (s >= 8.0) return const Color(0xFF047857);
    if (s >= 6.0) return const Color(0xFFB45309);
    return const Color(0xFFB91C1C);
  }

  @override
  Widget build(BuildContext context) {
    if (score == null) return const SizedBox.shrink();

    final bgColor = _getSolidColor(context, score!);
    final text = score!.toStringAsFixed(1);

    return Semantics(
      label: 'Score $text out of 10',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bgColor,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            text,
            style: TextStyle(
              fontSize: (size * 0.38).clamp(10.0, 24.0),
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
