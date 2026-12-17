import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';

/// Wraps a horizontally scrollable builder with compact left/right navigation
/// arrows that appear automatically whenever off-screen items exist in that direction.
class AniHorizontalScrollArrows extends StatefulWidget {
  final Widget Function(BuildContext context, ScrollController controller)
      builder;
  final ScrollController? controller;
  final double arrowSize;
  final double edgeInset;

  const AniHorizontalScrollArrows({
    super.key,
    required this.builder,
    this.controller,
    this.arrowSize = 30.0,
    this.edgeInset = 6.0,
  });

  @override
  State<AniHorizontalScrollArrows> createState() =>
      _AniHorizontalScrollArrowsState();
}

class _AniHorizontalScrollArrowsState extends State<AniHorizontalScrollArrows> {
  ScrollController? _ownedController;
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  ScrollController get _effectiveController =>
      widget.controller ?? (_ownedController ??= AniScrollController());

  @override
  void initState() {
    super.initState();
    if (PlatformGuard.showHorizontalScrollArrows) {
      _effectiveController.addListener(_syncFromController);
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromController());
    }
  }

  @override
  void didUpdateWidget(covariant AniHorizontalScrollArrows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownedController)
          ?.removeListener(_syncFromController);
      if (widget.controller != null) {
        _ownedController?.dispose();
        _ownedController = null;
      }
      if (PlatformGuard.showHorizontalScrollArrows) {
        _effectiveController.addListener(_syncFromController);
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromController());
      }
    }
  }

  @override
  void dispose() {
    (widget.controller ?? _ownedController)?.removeListener(_syncFromController);
    _ownedController?.dispose();
    _ownedController = null;
    super.dispose();
  }

  void _syncFromController() {
    if (!mounted) return;
    final ctrl = _effectiveController;
    if (!ctrl.hasClients) return;
    _updateMetrics(ctrl.position);
  }

  void _updateMetrics(ScrollMetrics metrics) {
    if (!mounted || !metrics.hasContentDimensions || !metrics.hasPixels) return;
    final left = metrics.pixels > 4.0;
    final right = (metrics.maxScrollExtent - metrics.pixels) > 4.0;
    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  void _scrollBy({required bool forward}) {
    final ctrl = _effectiveController;
    if (!ctrl.hasClients) return;
    final pos = ctrl.position;
    final delta = (pos.viewportDimension * 0.72).clamp(160.0, 640.0);
    final target = (pos.pixels + (forward ? delta : -delta))
        .clamp(0.0, pos.maxScrollExtent);

    if (MediaQuery.disableAnimationsOf(context)) {
      ctrl.jumpTo(target);
      return;
    }

    ctrl.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _effectiveController;
    if (!PlatformGuard.showHorizontalScrollArrows) {
      return widget.builder(context, ctrl);
    }
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.horizontal) {
          _updateMetrics(notification.metrics);
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.horizontal) {
            _updateMetrics(notification.metrics);
          }
          return false;
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            widget.builder(context, ctrl),
            Positioned(
              left: widget.edgeInset,
              child: _ScrollArrowButton(
                visible: _canScrollLeft,
                size: widget.arrowSize,
                icon: Symbols.chevron_left,
                tooltip: 'Scroll left',
                onTap: () => _scrollBy(forward: false),
              ),
            ),
            Positioned(
              right: widget.edgeInset,
              child: _ScrollArrowButton(
                visible: _canScrollRight,
                size: widget.arrowSize,
                icon: Symbols.chevron_right,
                tooltip: 'Scroll right',
                onTap: () => _scrollBy(forward: true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrollArrowButton extends StatelessWidget {
  final bool visible;
  final double size;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ScrollArrowButton({
    required this.visible,
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.92),
        shape: CircleBorder(
          side: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        clipBehavior: PlatformGuard.cardClipBehavior,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: (size * 0.62).clamp(16.0, 22.0),
              color: cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
