import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';

/// Top-level worker to decode large JSON cache strings off the UI isolate.
dynamic _decodeJsonWorker(String raw) => jsonDecode(raw);

/// Top-level worker to encode a cache envelope once with exact UTF-8 byte count.
({String encoded, int bytes}) _encodeEnvelopeSinglePass(
  Map<String, dynamic> envelope,
) {
  final raw = jsonEncode(envelope);
  final rawBytes = utf8.encode(raw).length;
  final delta1 = rawBytes.toString().length - 1;
  final exactBytes = rawBytes + (rawBytes + delta1).toString().length - 1;
  final encoded = raw.replaceFirst('"byte_size":0', '"byte_size":$exactBytes');
  return (encoded: encoded, bytes: exactBytes);
}

({String encoded, int bytes}) _encodeEnvelopeWorker(
  Map<String, dynamic> envelope,
) =>
    _encodeEnvelopeSinglePass(envelope);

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
  final String? lastAccessedAt;
  final int byteSize;
  final bool isFresh;

  const CachedEnvelope({
    required this.data,
    required this.dbTimestamp,
    required this.cachedAt,
    this.lastAccessedAt,
    this.byteSize = 0,
    required this.isFresh,
  });
}

class StructuredCacheUsage {
  final int totalBytes;
  final int catalogBytes;
  final int communityBytes;
  final int catalogEntries;
  final int communityEntries;
  final int protectedUserEntries;

  const StructuredCacheUsage({
    this.totalBytes = 0,
    this.catalogBytes = 0,
    this.communityBytes = 0,
    this.catalogEntries = 0,
    this.communityEntries = 0,
    this.protectedUserEntries = 0,
  });
}

