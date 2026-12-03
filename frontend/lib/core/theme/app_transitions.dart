import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
export 'package:flutter/rendering.dart' show ScrollCacheExtent;

/// Centralized motion tokens and transition primitives for AniTrack.
class AppMotion {
  AppMotion._();

  static const Duration pageDuration = Duration(milliseconds: 320);
  static const Duration pageReverseDuration = Duration(milliseconds: 260);
  static const Duration dialogDuration = Duration(milliseconds: 260);
  static const Duration dialogReverseDuration = Duration(milliseconds: 200);
  static const Duration sheetDuration = Duration(milliseconds: 320);
  static const Duration tabDuration = Duration(milliseconds: 240);
  static const Duration selectionDuration = Duration(milliseconds: 200);

  /// Apple / iOS native deceleration curve (smooth continuous momentum)
  static const Curve iosDefaultCurve = Cubic(0.25, 0.1, 0.25, 1.0);

  /// Apple / iOS spring bounce curve with soft overshoot
  static const Curve iosSpringCurve = Cubic(0.32, 0.72, 0.0, 1.0);

  /// Apple / iOS sheet presentation curve
  static const Curve iosSheetCurve = Cubic(0.32, 1.0, 0.32, 1.0);

  static const Curve enterCurve = iosDefaultCurve;
  static const Curve exitCurve = Cubic(0.25, 0.1, 0.25, 1.0);
  static const Curve crispCurve = iosSpringCurve;
}

enum AniRouteStyle {
  scaleFade,
  slideRightFade,
  slideUpFade,
  fade,
}

Widget buildAniPageTransition({
  required BuildContext context,
  required Animation<double> animation,
  required Animation<double> secondaryAnimation,
  required Widget child,
  AniRouteStyle style = AniRouteStyle.slideRightFade,
}) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return child;
  }

  final curved = CurvedAnimation(
    parent: animation,
    curve: AppMotion.enterCurve,
    reverseCurve: AppMotion.exitCurve,
  );

  final secondaryCurved = CurvedAnimation(
    parent: secondaryAnimation,
    curve: AppMotion.enterCurve,
    reverseCurve: AppMotion.exitCurve,
  );

  final Widget content = switch (style) {
    AniRouteStyle.scaleFade => FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      ),
    AniRouteStyle.slideRightFade => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.08, 0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(
              parent: animation,
              curve: const Interval(0.0, 0.85, curve: Curves.easeOut),
            ),
          ),
          child: child,
        ),
      ),
    AniRouteStyle.slideUpFade => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(
          opacity: curved,
          child: child,
        ),
      ),
    AniRouteStyle.fade => FadeTransition(
        opacity: curved,
        child: child,
      ),
  };

  // iOS depth effect: Background screen gently scales to 0.96 with subtle dimming.
  // Using RepaintBoundary and avoiding per-frame dynamic ClipRRect radius eliminates
  // expensive saveLayer re-allocations on the raster thread during page pushes.
  return AnimatedBuilder(
    animation: secondaryCurved,
    builder: (context, childWidget) {
      final progress = secondaryCurved.value;
      if (progress <= 0) return childWidget!;
      final scale = 1.0 - (0.04 * progress);
      return Transform.scale(
        scale: scale,
        child: RepaintBoundary(
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              childWidget!,
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.18 * progress),
                ),
              ),
            ],
          ),
        ),
      );
    },
    child: content,
  );
}

/// Global [PageTransitionsBuilder] applied through [ThemeData.pageTransitionsTheme]
/// so imperative [MaterialPageRoute] pushes share the same frosted motion feel.
class AniPageTransitionsBuilder extends PageTransitionsBuilder {
  final AniRouteStyle style;

  const AniPageTransitionsBuilder({
    this.style = AniRouteStyle.slideRightFade,
  });

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildAniPageTransition(
      context: context,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      style: style,
      child: child,
    );
  }
}

