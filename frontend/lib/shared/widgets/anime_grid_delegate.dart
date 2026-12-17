import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

/// Shared responsive grid calculations matching Discover's card sizing baseline
/// and the user's selected [AniSurfaceStyle.gridCardSizeOf] preference.
class AnimeGridDelegate {
  const AnimeGridDelegate._();

  /// Resolves the canonical target card width matching Discover across
  /// breakpoints, scaled by `'compact' | 'default' | 'large'`.
  static double targetExtentFor({
    required double maxWidth,
    BuildContext? context,
    String? gridCardSize,
    double? explicitTargetExtent,
  }) {
    if (explicitTargetExtent != null) return explicitTargetExtent;
    final sizeMode = gridCardSize ??
        (context != null ? AniSurfaceStyle.gridCardSizeOf(context) : 'default');
    final viewportWidth = context != null
        ? MediaQuery.sizeOf(context).width
        : (maxWidth >= 1000
            ? AppBreakpoints.desktop
            : (maxWidth >= 720
                ? AppBreakpoints.tablet
                : (maxWidth >= 560 ? AppBreakpoints.mobile : maxWidth)));

    final double baseTarget;
    if (viewportWidth >= AppBreakpoints.desktop) {
      baseTarget = 180.0;
    } else if (viewportWidth >= AppBreakpoints.tablet) {
      baseTarget = 160.0;
    } else if (viewportWidth >= AppBreakpoints.mobile) {
      baseTarget = 136.0;
    } else {
      baseTarget = 104.0;
    }

    return switch (sizeMode) {
      'compact' => viewportWidth < AppBreakpoints.mobile ? 88.0 : baseTarget * 0.72,
      'large' => viewportWidth < AppBreakpoints.mobile ? 156.0 : baseTarget * 1.22,
      _ => baseTarget,
    };
  }

  /// Computes cross-axis count, resolved card width, and effective grid spacing for [posterGrid]
  /// so all grid screens share identical card sizing for a given viewport and setting.
  static ({
    int crossAxisCount,
    double cardWidth,
    double crossAxisSpacing,
    double mainAxisSpacing,
  }) computeLayout({
    required double maxWidth,
    BuildContext? context,
    String? gridCardSize,
    double? targetExtent,
    double horizontalPadding = AppSpacing.lg * 2,
    double? crossAxisSpacing,
    double? mainAxisSpacing,
    int? minColumns,
    int maxColumns = 14,
  }) {
    final sizeMode = gridCardSize ??
        (context != null ? AniSurfaceStyle.gridCardSizeOf(context) : 'default');
    final viewportWidth = context != null
        ? MediaQuery.sizeOf(context).width
        : maxWidth;
    final isMobileViewport = viewportWidth < AppBreakpoints.mobile;
    if (isMobileViewport) {
      final effectivePad =
          horizontalPadding == AppSpacing.lg * 2 ? 16.0 : horizontalPadding;
      final available = math.max(240.0, maxWidth - effectivePad);
      final effectiveCrossSpacing = crossAxisSpacing ?? 8.0;
      final effectiveMainSpacing = mainAxisSpacing ?? 10.0;
      const crossAxisCount = 3;
      final cardWidth =
          (available - (crossAxisCount - 1) * effectiveCrossSpacing) /
              crossAxisCount;
      return (
        crossAxisCount: crossAxisCount,
        cardWidth: cardWidth,
        crossAxisSpacing: effectiveCrossSpacing,
        mainAxisSpacing: effectiveMainSpacing,
      );
    }

    final resolvedTarget = targetExtentFor(
      maxWidth: maxWidth,
      context: context,
      gridCardSize: sizeMode,
      explicitTargetExtent: targetExtent,
    );
    final effectiveMinCols = minColumns ?? 3;

    final available = math.max(240.0, maxWidth - horizontalPadding);
    final densityGap = context != null ? context.aniSpacing.gridGap : 12.0;
    final effectiveCrossSpacing = crossAxisSpacing ?? densityGap;
    final effectiveMainSpacing = mainAxisSpacing ?? densityGap;

    final rawFloat =
        (available + effectiveCrossSpacing) / (resolvedTarget + effectiveCrossSpacing);
    final floorCols = rawFloat.floor().clamp(effectiveMinCols, maxColumns);
    final ceilCols = (floorCols + 1).clamp(effectiveMinCols, maxColumns);

    double widthForCols(int cols) =>
        (available - (cols - 1) * effectiveCrossSpacing) / cols;

    final floorWidth = widthForCols(floorCols);
    final ceilWidth = widthForCols(ceilCols);
    final useCeil = ceilCols != floorCols &&
        (ceilWidth - resolvedTarget).abs() < (floorWidth - resolvedTarget).abs();

    final crossAxisCount = useCeil ? ceilCols : floorCols;
    final cardWidth = useCeil ? ceilWidth : floorWidth;
    return (
      crossAxisCount: crossAxisCount,
      cardWidth: cardWidth,
      crossAxisSpacing: effectiveCrossSpacing,
      mainAxisSpacing: effectiveMainSpacing,
    );
  }

  /// Computes a [SliverGridDelegateWithFixedCrossAxisCount] matched cleanly to [AnimeCard]'s
  /// outer card chrome, 2:3 inner poster aspect ratio, and scaled two-line title / one-line subtitle.
  static SliverGridDelegateWithFixedCrossAxisCount posterGrid({
    required double maxWidth,
    required double textScale,
    BuildContext? context,
    String? gridCardSize,
    double? targetExtent,
    double horizontalPadding = AppSpacing.lg * 2,
    double? crossAxisSpacing,
    double? mainAxisSpacing,
    int? minColumns,
    int maxColumns = 14,
    double extraBottomExtent = 0.0,
  }) {
    final layout = computeLayout(
      maxWidth: maxWidth,
      context: context,
      gridCardSize: gridCardSize,
      targetExtent: targetExtent,
      horizontalPadding: horizontalPadding,
      crossAxisSpacing: crossAxisSpacing,
      mainAxisSpacing: mainAxisSpacing,
      minColumns: minColumns,
      maxColumns: maxColumns,
    );
    final scale = textScale.clamp(1.0, 1.35);

    final mainAxisExtent =
        AnimeCard.computeHeight(cardWidth: layout.cardWidth, textScale: scale) +
            extraBottomExtent;

    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: layout.crossAxisCount,
      crossAxisSpacing: layout.crossAxisSpacing,
      mainAxisSpacing: layout.mainAxisSpacing,
      mainAxisExtent: mainAxisExtent,
    );
  }
}
