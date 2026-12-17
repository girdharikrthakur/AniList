import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

enum UpcomingSortMode { anticipated, earliestWindow, titleAz }

/// Chronological release horizon filter options for browsing upcoming releases.
enum UpcomingReleaseWindow { all, nextSeason, thisYear, nextYear, later, tba }

/// Pure date-relative helpers for grouping upcoming anime into release windows.
class UpcomingReleaseWindowHelper {
  const UpcomingReleaseWindowHelper._();

  /// Returns the immediate next seasonal broadcast window relative to [now].
  static ({String season, int year, String label}) nextSeasonInfo({
    DateTime? now,
  }) {
    final dt = now ?? DateTime.now();
    return switch (dt.month) {
      <= 3 => (season: 'SPRING', year: dt.year, label: 'Spring ${dt.year}'),
      <= 6 => (season: 'SUMMER', year: dt.year, label: 'Summer ${dt.year}'),
      <= 9 => (season: 'FALL', year: dt.year, label: 'Fall ${dt.year}'),
      _ => (
          season: 'WINTER',
          year: dt.year + 1,
          label: 'Winter ${dt.year + 1}',
        ),
    };
  }

  /// Evaluates whether [anime] falls inside the specified [window].
  static bool matchesWindow(
    AnimeModel anime,
    UpcomingReleaseWindow window, {
    DateTime? now,
  }) {
    final dt = now ?? DateTime.now();
    final next = nextSeasonInfo(now: dt);
    return switch (window) {
      UpcomingReleaseWindow.all => true,
      UpcomingReleaseWindow.nextSeason =>
        anime.seasonYear == next.year &&
            (anime.season?.trim().toUpperCase() == next.season),
      UpcomingReleaseWindow.thisYear => anime.seasonYear == dt.year,
      UpcomingReleaseWindow.nextYear => anime.seasonYear == dt.year + 1,
      UpcomingReleaseWindow.later =>
        anime.seasonYear != null && anime.seasonYear! >= dt.year + 2,
      UpcomingReleaseWindow.tba => anime.seasonYear == null,
    };
  }

  /// Human-readable label for a release [window] pill.
  static String labelForWindow(
    UpcomingReleaseWindow window, {
    DateTime? now,
  }) {
    final dt = now ?? DateTime.now();
    return switch (window) {
      UpcomingReleaseWindow.all => 'All Windows',
      UpcomingReleaseWindow.nextSeason => nextSeasonInfo(now: dt).label,
      UpcomingReleaseWindow.thisYear => '${dt.year}',
      UpcomingReleaseWindow.nextYear => '${dt.year + 1}',
      UpcomingReleaseWindow.later => '${dt.year + 2}+',
      UpcomingReleaseWindow.tba => 'TBA',
    };
  }
}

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

final selectedUpcomingFilterProvider =
    StateProvider.autoDispose<String>((ref) => 'All');
final selectedUpcomingWindowProvider =
    StateProvider.autoDispose<UpcomingReleaseWindow>(
  (ref) => UpcomingReleaseWindow.all,
);
final upcomingSearchQueryProvider =
    StateProvider.autoDispose<String>((ref) => '');
final upcomingSortModeProvider = StateProvider.autoDispose<UpcomingSortMode>(
  (ref) => UpcomingSortMode.anticipated,
);
final upcomingGridModeActiveProvider =
    StateProvider.autoDispose<bool>((ref) => false);
