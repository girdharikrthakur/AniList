import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';

enum CacheDomain {
  catalog('catalog'),
  community('community'),
  user('user');

  final String wireName;
  const CacheDomain(this.wireName);
}

class SyncTimestampSnapshot {
  final String? dbTimestamp;
  final String? catalogTimestamp;
  final String? communityTimestamp;
  final String? userTimestamp;

  const SyncTimestampSnapshot({
    this.dbTimestamp,
    this.catalogTimestamp,
    this.communityTimestamp,
    this.userTimestamp,
  });

  String? forDomain(CacheDomain domain) {
    return switch (domain) {
      CacheDomain.catalog => catalogTimestamp ?? dbTimestamp,
      CacheDomain.community => communityTimestamp ?? dbTimestamp,
      CacheDomain.user => userTimestamp ?? dbTimestamp,
    };
  }
}

class CachedEnvelope<T> {
  final T data;
  final String? dbTimestamp;
  final String? cachedAt;
  final bool isFresh;

  const CachedEnvelope({
    required this.data,
    required this.dbTimestamp,
    required this.cachedAt,
    required this.isFresh,
  });
}

/// Manages all non-image JSON data caching in Hive with DB/client update timestamps.
/// Image caches (CachedNetworkImage / DefaultCacheManager) are never touched here.
class DataCacheService {
  static const _metaGlobalKey = 'sync_meta_db_timestamp';
  static const _metaCatalogKey = 'sync_meta_catalog_timestamp';
  static const _metaCommunityKey = 'sync_meta_community_timestamp';
  static const _metaUserKey = 'sync_meta_user_timestamp';
  static const _envelopeMarker = '__anitrack_envelope';

  /// Upper bound for ephemeral catalog cache entries (detail/episodes/suggestions)
  /// so mobile disk storage and Hive key scans stay bounded over long-term use.
  @visibleForTesting
  static const int maxEphemeralCatalogEntries = 120;

  static bool _isPinnedCatalogKey(String key) {
    return key.startsWith('discover_bundle_') ||
        key == 'public_system_flags' ||
        key == 'search_quick_index' ||
        key == 'search_discovery_metadata' ||
        key == 'search_available_genres' ||
        key == 'search_available_tags' ||
        key == 'pinned_recently_viewed_anime_v1';
  }

  final Box? _animeBoxOverride;
  final Box? _communityBoxOverride;
  final Box? _watchlistBoxOverride;
  final Box? _settingsBoxOverride;

  SyncTimestampSnapshot _inMemoryTimestamps = const SyncTimestampSnapshot();
  final Map<String, Future<dynamic>> _inFlightNetworkFetches = {};

  Future<dynamic> _coalesceFetch(
    String flightKey,
    Future<dynamic> Function() networkFetch,
  ) {
    final existing = _inFlightNetworkFetches[flightKey];
    if (existing != null) return existing;
    final future = networkFetch().whenComplete(() {
      _inFlightNetworkFetches.remove(flightKey);
    });
    _inFlightNetworkFetches[flightKey] = future;
    return future;
  }

  DataCacheService({
    Box? animeBox,
    Box? communityBox,
    Box? watchlistBox,
    Box? settingsBox,
  })  : _animeBoxOverride = animeBox,
        _communityBoxOverride = communityBox,
        _watchlistBoxOverride = watchlistBox,
        _settingsBoxOverride = settingsBox {
    _loadPersistedTimestamps();
  }

  Box? _openBoxOrNull(String name, Box? override) {
    if (override != null) return override;
    try {
      if (Hive.isBoxOpen(name)) {
        return Hive.box(name);
      }
    } catch (_) {}
    return null;
  }

  Box? _boxForDomain(CacheDomain domain) {
    return switch (domain) {
      CacheDomain.catalog =>
        _openBoxOrNull(AppConstants.animeBoxName, _animeBoxOverride),
      CacheDomain.community =>
        _openBoxOrNull(AppConstants.communityBoxName, _communityBoxOverride),
      CacheDomain.user =>
        _openBoxOrNull(AppConstants.watchlistBoxName, _watchlistBoxOverride),
    };
  }

