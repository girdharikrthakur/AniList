import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox, ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
export 'package:flutter/rendering.dart' show ScrollCacheExtent;

/// Returns a platform-tuned [ScrollCacheExtent] so mobile devices (Android/iOS)
/// pre-warm offscreen cards ahead of fast flings while desktop keeps wide lookahead.
ScrollCacheExtent adaptiveScrollCacheExtent({
  double mobileViewportFactor = 1.25,
  double desktopViewportFactor = 1.5,
}) {
  final double factor;
  if (PlatformGuard.isMobileTouch) {
    factor = PlatformGuard.resolvedMobileCacheViewportFactor(mobileViewportFactor);
  } else if (PlatformGuard.isWeb) {
    factor = math.min(desktopViewportFactor, 0.75);
  } else {
    factor = desktopViewportFactor;
  }
  return ScrollCacheExtent.viewport(factor);
}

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

  return _AniPageTransitionHost(
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    style: style,
    child: child,
  );
}

class _AniPageTransitionHost extends StatefulWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final AniRouteStyle style;
  final Widget child;

  const _AniPageTransitionHost({
    required this.animation,
    required this.secondaryAnimation,
    required this.style,
    required this.child,
  });

  @override
  State<_AniPageTransitionHost> createState() => _AniPageTransitionHostState();
}

class _AniPageTransitionHostState extends State<_AniPageTransitionHost> {
  late CurvedAnimation _curved;
  late CurvedAnimation _slideRightFadeCurved;
  late CurvedAnimation _secondaryCurved;

  @override
  void initState() {
    super.initState();
    _initCurves();
  }

  void _initCurves() {
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: AppMotion.enterCurve,
      reverseCurve: AppMotion.exitCurve,
    );
    _slideRightFadeCurved = CurvedAnimation(
      parent: widget.animation,
      curve: const Interval(0.0, 0.85, curve: Curves.easeOut),
    );
    _secondaryCurved = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: AppMotion.enterCurve,
      reverseCurve: AppMotion.exitCurve,
    );
  }

  void _disposeCurves() {
    _curved.dispose();
    _slideRightFadeCurved.dispose();
    _secondaryCurved.dispose();
  }

  @override
  void didUpdateWidget(covariant _AniPageTransitionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation) ||
        !identical(oldWidget.secondaryAnimation, widget.secondaryAnimation)) {
      _disposeCurves();
      _initCurves();
    }
  }

  @override
  void dispose() {
    _disposeCurves();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isolatedChild = RepaintBoundary(child: widget.child);

    final Widget content = switch (widget.style) {
      AniRouteStyle.scaleFade => FadeTransition(
          opacity: _curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(_curved),
            child: isolatedChild,
          ),
        ),
      AniRouteStyle.slideRightFade => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(_curved),
          child: FadeTransition(
            opacity: Tween<double>(begin: 0.0, end: 1.0).animate(_slideRightFadeCurved),
            child: isolatedChild,
          ),
        ),
      AniRouteStyle.slideUpFade => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(_curved),
          child: FadeTransition(
            opacity: _curved,
            child: isolatedChild,
          ),
        ),
      AniRouteStyle.fade => FadeTransition(
          opacity: _curved,
          child: isolatedChild,
        ),
    };

    // Pure compositor-driven depth scale + dimming scrim on background routes:
    // cached CurvedAnimations avoid listener churn on rebuilds.
    return ScaleTransition(
      scale: Tween<double>(begin: 1.0, end: 0.96).animate(_secondaryCurved),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          content,
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: Tween<double>(begin: 0.0, end: 0.18).animate(_secondaryCurved),
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ],
      ),
    );
  }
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

class _OpaqueRouteSurface extends StatelessWidget {
  final Widget child;

  const _OpaqueRouteSurface({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Theme(
        data: theme.copyWith(scaffoldBackgroundColor: Colors.transparent),
        child: child,
      ),
    );
  }
}

