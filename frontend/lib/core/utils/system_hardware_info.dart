import 'dart:ffi';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:ffi/ffi.dart';

final class _MEMORYSTATUSEX extends Struct {
  @Uint32()
  external int dwLength;
  @Uint32()
  external int dwMemoryLoad;
  @Uint64()
  external int ullTotalPhys;
  @Uint64()
  external int ullAvailPhys;
  @Uint64()
  external int ullTotalPageFile;
  @Uint64()
  external int ullAvailPageFile;
  @Uint64()
  external int ullTotalVirtual;
  @Uint64()
  external int ullAvailVirtual;
  @Uint64()
  external int ullAvailExtendedVirtual;
}

typedef _GlobalMemoryStatusExNative = Int32 Function(Pointer<_MEMORYSTATUSEX> lpBuffer);
typedef _GlobalMemoryStatusExDart = int Function(Pointer<_MEMORYSTATUSEX> lpBuffer);

typedef _GetDiskFreeSpaceExWNative = Int32 Function(
  Pointer<Utf16> lpDirectoryName,
  Pointer<Uint64> lpFreeBytesAvailableToCaller,
  Pointer<Uint64> lpTotalNumberOfBytes,
  Pointer<Uint64> lpTotalNumberOfFreeBytes,
);
typedef _GetDiskFreeSpaceExWDart = int Function(
  Pointer<Utf16> lpDirectoryName,
  Pointer<Uint64> lpFreeBytesAvailableToCaller,
  Pointer<Uint64> lpTotalNumberOfBytes,
  Pointer<Uint64> lpTotalNumberOfFreeBytes,
);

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

    // Image cache footprint
    double? imgCacheMB;
    double? imgCacheMaxMB;
    try {
      final cache = PaintingBinding.instance.imageCache;
      imgCacheMB = double.parse((cache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(2));
      imgCacheMaxMB = double.parse((cache.maximumSizeBytes / (1024 * 1024)).toStringAsFixed(2));
    } catch (_) {}

    // CPU info
    int cores = 1;
    String arch = 'Unknown';
    try {
      if (!kIsWeb) {
        cores = Platform.numberOfProcessors;
        arch = Platform.environment['PROCESSOR_ARCHITECTURE'] ?? Abi.current().toString();
      }
    } catch (_) {}

    // Device Model & Manufacturer via device_info_plus
    String devModel = 'Unknown Device';
    String? manufacturer;
    String? brand;
    int? sdkInt;
    bool? isPhysical;

    try {
      final devInfo = DeviceInfoPlugin();
      if (!kIsWeb && Platform.isAndroid) {
        final a = await devInfo.androidInfo;
        manufacturer = a.manufacturer;
        brand = a.brand;
        sdkInt = a.version.sdkInt;
        isPhysical = a.isPhysicalDevice;
        devModel = '${a.manufacturer} ${a.model}'.trim();
        if (devModel.isEmpty) devModel = 'Android Device';
      } else if (!kIsWeb && Platform.isWindows) {
        final w = await devInfo.windowsInfo;
        devModel = 'Windows PC (${w.majorVersion}.${w.buildNumber})';
      } else if (!kIsWeb && Platform.isIOS) {
        final i = await devInfo.iosInfo;
        devModel = '${i.utsname.machine} (iOS ${i.systemVersion})';
        isPhysical = i.isPhysicalDevice;
      } else if (!kIsWeb && Platform.isLinux) {
        final l = await devInfo.linuxInfo;
        devModel = '${l.name} ${l.versionId ?? ''}'.trim();
      } else if (kIsWeb) {
        final b = await devInfo.webBrowserInfo;
        devModel = 'Web Browser (${b.browserName.name})';
      }
    } catch (_) {
      if (!kIsWeb) {
        devModel = '${Platform.operatingSystem} Device';
      }
    }

    // Memory (RAM) collection
    String? totalRam;
    String? freeRam;
    String? totalStorage;
    String? freeStorage;

    if (!kIsWeb) {
      if (Platform.isWindows) {
        final winMem = _getWindowsMemory();
        totalRam = winMem?.$1;
        freeRam = winMem?.$2;

        final winDisk = _getWindowsDiskStorage();
        totalStorage = winDisk?.$1;
        freeStorage = winDisk?.$2;
      } else if (Platform.isLinux || Platform.isAndroid) {
        final linuxMem = _getLinuxProcMemInfo();
        totalRam = linuxMem?.$1;
        freeRam = linuxMem?.$2;
      }
    }

    final physW = (size.width * dpr).toInt();
    final physH = (size.height * dpr).toInt();

    return SystemHardwareMetrics(
      deviceModel: devModel,
      manufacturer: manufacturer,
      brand: brand,
      sdkInt: sdkInt,
      isPhysicalDevice: isPhysical,
      totalRamGB: totalRam,
      freeRamGB: freeRam,
      totalStorageGB: totalStorage,
      freeStorageGB: freeStorage,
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
    );
  }

  static (String, String)? _getWindowsMemory() {
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final globalMem = kernel32.lookupFunction<_GlobalMemoryStatusExNative, _GlobalMemoryStatusExDart>(
        'GlobalMemoryStatusEx',
      );
      final pMem = calloc<_MEMORYSTATUSEX>();
      try {
        pMem.ref.dwLength = sizeOf<_MEMORYSTATUSEX>();
        final res = globalMem(pMem);
        if (res != 0) {
          final totalBytes = pMem.ref.ullTotalPhys;
          final freeBytes = pMem.ref.ullAvailPhys;
          final totalGb = '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
          final freeGb = '${(freeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
          return (totalGb, freeGb);
        }
      } finally {
        calloc.free(pMem);
      }
    } catch (_) {}
    return null;
  }

  static (String, String)? _getWindowsDiskStorage() {
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final getDiskSpace = kernel32.lookupFunction<_GetDiskFreeSpaceExWNative, _GetDiskFreeSpaceExWDart>(
        'GetDiskFreeSpaceExW',
      );
      final pFreeCaller = calloc<Uint64>();
      final pTotal = calloc<Uint64>();
      final pFreeTotal = calloc<Uint64>();
      try {
        final res = getDiskSpace(nullptr, pFreeCaller, pTotal, pFreeTotal);
        if (res != 0) {
          final totalBytes = pTotal.value;
          final freeBytes = pFreeCaller.value;
          final totalGb = '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
          final freeGb = '${(freeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
          return (totalGb, freeGb);
        }
      } finally {
        calloc.free(pFreeCaller);
        calloc.free(pTotal);
        calloc.free(pFreeTotal);
      }
    } catch (_) {}
    return null;
  }

  static (String, String)? _getLinuxProcMemInfo() {
    try {
      final memFile = File('/proc/meminfo');
      if (memFile.existsSync()) {
        final lines = memFile.readAsLinesSync();
        int? memTotalKb;
        int? memAvailKb;
        for (final line in lines) {
          if (line.startsWith('MemTotal:')) {
            memTotalKb = _extractKb(line);
          } else if (line.startsWith('MemAvailable:')) {
            memAvailKb = _extractKb(line);
          }
          if (memTotalKb != null && memAvailKb != null) break;
        }
        if (memTotalKb != null) {
          final totalGb = '${(memTotalKb / (1024 * 1024)).toStringAsFixed(1)} GB';
          final freeGb = (memAvailKb != null)
              ? '${(memAvailKb / (1024 * 1024)).toStringAsFixed(1)} GB'
              : 'Unknown';
          return (totalGb, freeGb);
        }
      }
    } catch (_) {}
    return null;
  }

  static int? _extractKb(String line) {
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return int.tryParse(parts[1]);
    }
    return null;
  }
}
