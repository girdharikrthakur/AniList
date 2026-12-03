import 'package:device_info_plus/device_info_plus.dart';

/// Web platform stub providing graceful, web-safe hardware telemetry.
class SystemHardwarePlatform {
  static (int, String) getCpuInfo() {
    return (1, 'JavaScript / Web');
  }

  static (String, String)? getWindowsMemory() => null;
  static (String, String)? getWindowsDiskStorage() => null;
  static (String, String)? getLinuxProcMemInfo() => null;

  static Future<({
    String devModel,
    String? manufacturer,
    String? brand,
    int? sdkInt,
    bool? isPhysical,
    String? totalRam,
    String? freeRam,
    String? totalStorage,
    String? freeStorage,
  })> getPlatformHardwareDetails(DeviceInfoPlugin devInfo) async {
    String devModel = 'Web Browser';
    try {
      final b = await devInfo.webBrowserInfo;
      devModel = 'Web Browser (${b.browserName.name})';
    } catch (_) {}

    return (
      devModel: devModel,
      manufacturer: null,
      brand: null,
      sdkInt: null,
      isPhysical: null,
      totalRam: null,
      freeRam: null,
      totalStorage: null,
      freeStorage: null,
    );
  }
}
