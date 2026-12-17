import 'dart:ui' show AppExitType;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform lifecycle and power-state bridge.
///
/// Moves the Android task to the back without finishing the Activity,
/// intercepts native desktop close requests for confirmation prompts, and
/// queries OS power-save status or opens OS notification settings where supported.
class AppBackgroundManager {
  static const MethodChannel _lifecycleChannel =
      MethodChannel('com.anitrack/lifecycle');

  static Future<bool> Function()? _closeRequestedHandler;
  static bool _handlerRegistered = false;

  /// Registers a callback invoked when the native desktop runner intercepts
  /// a window close request (`WM_CLOSE` on Windows).
  static void registerCloseHandler(Future<bool> Function()? handler) {
    _closeRequestedHandler = handler;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _lifecycleChannel.setMethodCallHandler((call) async {
        if (call.method == 'onCloseRequested') {
          final cb = _closeRequestedHandler;
          if (cb == null) return true;
          return await cb();
        }
        return null;
      });
    }
  }

  /// Explicitly closes/exits the application after user confirmation.
  static Future<void> exitApp() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _lifecycleChannel.invokeMethod('exitApp');
          return;
        } catch (_) {
          await SystemChannels.platform.invokeMethod<void>(
            'SystemNavigator.pop',
            true,
          );
          return;
        }
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        try {
          await _lifecycleChannel.invokeMethod('confirmWindowClose');
          return;
        } catch (_) {}
      }
      await ServicesBinding.instance.exitApplication(AppExitType.required);
    } catch (_) {
      // Graceful fallback
    }
  }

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