/// Builds a [CustomTransitionPage] for GoRouter using unified [AppMotion] tokens.
CustomTransitionPage<T> buildAniRoutePage<T>({
  required LocalKey key,
  required Widget child,
  AniRouteStyle style = AniRouteStyle.scaleFade,
  bool useAmbientGlass = true,
  bool opaqueBackdrop = true,
}) {
  final Widget resolvedChild = useAmbientGlass
      ? AmbientGlassSurface(child: child)
      : (opaqueBackdrop ? _OpaqueRouteSurface(child: child) : child);
  return CustomTransitionPage<T>(
    key: key,
    child: resolvedChild,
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
                  ? ClipRect(
                      child: AppSurfaces.buildBackdropFilter(
                        dialogContext,
                        sigma: blurSigma,
                        child: ColoredBox(color: effectiveBarrier),
                      ),
                    )
                  : ColoredBox(color: effectiveBarrier),
            ),
            child,
          ],
        );
      }

      return _AniDialogTransitionHost(
        animation: animation,
        effectiveBarrier: effectiveBarrier,
        blurSigma: blurSigma,
        onBarrierTap: onBarrierTap(),
        child: child,
      );
    },
  );
}

class _AniDialogTransitionHost extends StatefulWidget {
  final Animation<double> animation;
  final Color effectiveBarrier;
  final double blurSigma;
  final VoidCallback? onBarrierTap;
  final Widget child;

  const _AniDialogTransitionHost({
    required this.animation,
    required this.effectiveBarrier,
    required this.blurSigma,
    required this.onBarrierTap,
    required this.child,
  });

  @override
  State<_AniDialogTransitionHost> createState() =>
      _AniDialogTransitionHostState();
}

class _AniDialogTransitionHostState extends State<_AniDialogTransitionHost> {
  late CurvedAnimation _curved;
  late Animation<Offset> _slide;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _initCurves();
  }

  void _initCurves() {
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: AppMotion.crispCurve,
      reverseCurve: AppMotion.exitCurve,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.025),
      end: Offset.zero,
    ).animate(_curved);
    _scale = Tween<double>(begin: 0.94, end: 1.0).animate(_curved);
  }

  @override
  void didUpdateWidget(covariant _AniDialogTransitionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) {
      _curved.dispose();
      _initCurves();
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allowDesktopBlur = widget.blurSigma > 0.1 &&
        PlatformGuard.allowPersistentChromeBlur &&
        !PlatformGuard.isWeb;
    final settledBlurSigma = math.min(
      PlatformGuard.resolvedBlurSigma(widget.blurSigma, isOverlayOrChrome: true),
      7.0,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onBarrierTap,
          child: AnimatedBuilder(
            animation: _curved,
            builder: (context, _) {
              final t = _curved.value.clamp(0.0, 1.0);
              final scrim = ColoredBox(
                color: Color.lerp(
                  Colors.transparent,
                  widget.effectiveBarrier,
                  t,
                )!,
              );
              // Only apply Gaussian blur once settled on native desktop so dialog
              // open/close flight stays tear-free without per-frame blur saveLayers.
              if (allowDesktopBlur && t >= 0.99) {
                return ClipRect(
                  child: AppSurfaces.buildBackdropFilter(
                    context,
                    sigma: settledBlurSigma,
                    child: scrim,
                  ),
                );
              }
              return scrim;
            },
          ),
        ),
        FadeTransition(
          opacity: _curved,
          child: SlideTransition(
            position: _slide,
            child: ScaleTransition(
              scale: _scale,
              child: RepaintBoundary(child: widget.child),
            ),
          ),
        ),
      ],
    );
  }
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
  final effectiveBarrier = barrierColor ?? Colors.black.withValues(alpha: 0.56);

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
    builder: (ctx) => RepaintBoundary(child: builder(ctx)),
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
  late final Animation<double> _curved;
  late final Animation<double> _fade;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: 1.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.enterCurve,
    );
    _fade = Tween<double>(begin: 0.72, end: 1.0).animate(_curved);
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
    final slideAnimation = Tween<Offset>(
      begin: Offset(0.010 * _direction, 0),
      end: Offset.zero,
    ).animate(_curved);
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: slideAnimation,
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }
}

/// Stacked branch container that isolates active branch repaints, keeps
/// inactive branches frozen against background relayout during viewport/keyboard
/// resizes, and disables pointers, focus traversal, and tickers when hidden.
class AniFrozenBranchContainer extends StatefulWidget {
  final int currentIndex;
  final List<Widget> children;
  final bool lazyMount;

  const AniFrozenBranchContainer({
    super.key,
    required this.currentIndex,
    required this.children,
    this.lazyMount = false,
  });

  @override
  State<AniFrozenBranchContainer> createState() =>
      _AniFrozenBranchContainerState();
}

