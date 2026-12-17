import 'package:anitrack/core/services/brand_icon_sync_io.dart'
    if (dart.library.js_interop) 'package:anitrack/core/services/brand_icon_sync_web.dart';

/// Synchronizes platform/OS-level app & browser icons (Windows window/taskbar,
/// Android launcher alias, Web tab favicon) with the active user's Pro/Free tier.
class BrandIconSyncService {
  BrandIconSyncService._();

  static bool? _lastSyncedIsPro;

  static Future<void> sync({required bool isPro}) async {
    if (_lastSyncedIsPro == isPro) return;
    _lastSyncedIsPro = isPro;
    await applyPlatformBrandIcon(isPro: isPro);
  }

  /// Resets cached state for unit tests.
  static void resetForTest() {
    _lastSyncedIsPro = null;
  }
}
