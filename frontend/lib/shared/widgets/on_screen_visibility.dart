import 'package:flutter/material.dart';
import 'package:anitrack/core/utils/platform_guard.dart';

/// Reports whether its [child] currently intersects the enclosing viewport and
/// whether the application is in the active lifecycle state.
class OnScreenVisibilityObserver extends StatefulWidget {
  final Widget child;
  final ValueChanged<bool> onVisibilityChanged;
  final double minVisibleFraction;

  const OnScreenVisibilityObserver({
    super.key,
    required this.child,
    required this.onVisibilityChanged,
    this.minVisibleFraction = 0.15,
  });

  @override
  State<OnScreenVisibilityObserver> createState() =>
      _OnScreenVisibilityObserverState();
}

class _OnScreenVisibilityObserverState extends State<OnScreenVisibilityObserver>
    with WidgetsBindingObserver {
  ScrollPosition? _scrollPosition;
  bool? _lastVisible;
  bool _appResumed = true;
  bool _checkScheduled = false;
  double? _lastEvaluatedPixels;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleCheck(force: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = Scrollable.maybeOf(context)?.position;
    if (!identical(nextPosition, _scrollPosition)) {
      _scrollPosition?.removeListener(_onScrollPositionChanged);
      _scrollPosition = nextPosition;
      _scrollPosition?.addListener(_onScrollPositionChanged);
    }
    _scheduleCheck(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed != resumed) {
      _appResumed = resumed;
      _scheduleCheck(force: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollPosition?.removeListener(_onScrollPositionChanged);
    super.dispose();
  }

  void _onScrollPositionChanged() {
    final pos = _scrollPosition;
    final threshold = PlatformGuard.visibilityObserverScrollDeltaThreshold;
    if (pos != null &&
        threshold > 0 &&
        _lastEvaluatedPixels != null &&
        pos.hasPixels &&
        pos.isScrollingNotifier.value &&
        (pos.pixels - _lastEvaluatedPixels!).abs() < threshold) {
      return;
    }
    _scheduleCheck();
  }

  void _scheduleCheck({bool force = false}) {
    if (_checkScheduled || !mounted) return;
    if (!force) {
      final pos = _scrollPosition;
      final threshold = PlatformGuard.visibilityObserverScrollDeltaThreshold;
      if (pos != null &&
          threshold > 0 &&
          _lastEvaluatedPixels != null &&
          pos.hasPixels &&
          pos.isScrollingNotifier.value &&
          (pos.pixels - _lastEvaluatedPixels!).abs() < threshold) {
        return;
      }
    }
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (mounted) _evaluateVisibility();
    });
  }

  void _evaluateVisibility() {
    final pos = _scrollPosition;
    if (pos != null && pos.hasPixels) {
      _lastEvaluatedPixels = pos.pixels;
    }
    final renderObj = context.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) {
      _emit(false);
      return;
    }

    if (!_appResumed || !TickerMode.valuesOf(context).enabled) {
      _emit(false);
      return;
    }

    final size = renderObj.size;
    if (size.isEmpty) {
      _emit(false);
      return;
    }

    final topLeft = renderObj.localToGlobal(Offset.zero);
    final bottomRight = renderObj.localToGlobal(Offset(size.width, size.height));
    final widgetRect = Rect.fromPoints(topLeft, bottomRight);
    final viewportSize = MediaQuery.sizeOf(context);
    final viewportRect = Offset.zero & viewportSize;

    final intersection = widgetRect.intersect(viewportRect);
    if (intersection.isEmpty) {
      _emit(false);
      return;
    }

    final widgetArea = widgetRect.width * widgetRect.height;
    final visibleArea = intersection.width * intersection.height;
    final visible = widgetArea > 0 &&
        (visibleArea / widgetArea) >= widget.minVisibleFraction;
    _emit(visible);
  }

  void _emit(bool isVisible) {
    if (_lastVisible == isVisible) return;
    _lastVisible = isVisible;
    widget.onVisibilityChanged(isVisible);
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _scheduleCheck();
        return false;
      },
      child: widget.child,
    );
  }
}
