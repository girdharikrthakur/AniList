import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';

class FeatureFlagsState {
  final Map<String, dynamic> flags;
  final bool isLoading;
  final String? error;
  final DateTime? updatedAt;

  const FeatureFlagsState({
    this.flags = const {},
    this.isLoading = false,
    this.error,
    this.updatedAt,
  });

  bool isEnabled(String key, {bool defaultValue = true}) {
    if (!flags.containsKey(key)) return defaultValue;
    final val = flags[key];
    if (val is bool) return val;
    return defaultValue;
  }

  bool isPageEnabled(String pageKey) {
    final candidateKeys = [
      pageKey.startsWith('page_') ? pageKey : 'page_${pageKey}_enabled',
      pageKey.endsWith('_enabled') ? pageKey : '${pageKey}_enabled',
      pageKey,
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  bool isSectionEnabled(String sectionKey) {
    final candidateKeys = [
      sectionKey.startsWith('section_') ? sectionKey : 'section_${sectionKey}_enabled',
      sectionKey.endsWith('_enabled') ? sectionKey : '${sectionKey}_enabled',
      sectionKey,
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  bool isFeatureEnabled(String featureKey) {
    final candidateKeys = [
      featureKey.startsWith('feature_') ? featureKey : 'feature_${featureKey}_enabled',
      featureKey.endsWith('_enabled') ? featureKey : '${featureKey}_enabled',
      featureKey,
    ];
    for (final k in candidateKeys) {
      if (flags.containsKey(k)) {
        final val = flags[k];
        if (val is bool) return val;
      }
    }
    return true;
  }

  bool get isMaintenanceMode => isEnabled('maintenance_mode', defaultValue: false);
  bool get isVibeSearchEnabled => isFeatureEnabled('vibe_search');
  bool get isSocialWebhooksEnabled => isEnabled('social_webhooks_enabled', defaultValue: true);
  bool get isCreatorStudioEnabled => isFeatureEnabled('creator_studio');
  bool get isLaunchAdEnabled => isEnabled('feature_launch_ad_enabled', defaultValue: false);
  bool get isFeedEnabled => isPageEnabled('feed');
  bool get isSocialEnabled => isPageEnabled('social');
  bool get isCommunityPostsEnabled => isEnabled('community_posts_enabled', defaultValue: true) && isSocialEnabled;
  Map<String, dynamic>? get launchAdPayload {
    final val = flags['launch_ad_payload'];
    if (val is Map<String, dynamic>) return val;
    return null;
  }

  FeatureFlagsState copyWith({
    Map<String, dynamic>? flags,
    bool? isLoading,
    String? error,
    DateTime? updatedAt,
  }) {
    return FeatureFlagsState(
      flags: flags ?? this.flags,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class FeatureFlagsNotifier extends StateNotifier<FeatureFlagsState> {
  final Dio _dio;

  FeatureFlagsNotifier(this._dio) : super(const FeatureFlagsState(isLoading: true)) {
    loadFlags();
  }

  Future<void> loadFlags() async {
    try {
      state = state.copyWith(isLoading: true, error: null);
      final res = await _dio.get('/system/flags');
      final data = res.data as Map<String, dynamic>;
      final flagsMap = data['flags'] as Map<String, dynamic>? ?? {};
      DateTime? updated;
      if (data['updated_at'] != null) {
        updated = DateTime.tryParse(data['updated_at'].toString());
      }
      state = FeatureFlagsState(
        flags: flagsMap,
        isLoading: false,
        updatedAt: updated,
      );
    } catch (e) {
      // Keep existing flags or defaults on network error
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  void updateFlagLocal(String key, dynamic value) {
    final next = Map<String, dynamic>.from(state.flags);
    next[key] = value;
    state = state.copyWith(flags: next);
  }
}

final featureFlagsProvider =
    StateNotifierProvider<FeatureFlagsNotifier, FeatureFlagsState>((ref) {
  final dio = ref.watch(dioProvider);
  return FeatureFlagsNotifier(dio);
});
