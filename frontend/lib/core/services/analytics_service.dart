import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/core/utils/device_fingerprint_util.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/core/utils/system_hardware_info.dart';

class BehaviorEventRecord {
  final String eventVersion;
  final String eventName;
  final String category;
  final String? screen;
  final String? referrerRoute;
  final String? entityType;
  final String? entityId;
  final int? animeId;
  final int? postId;
  final int? durationMs;
  final double? value;
  final String? deviceClass;
  final String? platform;
  final String? os;
  final String? appVersion;
  final String? anonymousId;
  final Map<String, dynamic> properties;
  final DateTime clientTimestamp;

  BehaviorEventRecord({
    this.eventVersion = '1.0',
    required this.eventName,
    required this.category,
    this.screen,
    this.referrerRoute,
    this.entityType,
    this.entityId,
    this.animeId,
    this.postId,
    this.durationMs,
    this.value,
    this.deviceClass,
    this.platform,
    this.os,
    this.appVersion,
    this.anonymousId,
    this.properties = const {},
    DateTime? clientTimestamp,
  }) : clientTimestamp = clientTimestamp ?? DateTime.now().toUtc();

  Map<String, dynamic> toJson() => {
        'event_version': eventVersion,
        'event_name': eventName,
        'category': category,
        if (screen != null) 'screen': screen,
        if (referrerRoute != null) 'referrer_route': referrerRoute,
        if (entityType != null) 'entity_type': entityType,
        if (entityId != null) 'entity_id': entityId,
        if (animeId != null) 'anime_id': animeId,
        if (postId != null) 'post_id': postId,
        if (durationMs != null) 'duration_ms': durationMs,
        if (value != null) 'value': value,
        if (deviceClass != null) 'device_class': deviceClass,
        if (platform != null) 'platform': platform,
        if (os != null) 'os': os,
        if (appVersion != null) 'app_version': appVersion,
        if (anonymousId != null) 'anonymous_id': anonymousId,
        'properties': properties,
        'client_timestamp': clientTimestamp.toUtc().toIso8601String(),
      };

  factory BehaviorEventRecord.fromJson(Map<String, dynamic> json) {
    return BehaviorEventRecord(
      eventVersion: json['event_version'] as String? ?? '1.0',
      eventName: json['event_name'] as String? ?? 'unknown',
      category: json['category'] as String? ?? 'engagement',
      screen: json['screen'] as String?,
      referrerRoute: json['referrer_route'] as String?,
      entityType: json['entity_type'] as String?,
      entityId: json['entity_id'] as String?,
      animeId: (json['anime_id'] as num?)?.toInt(),
      postId: (json['post_id'] as num?)?.toInt(),
      durationMs: (json['duration_ms'] as num?)?.toInt(),
      value: (json['value'] as num?)?.toDouble(),
      deviceClass: json['device_class'] as String?,
      platform: json['platform'] as String?,
      os: json['os'] as String?,
      appVersion: json['app_version'] as String?,
      anonymousId: json['anonymous_id'] as String?,
      properties: json['properties'] is Map
          ? Map<String, dynamic>.from(json['properties'] as Map)
          : const {},
      clientTimestamp: json['client_timestamp'] is String
          ? DateTime.tryParse(json['client_timestamp'] as String)?.toUtc()
          : null,
    );
  }
}

/// Offline-first batched behavioral analytics collector with privacy controls.
class AnalyticsService {
  AnalyticsService({
    required this._dio,
    bool? analyticsEnabled,
    this._flushThreshold = 15,
  }) : _analyticsEnabled = analyticsEnabled ?? _readEnabledFromHive() {
    _loadPersistedQueue();
    _deviceId = _resolveDeviceId();
    _anonymousId = _resolveAnonymousId();
    _sessionId = _generateId('sess');
  }

  static const String _queueStorageKey = 'analytics_event_queue_v1';
  static const String _deviceIdStorageKey = 'analytics_device_id_v2';
  static const String _anonIdStorageKey = 'analytics_anon_id_v2';
  static const String _enabledStorageKey = 'analytics_enabled';
  static const int maxQueueSize = 150;