/// Builds a [CustomTransitionPage] for GoRouter using unified [AppMotion] tokens.
CustomTransitionPage<T> buildAniRoutePage<T>({
  required LocalKey key,
  required Widget child,
  AniRouteStyle style = AniRouteStyle.scaleFade,
  bool useAmbientGlass = true,
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: useAmbientGlass ? AmbientGlassSurface(child: child) : child,
    transitionDuration: AppMotion.pageDuration,
    reverseTransitionDuration: AppMotion.pageReverseDuration,
    transitionsBuilder: (context, animation, secondaryAnimation, c) {
      return buildAniPageTransition(
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        style: style,
        child: c,
      );
    },
  );
}

/// Displays a dialog with animated backdrop blur, scale depth, micro-slide, and fade.
Future<T?> showAniDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  double blurSigma = 14.0,
}) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  final effectiveBarrier = barrierColor ?? Colors.black.withValues(alpha: 0.58);

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration:
        disableAnimations ? Duration.zero : AppMotion.dialogDuration,
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      VoidCallback? onBarrierTap() {
        if (!barrierDismissible) return null;
        return () {
          final route = ModalRoute.of(dialogContext);
          if (route != null && route.isCurrent) {
            Navigator.of(dialogContext).maybePop();
          }
        };
      }

      if (disableAnimations) {
        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBarrierTap(),
              child: blurSigma > 0.1
                  ? BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: blurSigma,
                        sigmaY: blurSigma,
                      ),
                      child: ColoredBox(color: effectiveBarrier),
                    )
                  : ColoredBox(color: effectiveBarrier),
            ),
            child,
          ],
        );
      }

      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.crispCurve,
        reverseCurve: AppMotion.exitCurve,
      );
      final animatedBarrier = Color.lerp(
        Colors.transparent,
        effectiveBarrier,
        curved.value.clamp(0.0, 1.0),
      )!;

      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onBarrierTap(),
            child: blurSigma > 0.1
                ? FadeTransition(
                    opacity: curved,
                    child: RepaintBoundary(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                          sigmaX: blurSigma,
                          sigmaY: blurSigma,
                        ),
                        child: ColoredBox(color: effectiveBarrier),
                      ),
                    ),
                  )
                : ColoredBox(color: animatedBarrier),
          ),
          FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.025),
                end: Offset.zero,
              ).animate(curved),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
                child: RepaintBoundary(child: child),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Displays a modal bottom sheet with unified [AppMotion.sheetDuration],
/// [AppMotion.iosSheetCurve], and optional blurred backdrop scrim.
Future<T?> showAniModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor = Colors.transparent,
  Color? barrierColor,
  ShapeBorder? shape,
  double blurSigma = 0.0,
}) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  final effectiveBarrier = barrierColor ?? Colors.black.withValues(alpha: 0.55);

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: backgroundColor,
    barrierColor: effectiveBarrier,
    shape: shape,
    sheetAnimationStyle: disableAnimations
        ? AnimationStyle.noAnimation
        : AnimationStyle(
            duration: AppMotion.sheetDuration,
            reverseDuration: AppMotion.dialogReverseDuration,
            curve: AppMotion.iosSheetCurve,
            reverseCurve: AppMotion.exitCurve,
          ),
    builder: blurSigma > 0.1
        ? (ctx) => BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: builder(ctx),
            )
        : builder,
  );
}

/// Smoothly animates a single stateful shell/branch container (like [StatefulNavigationShell])
/// whenever [activeIndex] changes, without duplicating GlobalKeys.
class AniShellBranchTransition extends StatefulWidget {
  final int activeIndex;
  final Widget child;

  const AniShellBranchTransition({
    super.key,
    required this.activeIndex,
    required this.child,
  });

  @override
  State<AniShellBranchTransition> createState() =>
      _AniShellBranchTransitionState();
}

class _AniShellBranchTransitionState extends State<AniShellBranchTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _curved;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.tabDuration,
      value: 1.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.enterCurve,
    );
  }

  @override
  void didUpdateWidget(covariant AniShellBranchTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeIndex != oldWidget.activeIndex) {
      _direction = widget.activeIndex > oldWidget.activeIndex ? 1.0 : -1.0;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curved,
      child: widget.child,
      builder: (context, child) {
        final t = _curved.value;
        final dx = (1.0 - t) * 14.0 * _direction;
        final opacity = (0.45 + 0.55 * t).clamp(0.0, 1.0);
        final scale = 0.992 + 0.008 * t;
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(dx, 0),
            child: Transform.scale(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Crossfades and softly resizes selection / filter swaps inside cards and lists.
class AniContentSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final bool animateSize;

  const AniContentSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.selectionDuration,
    this.animateSize = true,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final switcher = AnimatedSwitcher(
      duration: disableAnimations ? Duration.zero : duration,
      switchInCurve: AppMotion.enterCurve,
      switchOutCurve: AppMotion.exitCurve,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            ?currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.015),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: child,
    );

    if (!animateSize || disableAnimations) return switcher;
    return AnimatedSize(
      duration: duration,
      curve: AppMotion.enterCurve,
      alignment: Alignment.topCenter,
      child: switcher,
    );
  }
}

