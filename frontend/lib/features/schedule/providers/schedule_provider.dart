import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';

enum ScheduleViewMode { grid, tree }

const String _kScheduleViewModeKey = 'anitrack_schedule_view_mode';

class ScheduleViewModeNotifier extends StateNotifier<ScheduleViewMode> {
  ScheduleViewModeNotifier() : super(_loadInitial());

  static ScheduleViewMode _loadInitial() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        final raw = Hive.box(AppConstants.settingsBoxName).get(_kScheduleViewModeKey);
        if (raw is String && raw.trim().toLowerCase() == 'tree') {
          return ScheduleViewMode.tree;
        }
      }
    } catch (_) {
      // Fallback to default grid mode when Hive box is unavailable in tests.
    }
    return ScheduleViewMode.grid;
  }

  void setViewMode(ScheduleViewMode mode) {
    if (state == mode) return;
    state = mode;
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        Hive.box(AppConstants.settingsBoxName).put(_kScheduleViewModeKey, mode.name);
      }
    } catch (_) {}
  }
}

final scheduleViewModeProvider =
    StateNotifierProvider<ScheduleViewModeNotifier, ScheduleViewMode>(
  (ref) => ScheduleViewModeNotifier(),
);

final selectedDayOffsetProvider = StateProvider<int>((ref) => 0);
final scheduleWatchingOnlyProvider = StateProvider<bool>((ref) => false);
final scheduleDubbedOnlyProvider = StateProvider<bool>((ref) => false);
final scheduleAudioLanguageProvider = StateProvider<String?>((ref) => null);

final airingScheduleProvider =
    FutureProvider.family<List<AiringScheduleItem>, int>((ref, dayOffset) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final watchingOnly = ref.watch(scheduleWatchingOnlyProvider);
  final dubbedOnly = ref.watch(scheduleDubbedOnlyProvider);
  final audioLanguage = ref.watch(scheduleAudioLanguageProvider);

  final now = DateTime.now();
  final today = now.toIso8601String().substring(0, 10);
  final tzOffsetMin = now.timeZoneOffset.inMinutes.clamp(-720, 840);

  return cache.fetchWithTimestampCache<List<AiringScheduleItem>>(
    domain: watchingOnly ? CacheDomain.user : CacheDomain.catalog,
    key:
        'airing_schedule_${today}_tz${tzOffsetMin}_day_${dayOffset}_w${watchingOnly}_d${dubbedOnly}_${audioLanguage ?? "all"}',
    networkFetch: () async {
      final params = <String, dynamic>{
        'day_offset': dayOffset,
        'tz_offset_min': tzOffsetMin,
        if (watchingOnly) 'watching_only': true,
        if (dubbedOnly) 'dubbed_only': true,
        if (audioLanguage != null && audioLanguage.isNotEmpty)
          'audio_language': audioLanguage,
      };
      final res = await dio.get(
        '/anime/schedule',
        queryParameters: params,
      );
      return (res.data as List<dynamic>?) ?? [];
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AiringScheduleItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
    shouldCacheNetworkJson: (raw) => raw is List && raw.isNotEmpty,
  );
});
