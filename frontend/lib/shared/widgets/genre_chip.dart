import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_spacing.dart';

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
    final isDark = theme.brightness == Brightness.dark;

    final unselectedBg = isDark
        ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.6)
        : const Color(0xFFF1F5F9);
    final unselectedBorder = isDark
        ? colorScheme.outlineVariant.withValues(alpha: 0.4)
        : const Color(0xFFE2E8F0);
    final unselectedText = isDark
        ? colorScheme.onSurfaceVariant
        : const Color(0xFF334155);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: AppDimensions.chipHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            color: isSelected ? colorScheme.primary : unselectedBg,
            borderRadius: BorderRadius.circular(AppRadius.chip),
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
