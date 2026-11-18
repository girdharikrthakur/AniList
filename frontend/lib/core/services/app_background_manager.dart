import 'dart:io';
import 'package:flutter/services.dart';

/// Central manager for background execution across Android and Windows.
/// Ensures the app process and background synchronization tasks stay active
/// when minimized or when the user navigates back at the root shell.
class AppBackgroundManager {
  static const MethodChannel _lifecycleChannel =
      MethodChannel('com.anitrack/lifecycle');

  /// Sends the app to the background without destroying activity/process state.
  static Future<void> moveToBackground() async {
    try {
      if (Platform.isAndroid) {
        // Invokes native Android moveTaskToBack(true) via MainActivity channel.
        // Fallback to platform SystemNavigator if channel is unavailable.
        try {
          await _lifecycleChannel.invokeMethod('moveToBackground');
        } catch (_) {
          await SystemChannels.platform.invokeMethod<void>(
            'SystemNavigator.pop',
            false,
          );
        }
      } else if (Platform.isWindows) {
        // On Windows desktop, we keep the process running.
      }
    } catch (_) {
      // Graceful degradation
    }
  }
}