  static bool _readEnabledFromHive() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        final box = Hive.box(AppConstants.settingsBoxName);
        final val = box.get(_enabledStorageKey);
        if (val is bool) return val;
      }
    } catch (_) {}
    return true;
  }

  final Dio _dio;
  final int _flushThreshold;
  final List<BehaviorEventRecord> _queue = [];
  bool _analyticsEnabled;
  bool _lowPowerMode = false;
  bool _isFlushing = false;
  bool _queueDirty = false;
  late String _deviceId;
  late String _anonymousId;
  late final String _sessionId;
  Map<String, dynamic>? _hardwareSnapshot;
  String? _currentDeviceClass;
  String? _activeScreen;
  String? _referrerRoute;
  DateTime? _screenEnteredAt;
  Timer? _periodicTimer;
  Timer? _persistTimer;

  bool get isEnabled => _analyticsEnabled;
  bool get isLowPowerMode => _lowPowerMode;
  int get queuedCount => _queue.length;
  String get sessionId => _sessionId;
  String get deviceId => _deviceId;
  String get anonymousId => _anonymousId;
  Map<String, dynamic>? get hardwareSnapshot => _hardwareSnapshot;
  String? get currentDeviceClass => _currentDeviceClass;
  String? get activeScreen => _activeScreen;
  String? get referrerRoute => _referrerRoute;

  void setAnalyticsEnabled(bool enabled) {
    _analyticsEnabled = enabled;
    if (!enabled) {
      _persistTimer?.cancel();
      _persistTimer = null;
      _queue.clear();
      _queueDirty = false;
      _persistQueue();
    }
  }

  void setLowPowerMode(bool enabled) {
    _lowPowerMode = enabled;
    if (enabled) {
      stopPeriodicFlush();
      flushPendingPersistence();
    }
  }

  void updateScreenContext(ScreenContext screenContext) {
    _currentDeviceClass = switch (screenContext.sizeClass) {
      ScreenSizeClass.compactMobile => 'compact_mobile',
      ScreenSizeClass.mobile => 'mobile',
      ScreenSizeClass.tablet => 'tablet',
      ScreenSizeClass.compactDesktop => 'compact_desktop',
      ScreenSizeClass.desktop => 'desktop',
      ScreenSizeClass.largeDesktop => 'large_desktop',
    };
  }

  void startPeriodicFlush({Duration interval = const Duration(seconds: 25)}) {
    _periodicTimer?.cancel();
    if (_lowPowerMode) {
      _periodicTimer = null;
      return;
    }
    _periodicTimer = Timer.periodic(interval, (_) {
      if (_queue.isNotEmpty) {
        unawaited(flush());
      }
    });
  }

  void stopPeriodicFlush() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  String _currentPlatformName() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'fuchsia',
    };
  }

  Box? _settingsBox() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        return Hive.box(AppConstants.settingsBoxName);
      }
    } catch (_) {}
    return null;
  }

  String _generateId(String prefix) {
    final rng = Random.secure();
    final bytes = List<int>.generate(6, (_) => rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${prefix}_$hex';
  }

  String _resolveDeviceId() {
    final cachedFp = DeviceFingerprintUtil.getCachedFingerprint();
    if (cachedFp != null) {
      return cachedFp;
    }
    final box = _settingsBox();
    final existing = box?.get(_deviceIdStorageKey);
    if (existing is String && existing.isNotEmpty) {
      return existing;
    }
    final created = _generateId('dev');
    try {
      box?.put(_deviceIdStorageKey, created);
    } catch (_) {}
    return created;
  }

  String _resolveAnonymousId() {
    final box = _settingsBox();
    final existing = box?.get(_anonIdStorageKey);
    if (existing is String && existing.isNotEmpty) {
      return existing;
    }
    final cachedFp = DeviceFingerprintUtil.getCachedFingerprint();
    final created = (cachedFp != null && cachedFp.startsWith('fp_'))
        ? 'anon_${cachedFp.substring(3)}'
        : _generateId('anon');
    try {
      box?.put(_anonIdStorageKey, created);
    } catch (_) {}
    return created;
  }

  /// Initializes deterministic device fingerprint and hardware telemetry snapshot.
  Future<void> initializeHardwareTelemetry(BuildContext context) async {
    try {
      final fingerprint = await DeviceFingerprintUtil.getOrComputeFingerprint(context);
      _deviceId = fingerprint;
      final box = _settingsBox();
      box?.put(_deviceIdStorageKey, fingerprint);

      if (_anonymousId.startsWith('anon_') && _anonymousId.length <= 16) {
        _anonymousId = 'anon_${fingerprint.substring(3)}';
        box?.put(_anonIdStorageKey, _anonymousId);
      }

      if (!context.mounted) return;
      final hw = await SystemHardwareMetrics.collect(context);
      _hardwareSnapshot = hw.toMap();
      _hardwareSnapshot!['device_fingerprint'] = fingerprint;
      final devLower = hw.deviceModel.toLowerCase();
      if (devLower.contains('mobile') || devLower.contains('phone')) {
        _currentDeviceClass = 'mobile';
      } else if (devLower.contains('pc') || devLower.contains('windows') || devLower.contains('mac') || devLower.contains('linux')) {
        _currentDeviceClass = 'desktop';
      }
    } catch (e) {
      debugPrint('[AnalyticsService] Hardware telemetry initialization skipped: $e');
    }
  }

  void _loadPersistedQueue() {
    final box = _settingsBox();
    final raw = box?.get(_queueStorageKey);
    if (raw is! String || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _queue.add(BehaviorEventRecord.fromJson(item));
          } else if (item is Map) {
            _queue.add(BehaviorEventRecord.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
    } catch (_) {}
  }

  void _schedulePersistQueue() {
    _queueDirty = true;
    _persistTimer ??= Timer(const Duration(seconds: 2), () {
      _persistTimer = null;
      if (_queueDirty) {
        _persistQueue();
      }
    });
  }

  /// Synchronously writes any debounced analytics events to Hive before backgrounding/disposal.
  void flushPendingPersistence() {
    _persistTimer?.cancel();
    _persistTimer = null;
    if (_queueDirty) {
      _persistQueue();
    }
  }

  void _persistQueue() {
    _queueDirty = false;
    final box = _settingsBox();
    if (box == null) return;
    try {
      box.put(
        _queueStorageKey,
        jsonEncode(_queue.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  void track(
    String eventName, {
    String category = 'engagement',
    String? screen,
    String? referrerRoute,
    String? entityType,
    String? entityId,
    int? animeId,
    int? postId,
    int? durationMs,
    double? value,
    Map<String, dynamic> properties = const {},
  }) {
    if (!_analyticsEnabled) return;

    final enrichedProps = Map<String, dynamic>.from(properties);
    enrichedProps['device_fingerprint'] = _deviceId;
    if (_hardwareSnapshot != null) {
      if (!enrichedProps.containsKey('device_model') && _hardwareSnapshot!['device_model'] != null) {
        enrichedProps['device_model'] = _hardwareSnapshot!['device_model'];
      }
      if (!enrichedProps.containsKey('cpu_cores') && _hardwareSnapshot!['cpu_cores'] != null) {
        enrichedProps['cpu_cores'] = _hardwareSnapshot!['cpu_cores'];
      }
      if (!enrichedProps.containsKey('total_ram') && _hardwareSnapshot!['total_ram'] != null) {
        enrichedProps['total_ram'] = _hardwareSnapshot!['total_ram'];
      }
      if (!enrichedProps.containsKey('viewport') && _hardwareSnapshot!['viewport_resolution'] != null) {
        enrichedProps['viewport'] = _hardwareSnapshot!['viewport_resolution'];
      }
      if (!enrichedProps.containsKey('dpr') && _hardwareSnapshot!['device_pixel_ratio'] != null) {
        enrichedProps['dpr'] = _hardwareSnapshot!['device_pixel_ratio'];
      }
      if (!enrichedProps.containsKey('country_code') && _hardwareSnapshot!['country_code'] != null) {
        enrichedProps['country_code'] = _hardwareSnapshot!['country_code'];
      }
      if (!enrichedProps.containsKey('locale') && _hardwareSnapshot!['locale'] != null) {
        enrichedProps['locale'] = _hardwareSnapshot!['locale'];
      }
    }

    if (!enrichedProps.containsKey('country_code')) {
      try {
        final loc = WidgetsBinding.instance.platformDispatcher.locale;
        if (loc.countryCode != null && loc.countryCode!.isNotEmpty) {
          enrichedProps['country_code'] = loc.countryCode;
        }
        enrichedProps['locale'] ??= loc.toLanguageTag();
      } catch (_) {}
    }

    final record = BehaviorEventRecord(
      eventVersion: '1.0',
      eventName: eventName,
      category: category,
      screen: screen ?? _activeScreen,
      referrerRoute: referrerRoute ?? _referrerRoute,
      entityType: entityType ?? (animeId != null ? 'anime' : null),
      entityId: entityId ?? animeId?.toString(),
      animeId: animeId,
      postId: postId,
      durationMs: durationMs,
      value: value,
      deviceClass: _currentDeviceClass,
      platform: _currentPlatformName(),
      os: _currentPlatformName(),
      appVersion: '2.0.0',
      anonymousId: _anonymousId,
      properties: enrichedProps,
    );

    if (_queue.length >= maxQueueSize) {
      _queue.removeAt(0);
    }
    _queue.add(record);
    _schedulePersistQueue();

    final effectiveThreshold = _lowPowerMode ? _flushThreshold * 2 : _flushThreshold;
    if (_queue.length >= effectiveThreshold) {
      unawaited(flush());
    }
  }

  void trackScreenView(String routeLocation) {
    final cleanRoute = routeLocation.trim();
    if (cleanRoute.isEmpty) return;
    final now = DateTime.now().toUtc();

    if (_activeScreen != null && _screenEnteredAt != null && _activeScreen != cleanRoute) {
      final elapsedMs = now.difference(_screenEnteredAt!).inMilliseconds;
      if (elapsedMs >= 500) {
        track(
          'page.dwell',
          category: 'navigation',
          screen: _activeScreen,
          referrerRoute: _referrerRoute,
          durationMs: elapsedMs,
        );
      }
    }

    _referrerRoute = _activeScreen;
    _activeScreen = cleanRoute;
    _screenEnteredAt = now;
    track(
      'page.viewed',
      category: 'navigation',
      screen: cleanRoute,
      referrerRoute: _referrerRoute,
    );
  }

  void trackAnimeView(int animeId, {String? sourceSurface}) {
    track(
      'anime.viewed',
      category: 'discovery',
      animeId: animeId,
      entityType: 'anime',
      entityId: animeId.toString(),
      properties: {
        'surface': ?sourceSurface,
      },
    );
  }

  void trackAnimeDwell(int animeId, int durationMs) {
    if (durationMs < 1000) return;
    track(
      'anime.dwell',
      category: 'engagement',
      animeId: animeId,
      entityType: 'anime',
      entityId: animeId.toString(),
      durationMs: durationMs,
    );
  }

  void trackGenreSelected(String genre, {int? animeId}) {
    track(
      'anime.genre.selected',
      category: 'discovery',
      animeId: animeId,
      entityType: 'genre',
      entityId: genre,
      properties: {'genre': genre},
    );
  }

  void trackCharacterViewed(int characterId, {int? animeId}) {
    track(
      'anime.character.viewed',
      category: 'discovery',
      animeId: animeId,
      entityType: 'character',
      entityId: characterId.toString(),
      properties: {'character_id': characterId},
    );
  }

  void trackStudioViewed(int studioId, {int? animeId}) {
    track(
      'anime.studio.viewed',
      category: 'discovery',
      animeId: animeId,
      entityType: 'studio',
      entityId: studioId.toString(),
      properties: {'studio_id': studioId},
    );
  }

  void trackStaffViewed(int staffId, {int? animeId}) {
    track(
      'anime.person.viewed',
      category: 'discovery',
      animeId: animeId,
      entityType: 'staff',
      entityId: staffId.toString(),
      properties: {'staff_id': staffId},
    );
  }

  void trackRelatedAnimeClick({required int sourceAnimeId, required int targetAnimeId}) {
    track(
      'anime.related.clicked',
      category: 'discovery',
      animeId: targetAnimeId,
      entityType: 'anime',
      entityId: targetAnimeId.toString(),
      properties: {
        'source_anime_id': sourceAnimeId,
        'target_anime_id': targetAnimeId,
      },
    );
  }

  void trackSearch({
    required String query,
    required int resultCount,
    bool hasFilters = false,
  }) {
    final eventName = resultCount == 0 ? 'anime.search.no_results' : 'anime.searched';
    track(
      eventName,
      category: 'search',
      screen: '/search',
      value: resultCount.toDouble(),
      properties: {
        'query': query,
        'result_count': resultCount,
        'has_filters': hasFilters,
      },
    );
  }

  void trackSearchResultClick({
    required String query,
    required int animeId,
    required int rank,
  }) {
    track(
      'anime.search.result_clicked',
      category: 'search',
      screen: '/search',
      animeId: animeId,
      entityType: 'anime',
      entityId: animeId.toString(),
      value: rank.toDouble(),
      properties: {
        'query': query,
        'rank': rank,
      },
    );
  }

  void trackWatchlistAction({
    required int animeId,
    required String eventName,
    String? status,
    int? progress,
  }) {
    final unifiedName = eventName == 'watchlist_add'
        ? 'anime.watchlist.added'
        : (eventName == 'watchlist_progress'
            ? 'anime.watchlist.progress'
            : (eventName == 'anime_completed' ? 'anime.completed' : eventName));

    track(
      unifiedName,
      category: 'engagement',
      animeId: animeId,
      entityType: 'anime',
      entityId: animeId.toString(),
      value: progress?.toDouble(),
      properties: {
        'status': ?status,
        'progress': ?progress,
      },
    );
  }

  void trackRating({required int animeId, required int score}) {
    track(
      'anime.rating.submitted',
      category: 'engagement',
      animeId: animeId,
      entityType: 'anime',
      entityId: animeId.toString(),
      value: score.toDouble(),
    );
  }

  void trackFeatureUse(String feature, {int? animeId, String? screen}) {
    track(
      'feature.used',
      category: 'engagement',
      animeId: animeId,
      screen: screen,
      properties: {'feature': feature},
    );
  }

  void trackRecommendationImpression(List<int> animeIds) {
    if (animeIds.isEmpty) return;
    track(
      'anime.recommendation.impression',
      category: 'recommendation',
      animeId: animeIds.first,
      value: animeIds.length.toDouble(),
      properties: {'count': animeIds.length},
    );
  }

  void trackRecommendationClick(int animeId, {int? rank}) {
    track(
      'anime.recommendation.clicked',
      category: 'recommendation',
      animeId: animeId,
      entityType: 'anime',
      entityId: animeId.toString(),
      value: rank?.toDouble(),
      properties: {'rank': ?rank},
    );
  }

  void trackImageLoadFailed({
    required String url,
    int? animeId,
    String? reason,
  }) {
    final uri = Uri.tryParse(url);
    final domain = uri?.host ?? 'external_cdn';
    track(
      'image.load.failed',
      category: 'diagnostics',
      animeId: animeId,
      properties: {
        'url': url,
        'domain': domain,
        'reason': ?reason,
      },
    );
  }

  void trackWebVitals({
    double? lcpMs,
    double? fcpMs,
    double? ttfbMs,
    double? clsScore,
  }) {
    track(
      'perf.web_vitals',
      category: 'performance',
      properties: {
        'lcp_ms': ?lcpMs,
        'fcp_ms': ?fcpMs,
        'ttfb_ms': ?ttfbMs,
        'cls_score': ?clsScore,
      },
    );
  }

  void trackRouteTransition(String routeLocation, int durationMs) {
    track(
      'perf.route_transition',
      category: 'performance',
      screen: routeLocation,
      durationMs: durationMs,
    );
  }

  void trackSessionStart({Map<String, dynamic>? hardwareSummary}) {
    track(
      'session.started',
      category: 'lifecycle',
      properties: hardwareSummary ?? {},
    );
  }

  void trackSessionEnd() {
    track(
      'session.ended',
      category: 'lifecycle',
    );
  }

  void trackError({
    required String source,
    required String message,
    String? screen,
  }) {
    track(
      'error.captured',
      category: 'error',
      screen: screen,
      properties: {
        'source': source,
        'message': message.length > 140 ? message.substring(0, 140) : message,
      },
    );
  }

  Future<bool> flush() async {
    if (!_analyticsEnabled || _isFlushing || _queue.isEmpty) return false;
    _isFlushing = true;

    final batch = List<BehaviorEventRecord>.from(_queue.take(50));
    try {
      final res = await _dio.post(
        '/analytics/events',
        data: {
          'session_id': _sessionId,
          'device_id': _deviceId,
          'anonymous_id': _anonymousId,
          'os': _currentPlatformName(),
          'app_version': '2.0.0',
          'device_fingerprint': _deviceId,
          'hardware': _hardwareSnapshot ?? {},
          'events': batch.map((e) => e.toJson()).toList(),
        },
        options: Options(
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      if (res.statusCode == 202 || res.statusCode == 200) {
        final removeCount = min(batch.length, _queue.length);
        _queue.removeRange(0, removeCount);
        _persistTimer?.cancel();
        _persistTimer = null;
        _persistQueue();
        return true;
      }
      return false;
    } catch (e) {
      AppLogger.instance.debug('Analytics', 'Deferred analytics batch (${batch.length}): $e');
      return false;
    } finally {
      _isFlushing = false;
    }
  }

  void dispose() {
    stopPeriodicFlush();
    flushPendingPersistence();
  }
}
