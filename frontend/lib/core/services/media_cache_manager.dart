import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:anitrack/core/services/media_cache_manager_types.dart';
import 'media_cache_manager_io.dart'
    if (dart.library.js_interop) 'media_cache_manager_web.dart';

export 'media_cache_manager_types.dart';

/// Platform-aware image cache orchestrator:
/// - Native/Desktop (`dart:io`): custom `CacheManager` (`anitrack_image_cache`)
///   with configurable `30/60/90`-day `stalePeriod` and LRU byte-budget enforcement (default 200 MB).
/// - Web (`dart.library.js_interop`): queries browser `navigator.storage.estimate()`
///   while delegating image HTTP persistence to browser storage.
class AniMediaCacheManager {
  AniMediaCacheManager._();

  static final AniMediaCacheManager instance = AniMediaCacheManager._();
  final AniMediaCacheManagerImpl _impl = AniMediaCacheManagerImpl();

  BaseCacheManager? get cacheManager => _impl.cacheManager;

  void configure({required int retentionDays}) =>
      _impl.configure(retentionDays: retentionDays);

  Future<MediaDiskCleanupResult> enforcePolicy({
    required int retentionDays,
    required int maxSizeMb,
    DateTime? now,
  }) =>
      _impl.enforcePolicy(
        retentionDays: retentionDays,
        maxSizeMb: maxSizeMb,
        now: now,
      );

  Future<MediaStorageInspection> inspectImageStorage() =>
      _impl.inspectImageStorage();

  Future<void> clearAllImageCaches() => _impl.clearAllImageCaches();
}
