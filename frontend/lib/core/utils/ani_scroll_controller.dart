import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:anitrack/core/utils/platform_guard.dart';

/// [ScrollController] that smoothly interpolates coarse discrete desktop/web
/// mouse-wheel steps (`>= 32 px`) across display frames using a single lazy
/// [Ticker] while preserving 1:1 sub-pixel precision trackpad scrolling and
/// touch drags with zero microtask churn.
class AniScrollController extends ScrollController {
  AniScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
    super.onAttach,
    super.onDetach,
  });

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _AniSmoothScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

class _AniSmoothScrollPosition extends ScrollPositionWithSingleContext {
  _AniSmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// Threshold separating discrete notched wheel clicks (typically 53-120 px)
  /// from continuous high-frequency trackpad deltas.
  static const double _coarseWheelThresholdPx = 32.0;
  static const double _decayRatePerSecond = 22.0;

  double? _targetScrollPixels;
  Ticker? _wheelTicker;
  Duration? _lastTickElapsed;
  bool _inWheelActivity = false;
  bool _isInitializingWheel = false;

  void _cancelWheelSmoothing({bool endScroll = false}) {
    _targetScrollPixels = null;
    _lastTickElapsed = null;
    if (_wheelTicker?.isActive ?? false) {
      _wheelTicker!.stop();
    }
    if (endScroll && _inWheelActivity) {
      _inWheelActivity = false;
      didEndScroll();
      super.goBallistic(0.0);
    } else {
      _inWheelActivity = false;
    }
  }

  @override
  void goIdle() {
    if (!_inWheelActivity && !_isInitializingWheel) {
      _cancelWheelSmoothing();
    }
    super.goIdle();
  }

  @override
  void beginActivity(ScrollActivity? newActivity) {
    // External drag, ballistic fling, or programmatic animation supersedes wheel glide.
    if (newActivity != null &&
        _inWheelActivity &&
        !_isInitializingWheel &&
        newActivity is! IdleScrollActivity) {
      _cancelWheelSmoothing();
    }
    super.beginActivity(newActivity);
  }

  @override
  void dispose() {
    _wheelTicker?.dispose();
    _wheelTicker = null;
    _targetScrollPixels = null;
    super.dispose();
  }

  @override
  void pointerScroll(double delta) {
    if (!PlatformGuard.allowSmoothWheelScroll ||
        delta == 0.0 ||
        delta.abs() < _coarseWheelThresholdPx ||
        !hasPixels) {
      _cancelWheelSmoothing();
      super.pointerScroll(delta);
      return;
    }

    final base = (_targetScrollPixels != null && (_wheelTicker?.isActive ?? false))
        ? _targetScrollPixels!
        : pixels;
    final targetPixels = math.min(
      math.max(base + delta, minScrollExtent),
      maxScrollExtent,
    );

    if ((targetPixels - pixels).abs() < 0.5) {
      _cancelWheelSmoothing(endScroll: true);
      return;
    }

    _targetScrollPixels = targetPixels;
    updateUserScrollDirection(
      -delta > 0.0 ? ScrollDirection.forward : ScrollDirection.reverse,
    );

    if (!_inWheelActivity) {
      _isInitializingWheel = true;
      _inWheelActivity = true;
      try {
        super.goIdle();
      } finally {
        _isInitializingWheel = false;
      }
      isScrollingNotifier.value = true;
      didStartScroll();
    }

    final ticker = _wheelTicker ??= context.vsync.createTicker(_onWheelTick);
    if (!ticker.isActive) {
      _lastTickElapsed = null;
      ticker.start();
    }
  }

  void _onWheelTick(Duration elapsed) {
    final target = _targetScrollPixels;
    if (target == null || !hasPixels) {
      _cancelWheelSmoothing(endScroll: true);
      return;
    }

    final dtSeconds = _lastTickElapsed == null
        ? (1.0 / 60.0)
        : ((elapsed - _lastTickElapsed!).inMicroseconds / 1000000.0)
            .clamp(0.001, 0.05);
    _lastTickElapsed = elapsed;

    final clampedTarget = math.min(math.max(target, minScrollExtent), maxScrollExtent);
    final diff = clampedTarget - pixels;
    if (diff.abs() <= 0.75) {
      final oldPixels = pixels;
      if (clampedTarget != oldPixels) {
        forcePixels(clampedTarget);
        didUpdateScrollPositionBy(pixels - oldPixels);
      }
      _cancelWheelSmoothing(endScroll: true);
      return;
    }

    final factor = 1.0 - math.exp(-_decayRatePerSecond * dtSeconds);
    final nextPixels = pixels + (diff * factor);
    final oldPixels = pixels;
    forcePixels(nextPixels);
    didUpdateScrollPositionBy(pixels - oldPixels);
  }
}

/// Provides an owned [AniScrollController] to [builder] and disposes it
/// automatically when unmounted.
class AniScrollControllerBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, ScrollController controller)
      builder;

  const AniScrollControllerBuilder({
    super.key,
    required this.builder,
  });

  @override
  State<AniScrollControllerBuilder> createState() =>
      _AniScrollControllerBuilderState();
}

class _AniScrollControllerBuilderState
    extends State<AniScrollControllerBuilder> {
  late final AniScrollController _controller = AniScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
