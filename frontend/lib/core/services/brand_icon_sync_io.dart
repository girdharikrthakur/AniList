import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

const MethodChannel _lifecycleChannel = MethodChannel('com.anitrack/lifecycle');

Future<void> applyPlatformBrandIcon({required bool isPro}) async {
  if (kIsWeb || !(Platform.isWindows || Platform.isAndroid)) {
    return;
  }
  try {
    await _lifecycleChannel.invokeMethod<bool>(
      'setBrandIconVariant',
      <String, dynamic>{'isPro': isPro},
    );
  } catch (_) {
    // Platform runner or test environment may not bind the channel.
  }
}
