import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_spacing.dart';

/// Shared responsive grid calculations eliminating aspectRatio dead-space below poster cards.
class AnimeGridDelegate {
  const AnimeGridDelegate._();

  /// Computes a [SliverGridDelegateWithFixedCrossAxisCount] matched cleanly to [AnimeCard]'s
  /// 2:3 poster aspect ratio plus scaled two-line title and one-line subtitle chrome.
  static SliverGridDelegateWithFixedCrossAxisCount posterGrid({
    required double maxWidth,
    required double textScale,
    double targetExtent = 176.0,
    double horizontalPadding = AppSpacing.lg * 2,
    double crossAxisSpacing = AppSpacing.lg,
    double mainAxisSpacing = AppSpacing.lg,
    int minColumns = 3,
    int maxColumns = 8,
    double extraBottomExtent = 0.0,
  }) {
    final available = (maxWidth - horizontalPadding).clamp(240.0, 1600.0);
    final effectiveCrossSpacing =
        available < 560 && crossAxisSpacing > 10.0 ? 10.0 : crossAxisSpacing;
    final effectiveMainSpacing =
        available < 560 && mainAxisSpacing > 12.0 ? 12.0 : mainAxisSpacing;
    final rawCols =
        ((available + effectiveCrossSpacing) / (targetExtent + effectiveCrossSpacing)).floor();
    final crossAxisCount = rawCols.clamp(minColumns, maxColumns);
    final cardWidth =
        (available - (crossAxisCount - 1) * effectiveCrossSpacing) / crossAxisCount;
    final isCompact = cardWidth < 120.0;
    final scale = textScale.clamp(1.0, 1.35);

    final gap1 = isCompact ? 5.0 : 8.0;
    final gap2 = isCompact ? 2.0 : 4.0;
    final titleHeight = (isCompact ? 32.0 : 38.0) * scale;
    final subtitleHeight = (isCompact ? 14.0 : 18.0) * scale;

    // 2:3 poster + exact card chrome + 2px anti-rounding safety buffer
    final mainAxisExtent =
        (cardWidth * 1.5) + gap1 + titleHeight + gap2 + subtitleHeight + 2.0 + extraBottomExtent;

    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: crossAxisCount,
      crossAxisSpacing: effectiveCrossSpacing,
      mainAxisSpacing: effectiveMainSpacing,
      mainAxisExtent: mainAxisExtent,
    );
  }
}