  Box? get _settingsBox =>
      _openBoxOrNull(AppConstants.settingsBoxName, _settingsBoxOverride);

  void _loadPersistedTimestamps() {
    final box = _settingsBox;
    if (box == null) return;
    try {
      _inMemoryTimestamps = SyncTimestampSnapshot(
        dbTimestamp: box.get(_metaGlobalKey) as String?,
        catalogTimestamp: box.get(_metaCatalogKey) as String?,
        communityTimestamp: box.get(_metaCommunityKey) as String?,
        userTimestamp: box.get(_metaUserKey) as String?,
      );
    } catch (_) {}
  }

  SyncTimestampSnapshot get timestamps => _inMemoryTimestamps;

  Future<void> saveTimestamps(SyncTimestampSnapshot snapshot) async {
    _inMemoryTimestamps = snapshot;
    final box = _settingsBox;
    if (box == null) return;
    try {
      if (snapshot.dbTimestamp != null) {
        await box.put(_metaGlobalKey, snapshot.dbTimestamp);
      }
      if (snapshot.catalogTimestamp != null) {
        await box.put(_metaCatalogKey, snapshot.catalogTimestamp);
      }
      if (snapshot.communityTimestamp != null) {
        await box.put(_metaCommunityKey, snapshot.communityTimestamp);
      }
      if (snapshot.userTimestamp != null) {
        await box.put(_metaUserKey, snapshot.userTimestamp);
      } else {
        await box.delete(_metaUserKey);
      }
    } catch (e) {
      developer.log('Failed saving sync timestamps: $e', name: 'AniTrack.Cache');
    }
  }

