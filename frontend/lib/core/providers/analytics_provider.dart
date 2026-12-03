import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/analytics_service.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class LearnedAffinityModel {
  final String name;
  final double score;
  final double sharePercent;

  const LearnedAffinityModel({
    required this.name,
    required this.score,
    required this.sharePercent,
  });

  factory LearnedAffinityModel.fromJson(Map<String, dynamic> json) {
    return LearnedAffinityModel(
      name: json['name'] as String? ?? '',
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      sharePercent: (json['share_percent'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class UserBehaviorInsightsModel {
  final bool analyticsEnabled;
  final int totalEvents;
  final int totalDwellMinutes;
  final int? peakHourUtc;
  final String peakWindowLabel;
  final String preferredDevice;
  final List<LearnedAffinityModel> topGenres;
  final List<LearnedAffinityModel> topFormats;
  final List<LearnedAffinityModel> topEras;
  final Map<String, double> axisScores;
  final List<LearnedAffinityModel> topFeatures;
  final String estimatedTasteArchetype;
  final String lifecycleTier;
  final List<String> topSearchIntent;
  final int daysActive;

  const UserBehaviorInsightsModel({
    this.analyticsEnabled = true,
    this.totalEvents = 0,
    this.totalDwellMinutes = 0,
    this.peakHourUtc,
    this.peakWindowLabel = 'Not enough activity yet',
    this.preferredDevice = 'Unknown',
    this.topGenres = const [],
    this.topFormats = const [],
    this.topEras = const [],
    this.axisScores = const {},
    this.topFeatures = const [],
    this.estimatedTasteArchetype = 'Well-Rounded Explorer',
    this.lifecycleTier = 'Explorer',
    this.topSearchIntent = const [],
    this.daysActive = 0,
  });

  factory UserBehaviorInsightsModel.fromJson(Map<String, dynamic> json) {
    final rawAxes = (json['learned_taste_axes'] as Map<String, dynamic>?) ??
        (json['axis_scores'] as Map<String, dynamic>?) ??
        const {};
    final rawGenres = (json['learned_genre_affinities'] as List<dynamic>?) ??
        (json['top_genres'] as List<dynamic>?) ??
        const [];
    final optOut = json['analytics_opt_out'] as bool?;
    final enabled = optOut != null ? !optOut : (json['analytics_enabled'] as bool? ?? true);
    final totalEv = (json['total_events_logged'] as num?)?.toInt() ??
        (json['total_events'] as num?)?.toInt() ??
        0;

    return UserBehaviorInsightsModel(
      analyticsEnabled: enabled,
      totalEvents: totalEv,
      totalDwellMinutes: (json['total_dwell_minutes'] as num?)?.toInt() ?? 0,
      peakHourUtc: (json['peak_hour_utc'] as num?)?.toInt(),
      peakWindowLabel: json['peak_window_label'] as String? ?? 'Not enough activity yet',
      preferredDevice: json['preferred_device'] as String? ?? 'Unknown',
      topGenres: rawGenres
          .map((e) => LearnedAffinityModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      topFormats: (json['top_formats'] as List<dynamic>? ?? [])
          .map((e) => LearnedAffinityModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      topEras: (json['top_eras'] as List<dynamic>? ?? [])
          .map((e) => LearnedAffinityModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      axisScores: rawAxes.map((k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0)),
      topFeatures: (json['top_features'] as List<dynamic>? ?? [])
          .map((e) => LearnedAffinityModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      estimatedTasteArchetype:
          json['estimated_taste_archetype'] as String? ?? 'Well-Rounded Explorer',
      lifecycleTier: json['lifecycle_tier'] as String? ?? 'Explorer',
      topSearchIntent: (json['top_search_intent'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      daysActive: (json['days_active'] as num?)?.toInt() ?? 0,
    );
  }
}

class PersonalizedRecommendationModel {
  final AnimeModel anime;
  final int matchPercent;
  final String reason;
  final String primaryAxis;
  final List<String> signalsUsed;

  const PersonalizedRecommendationModel({
    required this.anime,
    required this.matchPercent,
    required this.reason,
    required this.primaryAxis,
    this.signalsUsed = const [],
  });

  factory PersonalizedRecommendationModel.fromJson(Map<String, dynamic> json) {
    return PersonalizedRecommendationModel(
      anime: AnimeModel.fromJson(json['anime'] as Map<String, dynamic>),
      matchPercent: (json['match_percent'] as num?)?.toInt() ?? 80,
      reason: json['reason'] as String? ?? 'Recommended for you',
      primaryAxis: json['primary_axis'] as String? ?? 'Psychological',
      signalsUsed: (json['signals_used'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class PersonalizedRecommendationsResult {
  final List<PersonalizedRecommendationModel> items;
  final String learningSource;
  final int analyzedSignals;

  const PersonalizedRecommendationsResult({
    this.items = const [],
    this.learningSource = 'popularity',
    this.analyzedSignals = 0,
  });

  factory PersonalizedRecommendationsResult.fromJson(Map<String, dynamic> json) {
    return PersonalizedRecommendationsResult(
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => PersonalizedRecommendationModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      learningSource: json['learning_source'] as String? ?? 'popularity',
      analyzedSignals: (json['analyzed_signals'] as num?)?.toInt() ?? 0,
    );
  }
}

final analyticsServiceProvider = Provider<AnalyticsService>((ref) {
  final dio = ref.watch(dioProvider);
  final service = AnalyticsService(dio: dio);
  ref.onDispose(service.dispose);
  return service;
});

final myBehaviorInsightsProvider = FutureProvider<UserBehaviorInsightsModel?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final dio = ref.watch(dioProvider);
  try {
    final res = await dio.get('/analytics/me/insights');
    return UserBehaviorInsightsModel.fromJson(res.data as Map<String, dynamic>);
  } catch (_) {
    return null;
  }
});

final personalizedRecommendationsProvider =
    FutureProvider<PersonalizedRecommendationsResult>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return const PersonalizedRecommendationsResult();
  }
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  try {
    return await cache.fetchWithTimestampCache<PersonalizedRecommendationsResult>(
      domain: CacheDomain.user,
      key: 'personalized_recs_${user.id}_12',
      networkFetch: () async {
        final res = await dio.get('/analytics/recommendations', queryParameters: {'limit': 12});
        return res.data;
      },
      parser: (raw) => PersonalizedRecommendationsResult.fromJson(
        Map<String, dynamic>.from(raw as Map),
      ),
      staleWhileRevalidate: true,
      onBackgroundUpdated: () => ref.invalidateSelf(),
      offlineFallback: () => const PersonalizedRecommendationsResult(),
    );
  } catch (_) {
    return const PersonalizedRecommendationsResult();
  }
});

Future<bool> clearMyBehaviorHistory(WidgetRef ref) async {
  final dio = ref.read(dioProvider);
  try {
    final res = await dio.delete('/analytics/me/history');
    if (res.statusCode == 200) {
      ref.invalidate(myBehaviorInsightsProvider);
      ref.invalidate(personalizedRecommendationsProvider);
      return true;
    }
  } catch (_) {}
  return false;
}

/// NavigatorObserver attached to GoRouter for automatic screen view & dwell tracking.
class AnalyticsRouteObserver extends NavigatorObserver {
  final AnalyticsService analytics;

  AnalyticsRouteObserver(this.analytics);

  void _recordRoute(Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name != null && name.isNotEmpty) {
      analytics.trackScreenView(name);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _recordRoute(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _recordRoute(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _recordRoute(previousRoute);
  }
}