class _AniFrozenBranchContainerState extends State<AniFrozenBranchContainer> {
  final Set<int> _activatedIndices = <int>{};

  @override
  void initState() {
    super.initState();
    _markCurrentActivated();
  }

  @override
  void didUpdateWidget(covariant AniFrozenBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _markCurrentActivated();
  }

  void _markCurrentActivated() {
    if (widget.currentIndex >= 0 &&
        widget.currentIndex < widget.children.length) {
      _activatedIndices.add(widget.currentIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: List<Widget>.generate(widget.children.length, (int index) {
        final bool isActive = index == widget.currentIndex;
        final bool shouldMount =
            !widget.lazyMount || isActive || _activatedIndices.contains(index);

        final Widget branchChild = shouldMount
            ? widget.children[index]
            : const SizedBox.shrink();

        return RepaintBoundary(
          child: Offstage(
            offstage: !isActive,
            child: IgnorePointer(
              ignoring: !isActive,
              child: TickerMode(
                enabled: isActive,
                child: ExcludeFocus(
                  excluding: !isActive,
                  child: _FrozenOffstageLayout(
                    isActive: isActive,
                    child: branchChild,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Caches the last active [Size] of a branch while [isActive] is false so
/// viewport, rotation, or keyboard resizes only relayout the visible branch.
class _FrozenOffstageLayout extends SingleChildRenderObjectWidget {
  final bool isActive;

  const _FrozenOffstageLayout({
    required this.isActive,
    required super.child,
  });

  @override
  _RenderFrozenOffstageLayout createRenderObject(BuildContext context) {
    return _RenderFrozenOffstageLayout(isActive);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFrozenOffstageLayout renderObject,
  ) {
    renderObject.isActive = isActive;
  }
}

class _RenderFrozenOffstageLayout extends RenderProxyBox {
  _RenderFrozenOffstageLayout(this._isActive);

  bool _isActive;
  BoxConstraints? _frozenConstraints;
  Size? _frozenSize;

  set isActive(bool value) {
    if (_isActive == value) return;
    _isActive = value;
    if (value) {
      markNeedsLayout();
    }
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }

    if (!_isActive && _frozenConstraints != null && _frozenSize != null) {
      c.layout(_frozenConstraints!, parentUsesSize: true);
      size = constraints.constrain(_frozenSize!);
      return;
    }

    _frozenConstraints = constraints;
    c.layout(constraints, parentUsesSize: true);
    size = c.size;
    _frozenSize = size;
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
      child: RepaintBoundary(child: child),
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
    this.itemDelay = const Duration(milliseconds: 22),
    this.baseDelay = Duration.zero,
    this.duration = const Duration(milliseconds: 340),
    this.maxStaggerIndex = 32,
    this.slideOffset = const Offset(0, 0.06),
  });

  @override
  State<AniStaggeredItem> createState() => _AniStaggeredItemState();
}

class _AniStaggeredItemState extends State<AniStaggeredItem>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _fade;
  Animation<Offset>? _slide;
  Timer? _timer;
  bool _initialized = false;
  bool _bypassAnimation = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isActivelyScrolling = Scrollable.recommendDeferredLoadingForContext(context) ||
        (Scrollable.maybeOf(context)?.position.isScrollingNotifier.value ?? false);
    final shouldSkipOnScroll = isActivelyScrolling ||
        (PlatformGuard.throttleScrollItemAnimations &&
            widget.index > widget.maxStaggerIndex);

    if (disableAnimations || shouldSkipOnScroll) {
      _bypassAnimation = true;
      return;
    }

    final isBeyondInitialFold = widget.index > widget.maxStaggerIndex;
    final effectiveDuration = isBeyondInitialFold
        ? Duration(
            milliseconds:
                (widget.duration.inMilliseconds * 0.55).round().clamp(140, 220),
          )
        : widget.duration;
    final ctrl = AnimationController(
      vsync: this,
      duration: effectiveDuration,
    );
    _ctrl = ctrl;
    final curved = CurvedAnimation(
      parent: ctrl,
      curve: AppMotion.iosSpringCurve,
    );
    _fade = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _slide = Tween<Offset>(
      begin: isBeyondInitialFold ? widget.slideOffset * 0.6 : widget.slideOffset,
      end: Offset.zero,
    ).animate(curved);

    final delay = isBeyondInitialFold
        ? Duration.zero
        : widget.baseDelay + (widget.itemDelay * widget.index);

    if (delay == Duration.zero) {
      ctrl.forward();
    } else {
      _timer = Timer(delay, () {
        if (mounted) {
          ctrl.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_bypassAnimation || _fade == null || _slide == null || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _fade!,
        child: SlideTransition(
          position: _slide!,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Attaches to [route]'s transition animation (waiting cleanly past Flutter's
/// Frame-0 `offstage` Hero measurement pass where `animation` is temporarily
/// `kAlwaysCompleteAnimation`) and invokes [onSettled] once the route finishes
/// transitioning (or after [fallbackDelay]).
VoidCallback watchRouteTransitionSettled({
  required ModalRoute<dynamic>? route,
  required VoidCallback onSettled,
  Duration fallbackDelay = const Duration(milliseconds: 420),
}) {
  final routeAnimation = route?.animation;
  if (route == null || routeAnimation == null) {
    onSettled();
    return () {};
  }

  if (!route.offstage && routeAnimation.isCompleted) {
    onSettled();
    return () {};
  }

  var done = false;
  Timer? fallbackTimer;
  void Function(AnimationStatus)? statusListener;

  void finish() {
    if (done) return;
    done = true;
    fallbackTimer?.cancel();
    fallbackTimer = null;
    if (statusListener != null) {
      routeAnimation.removeStatusListener(statusListener);
    }
    onSettled();
  }

  statusListener = (status) {
    if (!route.offstage && status == AnimationStatus.completed) {
      finish();
    }
  };

  routeAnimation.addStatusListener(statusListener);
  fallbackTimer = Timer(fallbackDelay, finish);

  // Handles zero-duration transitions cleanly once the Frame-0 offstage pass ends.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!done && !route.offstage && routeAnimation.isCompleted) {
      finish();
    }
  });

  return () {
    done = true;
    fallbackTimer?.cancel();
    fallbackTimer = null;
    if (statusListener != null) {
      routeAnimation.removeStatusListener(statusListener);
    }
  };
}

/// Holds heavyweight screen bodies behind a lightweight [placeholderBuilder]
/// while the enclosing [ModalRoute] push transition is in flight so incoming
/// data mounts and deep widget trees never contend with page flight.
class AniTransitionSettledGate extends StatefulWidget {
  final WidgetBuilder placeholderBuilder;
  final WidgetBuilder childBuilder;
  final Duration fallbackDelay;
  final Duration revealDuration;

  const AniTransitionSettledGate({
    super.key,
    required this.placeholderBuilder,
    required this.childBuilder,
    this.fallbackDelay = const Duration(milliseconds: 420),
    this.revealDuration = const Duration(milliseconds: 180),
  });

  @override
  State<AniTransitionSettledGate> createState() =>
      _AniTransitionSettledGateState();
}

class _AniTransitionSettledGateState extends State<AniTransitionSettledGate> {
  bool _settled = false;
  bool _watchedRoute = false;
  VoidCallback? _cancelRouteWatch;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settled || _watchedRoute) return;

    if (MediaQuery.disableAnimationsOf(context)) {
      _settled = true;
      return;
    }

    _watchedRoute = true;
    var initializing = true;
    _cancelRouteWatch = watchRouteTransitionSettled(
      route: ModalRoute.of(context),
      fallbackDelay: widget.fallbackDelay,
      onSettled: () {
        if (_settled) return;
        if (initializing) {
          _settled = true;
        } else if (mounted) {
          setState(() => _settled = true);
        }
      },
    );
    initializing = false;
  }

  @override
  void dispose() {
    _cancelRouteWatch?.call();
    _cancelRouteWatch = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final Widget content = _settled
        ? KeyedSubtree(
            key: const ValueKey<String>('ani_transition_settled_child'),
            child: widget.childBuilder(context),
          )
        : KeyedSubtree(
            key: const ValueKey<String>('ani_transition_settled_placeholder'),
            child: widget.placeholderBuilder(context),
          );

    if (disableAnimations || widget.revealDuration == Duration.zero) {
      return content;
    }

    return AnimatedSwitcher(
      duration: widget.revealDuration,
      switchInCurve: AppMotion.enterCurve,
      switchOutCurve: AppMotion.exitCurve,
      child: content,
    );
  }
}