  /// Fetch current DB update timestamps from the server without clearing caches.
  Future<SyncTimestampSnapshot?> fetchServerTimestamps(Dio dio) async {
    try {
      final res = await dio.get('/sync/timestamp');
      final data = res.data;
      if (data is! Map<String, dynamic>) return null;
      final domains = data['domains'] as Map<String, dynamic>? ?? const {};
      return SyncTimestampSnapshot(
        dbTimestamp: data['db_timestamp'] as String?,
        catalogTimestamp: domains['catalog'] as String?,
        communityTimestamp: domains['community'] as String?,
        userTimestamp: domains['user'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// Update locally stored timestamps after an intentional local write mutation.
  Future<void> syncAfterLocalMutation(Dio dio) async {
    final latest = await fetchServerTimestamps(dio);
    if (latest != null) {
      await saveTimestamps(latest);
    }
  }

  CachedEnvelope<dynamic>? readEnvelope(CacheDomain domain, String key) {
    final box = _boxForDomain(domain);
    if (box == null) return null;

    final raw = box.get(key);
    if (raw == null) return null;

    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      final expectedTs = _inMemoryTimestamps.forDomain(domain);

      if (decoded is Map && decoded[_envelopeMarker] == true) {
        final entryTs = decoded['db_timestamp'] as String?;
        final cachedAt = decoded['cached_at'] as String?;
        final data = decoded['data'];
        final isFresh =
            expectedTs != null && entryTs != null && entryTs == expectedTs;
        return CachedEnvelope<dynamic>(
          data: data,
          dbTimestamp: entryTs,
          cachedAt: cachedAt,
          isFresh: isFresh,
        );
      }

      // Legacy unwrapped entry from prior app version: treat as stale
      return CachedEnvelope<dynamic>(
        data: decoded,
        dbTimestamp: null,
        cachedAt: null,
        isFresh: false,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> writeEnvelope(
    CacheDomain domain,
    String key,
    dynamic data, {
    String? overrideDbTimestamp,
  }) async {
    final box = _boxForDomain(domain);
    if (box == null) return;

    final ts = overrideDbTimestamp ?? _inMemoryTimestamps.forDomain(domain);
    final envelope = <String, dynamic>{
      _envelopeMarker: true,
      'domain': domain.wireName,
      'db_timestamp': ts,
      'cached_at': DateTime.now().toUtc().toIso8601String(),
      'data': data,
    };

    try {
      await box.put(key, jsonEncode(envelope));
      if (domain == CacheDomain.catalog && !_isPinnedCatalogKey(key)) {
        await pruneCatalogCacheIfNeeded();
      }
    } catch (e) {
      developer.log('Cache write failed for $key: $e', name: 'AniTrack.Cache');
    }
  }

  /// Evicts oldest ephemeral catalog entries when exceeding [maxEphemeralCatalogEntries].
  Future<void> pruneCatalogCacheIfNeeded({
    int maxEntries = maxEphemeralCatalogEntries,
  }) async {
    final box = _boxForDomain(CacheDomain.catalog);
    if (box == null) return;

    final ephemeralKeys = <({String key, String cachedAt})>[];
    for (final rawKey in box.keys) {
      final key = rawKey.toString();
      if (_isPinnedCatalogKey(key)) continue;
      String cachedAt = '';
      try {
        final raw = box.get(rawKey);
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map && decoded['cached_at'] is String) {
          cachedAt = decoded['cached_at'] as String;
        }
      } catch (_) {}
      ephemeralKeys.add((key: key, cachedAt: cachedAt));
    }

    if (ephemeralKeys.length <= maxEntries) return;
    ephemeralKeys.sort((a, b) => a.cachedAt.compareTo(b.cachedAt));
    final toRemoveCount = ephemeralKeys.length - maxEntries;
    for (var i = 0; i < toRemoveCount; i++) {
      try {
        await box.delete(ephemeralKeys[i].key);
      } catch (_) {}
    }
  }

  Future<void> deleteKey(CacheDomain domain, String key) async {
    final box = _boxForDomain(domain);
    if (box == null) return;
    try {
      await box.delete(key);
    } catch (_) {}
  }

  Future<void> clearDomain(CacheDomain domain) async {
    final box = _boxForDomain(domain);
    if (box == null) return;
    try {
      await box.clear();
    } catch (_) {}
  }

  /// Clear all non-image cached JSON data (optionally keeping user data) without touching image caches or theme settings.
  Future<void> clearNonImageDataCaches({bool preserveUser = false}) async {
    try {
      await _boxForDomain(CacheDomain.catalog)?.clear();
    } catch (_) {}
    try {
      await _boxForDomain(CacheDomain.community)?.clear();
    } catch (_) {}
    if (!preserveUser) {
      try {
        await _boxForDomain(CacheDomain.user)?.clear();
      } catch (_) {}
    }
  }

  /// Read cached non-image data only if timestamp matches (or offline fallback on network error).
  /// When [db_timestamp] differs from local entry timestamp, fetches fresh data for this key
  /// and overwrites the Hive envelope with the updated timestamp.
  Future<T> fetchWithTimestampCache<T>({
    required CacheDomain domain,
    required String key,
    required Future<dynamic> Function() networkFetch,
    required FutureOr<T> Function(dynamic rawJson) parser,
    bool Function(T parsed)? isValidCache,
    bool Function(dynamic rawJson)? shouldCacheNetworkJson,
    T Function()? offlineFallback,
    bool forceRefresh = false,
    bool staleWhileRevalidate = false,
    void Function()? onBackgroundUpdated,
  }) async {
    final env = forceRefresh ? null : readEnvelope(domain, key);
    T? staleCandidate;

    if (env != null && env.data != null) {
      try {
        final parsed = await parser(env.data);
        final valid = isValidCache == null || isValidCache(parsed);
        if (valid) {
          if (env.isFresh) {
            return parsed;
          }
          staleCandidate = parsed;
        }
      } catch (_) {}
    }

    final flightKey = '${domain.wireName}:$key';

    if (staleWhileRevalidate && staleCandidate != null && !forceRefresh) {
      if (!_inFlightNetworkFetches.containsKey(flightKey)) {
        unawaited(() async {
          try {
            final freshRaw = await _coalesceFetch(flightKey, networkFetch);
            final freshParsed = await parser(freshRaw);
            final valid = isValidCache == null || isValidCache(freshParsed);
            final shouldCache =
                shouldCacheNetworkJson == null || shouldCacheNetworkJson(freshRaw);
            if (valid && shouldCache) {
              await writeEnvelope(domain, key, freshRaw);
              if (_inMemoryTimestamps.forDomain(domain) != null) {
                onBackgroundUpdated?.call();
              }
            }
          } catch (_) {}
        }());
      }
      return staleCandidate;
    }

    try {
      final freshRaw = await _coalesceFetch(flightKey, networkFetch);
      final freshParsed = await parser(freshRaw);
      final shouldCache =
          shouldCacheNetworkJson == null || shouldCacheNetworkJson(freshRaw);
      if (shouldCache) {
        await writeEnvelope(domain, key, freshRaw);
      }
      return freshParsed;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 404 || code == 410) {
        await deleteKey(domain, key);
        if (key.startsWith('detail_')) {
          final animeIdStr = key.replaceFirst('detail_', '');
          final animeId = int.tryParse(animeIdStr);
          if (animeId != null) {
            await deleteKey(domain, 'episodes_$animeId');
          }
        }
        rethrow;
      }
      if (staleCandidate != null) return staleCandidate;
      if (offlineFallback != null) return offlineFallback();
      rethrow;
    } catch (_) {
      if (staleCandidate != null) return staleCandidate;
      if (offlineFallback != null) return offlineFallback();
      rethrow;
    }
  }

  /// Collects unique cached raw JSON maps for anime entries stored across catalog cache keys.
  List<Map<String, dynamic>> readCachedAnimeMaps() {
    final box = _boxForDomain(CacheDomain.catalog);
    if (box == null) return const [];

    final byId = <int, Map<String, dynamic>>{};
    void collect(dynamic node) {
      if (node is Map) {
        final map = Map<String, dynamic>.from(node);
        final id = map['id'];
        final romaji = map['title_romaji'];
        if (id is int && romaji is String && romaji.isNotEmpty) {
          byId.putIfAbsent(id, () => map);
          return;
        }
        if (map['items'] is List) {
          collect(map['items']);
        }
      } else if (node is List) {
        for (final item in node) {
          collect(item);
        }
      }
    }

    for (final key in box.keys) {
      try {
        final raw = box.get(key);
        if (raw == null) continue;
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map && decoded[_envelopeMarker] == true) {
          collect(decoded['data']);
        } else {
          collect(decoded);
        }
      } catch (_) {}
    }
    return byId.values.toList();
  }

  static const _recentlyViewedKey = 'pinned_recently_viewed_anime_v1';
  static const int maxRecentlyViewed = 30;

  /// Persists an ordered list of recently viewed anime summaries in Hive for offline access.
  Future<void> recordRecentlyViewed(Map<String, dynamic> animeJson) async {
    final box = _boxForDomain(CacheDomain.catalog);
    if (box == null) return;
    final id = animeJson['id'];
    if (id is! int || id <= 0) return;
    try {
      final current = readRecentlyViewedMaps()
          .where((item) => item['id'] != id)
          .toList();
      final next = [animeJson, ...current].take(maxRecentlyViewed).toList();
      await box.put(_recentlyViewedKey, jsonEncode(next));
    } catch (e) {
      developer.log('Failed recording recently viewed anime: $e', name: 'AniTrack.Cache');
    }
  }

  List<Map<String, dynamic>> readRecentlyViewedMaps() {
    final box = _boxForDomain(CacheDomain.catalog);
    if (box == null) return const [];
    final raw = box.get(_recentlyViewedKey);
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> clearRecentlyViewed() =>
      deleteKey(CacheDomain.catalog, _recentlyViewedKey);
}

final dataCacheServiceProvider = Provider<DataCacheService>((ref) {
  return DataCacheService();
});
