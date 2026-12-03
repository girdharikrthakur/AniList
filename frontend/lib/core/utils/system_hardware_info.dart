import 'package:flutter/widgets.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'system_hardware_native.dart';

/// Comprehensive, privacy-preserving client hardware and environment telemetry snapshot.
class SystemHardwareMetrics {
  final String deviceModel;
  final String? manufacturer;
  final String? brand;
  final int? sdkInt;
  final bool? isPhysicalDevice;
  final String? totalRamGB;
  final String? freeRamGB;
  final String? totalStorageGB;
  final String? freeStorageGB;
  final int cpuCores;
  final String cpuArchitecture;
  final String physicalResolution;
  final String viewportResolution;
  final double devicePixelRatio;
  final double? refreshRateHz;
  final double cutoutTopInset;
  final double navBottomInset;
  final double textScaleFactor;
  final double? imageCacheCurrentMB;
  final double? imageCacheMaxMB;
  final String? countryCode;
  final String? localeTag;

  const SystemHardwareMetrics({
    required this.deviceModel,
    this.manufacturer,
    this.brand,
    this.sdkInt,
    this.isPhysicalDevice,
    this.totalRamGB,
    this.freeRamGB,
    this.totalStorageGB,
    this.freeStorageGB,
    required this.cpuCores,
    required this.cpuArchitecture,
    required this.physicalResolution,
    required this.viewportResolution,
    required this.devicePixelRatio,
    this.refreshRateHz,
    required this.cutoutTopInset,
    required this.navBottomInset,
    required this.textScaleFactor,
    this.imageCacheCurrentMB,
    this.imageCacheMaxMB,
    this.countryCode,
    this.localeTag,
  });

  Map<String, dynamic> toMap() {
    return {
      'device_model': deviceModel,
      if (manufacturer != null) 'manufacturer': manufacturer,
      if (brand != null) 'brand': brand,
      if (sdkInt != null) 'android_sdk_int': sdkInt,
      if (isPhysicalDevice != null) 'is_physical_device': isPhysicalDevice,
      if (totalRamGB != null) 'total_ram': totalRamGB,
      if (freeRamGB != null) 'free_ram': freeRamGB,
      if (totalStorageGB != null) 'total_storage': totalStorageGB,
      if (freeStorageGB != null) 'free_storage': freeStorageGB,
      'cpu_cores': cpuCores,
      'cpu_architecture': cpuArchitecture,
      'physical_resolution': physicalResolution,
      'viewport_resolution': viewportResolution,
      'device_pixel_ratio': devicePixelRatio,
      if (refreshRateHz != null) 'refresh_rate_hz': refreshRateHz,
      'cutout_top_inset': cutoutTopInset,
      'nav_bottom_inset': navBottomInset,
      'text_scale_factor': textScaleFactor,
      if (imageCacheCurrentMB != null) 'image_cache_current_mb': imageCacheCurrentMB,
      if (imageCacheMaxMB != null) 'image_cache_max_mb': imageCacheMaxMB,
      if (countryCode != null) 'country_code': countryCode,
      if (localeTag != null) 'locale': localeTag,
    };
  }

  /// Collects all client hardware and display metrics.
  static Future<SystemHardwareMetrics> collect(BuildContext context) async {
    final media = MediaQuery.of(context);
    final size = media.size;
    final dpr = media.devicePixelRatio;
    final padding = media.padding;
    final textScale = media.textScaler.scale(1.0);

    // Refresh rate from FlutterView if available
    double? refreshHz;
    try {
      refreshHz = View.of(context).display.refreshRate;
    } catch (_) {}

    // Zero-permission country and locale resolution (synchronous before async gaps)
    String? country;
    String? localeTag;
    try {
      final loc = View.of(context).platformDispatcher.locale;
      country = loc.countryCode;
      localeTag = loc.toLanguageTag();
    } catch (_) {
      try {
        final loc = WidgetsBinding.instance.platformDispatcher.locale;
        country = loc.countryCode;
        localeTag = loc.toLanguageTag();
      } catch (_) {}
    }

    // Image cache footprint
    double? imgCacheMB;
    double? imgCacheMaxMB;
    try {
      final cache = PaintingBinding.instance.imageCache;
      imgCacheMB = double.parse((cache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(2));
      imgCacheMaxMB = double.parse((cache.maximumSizeBytes / (1024 * 1024)).toStringAsFixed(2));
    } catch (_) {}

    // CPU info via platform helper
    final (cores, arch) = SystemHardwarePlatform.getCpuInfo();

    // Hardware details via platform helper
    final devInfo = DeviceInfoPlugin();
    final hw = await SystemHardwarePlatform.getPlatformHardwareDetails(devInfo);

    final physW = (size.width * dpr).toInt();
    final physH = (size.height * dpr).toInt();

    return SystemHardwareMetrics(
      deviceModel: hw.devModel,
      manufacturer: hw.manufacturer,
      brand: hw.brand,
      sdkInt: hw.sdkInt,
      isPhysicalDevice: hw.isPhysical,
      totalRamGB: hw.totalRam,
      freeRamGB: hw.freeRam,
      totalStorageGB: hw.totalStorage,
      freeStorageGB: hw.freeStorage,
      cpuCores: cores,
      cpuArchitecture: arch,
      physicalResolution: '${physW}x$physH',
      viewportResolution: '${size.width.toInt()}x${size.height.toInt()}',
      devicePixelRatio: double.parse(dpr.toStringAsFixed(2)),
      refreshRateHz: refreshHz != null ? double.parse(refreshHz.toStringAsFixed(1)) : null,
      cutoutTopInset: padding.top,
      navBottomInset: padding.bottom,
      textScaleFactor: double.parse(textScale.toStringAsFixed(2)),
      imageCacheCurrentMB: imgCacheMB,
      imageCacheMaxMB: imgCacheMaxMB,
      countryCode: country,
      localeTag: localeTag,
    );
  }
}
