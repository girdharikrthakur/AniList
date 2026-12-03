import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';

enum UpcomingSortMode { anticipated, earliestWindow, titleAz }

final _upcomingForceRefreshFlagProvider = StateProvider<bool>((ref) => false);

final upcomingBundleProvider = FutureProvider<UpcomingBundleModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final filter18Plus =
      ref.watch(userPreferencesProvider.select((p) => p.filter18Plus));
  final forceRefresh = ref.read(_upcomingForceRefreshFlagProvider);
  if (forceRefresh) {
    // Consume the one-shot bypass flag so subsequent mounts resume cache-first reads.
    Future.microtask(() {
      ref.read(_upcomingForceRefreshFlagProvider.notifier).state = false;
    });
  }

  return cache.fetchWithTimestampCache<UpcomingBundleModel>(
    domain: CacheDomain.catalog,
    key: 'upcoming_anime_bundle_f18_$filter18Plus',
    forceRefresh: forceRefresh,
    networkFetch: () async {
      final res = await dio.get(
        '/anime/upcoming',
        queryParameters: {
          'filter_18_plus': filter18Plus,
          if (forceRefresh) 'force_refresh': true,
        },
      );
      return res.data;
    },
    parser: (raw) => UpcomingBundleModel.fromJson(
      Map<String, dynamic>.from(raw as Map),
      filter18Plus: filter18Plus,
    ),
    isValidCache: (bundle) =>
        bundle.rails.isNotEmpty && (bundle.heroSlides.isNotEmpty || bundle.totalUpcoming > 0),
  );
});

Future<UpcomingBundleModel> forceRefreshUpcomingBundle(WidgetRef ref) async {
  final cache = ref.read(dataCacheServiceProvider);
  await cache.deleteKey(CacheDomain.catalog, 'upcoming_anime_bundle_f18_true');
  await cache.deleteKey(CacheDomain.catalog, 'upcoming_anime_bundle_f18_false');
  await cache.deleteKey(CacheDomain.catalog, 'upcoming_anime_bundle');
  ref.read(_upcomingForceRefreshFlagProvider.notifier).state = true;
  ref.invalidate(upcomingBundleProvider);
  return ref.read(upcomingBundleProvider.future);
}

final selectedUpcomingFilterProvider = StateProvider<String>((ref) => 'All');
final upcomingSearchQueryProvider = StateProvider<String>((ref) => '');
final upcomingSortModeProvider = StateProvider<UpcomingSortMode>(
  (ref) => UpcomingSortMode.anticipated,
);
