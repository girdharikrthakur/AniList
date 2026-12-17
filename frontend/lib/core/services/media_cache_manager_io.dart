import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:anitrack/core/services/media_cache_manager_types.dart';

class AniMediaCacheManagerImpl {
  static const String cacheKey = 'anitrack_image_cache';
  CacheManager? _manager;
  CacheInfoRepository? _repo;
  int _configuredRetentionDays = 30;

  BaseCacheManager? get cacheManager {
    try {
      return _manager ??= _buildManager(_configuredRetentionDays);
    } catch (_) {
      return null;
    }
  }

  CacheManager _buildManager(int retentionDays) {
    final repo = JsonCacheInfoRepository(databaseName: cacheKey);
    _repo = repo;
    return CacheManager(
      Config(
        cacheKey,
        stalePeriod: Duration(days: retentionDays),
        maxNrOfCacheObjects: 5000,
        repo: repo,
      ),
    );
  }

  void configure({required int retentionDays}) {
    if (_configuredRetentionDays == retentionDays && _manager != null) return;
    _configuredRetentionDays = retentionDays;
    final previous = _manager;
    try {
      _manager = _buildManager(retentionDays);
      if (previous != null) {
        unawaited(previous.dispose().catchError((_) {}));
      }
    } catch (_) {}
  }

  Future<Directory?> _resolveImageCacheDir() async {
    try {
      final tmp = await getTemporaryDirectory().timeout(const Duration(milliseconds: 250));
      return Directory('${tmp.path}${Platform.pathSeparator}$cacheKey');
    } catch (_) {
      return null;
    }
  }

  /// Exposed for unit testing boundary enforcement on arbitrary temp directories.
  Future<MediaDiskCleanupResult> enforceImageDiskCachePolicy({
    required Directory cacheDir,
    required int retentionDays,
    required int maxBytes,
    DateTime? now,
    CacheInfoRepository? infoRepo,
  }) async {
    final clockNow = (now ?? DateTime.now()).toUtc();
    if (!await cacheDir.exists()) {
      return const MediaDiskCleanupResult();
    }

    final repo = infoRepo ?? _repo;
    final repoByRelPath = <String, CacheObject>{};
    var repoOpened = false;
    if (repo != null) {
      try {
        repoOpened = await repo.open().timeout(const Duration(milliseconds: 400));
        if (repoOpened) {
          final objs = await repo.getAllObjects().timeout(const Duration(milliseconds: 400));
          for (final obj in objs) {
            final normalizedRel = obj.relativePath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
            repoByRelPath[normalizedRel] = obj;
          }
        }
      } catch (e) {
        developer.log('Cache repo metadata read skipped: $e', name: 'AniTrack.MediaCache');
      }
    }

    final cutoff = clockNow.subtract(Duration(days: retentionDays));
    var deletedByTtl = 0;
    var deletedBySize = 0;
    final evictedIds = <int>{};
    final surviving = <({File file, int size, DateTime lastUsed, int? repoId})>[];
    final rootPrefix = '${cacheDir.path.replaceAll('\\', '/')}/';

    try {
      await for (final entity in cacheDir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        try {
          final stat = await entity.stat();
          final normalizedPath = entity.path.replaceAll('\\', '/');
          final relPath = normalizedPath.startsWith(rootPrefix)
              ? normalizedPath.substring(rootPrefix.length)
              : normalizedPath.split('/').last;
          final repoObj = repoByRelPath[relPath] ?? repoByRelPath[normalizedPath.split('/').last];

          var lastUsed = stat.modified.toUtc();
          final accessed = stat.accessed.toUtc();
          if (accessed.isAfter(lastUsed)) lastUsed = accessed;
          final touched = repoObj?.touched?.toUtc();
          if (touched != null && touched.isAfter(lastUsed)) {
            lastUsed = touched;
          }

          if (lastUsed.isBefore(cutoff)) {
            await entity.delete();
            if (repoObj?.id != null) evictedIds.add(repoObj!.id!);
            deletedByTtl++;
            continue;
          }
          surviving.add((
            file: entity,
            size: stat.size,
            lastUsed: lastUsed,
            repoId: repoObj?.id,
          ));
        } catch (e) {
          developer.log('Skipping locked/unavailable cache file ${entity.path}: $e', name: 'AniTrack.MediaCache');
        }
      }
    } catch (e) {
      developer.log('Disk cache scan failed for ${cacheDir.path}: $e', name: 'AniTrack.MediaCache');
    }

    var totalBytes = surviving.fold<int>(0, (sum, item) => sum + item.size);
    var remainingCount = surviving.length;
    if (totalBytes > maxBytes) {
      surviving.sort((a, b) => a.lastUsed.compareTo(b.lastUsed));
      final kept = <({File file, int size, DateTime lastUsed, int? repoId})>[];
      for (final entry in surviving) {
        if (totalBytes > maxBytes) {
          try {
            await entry.file.delete();
            if (entry.repoId != null) evictedIds.add(entry.repoId!);
            totalBytes -= entry.size;
            deletedBySize++;
            continue;
          } catch (e) {
            developer.log('Failed evicting cache file ${entry.file.path}: $e', name: 'AniTrack.MediaCache');
          }
        }
        kept.add(entry);
      }
      remainingCount = kept.length;
    }

    if (repo != null && repoOpened && evictedIds.isNotEmpty) {
      try {
        await repo.deleteAll(evictedIds.toList()).timeout(const Duration(milliseconds: 500));
      } catch (e) {
        developer.log('Failed syncing cache metadata index on eviction: $e', name: 'AniTrack.MediaCache');
      }
    }

    return MediaDiskCleanupResult(
      deletedByTtl: deletedByTtl,
      deletedBySize: deletedBySize,
      remainingBytes: totalBytes < 0 ? 0 : totalBytes,
      fileCount: remainingCount,
    );
  }

  Future<MediaDiskCleanupResult> enforcePolicy({
    required int retentionDays,
    required int maxSizeMb,
    DateTime? now,
  }) async {
    configure(retentionDays: retentionDays);
    final dir = await _resolveImageCacheDir();
    if (dir == null) return const MediaDiskCleanupResult();
    final maxBytes = maxSizeMb * 1024 * 1024;
    return enforceImageDiskCachePolicy(
      cacheDir: dir,
      retentionDays: retentionDays,
      maxBytes: maxBytes,
      now: now,
    );
  }

  Future<MediaStorageInspection> inspectImageStorage() async {
    final dir = await _resolveImageCacheDir();
    if (dir == null || !await dir.exists()) {
      return const MediaStorageInspection(isWebManaged: false);
    }
    var bytes = 0;
    var files = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        try {
          final stat = await entity.stat();
          bytes += stat.size;
          files++;
        } catch (_) {}
      }
    } catch (_) {}
    return MediaStorageInspection(
      diskBytes: bytes,
      diskFiles: files,
      isWebManaged: false,
    );
  }

  Future<void> clearAllImageCaches() async {
    final dir = await _resolveImageCacheDir();
    if (dir != null) {
      try {
        await cacheManager?.emptyCache().timeout(const Duration(milliseconds: 500));
      } catch (_) {}
      try {
        await DefaultCacheManager().emptyCache().timeout(const Duration(milliseconds: 500));
      } catch (_) {}
      try {
        if (await dir.exists()) {
          await for (final entity in dir.list(recursive: true, followLinks: false)) {
            if (entity is File) {
              try {
                await entity.delete();
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    }
    try {
      PaintingBinding.instance.imageCache.clearLiveImages();
      PaintingBinding.instance.imageCache.clear();
    } catch (_) {}
  }
}