/// Manages all non-image JSON data caching in Hive with DB/client update timestamps,
/// configurable 30/60/90-day retention, and bounded LRU byte-size eviction.
/// Disk image caches are managed separately by AniMediaCacheManager.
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

  @visibleForTesting
  static const int maxEphemeralCommunityEntries = 80;

  /// Separate budget for structured JSON caches (25 MB).
  static const int defaultMaxStructuredBytes = 25 * 1024 * 1024;

  static const int defaultRetentionDays = 30;

  static bool _isPinnedCatalogKey(String key) {
    return key.startsWith('discover_bundle_') ||
        key == 'public_system_flags' ||
        key == 'search_quick_index' ||
        key == 'search_discovery_metadata' ||
        key == 'search_available_genres' ||
        key == 'search_available_tags' ||
        key == 'pinned_recently_viewed_anime_v1';
  }

  static bool _isRetentionExemptCatalogKey(String key) {
    return key == 'pinned_recently_viewed_anime_v1' ||
        key == 'public_system_flags';
  }

  static const int _isolateJsonThresholdBytes = 24 * 1024;
  static final RegExp _cachedAtPrefixRe =
      RegExp(r'"cached_at":"([^"]+)"');
  static final RegExp _lastAccessedPrefixRe =
      RegExp(r'"last_accessed_at":"([^"]+)"');

  final Box? _animeBoxOverride;
  final Box? _communityBoxOverride;
  final Box? _watchlistBoxOverride;
  final Box? _settingsBoxOverride;
  final DateTime Function() _clock;
  int _retentionDays;
  int _maxStructuredBytes;

  SyncTimestampSnapshot _inMemoryTimestamps = const SyncTimestampSnapshot();
  final Map<String, Future<dynamic>> _inFlightNetworkFetches = {};
  final Map<CacheDomain, Map<dynamic, ({String lruTs, int bytes, bool isPinned})>>
      _domainIndex = {};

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
    DateTime Function()? clock,
    int? retentionDays,
    int? maxStructuredBytes,
  })  : _animeBoxOverride = animeBox,
        _communityBoxOverride = communityBox,
        _watchlistBoxOverride = watchlistBox,
        _settingsBoxOverride = settingsBox,
        _clock = clock ?? (() => DateTime.now().toUtc()),
        _retentionDays = retentionDays ?? defaultRetentionDays,
        _maxStructuredBytes = maxStructuredBytes ?? defaultMaxStructuredBytes {
    _loadPersistedTimestamps();
    if (retentionDays == null) {
      _loadPersistedRetention();
    }
  }

  int get retentionDays => _retentionDays;
  int get maxStructuredBytes => _maxStructuredBytes;

  void updatePolicy({int? retentionDays, int? maxStructuredBytes}) {
    if (retentionDays != null && retentionDays > 0) {
      _retentionDays = retentionDays;
    }
    if (maxStructuredBytes != null && maxStructuredBytes > 0) {
      _maxStructuredBytes = maxStructuredBytes;
    }
  }

  void _loadPersistedRetention() {
    final box = _settingsBox;
    if (box == null) return;
    try {
      final raw = box.get('user_preferences_v2');
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['cache_retention_days'] is num) {
          final days = (decoded['cache_retention_days'] as num).toInt();
          if (days == 30 || days == 60 || days == 90) {
            _retentionDays = days;
          }
        }
      }
    } catch (_) {}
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

  static DateTime? _parseIsoUtc(dynamic raw) {
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  static bool _shouldOffloadEncode(dynamic data) {
    if (kIsWeb) return false;
    if (data is Map) return data.length >= 6;
    if (data is List) return data.length >= 10;
    if (data is String) return data.length >= _isolateJsonThresholdBytes;
    return false;
  }

  void _touchIndexEntry(
    CacheDomain domain,
    dynamic rawKey, {
    required String lruTs,
    required int bytes,
  }) {
    if (domain == CacheDomain.user) return;
    final idx = _domainIndex[domain];
    if (idx == null) return;
    final key = rawKey.toString();
    idx[rawKey] = (
      lruTs: lruTs,
      bytes: bytes,
      isPinned: domain == CacheDomain.catalog && _isPinnedCatalogKey(key),
    );
  }

  CachedEnvelope<dynamic>? _interpretDecodedEnvelope({
    required Box box,
    required CacheDomain domain,
    required String key,
    required dynamic raw,
    required dynamic decoded,
    required bool enforceRetention,
  }) {
    final expectedTs = _inMemoryTimestamps.forDomain(domain);

    if (decoded is Map && decoded[_envelopeMarker] == true) {
      final entryTs = decoded['db_timestamp'] as String?;
      final cachedAt = decoded['cached_at'] as String?;
      final lastAccessedAt =
          (decoded['last_accessed_at'] as String?) ?? cachedAt;
      final byteSize = (decoded['byte_size'] as num?)?.toInt() ??
          (raw is String ? utf8.encode(raw).length : 0);
      final data = decoded['data'];

      final isProtected = domain == CacheDomain.user ||
          (domain == CacheDomain.catalog && _isRetentionExemptCatalogKey(key));
      if (enforceRetention && !isProtected) {
        final refDt = _parseIsoUtc(lastAccessedAt) ?? _parseIsoUtc(cachedAt);
        if (refDt != null &&
            _clock().difference(refDt) > Duration(days: _retentionDays)) {
          return null;
        }
      }

      // Throttled in-place LRU touch (>1h old) so frequently read items remain hot
      if (domain != CacheDomain.user) {
        final lastTouchDt = _parseIsoUtc(lastAccessedAt);
        final nowUtc = _clock();
        if (lastTouchDt != null &&
            nowUtc.difference(lastTouchDt) > const Duration(hours: 1)) {
          final nowIso = nowUtc.toIso8601String();
          _touchIndexEntry(domain, key, lruTs: nowIso, bytes: byteSize);
          unawaited(Future<void>.delayed(
            kIsWeb ? const Duration(milliseconds: 350) : Duration.zero,
            () async {
            try {
              if (!box.isOpen || !box.containsKey(key)) return;
              final updatedMap = Map<String, dynamic>.from(decoded);
              updatedMap['last_accessed_at'] = nowIso;
              updatedMap['byte_size'] = 0;
              final result = _shouldOffloadEncode(updatedMap['data'])
                  ? await compute(_encodeEnvelopeWorker, updatedMap)
                  : _encodeEnvelopeSinglePass(updatedMap);
              if (box.isOpen && box.containsKey(key)) {
                await box.put(key, result.encoded);
              }
            } catch (_) {}
          },
          ));
        }
      }

      final isFresh =
          expectedTs != null && entryTs != null && entryTs == expectedTs;
      return CachedEnvelope<dynamic>(
        data: data,
        dbTimestamp: entryTs,
        cachedAt: cachedAt,
        lastAccessedAt: lastAccessedAt,
        byteSize: byteSize,
        isFresh: isFresh,
      );
    }

    // Legacy unwrapped entry from prior app version: treat as stale
    return CachedEnvelope<dynamic>(
      data: decoded,
      dbTimestamp: null,
      cachedAt: null,
      lastAccessedAt: null,
      byteSize: raw is String ? utf8.encode(raw).length : 0,
      isFresh: false,
    );
  }

  CachedEnvelope<dynamic>? readEnvelope(
    CacheDomain domain,
    String key, {
    bool enforceRetention = true,
  }) {
    final box = _boxForDomain(domain);
    if (box == null) return null;

    final raw = box.get(key);
    if (raw == null) return null;

    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      return _interpretDecodedEnvelope(
        box: box,
        domain: domain,
        key: key,
        raw: raw,
        decoded: decoded,
        enforceRetention: enforceRetention,
      );
    } catch (_) {
      return null;
    }
  }

  /// Async envelope reader that offloads large Hive JSON decodes (`>= 24 KB`) to a
  /// background isolate on native platforms so frame painting stays uninterrupted.
  Future<CachedEnvelope<dynamic>?> readEnvelopeAsync(
    CacheDomain domain,
    String key, {
    bool enforceRetention = true,
  }) async {
    final box = _boxForDomain(domain);
    if (box == null) return null;

    final raw = box.get(key);
    if (raw == null) return null;

    try {
      final dynamic decoded;
      if (raw is String) {
        decoded = (!kIsWeb && raw.length >= _isolateJsonThresholdBytes)
            ? await compute(_decodeJsonWorker, raw)
            : jsonDecode(raw);
      } else {
        decoded = raw;
      }
      return _interpretDecodedEnvelope(
        box: box,
        domain: domain,
        key: key,
        raw: raw,
        decoded: decoded,
        enforceRetention: enforceRetention,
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

    final nowIso = _clock().toIso8601String();
    final ts = overrideDbTimestamp ?? _inMemoryTimestamps.forDomain(domain);
    final envelope = <String, dynamic>{
      _envelopeMarker: true,
      'domain': domain.wireName,
      'db_timestamp': ts,
      'cached_at': nowIso,
      'last_accessed_at': nowIso,
      'byte_size': 0,
      'data': data,
    };

    try {
      ({String encoded, int bytes}) serialized;
      if (_shouldOffloadEncode(data)) {
        try {
          serialized = await compute(_encodeEnvelopeWorker, envelope);
        } catch (_) {
          serialized = _encodeEnvelopeSinglePass(envelope);
        }
      } else {
        serialized = _encodeEnvelopeSinglePass(envelope);
      }

      await box.put(key, serialized.encoded);
      _touchIndexEntry(
        domain,
        key,
        lruTs: nowIso,
        bytes: serialized.bytes,
      );

      if (domain == CacheDomain.catalog && !_isPinnedCatalogKey(key)) {
        await pruneCatalogCacheIfNeeded(useIndexFastPath: true);
      } else if (domain == CacheDomain.community) {
        await _pruneDomain(
          box: box,
          domain: CacheDomain.community,
          maxEntries: maxEphemeralCommunityEntries,
          maxBytes: _maxStructuredBytes ~/ 2,
          retentionDays: _retentionDays,
          useIndexFastPath: true,
        );
      }
    } catch (e) {
      developer.log('Cache write failed for $key: $e', name: 'AniTrack.Cache');
    }
  }

  /// Evicts expired and oldest-accessed entries across catalog/community boxes
  /// within entry count and byte-size budgets while leaving user boxes untouched.
  Future<void> pruneCatalogCacheIfNeeded({
    int maxEntries = maxEphemeralCatalogEntries,
    int? maxBytes,
    int? retentionDays,
    bool useIndexFastPath = false,
  }) async {
    final box = _boxForDomain(CacheDomain.catalog);
    if (box == null) return;
    await _pruneDomain(
      box: box,
      domain: CacheDomain.catalog,
      maxEntries: maxEntries,
      maxBytes: maxBytes ?? _maxStructuredBytes,
      retentionDays: retentionDays ?? _retentionDays,
      useIndexFastPath: useIndexFastPath,
    );
  }

  Future<int> pruneExpiredAndOversized({
    int? retentionDays,
    int? maxStructuredBytes,
    int maxCatalogEntries = maxEphemeralCatalogEntries,
    int maxCommunityEntries = maxEphemeralCommunityEntries,
  }) async {
    final effRetention = retentionDays ?? _retentionDays;
    final effBytes = maxStructuredBytes ?? _maxStructuredBytes;
    var removed = 0;

    final catBox = _boxForDomain(CacheDomain.catalog);
    if (catBox != null) {
      removed += await _pruneDomain(
        box: catBox,
        domain: CacheDomain.catalog,
        maxEntries: maxCatalogEntries,
        maxBytes: effBytes,
        retentionDays: effRetention,
      );
    }

    final commBox = _boxForDomain(CacheDomain.community);
    if (commBox != null) {
      removed += await _pruneDomain(
        box: commBox,
        domain: CacheDomain.community,
        maxEntries: maxCommunityEntries,
        maxBytes: effBytes ~/ 2,
        retentionDays: effRetention,
      );
    }
    return removed;
  }

  ({String? cachedAt, String? lastAccessed, bool corrupt}) _inspectEnvelopeHeader(
    dynamic raw,
  ) {
    if (raw is String) {
      final headerLen = math.min(raw.length, 380);
      final header = raw.substring(0, headerLen);
      if (header.startsWith('{"$_envelopeMarker":true,')) {
        final cachedAt = _cachedAtPrefixRe.firstMatch(header)?.group(1);
        final lastAccessed =
            _lastAccessedPrefixRe.firstMatch(header)?.group(1) ?? cachedAt;
        if (cachedAt != null || lastAccessed != null) {
          return (cachedAt: cachedAt, lastAccessed: lastAccessed, corrupt: false);
        }
      }
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final c = decoded['cached_at'] as String?;
          final l = (decoded['last_accessed_at'] as String?) ?? c;
          return (cachedAt: c, lastAccessed: l, corrupt: false);
        }
        return (cachedAt: null, lastAccessed: null, corrupt: false);
      } catch (_) {
        return (cachedAt: null, lastAccessed: null, corrupt: true);
      }
    }
    if (raw is Map) {
      final c = raw['cached_at'] as String?;
      final l = (raw['last_accessed_at'] as String?) ?? c;
      return (cachedAt: c, lastAccessed: l, corrupt: false);
    }
    return (cachedAt: null, lastAccessed: null, corrupt: false);
  }

  Future<int> _pruneDomain({
    required Box box,
    required CacheDomain domain,
    required int maxEntries,
    required int maxBytes,
    required int retentionDays,
    bool useIndexFastPath = false,
  }) async {
    final now = _clock();
    final cutoff = now.subtract(Duration(days: retentionDays));
    var removedCount = 0;

    final existingIdx = _domainIndex[domain];
    if (useIndexFastPath && existingIdx != null) {
      var pinnedBytes = 0;
      final evictable = <({dynamic rawKey, String lruTs, int bytes})>[];
      for (final entry in existingIdx.entries) {
        if (entry.value.isPinned) {
          pinnedBytes += entry.value.bytes;
        } else {
          evictable.add((
            rawKey: entry.key,
            lruTs: entry.value.lruTs,
            bytes: entry.value.bytes,
          ));
        }
      }
      var totalBytes = pinnedBytes + evictable.fold<int>(0, (s, e) => s + e.bytes);
      if (evictable.length <= maxEntries && totalBytes <= maxBytes) {
        return 0;
      }
      evictable.sort((a, b) => a.lruTs.compareTo(b.lruTs));
      var remainingEntries = evictable.length;
      for (final item in evictable) {
        if (remainingEntries <= maxEntries && totalBytes <= maxBytes) break;
        try {
          await box.delete(item.rawKey);
          existingIdx.remove(item.rawKey);
          remainingEntries--;
          totalBytes -= item.bytes;
          removedCount++;
        } catch (_) {}
      }
      return removedCount;
    }

    final evictable = <({dynamic rawKey, String lruTs, int bytes})>[];
    final builtIndex = <dynamic, ({String lruTs, int bytes, bool isPinned})>{};
    var pinnedBytes = 0;

    final keys = box.keys.toList();
    for (var i = 0; i < keys.length; i++) {
      if (i > 0 && i % 24 == 0) {
        await Future<void>.delayed(Duration.zero);
        if (!box.isOpen) return removedCount;
      }
      final rawKey = keys[i];
      final key = rawKey.toString();
      final raw = box.get(rawKey);
      final entryBytes = raw is String ? utf8.encode(raw).length : 64;
      final isPinned =
          domain == CacheDomain.catalog && _isPinnedCatalogKey(key);

      if (isPinned) {
        pinnedBytes += entryBytes;
        builtIndex[rawKey] = (lruTs: '', bytes: entryBytes, isPinned: true);
        continue;
      }

      final meta = _inspectEnvelopeHeader(raw);
      if (meta.corrupt) {
        try {
          await box.delete(rawKey);
          removedCount++;
        } catch (_) {}
        continue;
      }

      final refDt = _parseIsoUtc(meta.lastAccessed) ?? _parseIsoUtc(meta.cachedAt);
      if (refDt != null && refDt.isBefore(cutoff)) {
        try {
          await box.delete(rawKey);
          removedCount++;
        } catch (_) {}
        continue;
      }

      final lruTs = meta.lastAccessed ?? meta.cachedAt ?? '';
      builtIndex[rawKey] = (lruTs: lruTs, bytes: entryBytes, isPinned: false);
      evictable.add((
        rawKey: rawKey,
        lruTs: lruTs,
        bytes: entryBytes,
      ));
    }

    var totalBytes = pinnedBytes + evictable.fold<int>(0, (s, e) => s + e.bytes);
    if (evictable.length > maxEntries || totalBytes > maxBytes) {
      evictable.sort((a, b) => a.lruTs.compareTo(b.lruTs));
      var remainingEntries = evictable.length;
      for (final item in evictable) {
        if (remainingEntries <= maxEntries && totalBytes <= maxBytes) break;
        try {
          await box.delete(item.rawKey);
          builtIndex.remove(item.rawKey);
          remainingEntries--;
          totalBytes -= item.bytes;
          removedCount++;
        } catch (_) {}
      }
    }

    _domainIndex[domain] = builtIndex;
    return removedCount;
  }

  /// Evicts stale ephemeral entries in [domain] on server timestamp advance
  /// while keeping user-curated pinned entries (recently viewed, public flags) intact.
  Future<void> invalidateDomainSoft(CacheDomain domain) async {
    final box = _boxForDomain(domain);
    if (box == null) return;
    final idx = _domainIndex[domain];
    for (final rawKey in box.keys.toList()) {
      final key = rawKey.toString();
      if (domain == CacheDomain.catalog &&
          (key == _recentlyViewedKey || key == 'public_system_flags')) {
        continue;
      }
      try {
        await box.delete(rawKey);
        idx?.remove(rawKey);
      } catch (_) {}
    }
  }

  StructuredCacheUsage inspectStructuredUsage() {
    int measureBox(Box? box, List<int> countOut) {
      if (box == null) return 0;
      var total = 0;
      var entries = 0;
      try {
        for (final k in box.keys) {
          entries++;
          final raw = box.get(k);
          if (raw is String) {
            total += utf8.encode(raw).length;
          } else if (raw != null) {
            total += 128;
          }
        }
      } catch (_) {}
      countOut[0] = entries;
      return total;
    }

    final catCount = [0];
    final commCount = [0];
    final userCount = [0];
    final catBytes = measureBox(_boxForDomain(CacheDomain.catalog), catCount);
    final commBytes = measureBox(_boxForDomain(CacheDomain.community), commCount);
    measureBox(_boxForDomain(CacheDomain.user), userCount);

    return StructuredCacheUsage(
      totalBytes: catBytes + commBytes,
      catalogBytes: catBytes,
      communityBytes: commBytes,
      catalogEntries: catCount[0],
      communityEntries: commCount[0],
      protectedUserEntries: userCount[0],
    );
  }

  Future<void> deleteKey(CacheDomain domain, String key) async {
    final box = _boxForDomain(domain);
    if (box == null) return;
    try {
      await box.delete(key);
      _domainIndex[domain]?.remove(key);
    } catch (_) {}
  }

  Future<void> clearDomain(CacheDomain domain) async {
    final box = _boxForDomain(domain);
    if (box == null) return;
    try {
      await box.clear();
      _domainIndex.remove(domain);
    } catch (_) {}
  }

  /// Clear all non-image cached JSON data (optionally keeping user data) without touching image caches or theme settings.
  Future<void> clearNonImageDataCaches({bool preserveUser = false}) async {
    try {
      await _boxForDomain(CacheDomain.catalog)?.clear();
      _domainIndex.remove(CacheDomain.catalog);
    } catch (_) {}
    try {
      await _boxForDomain(CacheDomain.community)?.clear();
      _domainIndex.remove(CacheDomain.community);
    } catch (_) {}
    if (!preserveUser) {
      try {
        await _boxForDomain(CacheDomain.user)?.clear();
      } catch (_) {}
    }
  }

  /// Records a persistent timestamped cooldown key in settingsBox so background auto-heal
  /// operations do not repeatedly hit the backend across screen re-opens.
  Future<void> markActionCooldown(String key) async {
    final box = _settingsBox;
    if (box == null) return;
    try {
      await box.put('cd_$key', _clock().toIso8601String());
    } catch (_) {}
  }

  /// Returns true if [key] was marked within [cooldown].
  bool isActionOnCooldown(String key, Duration cooldown) {
    final box = _settingsBox;
    if (box == null) return false;
    try {
      final raw = box.get('cd_$key');
      final dt = _parseIsoUtc(raw);
      if (dt == null) return false;
      return _clock().difference(dt) < cooldown;
    } catch (_) {
      return false;
    }
  }

  /// Read cached non-image data only if timestamp matches or within [localTtl] (or offline fallback on network error).
  /// When [db_timestamp] differs from local entry timestamp and outside [localTtl], fetches fresh data for this key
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
    Duration? localTtl,
    void Function()? onBackgroundUpdated,
  }) async {
    final env = forceRefresh ? null : await readEnvelopeAsync(domain, key);
    T? staleCandidate;

    if (env != null && env.data != null) {
      try {
        final parsed = await parser(env.data);
        final valid = isValidCache == null || isValidCache(parsed);
        if (valid) {
          var withinLocalTtl = false;
          if (localTtl != null) {
            final cachedDt = _parseIsoUtc(env.cachedAt);
            if (cachedDt != null && _clock().difference(cachedDt) < localTtl) {
              withinLocalTtl = true;
            }
          }
          if (env.isFresh || withinLocalTtl) {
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

  /// Collects unique cached raw JSON maps for anime entries stored across catalog cache keys
  /// (and optionally cached user watchlist entries) for offline/local search.
  List<Map<String, dynamic>> readCachedAnimeMaps({bool includeUserBox = false}) {
    final byId = <int, Map<String, dynamic>>{};
    const skipSubtrees = <String>{
      'relations',
      'characters',
      'episodes_list',
      'staff',
      'studios',
      'voice_actors',
    };

    void collect(dynamic node, int depth) {
      if (depth > 4 || node == null) return;
      if (node is Map) {
        final id = node['id'];
        final romaji = node['title_romaji'];
        if (id is int && romaji is String && romaji.isNotEmpty) {
          final existing = byId[id];
          if (existing == null || node.length > existing.length) {
            byId[id] = Map<String, dynamic>.from(node);
          }
          return;
        }
        for (final entry in node.entries) {
          final k = entry.key.toString();
          if (skipSubtrees.contains(k)) continue;
          final v = entry.value;
          if (v is Map || v is List) {
            collect(v, depth + 1);
          }
        }
      } else if (node is List) {
        for (final item in node) {
          if (item is Map || item is List) {
            collect(item, depth + 1);
          }
        }
      }
    }

    void scanBox(Box? box, {bool userWatchlistOnly = false}) {
      if (box == null) return;
      for (final key in box.keys) {
        if (userWatchlistOnly && !key.toString().startsWith('user_watchlist')) {
          continue;
        }
        try {
          final raw = box.get(key);
          if (raw == null) continue;
          final decoded = raw is String ? jsonDecode(raw) : raw;
          if (decoded is Map && decoded[_envelopeMarker] == true) {
            collect(decoded['data'], 0);
          } else {
            collect(decoded, 0);
          }
        } catch (_) {}
      }
    }

    scanBox(_boxForDomain(CacheDomain.catalog));
    if (includeUserBox) {
      scanBox(_boxForDomain(CacheDomain.user), userWatchlistOnly: true);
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
