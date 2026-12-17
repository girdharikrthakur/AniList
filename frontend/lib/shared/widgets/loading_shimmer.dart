import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class _ShimmerAnimationInherited extends InheritedWidget {
  final Animation<double> animation;

  const _ShimmerAnimationInherited({
    required this.animation,
    required super.child,
  });

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ShimmerAnimationInherited>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(_ShimmerAnimationInherited oldWidget) =>
      !identical(oldWidget.animation, animation);
}

/// Provides a single shared [AnimationController] for all descendant [ShimmerBox]
/// widgets so large skeleton grids run 1 ticker instead of dozens, and honors
/// reduced-motion settings automatically.
class ShimmerTickerScope extends StatefulWidget {
  final Widget child;

  const ShimmerTickerScope({super.key, required this.child});

  @override
  State<ShimmerTickerScope> createState() => _ShimmerTickerScopeState();
}

class _ShimmerTickerScopeState extends State<ShimmerTickerScope>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _animation;
  bool _reducedMotion = false;
  bool _waitingForRoute = false;
  VoidCallback? _cancelRouteWatch;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.disableAnimationsOf(context);
    if (disable) {
      _reducedMotion = true;
      _cancelRouteWatch?.call();
      _cancelRouteWatch = null;
      _controller?.stop();
      return;
    }

    _reducedMotion = false;
    _ensureController();

    if (!_waitingForRoute && !_controller!.isAnimating) {
      var settledSync = false;
      _cancelRouteWatch = watchRouteTransitionSettled(
        route: ModalRoute.of(context),
        onSettled: () {
          settledSync = true;
          _waitingForRoute = false;
          if (mounted && !_reducedMotion && _controller != null && !_controller!.isAnimating) {
            _controller!.repeat(reverse: true);
          }
        },
      );
      if (!settledSync) {
        // Keep skeleton calm during route push flight so 12-20 shimmer boxes
        // do not invalidate every frame mid-transition; pulse resumes on land.
        _waitingForRoute = true;
        _controller!.value = 0.28;
      }
    }
  }

  void _ensureController() {
    if (_controller != null) return;
    final ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _controller = ctrl;
    _animation = Tween<double>(begin: 0.3, end: 0.78).animate(
      CurvedAnimation(parent: ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _cancelRouteWatch?.call();
    _cancelRouteWatch = null;
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reducedMotion || _animation == null) {
      return widget.child;
    }
    return _ShimmerAnimationInherited(
      animation: _animation!,
      child: widget.child,
    );
  }
}

class ShimmerBox extends StatelessWidget {
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  const ShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = borderRadius ?? AniSurfaceStyle.panelBorderRadiusOf(context);
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.52),
          borderRadius: radius,
        ),
      );
    }

    final sharedAnim = _ShimmerAnimationInherited.maybeOf(context);
    if (sharedAnim == null) {
      // Avoid allocating per-widget infinite AnimationControllers for standalone
      // placeholders (e.g., cached image placeholders outside a ShimmerTickerScope).
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.48),
          borderRadius: radius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: sharedAnim,
      builder: (context, child) {
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(
              alpha: sharedAnim.value,
            ),
            borderRadius: radius,
          ),
        );
      },
    );
  }
}

