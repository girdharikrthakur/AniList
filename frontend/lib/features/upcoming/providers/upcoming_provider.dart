import 'dart:isolate';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';

final upcomingBundleProvider = FutureProvider<UpcomingBundleModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<UpcomingBundleModel>(
    domain: CacheDomain.catalog,
    key: 'upcoming_anime_bundle',
    networkFetch: () async {
      final res = await dio.get('/anime/upcoming');
      return res.data;
    },
    parser: (raw) async {
      final rawMap = Map<String, dynamic>.from(raw as Map);
      return await Isolate.run(() => UpcomingBundleModel.fromJson(rawMap));
    },
    isValidCache: (bundle) =>
        bundle.rails.isNotEmpty && (bundle.heroSlides.isNotEmpty || bundle.totalUpcoming > 0),
  );
});

final selectedUpcomingFilterProvider = StateProvider<String>((ref) => 'All');
