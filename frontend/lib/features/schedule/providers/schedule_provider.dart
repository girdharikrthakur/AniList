import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';

final selectedDayOffsetProvider = StateProvider<int>((ref) => 0);

final airingScheduleProvider =
    FutureProvider.family<List<AiringScheduleItem>, int>((ref, dayOffset) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  final today = DateTime.now().toIso8601String().substring(0, 10);
  return cache.fetchWithTimestampCache<List<AiringScheduleItem>>(
    domain: CacheDomain.catalog,
    key: 'airing_schedule_${today}_day_$dayOffset',
    networkFetch: () async {
      final res = await dio.get(
        '/anime/schedule',
        queryParameters: {'day_offset': dayOffset},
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
