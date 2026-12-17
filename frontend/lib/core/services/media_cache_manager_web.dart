import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:anitrack/core/services/media_cache_manager_types.dart';

class AniMediaCacheManagerImpl {
  BaseCacheManager? get cacheManager => null;

  void configure({required int retentionDays}) {}

  Future<MediaDiskCleanupResult> enforcePolicy({
    required int retentionDays,
    required int maxSizeMb,
    DateTime? now,
  }) async {
    return const MediaDiskCleanupResult();
  }

  Future<MediaStorageInspection> inspectImageStorage() async {
    int? usage;
    int? quota;
    try {
      final navigator = globalContext['navigator'];
      if (navigator.isA<JSObject>()) {
        final storage = (navigator as JSObject)['storage'];
        if (storage.isA<JSObject>()) {
          final promise =
              (storage as JSObject).callMethod<JSPromise<JSObject>>('estimate'.toJS);
          final estimate = await promise.toDart;
          final rawUsage = estimate['usage'];
          final rawQuota = estimate['quota'];
          if (rawUsage.isA<JSNumber>()) {
            usage = (rawUsage as JSNumber).toDartInt;
          }
          if (rawQuota.isA<JSNumber>()) {
            quota = (rawQuota as JSNumber).toDartInt;
          }
        }
      }
    } catch (_) {}
    return MediaStorageInspection(
      webUsageBytes: usage,
      webQuotaBytes: quota,
      isWebManaged: true,
    );
  }

  Future<void> clearAllImageCaches() async {
    try {
      PaintingBinding.instance.imageCache.clearLiveImages();
      PaintingBinding.instance.imageCache.clear();
    } catch (_) {}
  }
}
