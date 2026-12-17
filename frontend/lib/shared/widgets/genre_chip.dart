import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class GenreChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  const GenreChip({
    super.key,
    required this.label,
    this.isSelected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final unselectedBg = AppSurfaces.cardFill(context);
    final unselectedBorder = AppSurfaces.borderColor(context);
    final unselectedText = colorScheme.onSurfaceVariant;
    final chipBorderRadius = AniSurfaceStyle.chipBorderRadiusOf(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: chipBorderRadius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: AppDimensions.chipHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            color: isSelected ? colorScheme.primary : unselectedBg,
            borderRadius: chipBorderRadius,
            border: Border.all(
              color: isSelected ? colorScheme.primary : unselectedBorder,
              width: 1,
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? colorScheme.onPrimary : unselectedText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
