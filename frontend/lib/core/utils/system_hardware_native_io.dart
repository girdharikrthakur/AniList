import 'dart:ffi';
import 'dart:io';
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

/// Native platform implementation providing low-level OS, CPU, memory, and disk telemetry.
class SystemHardwarePlatform {
  static (int, String) getCpuInfo() {
    try {
      final cores = Platform.numberOfProcessors;
      final arch = Platform.environment['PROCESSOR_ARCHITECTURE'] ?? Abi.current().toString();
      return (cores, arch);
    } catch (_) {
      return (1, 'Unknown');
    }
  }

  static (String, String)? getWindowsMemory() {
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

  static (String, String)? getWindowsDiskStorage() {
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

  static (String, String)? getLinuxProcMemInfo() {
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
    String devModel = 'Unknown Device';
    String? manufacturer;
    String? brand;
    int? sdkInt;
    bool? isPhysical;
    String? totalRam;
    String? freeRam;
    String? totalStorage;
    String? freeStorage;

    try {
      if (Platform.isAndroid) {
        final a = await devInfo.androidInfo;
        manufacturer = a.manufacturer;
        brand = a.brand;
        sdkInt = a.version.sdkInt;
        isPhysical = a.isPhysicalDevice;
        devModel = '${a.manufacturer} ${a.model}'.trim();
        if (devModel.isEmpty) devModel = 'Android Device';
        final linuxMem = getLinuxProcMemInfo();
        totalRam = linuxMem?.$1;
        freeRam = linuxMem?.$2;
      } else if (Platform.isWindows) {
        final w = await devInfo.windowsInfo;
        devModel = 'Windows PC (${w.majorVersion}.${w.buildNumber})';
        final winMem = getWindowsMemory();
        totalRam = winMem?.$1;
        freeRam = winMem?.$2;
        final winDisk = getWindowsDiskStorage();
        totalStorage = winDisk?.$1;
        freeStorage = winDisk?.$2;
      } else if (Platform.isIOS) {
        final i = await devInfo.iosInfo;
        devModel = '${i.utsname.machine} (iOS ${i.systemVersion})';
        isPhysical = i.isPhysicalDevice;
      } else if (Platform.isMacOS) {
        final m = await devInfo.macOsInfo;
        devModel = '${m.model} (macOS ${m.osRelease})';
      } else if (Platform.isLinux) {
        final l = await devInfo.linuxInfo;
        devModel = '${l.name} ${l.versionId ?? ''}'.trim();
        final linuxMem = getLinuxProcMemInfo();
        totalRam = linuxMem?.$1;
        freeRam = linuxMem?.$2;
      }
    } catch (_) {
      devModel = '${Platform.operatingSystem} Device';
    }

    return (
      devModel: devModel,
      manufacturer: manufacturer,
      brand: brand,
      sdkInt: sdkInt,
      isPhysical: isPhysical,
      totalRam: totalRam,
      freeRam: freeRam,
      totalStorage: totalStorage,
      freeStorage: freeStorage,
    );
  }
}
