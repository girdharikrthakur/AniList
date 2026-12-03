import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.disableAnimationsOf(context);
    if (disable) {
      _reducedMotion = true;
      _controller?.stop();
    } else {
      _reducedMotion = false;
      _ensureController();
      if (_controller != null && !_controller!.isAnimating) {
        _controller!.repeat(reverse: true);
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

class ShimmerBox extends StatefulWidget {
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
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _ownedController;
  Animation<double>? _ownedAnimation;

  void _ensureOwnedAnimation() {
    if (_ownedController != null) return;
    final ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _ownedController = ctrl;
    _ownedAnimation = Tween<double>(begin: 0.3, end: 0.78).animate(
      CurvedAnimation(parent: ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = widget.borderRadius ?? BorderRadius.circular(12);
    if (MediaQuery.disableAnimationsOf(context)) {
      _ownedController?.stop();
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.52),
          borderRadius: radius,
        ),
      );
    }

    final sharedAnim = _ShimmerAnimationInherited.maybeOf(context);
    final Animation<double> anim;
    if (sharedAnim != null) {
      if (_ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
        _ownedAnimation = null;
      }
      anim = sharedAnim;
    } else {
      _ensureOwnedAnimation();
      anim = _ownedAnimation!;
    }

    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(
              alpha: anim.value,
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
    final radius = borderRadius ?? BorderRadius.circular(12);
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
        final isCompact = effectiveWidth < 120.0;
        final gap1 = isCompact ? 5.0 : 8.0;
        final gap2 = isCompact ? 2.0 : 4.0;
        final posterRadius = BorderRadius.circular(isCompact ? 10 : 16);
        final hasBoundedHeight =
            constraints.hasBoundedHeight && constraints.maxHeight.isFinite;

        final posterStack = Stack(
          fit: StackFit.expand,
          children: [
            ShimmerBox(
              width: double.infinity,
              height: double.infinity,
              borderRadius: posterRadius,
            ),
            Positioned(
              top: isCompact ? 6 : 8,
              left: isCompact ? 6 : 8,
              child: ShimmerBox(
                width: isCompact ? 28 : 36,
                height: isCompact ? 14 : 18,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Positioned(
              bottom: isCompact ? 6 : 8,
              right: isCompact ? 6 : 8,
              child: ShimmerBox(
                width: isCompact ? 34 : 42,
                height: isCompact ? 16 : 20,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        );

        return SizedBox(
          width: effectiveWidth,
          height: hasBoundedHeight ? constraints.maxHeight : null,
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
              SizedBox(height: gap1),
              ShimmerBox(
                width: effectiveWidth * 0.9,
                height: isCompact ? 10 : 12,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 4),
              ShimmerBox(
                width: effectiveWidth * 0.58,
                height: isCompact ? 10 : 12,
                borderRadius: BorderRadius.circular(4),
              ),
              SizedBox(height: gap2 + 2),
              ShimmerBox(
                width: effectiveWidth * 0.45,
                height: isCompact ? 8 : 10,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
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

  const ShimmerGrid({
    super.key,
    this.count = 12,
    this.aspectRatio = 0.48,
  });

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
          return GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            gridDelegate: AnimeGridDelegate.posterGrid(
              maxWidth: constraints.maxWidth,
              textScale: textScale,
            ),
            itemCount: count,
            itemBuilder: (_, _) => const ShimmerAnimeCard(),
          );
        },
      ),
    );
  }
}

/// Hero banner skeleton mirroring HeroSlideshow dimensions and overlay hierarchy.
class ShimmerHeroSlideshow extends StatelessWidget {
  final double height;

  const ShimmerHeroSlideshow({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: height,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      clipBehavior: Clip.antiAlias,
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
                    ShimmerBox(width: 64, height: 22, borderRadius: BorderRadius.circular(8)),
                    const SizedBox(width: 8),
                    ShimmerBox(width: 72, height: 22, borderRadius: BorderRadius.circular(8)),
                    const SizedBox(width: 8),
                    ShimmerBox(width: 58, height: 22, borderRadius: BorderRadius.circular(8)),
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

/// Skeleton row mirroring AnimeCardCompact (50x72 poster, title, metadata, progress bar, action button).
class ShimmerCompactAnimeCard extends StatelessWidget {
  const ShimmerCompactAnimeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: SkeletonSurfaceCard(
        borderRadius: BorderRadius.circular(12),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            ShimmerBox(
              width: 50,
              height: 72,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ShimmerBox(
                    width: double.infinity,
                    height: 14,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(height: 6),
                  ShimmerBox(
                    width: 140,
                    height: 11,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(height: 10),
                  ShimmerBox(
                    width: double.infinity,
                    height: 6,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ShimmerBox(
              width: 34,
              height: 34,
              borderRadius: BorderRadius.circular(10),
            ),
          ],
        ),
      ),
    );
  }
}

class ShimmerCompactAnimeGrid extends StatelessWidget {
  final int count;

  const ShimmerCompactAnimeGrid({super.key, this.count = 8});

  @override
  Widget build(BuildContext context) {
    return ShimmerTickerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
          if (w >= 1020) {
            final cols = (w / 340).floor().clamp(3, 5);
            return GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisExtent: 96,
                mainAxisSpacing: 10,
                crossAxisSpacing: 12,
              ),
              itemCount: count,
              itemBuilder: (_, _) => const ShimmerCompactAnimeCard(),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            gridDelegate: AnimeGridDelegate.posterGrid(
              maxWidth: w,
              horizontalPadding: 24,
              crossAxisSpacing: w < AppBreakpoints.mobile ? 8 : 12,
              mainAxisSpacing: 12,
              textScale: textScale,
              extraBottomExtent: 34,
            ),
            itemCount: count,
            itemBuilder: (_, _) => const ShimmerAnimeCard(),
          );
        },
      ),
    );
  }
}

/// Schedule card skeleton matching AiringScheduleScreen (90px cover + episode badge + time + title).
class _ShimmerScheduleCard extends StatelessWidget {
  const _ShimmerScheduleCard();

  @override
  Widget build(BuildContext context) {
    return SkeletonSurfaceCard(
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShimmerBox(
            width: 90,
            height: double.infinity,
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      ShimmerBox(width: 44, height: 18, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(width: 8),
                      ShimmerBox(width: 72, height: 12, borderRadius: BorderRadius.circular(4)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: double.infinity, height: 14, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 6),
                      ShimmerBox(width: 120, height: 12, borderRadius: BorderRadius.circular(4)),
                    ],
                  ),
                  Row(
                    children: [
                      ShimmerBox(width: 58, height: 18, borderRadius: BorderRadius.circular(6)),
                      const SizedBox(width: 6),
                      ShimmerBox(width: 52, height: 18, borderRadius: BorderRadius.circular(6)),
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
          final spacing = width < AppBreakpoints.mobile ? 8.0 : 16.0;
          final crossAxisCount = (width / 320).floor().clamp(3, 5);
          final cardWidth =
              (width - (paddingH * 2) - ((crossAxisCount - 1) * spacing)) / crossAxisCount;
          final isCompactVertical = cardWidth < 235.0;
          final mainAxisExtent = isCompactVertical ? (cardWidth * 1.35) + 64.0 : 148.0;
          return GridView.builder(
            padding: EdgeInsets.all(paddingH),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: spacing,
              mainAxisSpacing: spacing,
              mainAxisExtent: mainAxisExtent,
            ),
            itemCount: count,
            itemBuilder: (_, _) =>
                isCompactVertical ? const ShimmerAnimeCard() : const _ShimmerScheduleCard(),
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
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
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
                      borderRadius: BorderRadius.circular(17),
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
                    ShimmerBox(width: 58, height: 22, borderRadius: BorderRadius.circular(8)),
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
                    ShimmerBox(width: 56, height: 28, borderRadius: BorderRadius.circular(14)),
                    const SizedBox(width: 8),
                    ShimmerBox(width: 56, height: 28, borderRadius: BorderRadius.circular(14)),
                    const Spacer(),
                    ShimmerBox(width: 34, height: 28, borderRadius: BorderRadius.circular(14)),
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

  const ShimmerPostFeed({
    super.key,
    this.singleColumnConstrained = false,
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
          final columns = w >= AppBreakpoints.desktop
              ? 3
              : w >= 760
                  ? 2
                  : 1;

          if (columns == 1) {
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (_, idx) => ShimmerFeedPostCard(showMedia: idx.isEven),
            );
          }

          final cardWidth = ((w - 40 - (columns - 1) * 16) / columns).clamp(260.0, 520.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: List.generate(
                columns * 2,
                (idx) => SizedBox(
                  width: cardWidth,
                  child: ShimmerFeedPostCard(showMedia: idx % 2 == 0),
                ),
              ),
            ),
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
                const AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ShimmerBox(
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: BorderRadius.all(Radius.circular(18)),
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
                    ShimmerBox(width: 88, height: 32, borderRadius: BorderRadius.circular(16)),
                  ],
                ),
                const SizedBox(height: 18),
                ShimmerBox(width: double.infinity, height: 28, borderRadius: BorderRadius.circular(6)),
                const SizedBox(height: 8),
                ShimmerBox(width: 240, height: 22, borderRadius: BorderRadius.circular(6)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ShimmerBox(width: 68, height: 24, borderRadius: BorderRadius.circular(12)),
                    const SizedBox(width: 8),
                    ShimmerBox(width: 78, height: 24, borderRadius: BorderRadius.circular(12)),
                  ],
                ),
                const SizedBox(height: 20),
                SkeletonSurfaceCard(
                  borderRadius: BorderRadius.circular(16),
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
                      ShimmerBox(width: double.infinity, height: 96, borderRadius: BorderRadius.circular(10)),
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
      borderRadius: BorderRadius.circular(14),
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
                    borderRadius: BorderRadius.circular(10),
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
          const SizedBox(height: 14),
          ShimmerBox(width: double.infinity, height: 10, borderRadius: BorderRadius.circular(5)),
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
                borderRadius: BorderRadius.circular(14),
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
            borderRadius: BorderRadius.circular(14),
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
                    child: ShimmerBox(width: double.infinity, height: 34, borderRadius: BorderRadius.circular(8)),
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
        borderRadius: BorderRadius.circular(12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            ShimmerBox(
              width: hasThumbnail ? 44 : 28,
              height: hasThumbnail ? 60 : 28,
              borderRadius: BorderRadius.circular(hasThumbnail ? 6 : 8),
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
            ShimmerBox(width: 72, height: 28, borderRadius: BorderRadius.circular(8)),
          ],
        ),
      ),
    ),
    );
  }
}