/// Apple / iOS App Store tactile card press spring animation.
/// Gently squishes to [scaleDown] on touch-down with light haptics,
/// and springs back with momentum on release.
class AniPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final double scaleDown;
  final Duration duration;
  final HitTestBehavior behavior;

  const AniPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.scaleDown = 0.965,
    this.duration = const Duration(milliseconds: 140),
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<AniPressable> createState() => _AniPressableState();
}

class _AniPressableState extends State<AniPressable>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _scale;

  AnimationController _ensureController() {
    final existing = _ctrl;
    if (existing != null) return existing;
    final ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: const Duration(milliseconds: 220),
    );
    _ctrl = ctrl;
    _scale = Tween<double>(begin: 1.0, end: widget.scaleDown).animate(
      CurvedAnimation(parent: ctrl, curve: AppMotion.iosSpringCurve),
    );
    return ctrl;
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.onTap != null || widget.onLongPress != null) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        final ctrl = _ensureController();
        if (mounted) {
          setState(() {});
        }
        ctrl.forward();
      }
      try {
        HapticFeedback.selectionClick();
      } catch (_) {}
    }
  }

  void _onTapUp(TapUpDetails _) {
    _ctrl?.reverse();
  }

  void _onTapCancel() {
    _ctrl?.reverse();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return GestureDetector(
        behavior: widget.behavior,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTap: widget.onSecondaryTap,
        child: widget.child,
      );
    }

    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onSecondaryTap: widget.onSecondaryTap,
      child: _scale != null
          ? ScaleTransition(
              scale: _scale!,
              child: widget.child,
            )
          : widget.child,
    );
  }
}

/// Builds an Apple iOS-style cross-fade and micro-scale page transition
/// for switching main shell tabs.
Widget buildAniTabTransition({
  required BuildContext context,
  required Animation<double> animation,
  required Widget child,
}) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return child;
  }
  final curved = CurvedAnimation(
    parent: animation,
    curve: AppMotion.iosDefaultCurve,
  );
  return FadeTransition(
    opacity: curved,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.985, end: 1.0).animate(curved),
      child: child,
    ),
  );
}

/// Renders an item with a high-performance staggered entrance animation
/// (subtle upward slide + opacity fade).
/// Capped at [maxStaggerIndex] to ensure items below the fold during fast
/// scrolling do not experience unnecessary delays.
class AniStaggeredItem extends StatefulWidget {
  final int index;
  final Widget child;
  final Duration itemDelay;
  final Duration baseDelay;
  final Duration duration;
  final int maxStaggerIndex;
  final Offset slideOffset;

  const AniStaggeredItem({
    super.key,
    required this.index,
    required this.child,
    this.itemDelay = const Duration(milliseconds: 32),
    this.baseDelay = Duration.zero,
    this.duration = const Duration(milliseconds: 340),
    this.maxStaggerIndex = 8,
    this.slideOffset = const Offset(0, 0.06),
  });

  @override
  State<AniStaggeredItem> createState() => _AniStaggeredItemState();
}

class _AniStaggeredItemState extends State<AniStaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: AppMotion.iosSpringCurve,
    );
    _fade = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _slide = Tween<Offset>(begin: widget.slideOffset, end: Offset.zero).animate(curved);

    final effectiveIndex = widget.index.clamp(0, widget.maxStaggerIndex);
    final delay = widget.baseDelay + (widget.itemDelay * effectiveIndex);

    if (delay == Duration.zero) {
      _ctrl.forward();
    } else {
      _timer = Timer(delay, () {
        if (mounted) {
          _ctrl.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