/// Shared surface card shell used by container-accurate loading skeletons.
class SkeletonSurfaceCard extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;

  const SkeletonSurfaceCard({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = borderRadius ?? AniSurfaceStyle.cardBorderRadiusOf(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.45),
        borderRadius: radius,
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Card skeleton matching AnimeCard geometry (2:3 poster, corner badges, 2-line title, metadata).
class ShimmerAnimeCard extends StatelessWidget {
  final double? width;

  const ShimmerAnimeCard({
    super.key,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveWidth = width ??
            (constraints.hasBoundedWidth && constraints.maxWidth > 0
                ? constraints.maxWidth
                : 164.0);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final isCompact = effectiveWidth < 120.0;
        final badgeOffset = isCompact ? 5.0 : 8.0;
        final scoreBadgeSize = isCompact ? 22.0 : 28.0;
        final padH = isCompact ? 8.0 : 10.0;
        final padBottom = isCompact ? 8.0 : 10.5;
        final gap1 = isCompact ? 6.5 : 9.0;
        final gap2 = isCompact ? 3.5 : 5.0;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        final titleBoxHeight = (isCompact ? 25.0 : 30.0) * textScale;
        final subtitleBoxHeight = (isCompact ? 13.5 : 15.5) * textScale;
        final outerRadius = isCompact
            ? AniSurfaceStyle.mediaRadiusOf(context)
            : AniSurfaceStyle.cardRadiusOf(context);
        final hasBoundedHeight =
            constraints.hasBoundedHeight && constraints.maxHeight.isFinite;
        final restingBorderColor = isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.black.withValues(alpha: 0.14);

        final posterStack = Stack(
          fit: StackFit.expand,
          children: [
            const ShimmerBox(
              width: double.infinity,
              height: double.infinity,
              borderRadius: BorderRadius.zero,
            ),
            Positioned(
              top: badgeOffset,
              left: badgeOffset,
              child: ShimmerBox(
                width: isCompact ? 26 : 34,
                height: isCompact ? 13 : 16,
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
              ),
            ),
            Positioned(
              bottom: badgeOffset,
              left: badgeOffset,
              child: ShimmerBox(
                width: isCompact ? 30 : 40,
                height: isCompact ? 13 : 16,
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
              ),
            ),
            Positioned(
              bottom: badgeOffset,
              right: badgeOffset,
              child: ShimmerBox(
                width: scoreBadgeSize,
                height: scoreBadgeSize,
                borderRadius: BorderRadius.circular(scoreBadgeSize / 2),
              ),
            ),
          ],
        );

        return Container(
          width: effectiveWidth,
          height: hasBoundedHeight
              ? constraints.maxHeight
              : AnimeCard.computeHeight(
                  cardWidth: effectiveWidth,
                  textScale: textScale,
                ),
          decoration: AppSurfaces.cardDecoration(
            context,
            radius: outerRadius,
            borderColor: restingBorderColor,
            withShadow: false,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              AniSurfaceStyle.innerRadius(outerRadius),
            ),
            clipBehavior: PlatformGuard.cardClipBehavior,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (hasBoundedHeight)
                  Expanded(child: posterStack)
                else
                  AspectRatio(
                    aspectRatio: 2 / 3,
                    child: posterStack,
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(padH, gap1, padH, padBottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: titleBoxHeight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ShimmerBox(
                              width: (effectiveWidth - padH * 2) * 0.9,
                              height: isCompact ? 9.5 : 11.5,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 3.5),
                            ShimmerBox(
                              width: (effectiveWidth - padH * 2) * 0.58,
                              height: isCompact ? 9.5 : 11.5,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: gap2),
                      SizedBox(
                        height: subtitleBoxHeight,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ShimmerBox(
                            width: (effectiveWidth - padH * 2) * 0.45,
                            height: isCompact ? 8 : 9.5,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ShimmerCardRow extends StatelessWidget {
  final int count;
  final double cardWidth;
  final double spacing;

  const ShimmerCardRow({
    super.key,
    this.count = 6,
    this.cardWidth = 164.0,
    this.spacing = 14.0,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: cardWidth,
      textScale: textScale,
      verticalPadding: 16.0,
    );
    return ShimmerTickerScope(
      child: SizedBox(
        height: rowHeight,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          separatorBuilder: (_, _) => SizedBox(width: spacing),
          itemBuilder: (_, _) => ShimmerAnimeCard(width: cardWidth),
        ),
      ),
    );
  }
}

class ShimmerGrid extends StatelessWidget {
  final int count;
  final double aspectRatio;
  final EdgeInsetsGeometry padding;
  final double? targetExtent;
  final int? minColumns;
  final int maxColumns;
  final bool showResultHeader;

  const ShimmerGrid({
    super.key,
    this.count = 12,
    this.aspectRatio = 0.48,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.targetExtent,
    this.minColumns,
    this.maxColumns = 14,
    this.showResultHeader = false,
  });

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1.0);
          final grid = GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            padding: padding,
            gridDelegate: AnimeGridDelegate.posterGrid(
              context: context,
              maxWidth: constraints.maxWidth,
              textScale: textScale,
              targetExtent: targetExtent,
              minColumns: minColumns,
              maxColumns: maxColumns,
            ),
            itemCount: count,
            itemBuilder: (_, _) => const ShimmerAnimeCard(),
          );

          if (!showResultHeader) return grid;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    ShimmerBox(
                      width: 180,
                      height: 14,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
              ),
              grid,
            ],
          );
        },
      ),
    );
  }
}

/// Hero banner skeleton mirroring HeroSlideshow dimensions, overlay hierarchy, and indicator dots.
class ShimmerHeroSlideshow extends StatelessWidget {
  final double height;

  const ShimmerHeroSlideshow({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Container(
            height: height - 4,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh.withValues(alpha: 0.4),
              borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.25),
              ),
            ),
            clipBehavior: PlatformGuard.cardClipBehavior,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ShimmerBox(
                  width: double.infinity,
                  height: double.infinity,
                  borderRadius: BorderRadius.zero,
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ShimmerBox(
                        width: 112,
                        height: 22,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(height: 10),
                      ShimmerBox(
                        width: 260,
                        height: 24,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 8),
                      ShimmerBox(
                        width: 210,
                        height: 14,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          ShimmerBox(width: 64, height: 22, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                          const SizedBox(width: 8),
                          ShimmerBox(width: 72, height: 22, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                          const SizedBox(width: 8),
                          ShimmerBox(width: 58, height: 22, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            4,
            (i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: ShimmerBox(
                width: i == 0 ? 18 : 6,
                height: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Skeleton row mirroring AnimeCardCompact (76x108 poster, title/meta + status/score, progress bar, Edit/+1 buttons).
class ShimmerCompactAnimeCard extends StatelessWidget {
  const ShimmerCompactAnimeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonSurfaceCard(
      borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ShimmerBox(
            width: 76,
            height: 108,
            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 108),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ShimmerBox(
                              width: double.infinity,
                              height: 15,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 5),
                            ShimmerBox(
                              width: 130,
                              height: 11,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ShimmerBox(
                            width: 58,
                            height: 20,
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          ),
                          const SizedBox(width: 6),
                          ShimmerBox(
                            width: 28,
                            height: 28,
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ShimmerBox(
                              width: 64,
                              height: 11,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 6),
                            ShimmerBox(
                              width: double.infinity,
                              height: 6,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ShimmerBox(
                        width: 34,
                        height: 34,
                        borderRadius: BorderRadius.circular(
                          AniSurfaceStyle.buttonRadiusOf(context),
                        ),
                      ),
                      const SizedBox(width: 7),
                      ShimmerBox(
                        width: 46,
                        height: 34,
                        borderRadius: BorderRadius.circular(
                          AniSurfaceStyle.buttonRadiusOf(context),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ShimmerCompactAnimeGrid extends StatelessWidget {
  final int count;
  final bool isPosterGrid;

  const ShimmerCompactAnimeGrid({
    super.key,
    this.count = 8,
    this.isPosterGrid = false,
  });

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);

          if (isPosterGrid) {
            final gridLayout = AnimeGridDelegate.computeLayout(
              context: context,
              maxWidth: w,
            );
            final cardW = gridLayout.cardWidth;
            final isCompactCard = cardW < 145.0;
            final extraFooter = (isCompactCard ? 74.0 : 88.0) *
                textScale.clamp(1.0, 1.35);
            final posterTileHeight = AnimeCard.computeHeight(
                  cardWidth: cardW,
                  textScale: textScale,
                  coverOnly: true,
                ) +
                extraFooter;

            return GridView.builder(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 12,
              ),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: gridLayout.crossAxisCount,
                mainAxisExtent: posterTileHeight,
                mainAxisSpacing: gridLayout.mainAxisSpacing,
                crossAxisSpacing: gridLayout.crossAxisSpacing,
              ),
              itemCount: count,
              itemBuilder: (_, _) => ShimmerAnimeCard(width: cardW),
            );
          }

          if (w < 640) {
            return ListView.separated(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: count,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, _) => const ShimmerCompactAnimeCard(),
            );
          }

          final listSize = AniSurfaceStyle.listCardSizeOf(context);
          final desktopCols = switch (listSize) {
            'compact' => w < 900 ? 2 : (w / 320).floor().clamp(3, 6),
            'large' => w < 1060 ? 2 : (w / 420).floor().clamp(2, 4),
            _ => w < 1020 ? 2 : (w / 360).floor().clamp(3, 5),
          };
          final desktopExtent = switch (listSize) {
            'compact' => (116 * textScale).clamp(116.0, 190.0),
            'large' => (174 * textScale).clamp(174.0, 276.0),
            _ => (144 * textScale).clamp(144.0, 232.0),
          };
          return GridView.builder(
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: desktopCols,
              mainAxisExtent: desktopExtent,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            itemCount: count,
            itemBuilder: (_, _) => const ShimmerCompactAnimeCard(),
          );
        },
      ),
    );
  }
}

/// Schedule card skeleton matching AiringScheduleScreen (106/122px poster + header band + 4-row 2-column grid).
class _ShimmerScheduleCard extends StatelessWidget {
  final bool isCompactCard;

  const _ShimmerScheduleCard({this.isCompactCard = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardRadius = AniSurfaceStyle.cardRadiusOf(context);
    final gridBorderColor = cs.outlineVariant.withValues(alpha: 0.22);

    return SkeletonSurfaceCard(
      borderRadius: BorderRadius.circular(cardRadius),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AniSurfaceStyle.innerRadius(cardRadius)),
        clipBehavior: PlatformGuard.cardClipBehavior,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: isCompactCard ? 106 : 122,
              decoration: BoxDecoration(
                border: Border(
                  right: BorderSide(color: gridBorderColor, width: 1),
                ),
              ),
              child: const ShimmerBox(
                width: double.infinity,
                height: double.infinity,
                borderRadius: BorderRadius.zero,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 6, 5),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: gridBorderColor, width: 1),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerBox(
                                width: double.infinity,
                                height: 12,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              const SizedBox(height: 4),
                              ShimmerBox(
                                width: 96,
                                height: 11,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        ShimmerBox(
                          width: 30,
                          height: 18,
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        ),
                        const SizedBox(width: 4),
                        ShimmerBox(
                          width: 22,
                          height: 22,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                      ],
                    ),
                  ),
                  for (var row = 0; row < 4; row++)
                    Expanded(
                      child: Container(
                        decoration: row < 3
                            ? BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: gridBorderColor, width: 1),
                                ),
                              )
                            : null,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: row == 3 ? 3 : 1,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7),
                                decoration: BoxDecoration(
                                  border: Border(
                                    right: BorderSide(color: gridBorderColor, width: 1),
                                  ),
                                ),
                                alignment: Alignment.centerLeft,
                                child: ShimmerBox(
                                  width: row == 3 ? 72 : 58,
                                  height: 10,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                            Expanded(
                              flex: row == 3 ? 2 : 1,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7),
                                alignment: Alignment.centerLeft,
                                child: ShimmerBox(
                                  width: row == 3 ? 44 : 54,
                                  height: 10,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ShimmerScheduleGrid extends StatelessWidget {
  final int count;

  const ShimmerScheduleGrid({super.key, this.count = 9});

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final paddingH = width < AppBreakpoints.mobile ? 12.0 : 16.0;
          final spacing = width < AppBreakpoints.mobile ? 10.0 : 14.0;
          final crossAxisCount = width < AppBreakpoints.mobile
              ? 1
              : (width < AppBreakpoints.tablet
                  ? 2
                  : (width / 380).floor().clamp(2, 4));
          final textScale =
              MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
          final isMobileGrid = width < AppBreakpoints.mobile;
          final mainAxisExtent = (isMobileGrid ? 152.0 : 158.0) * textScale;

          return GridView.builder(
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            padding: EdgeInsets.all(paddingH),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: spacing,
              mainAxisSpacing: spacing,
              mainAxisExtent: mainAxisExtent,
            ),
            itemCount: count,
            itemBuilder: (_, _) =>
                _ShimmerScheduleCard(isCompactCard: isMobileGrid),
          );
        },
      ),
    );
  }
}

/// Skeleton matching FeedPostCard (16:9 media, author header, title, body preview, action row).
class ShimmerFeedPostCard extends StatelessWidget {
  final bool showMedia;

  const ShimmerFeedPostCard({super.key, this.showMedia = true});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      clipBehavior: PlatformGuard.cardClipBehavior,
      shape: RoundedRectangleBorder(
        borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showMedia)
            const AspectRatio(
              aspectRatio: 16 / 9,
              child: ShimmerBox(
                width: double.infinity,
                height: double.infinity,
                borderRadius: BorderRadius.zero,
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ShimmerBox(
                      width: 34,
                      height: 34,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShimmerBox(width: 110, height: 12, borderRadius: BorderRadius.circular(4)),
                          const SizedBox(height: 5),
                          ShimmerBox(width: 72, height: 10, borderRadius: BorderRadius.circular(4)),
                        ],
                      ),
                    ),
                    ShimmerBox(width: 58, height: 22, borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context)),
                  ],
                ),
                const SizedBox(height: 14),
                ShimmerBox(width: double.infinity, height: 18, borderRadius: BorderRadius.circular(5)),
                const SizedBox(height: 8),
                ShimmerBox(width: double.infinity, height: 12, borderRadius: BorderRadius.circular(4)),
                const SizedBox(height: 5),
                ShimmerBox(width: 210, height: 12, borderRadius: BorderRadius.circular(4)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    ShimmerBox(width: 56, height: 28, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                    const SizedBox(width: 8),
                    ShimmerBox(width: 56, height: 28, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                    const Spacer(),
                    ShimmerBox(width: 34, height: 28, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ShimmerPostFeed extends StatelessWidget {
  final bool singleColumnConstrained;
  final int? columns;
  final bool embedded;

  const ShimmerPostFeed({
    super.key,
    this.singleColumnConstrained = false,
    this.columns,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (singleColumnConstrained) {
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 84),
                  itemCount: 4,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (_, idx) => ShimmerFeedPostCard(showMedia: idx.isEven),
                ),
              ),
            );
          }

          final w = constraints.maxWidth;
          final viewportW = MediaQuery.sizeOf(context).width;
          final resolvedColumns = columns ??
              (viewportW >= AppBreakpoints.desktop
                  ? 3
                  : viewportW >= AppBreakpoints.mobile
                      ? 2
                      : 1);
          final horizontalPad = embedded ? 0.0 : (w < AppBreakpoints.mobile ? AppSpacing.md : AppSpacing.lg);
          final verticalPadding = EdgeInsets.fromLTRB(
            horizontalPad,
            AppSpacing.md,
            horizontalPad,
            AppSpacing.xl,
          );

          if (resolvedColumns <= 1) {
            return ListView.separated(
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              padding: verticalPadding,
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, idx) => ShimmerFeedPostCard(showMedia: idx.isEven),
            );
          }

          final rowCount = 2;
          return ListView.separated(
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            padding: verticalPadding,
            itemCount: rowCount,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
            itemBuilder: (_, rowIdx) {
              final start = rowIdx * resolvedColumns;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < resolvedColumns; col++) ...[
                      if (col > 0) const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: ShimmerFeedPostCard(
                          showMedia: (start + col).isEven,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Full-page article/editor skeleton replacing bare spinners in PostDetailScreen and PostEditorScreen.
class ShimmerPostDetailPage extends StatelessWidget {
  final String title;

  const ShimmerPostDetailPage({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ShimmerBox(
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ShimmerBox(width: 40, height: 40, borderRadius: BorderRadius.circular(20)),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(width: 130, height: 14, borderRadius: BorderRadius.circular(4)),
                        const SizedBox(height: 6),
                        ShimmerBox(width: 90, height: 11, borderRadius: BorderRadius.circular(4)),
                      ],
                    ),
                    const Spacer(),
                    ShimmerBox(width: 88, height: 32, borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true)),
                  ],
                ),
                const SizedBox(height: 18),
                ShimmerBox(width: double.infinity, height: 28, borderRadius: BorderRadius.circular(6)),
                const SizedBox(height: 8),
                ShimmerBox(width: 240, height: 22, borderRadius: BorderRadius.circular(6)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ShimmerBox(width: 68, height: 24, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                    const SizedBox(width: 8),
                    ShimmerBox(width: 78, height: 24, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                  ],
                ),
                const SizedBox(height: 20),
                SkeletonSurfaceCard(
                  borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: double.infinity, height: 14, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 10),
                      ShimmerBox(width: double.infinity, height: 14, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 10),
                      ShimmerBox(width: 280, height: 14, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 16),
                      ShimmerBox(width: double.infinity, height: 96, borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// Skeleton mirroring ProfileScreen's _buildOtakuStatsCard layout.
class ShimmerProfileStatsCard extends StatelessWidget {
  const ShimmerProfileStatsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonSurfaceCard(
      borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(4, (idx) {
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: idx < 3 ? 8 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.35),
                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                  ),
                  child: Column(
                    children: [
                      ShimmerBox(width: 20, height: 20, borderRadius: BorderRadius.circular(6)),
                      const SizedBox(height: 8),
                      ShimmerBox(width: 44, height: 18, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 6),
                      ShimmerBox(width: 56, height: 10, borderRadius: BorderRadius.circular(4)),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, thickness: 0.5),
          const SizedBox(height: 12),
          ShimmerBox(width: 112, height: 12, borderRadius: BorderRadius.circular(4)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final width in const [62.0, 74.0, 56.0, 68.0])
                ShimmerBox(
                  width: width,
                  height: 24,
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Role card skeleton mirroring VoiceActorDetailScreen._buildRoleCard.
class ShimmerRoleCard extends StatelessWidget {
  const ShimmerRoleCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.2)),
      ),
      clipBehavior: PlatformGuard.cardClipBehavior,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ShimmerBox(
                  width: double.infinity,
                  height: double.infinity,
                  borderRadius: BorderRadius.zero,
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: ShimmerBox(
                    width: 28,
                    height: 14,
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  ),
                ),
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: ShimmerBox(
                    width: 22,
                    height: 22,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(
                        width: double.infinity,
                        height: 11,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 4),
                      ShimmerBox(
                        width: 68,
                        height: 11,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  ),
                  ShimmerBox(
                    width: double.infinity,
                    height: 20,
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Admin KPI overview skeleton matching _buildOverviewTab cards and breakdowns.
class ShimmerAdminOverviewSkeleton extends StatelessWidget {
  const ShimmerAdminOverviewSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: List.generate(
              4,
              (_) => SkeletonSurfaceCard(
                borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: 176,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ShimmerBox(width: 90, height: 12, borderRadius: BorderRadius.circular(4)),
                          ShimmerBox(width: 24, height: 24, borderRadius: BorderRadius.circular(6)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ShimmerBox(width: 72, height: 26, borderRadius: BorderRadius.circular(6)),
                      const SizedBox(height: 8),
                      ShimmerBox(width: 130, height: 11, borderRadius: BorderRadius.circular(4)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SkeletonSurfaceCard(
            borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBox(width: 180, height: 18, borderRadius: BorderRadius.circular(5)),
                const SizedBox(height: 12),
                ...List.generate(
                  4,
                  (i) => Padding(
                    padding: EdgeInsets.only(bottom: i < 3 ? 10 : 0),
                    child: ShimmerBox(width: double.infinity, height: 34, borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }
}

/// Reusable Admin list card skeleton matching Catalog, Curations, Users, Ratings, Logs, and Audit lists.
class ShimmerAdminListSkeleton extends StatelessWidget {
  final int itemCount;
  final bool hasThumbnail;
  final bool shrinkWrap;
  final EdgeInsetsGeometry padding;

  const ShimmerAdminListSkeleton({
    super.key,
    this.itemCount = 6,
    this.hasThumbnail = false,
    this.shrinkWrap = false,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: ListView.separated(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: padding,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, _) => SkeletonSurfaceCard(
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            ShimmerBox(
              width: hasThumbnail ? 44 : 28,
              height: hasThumbnail ? 60 : 28,
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: 220, height: 14, borderRadius: BorderRadius.circular(4)),
                  const SizedBox(height: 6),
                  ShimmerBox(width: 150, height: 11, borderRadius: BorderRadius.circular(4)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ShimmerBox(width: 72, height: 28, borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true)),
          ],
        ),
      ),
    ),
    );
  }
}
