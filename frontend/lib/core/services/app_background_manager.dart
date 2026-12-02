import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform lifecycle and power-state bridge.
///
/// Moves the Android task to the back without finishing the Activity, and
/// queries OS power-save status or opens OS notification settings where supported.
/// Consumer mobile OSes (Android and iOS) always retain authority to suspend
/// or terminate backgrounded apps.
class AppBackgroundManager {
  static const MethodChannel _lifecycleChannel =
      MethodChannel('com.anitrack/lifecycle');

  /// Moves the Android task to the background rather than popping the root route.
  /// On iOS, programmatic app backgrounding is unsupported by platform guidelines.
  static Future<void> moveToBackground() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _lifecycleChannel.invokeMethod('moveToBackground');
        } catch (_) {
          await SystemChannels.platform.invokeMethod<void>(
            'SystemNavigator.pop',
            false,
          );
        }
      }
    } catch (_) {
      // Graceful degradation
    }
  }

  /// Queries OS Battery Saver / Low Power Mode on Android and iOS;
  /// returns false on unsupported platforms.
  static Future<bool> isPowerSaveMode() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    try {
      final result = await _lifecycleChannel.invokeMethod<bool>('isPowerSaveMode');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the OS-level notification settings screen for AniTrack on Android/iOS.
  /// Returns true if the settings screen was launched.
  static Future<bool> openNotificationSettings() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    try {
      final opened =
          await _lifecycleChannel.invokeMethod<bool>('openNotificationSettings');
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }
}
