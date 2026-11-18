import 'package:flutter/material.dart';
import 'in_app_notification.dart';

/// Legacy enum kept for backwards-compatibility.
/// New code should prefer [InAppNotificationType].
enum AniToastType {
  success,
  error,
  info,
  warning,
}

/// Backwards-compatible adapter for [InAppNotification].
/// All notifications are dynamically consolidated into the sleek Dynamic Pill notification system.
class AniToast {
  static void show(
    BuildContext? context, {
    required String message,
    AniToastType type = AniToastType.info,
    IconData? customIcon,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    final mappedType = switch (type) {
      AniToastType.success => InAppNotificationType.success,
      AniToastType.error => InAppNotificationType.error,
      AniToastType.warning => InAppNotificationType.warning,
      AniToastType.info => InAppNotificationType.info,
    };

    InAppNotification.show(
      context,
      message: message,
      type: mappedType,
      customIcon: customIcon,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  static void success(BuildContext? context, String message) {
    InAppNotification.success(context, message);
  }

  static void error(BuildContext? context, String message) {
    InAppNotification.error(context, message);
  }

  static void info(BuildContext? context, String message) {
    InAppNotification.info(context, message);
  }

  static void warning(BuildContext? context, String message) {
    InAppNotification.warning(context, message);
  }
}
