import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Deterministic, privacy-preserving client device fingerprinter.
/// Generates a stable hardware hash (fp_<16_hex>) to reliably identify
/// and distinguish physical devices across guest and authenticated sessions.
class DeviceFingerprintUtil {
  static const String _fingerprintStorageKey = 'analytics_device_fingerprint_v1';
  static String? _inMemoryCachedFingerprint;

  /// Returns the currently cached device fingerprint if already computed.
  static String? getCachedFingerprint() {
    if (_inMemoryCachedFingerprint != null &&
        _inMemoryCachedFingerprint!.startsWith('fp_') &&
        _inMemoryCachedFingerprint!.length >= 19) {
      return _inMemoryCachedFingerprint;
    }
    try {
      if (Hive.isBoxOpen('settings')) {
        final box = Hive.box('settings');
        final saved = box.get(_fingerprintStorageKey);
        if (saved is String && saved.startsWith('fp_') && saved.length >= 19) {
          _inMemoryCachedFingerprint = saved;
          return saved;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Computes or retrieves the deterministic device fingerprint.
  /// If [context] is provided, physical resolution and DPR are factored in.
  static Future<String> getOrComputeFingerprint([BuildContext? context]) async {
    final cached = getCachedFingerprint();
    if (cached != null) {
      return cached;
    }

    // Safely extract display metrics synchronously before any async gap
    final media = (context != null && context.mounted) ? MediaQuery.maybeOf(context) : null;

    final buffer = StringBuffer();

    // 1. Platform & OS Baseline
    if (kIsWeb) {
      buffer.write('web|');
    } else {
      try {
        buffer.write('${Platform.operatingSystem}|${Platform.operatingSystemVersion}|');
      } catch (_) {
        buffer.write('unknown_os|');
      }
    }

    // 2. Hardware traits via device_info_plus
    try {
      final devInfo = DeviceInfoPlugin();
      if (!kIsWeb && Platform.isWindows) {
        final w = await devInfo.windowsInfo;
        buffer.write('${w.deviceId}|${w.productId}|${w.numberOfCores}|${w.productName}|${w.systemMemoryInMegabytes}|');
      } else if (!kIsWeb && Platform.isAndroid) {
        final a = await devInfo.androidInfo;
        buffer.write('${a.id}|${a.fingerprint}|${a.hardware}|${a.model}|${a.manufacturer}|${a.brand}|${a.board}|');
      } else if (!kIsWeb && Platform.isIOS) {
        final i = await devInfo.iosInfo;
        buffer.write('${i.identifierForVendor}|${i.utsname.machine}|${i.model}|${i.systemVersion}|');
      } else if (!kIsWeb && Platform.isLinux) {
        final l = await devInfo.linuxInfo;
        buffer.write('${l.machineId}|${l.name}|${l.versionId}|');
      } else if (!kIsWeb && Platform.isMacOS) {
        final m = await devInfo.macOsInfo;
        buffer.write('${m.systemGUID}|${m.model}|${m.computerName}|${m.kernelVersion}|');
      } else if (kIsWeb) {
        final b = await devInfo.webBrowserInfo;
        buffer.write('${b.browserName.name}|${b.platform}|${b.userAgent}|${b.hardwareConcurrency}|${b.vendor}|');
      }
    } catch (_) {}

    // 3. Processors & Architecture
    try {
      if (!kIsWeb) {
        buffer.write('${Platform.numberOfProcessors}|${Platform.environment['PROCESSOR_ARCHITECTURE'] ?? ''}|');
      }
    } catch (_) {}

    // 4. Timezone & Locale
    try {
      final now = DateTime.now();
      buffer.write('${now.timeZoneName}|${now.timeZoneOffset.inMinutes}|');
    } catch (_) {}

    // 5. Display Geometry
    if (media != null) {
      try {
        final physW = (media.size.width * media.devicePixelRatio).round();
        final physH = (media.size.height * media.devicePixelRatio).round();
        buffer.write('${physW}x$physH@${media.devicePixelRatio.toStringAsFixed(2)}|');
      } catch (_) {}
    }

    final rawTraits = buffer.toString();
    final bytes = utf8.encode(rawTraits);
    final digest = sha256.convert(bytes);
    final hashPrefix = digest.toString().substring(0, 16);
    final fingerprint = 'fp_$hashPrefix';

    _inMemoryCachedFingerprint = fingerprint;

    try {
      if (Hive.isBoxOpen('settings')) {
        final box = Hive.box('settings');
        box.put(_fingerprintStorageKey, fingerprint);
      }
    } catch (_) {}

    return fingerprint;
  }
}
