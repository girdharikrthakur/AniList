import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/core/utils/screen_context.dart';

class BehaviorEventRecord {
  final String eventName;
  final String category;
  final String? screen;
  final int? animeId;
  final int? postId;
  final int? durationMs;
  final double? value;
  final String? deviceClass;
  final String? platform;
  final Map<String, dynamic> properties;
  final DateTime clientTimestamp;

  BehaviorEventRecord({
    required this.eventName,
    required this.category,
    this.screen,
    this.animeId,
    this.postId,
    this.durationMs,
    this.value,
    this.deviceClass,
    this.platform,
    this.properties = const {},
    DateTime? clientTimestamp,
  }) : clientTimestamp = clientTimestamp ?? DateTime.now().toUtc();

  Map<String, dynamic> toJson() => {
        'event_name': eventName,
        'category': category,
        if (screen != null) 'screen': screen,
        if (animeId != null) 'anime_id': animeId,
        if (postId != null) 'post_id': postId,
        if (durationMs != null) 'duration_ms': durationMs,
        if (value != null) 'value': value,
        if (deviceClass != null) 'device_class': deviceClass,
        if (platform != null) 'platform': platform,
        'properties': properties,
        'client_timestamp': clientTimestamp.toUtc().toIso8601String(),
      };

  factory BehaviorEventRecord.fromJson(Map<String, dynamic> json) {
    return BehaviorEventRecord(
      eventName: json['event_name'] as String? ?? 'unknown',
      category: json['category'] as String? ?? 'engagement',
      screen: json['screen'] as String?,
      animeId: (json['anime_id'] as num?)?.toInt(),
      postId: (json['post_id'] as num?)?.toInt(),
      durationMs: (json['duration_ms'] as num?)?.toInt(),
      value: (json['value'] as num?)?.toDouble(),
      deviceClass: json['device_class'] as String?,
      platform: json['platform'] as String?,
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
    _sessionId = _generateId('sess');
  }

  static const String _queueStorageKey = 'analytics_event_queue_v1';
  static const String _deviceIdStorageKey = 'analytics_device_id_v1';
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
  bool _isFlushing = false;
  late final String _deviceId;
  late final String _sessionId;
  String? _currentDeviceClass;
  String? _activeScreen;
  DateTime? _screenEnteredAt;
  Timer? _periodicTimer;

  bool get isEnabled => _analyticsEnabled;
  int get queuedCount => _queue.length;
  String get sessionId => _sessionId;
  String? get currentDeviceClass => _currentDeviceClass;

  void setAnalyticsEnabled(bool enabled) {
    _analyticsEnabled = enabled;
    if (!enabled) {
      _queue.clear();
      _persistQueue();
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

  void _persistQueue() {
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
    int? animeId,
    int? postId,
    int? durationMs,
    double? value,
    Map<String, dynamic> properties = const {},
  }) {
    if (!_analyticsEnabled) return;
    final record = BehaviorEventRecord(
      eventName: eventName,
      category: category,
      screen: screen ?? _activeScreen,
      animeId: animeId,
      postId: postId,
      durationMs: durationMs,
      value: value,
      deviceClass: _currentDeviceClass,
      platform: _currentPlatformName(),
      properties: properties,
    );

    if (_queue.length >= maxQueueSize) {
      _queue.removeAt(0);
    }
    _queue.add(record);
    _persistQueue();

    if (_queue.length >= _flushThreshold) {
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
          'screen_dwell',
          category: 'navigation',
          screen: _activeScreen,
          durationMs: elapsedMs,
        );
      }
    }

    _activeScreen = cleanRoute;
    _screenEnteredAt = now;
    track('screen_view', category: 'navigation', screen: cleanRoute);
  }

  void trackAnimeView(int animeId, {String? sourceSurface}) {
    track(
      'anime_view',
      category: 'engagement',
      animeId: animeId,
      properties: {
        'surface': ?sourceSurface,
      },
    );
  }

  void trackAnimeDwell(int animeId, int durationMs) {
    if (durationMs < 1000) return;
    track(
      'anime_dwell',
      category: 'engagement',
      animeId: animeId,
      durationMs: durationMs,
    );
  }

  void trackSearch({
    required String query,
    required int resultCount,
    bool hasFilters = false,
  }) {
    track(
      'search_executed',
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
      'search_result_click',
      category: 'search',
      screen: '/search',
      animeId: animeId,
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
    track(
      eventName,
      category: 'engagement',
      animeId: animeId,
      value: progress?.toDouble(),
      properties: {
        'status': ?status,
        'progress': ?progress,
      },
    );
  }

  void trackRating({required int animeId, required int score}) {
    track(
      'anime_rating',
      category: 'engagement',
      animeId: animeId,
      value: score.toDouble(),
    );
  }

  void trackFeatureUse(String feature, {int? animeId, String? screen}) {
    track(
      'feature_use',
      category: 'engagement',
      animeId: animeId,
      screen: screen,
      properties: {'feature': feature},
    );
  }

  void trackRecommendationImpression(List<int> animeIds) {
    if (animeIds.isEmpty) return;
    track(
      'recommendation_impression',
      category: 'recommendation',
      animeId: animeIds.first,
      value: animeIds.length.toDouble(),
      properties: {'count': animeIds.length},
    );
  }

  void trackRecommendationClick(int animeId, {int? rank}) {
    track(
      'recommendation_click',
      category: 'recommendation',
      animeId: animeId,
      value: rank?.toDouble(),
      properties: {'rank': ?rank},
    );
  }

  void trackError({
    required String source,
    required String message,
    String? screen,
  }) {
    track(
      'app_error',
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
  }
}
