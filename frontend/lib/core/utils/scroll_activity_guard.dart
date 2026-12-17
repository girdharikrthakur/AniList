import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

/// Tracks global scroll activity so hover animations and live persistent chrome
/// backdrop blurs can suspend cleanly while viewports are actively moving,
/// restoring full visuals immediately once scrolling settles.
class ScrollActivityGuard {
  ScrollActivityGuard._();

  static const Duration _defaultSettleDelay = Duration(milliseconds: 140);

  static final ValueNotifier<bool> _isScrolling = ValueNotifier<bool>(false);
  static Timer? _settleTimer;

  static ValueListenable<bool> get isScrollingListenable => _isScrolling;

  static bool get isScrolling => _isScrolling.value;

  static void markScrolling({Duration settleDelay = _defaultSettleDelay}) {
    if (!_isScrolling.value) {
      _isScrolling.value = true;
    }
    _settleTimer?.cancel();
    _settleTimer = Timer(settleDelay, _clearScrolling);
  }

  static void scheduleSettle({
    Duration delay = const Duration(milliseconds: 90),
  }) {
    if (!_isScrolling.value) return;
    _settleTimer?.cancel();
    _settleTimer = Timer(delay, _clearScrolling);
  }

  static void _clearScrolling() {
    _settleTimer?.cancel();
    _settleTimer = null;
    if (_isScrolling.value) {
      _isScrolling.value = false;
    }
  }

  /// Resets timer and state for deterministic widget/unit tests.
  static void resetForTest() {
    _clearScrolling();
  }
}

/// Root observer placed once around the navigator/app tree to keep
/// [ScrollActivityGuard] updated across tabs, routes, and modal sheets.
class ScrollActivityObserver extends StatelessWidget {
  final Widget child;

  const ScrollActivityObserver({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification ||
            notification is ScrollUpdateNotification ||
            notification is OverscrollNotification) {
          ScrollActivityGuard.markScrolling();
        } else if (notification is ScrollEndNotification) {
          ScrollActivityGuard.scheduleSettle();
        }
        return false;
      },
      child: child,
    );
  }
}
