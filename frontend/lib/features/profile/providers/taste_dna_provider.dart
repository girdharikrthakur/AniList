import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class TasteAxisScore {
  final String label;
  final double value; // 0.0 to 1.0

  const TasteAxisScore({required this.label, required this.value});
}

class TasteDnaProfile {
  final List<TasteAxisScore> axes;
  final String archetypeTitle;
  final String archetypeDescription;
  final String calibrationLabel;
  final int analyzedEntries;
  final List<String> topGenres;
  final bool isUncalibrated;
  final bool isUsingSeedCalibration;

  const TasteDnaProfile({
    required this.axes,
    required this.archetypeTitle,
    required this.archetypeDescription,
    this.calibrationLabel = '',
    required this.analyzedEntries,
    required this.topGenres,
    this.isUncalibrated = false,
    this.isUsingSeedCalibration = false,
  });

  /// Compute a personalized 0-100 compatibility score and reasoning for an anime.
  ({int scorePercent, String reason}) computeMatch(AnimeModel anime) {
    if (isUncalibrated || analyzedEntries == 0) {
      final base = anime.avgScore != null ? ((anime.avgScore! * 8.5).round()).clamp(70, 95) : 80;
      return (
        scorePercent: base,
        reason: 'Estimated from community score (calibrate Taste DNA for personal match)',
      );
    }

    final animeVec = _vectorForAnime(anime);
    double dot = 0.0;
    double normUser = 0.0;
    double normAnime = 0.0;

    for (var i = 0; i < axes.length; i++) {
      final u = axes[i].value;
      final a = animeVec[i];
      dot += u * a;
      normUser += u * u;
      normAnime += a * a;
    }

    double similarity = 0.6;
    if (normUser > 0 && normAnime > 0) {
      similarity = dot / (math.sqrt(normUser) * math.sqrt(normAnime));
    }

    final qualityBoost = ((anime.avgScore ?? 7.5) - 7.0) * 0.03;
    final rawPercent = ((0.55 + similarity * 0.42 + qualityBoost) * 100).round();
    final clamped = rawPercent.clamp(55, 99);

    var bestIdx = 0;
    var bestOverlap = -1.0;
    for (var i = 0; i < axes.length; i++) {
      final overlap = axes[i].value * animeVec[i];
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        bestIdx = i;
      }
    }

    final matchedDim = axes[bestIdx].label;
    final sharedGenres = anime.genres.where((g) => topGenres.contains(g)).take(2).toList();
    final reason = sharedGenres.isNotEmpty
        ? 'Matches your top ${sharedGenres.join(" & ")} picks ($matchedDim)'
        : 'Strong alignment with your $matchedDim affinity';

    return (scorePercent: clamped, reason: reason);
  }
}

const List<String> kTasteAxisLabels = [
  'Psychological',
  'Adrenaline',
  'Emotion',
  'Worldbuilding',
  'Wholesome',
  'Classics',
];

class TasteCalibrationNotifier extends StateNotifier<List<String>> {
  final Ref _ref;

  TasteCalibrationNotifier(this._ref)
      : super(
          _ref
              .read(userPreferencesProvider)
              .tasteSeedAxes
              .where(kTasteAxisLabels.contains)
              .toList(),
        ) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      final filtered = next.tasteSeedAxes.where(kTasteAxisLabels.contains).toList();
      if (state.length != filtered.length ||
          !List.generate(state.length, (i) => state[i] == filtered[i]).every((e) => e)) {
        state = filtered;
      }
    });
  }

  void toggleAxis(String axisLabel) {
    if (!kTasteAxisLabels.contains(axisLabel)) return;
    final next = [...state];
    if (next.contains(axisLabel)) {
      next.remove(axisLabel);
    } else {
      if (next.length >= 3) next.removeAt(0);
      next.add(axisLabel);
    }
    state = next;
    _ref.read(userPreferencesProvider.notifier).setTasteSeedAxes(next);
  }

  void clear() {
    state = [];
    _ref.read(userPreferencesProvider.notifier).setTasteSeedAxes(const []);
  }
}

final tasteCalibrationSeedsProvider =
    StateNotifierProvider<TasteCalibrationNotifier, List<String>>((ref) {
  return TasteCalibrationNotifier(ref);
});

List<double> _vectorForAnime(AnimeModel anime) {
  final genresLower = anime.genres.map((g) => g.toLowerCase()).toSet();

  double psych = 0.0;
  double action = 0.0;
  double emotion = 0.0;
  double lore = 0.0;
  double wholesome = 0.0;
  double classic = 0.0;

  for (final g in genresLower) {
    if (g.contains('psych') ||
        g.contains('mystery') ||
        g.contains('thriller') ||
        g.contains('horror') ||
        g.contains('suspense')) {
      psych += 0.5;
    }
    if (g.contains('action') ||
        g.contains('mecha') ||
        g.contains('sports') ||
        g.contains('martial')) {
      action += 0.5;
    }
    if (g.contains('drama') || g.contains('romance') || g.contains('music')) {
      emotion += 0.5;
    }
    if (g.contains('fantasy') ||
        g.contains('sci-fi') ||
        g.contains('adventure') ||
        g.contains('supernatural') ||
        g.contains('mahou')) {
      lore += 0.5;
    }
    if (g.contains('comedy') || g.contains('slice of life')) {
      wholesome += 0.5;
    }
  }

  if (anime.seasonYear != null) {
    if (anime.seasonYear! < 2012) {
      classic += 0.85;
    } else if (anime.seasonYear! < 2018) {
      classic += 0.40;
    } else {
      classic += 0.10;
    }
  }

  return [
    psych.clamp(0.0, 1.0),
    action.clamp(0.0, 1.0),
    emotion.clamp(0.0, 1.0),
    lore.clamp(0.0, 1.0),
    wholesome.clamp(0.0, 1.0),
    classic.clamp(0.0, 1.0),
  ];
}

(String, String) _archetypeForIndex(int idx) {
  return switch (idx) {
    0 => (
        'Mind-Game Strategist',
        'Drawn to tense mysteries, high-stakes psychological duels, and intricate plotting.',
      ),
    1 => (
        'Adrenaline Vanguard',
        'Thrives on kinetic choreography, high-intensity battles, and bold momentum.',
      ),
    2 => (
        'Story & Heart Connoisseur',
        'Values character bonds, emotional resonance, and unforgettable dramatic arcs.',
      ),
    3 => (
        'Lore Architect',
        'Captivated by expansive fantasy worlds, deep sci-fi systems, and grand journeys.',
      ),
    4 => (
        'Wholesome Curator',
        'Finds joy in warm comedy, cozy slice-of-life comfort, and restorative pacing.',
      ),
    _ => (
        'Timeless Classicist',
        'Appreciates influential classics and golden-era craftsmanship across decades.',
      ),
  };
}

final tasteDnaRevisionProvider = StateProvider<int>((ref) => 0);

List<({AnimeModel anime, int? userScore})> _collectCachedRatedAnime(
  Box cacheBox,
  Set<int> excludeIds,
) {
  final out = <({AnimeModel anime, int? userScore})>[];
  try {
    for (final key in cacheBox.keys) {
      if (key is! String || !key.startsWith('anitrack_rating_')) continue;
      final idStr = key.substring('anitrack_rating_'.length);
      final animeId = int.tryParse(idStr);
      if (animeId == null || excludeIds.contains(animeId)) continue;

      final rawRating = cacheBox.get(key);
      if (rawRating is! String) continue;
      final rawRatingDecoded = jsonDecode(rawRating);
      if (rawRatingDecoded is! Map<String, dynamic>) continue;
      final ratingJson = rawRatingDecoded['data'] is Map<String, dynamic>
          ? rawRatingDecoded['data'] as Map<String, dynamic>
          : rawRatingDecoded;
      final userRating = (ratingJson['user_rating'] as num?)?.toInt();
      if (userRating == null || userRating <= 0) continue;

      final rawDetail = cacheBox.get('detail_$animeId');
      if (rawDetail is String) {
        final rawDetailDecoded = jsonDecode(rawDetail);
        if (rawDetailDecoded is Map<String, dynamic>) {
          final detailJson = rawDetailDecoded['data'] is Map<String, dynamic>
              ? rawDetailDecoded['data'] as Map<String, dynamic>
              : rawDetailDecoded;
          out.add((anime: AnimeModel.fromJson(detailJson), userScore: userRating));
        }
      }
    }
  } catch (_) {}
  return out;
}

final tasteDnaProvider = Provider<TasteDnaProfile>((ref) {
  ref.watch(tasteDnaRevisionProvider);
  final watchlistState = ref.watch(watchlistProvider);
  final seedAxes = ref.watch(tasteCalibrationSeedsProvider);
  final cacheBox = ref.watch(animeCacheBoxProvider);
  UserBehaviorInsightsModel? behaviorInsights;
  try {
    behaviorInsights = ref.watch(myBehaviorInsightsProvider).valueOrNull;
  } catch (_) {}

  final List<WatchlistEntryModel> entries = switch (watchlistState) {
    WatchlistLoaded(:final data) => data.items,
    WatchlistLoading(:final cachedData) => cachedData?.items ?? [],
    WatchlistError(:final cachedData) => cachedData?.items ?? [],
    _ => [],
  };

  final entryIds = entries.map((e) => e.animeId).toSet();
  final ratedExtras = _collectCachedRatedAnime(cacheBox, entryIds);
  final totalRealCount = entries.length + ratedExtras.length;

  // Real Watchlist + Rated Anime Calibration
  if (totalRealCount > 0) {
    final totals = List<double>.filled(6, 0.0);
    double weightSum = 0.0;
    final Map<String, double> genreWeights = {};

    for (final entry in entries) {
      final anime = entry.anime;
      double w = switch (entry.status.toUpperCase()) {
        'COMPLETED' => 1.5,
        'WATCHING' => 1.25,
        'REWATCHING' => 1.65,
        'DROPPED' => 0.2,
        _ => 0.8,
      };
      if (entry.progress > 0 && (anime.episodes ?? 0) > 0) {
        final completionRatio = (entry.progress / anime.episodes!).clamp(0.1, 1.0);
        w *= (0.75 + 0.35 * completionRatio);
      }
      if (entry.score != null && entry.score! > 0) {
        w *= (0.5 + (entry.score! / 10.0));
      }

      final vec = _vectorForAnime(anime);
      for (var i = 0; i < 6; i++) {
        totals[i] += vec[i] * w;
      }
      for (final g in anime.genres) {
        genreWeights[g] = (genreWeights[g] ?? 0) + w;
      }
      weightSum += w;
    }

    for (final rated in ratedExtras) {
      final w = 0.7 + ((rated.userScore ?? 7) / 10.0);
      final vec = _vectorForAnime(rated.anime);
      for (var i = 0; i < 6; i++) {
        totals[i] += vec[i] * w;
      }
      for (final g in rated.anime.genres) {
        genreWeights[g] = (genreWeights[g] ?? 0) + w;
      }
      weightSum += w;
    }

    if (weightSum <= 0) weightSum = 1.0;

    final normalized = totals.map((t) => t / weightSum).toList();
    if (behaviorInsights != null && behaviorInsights.totalEvents > 0) {
      for (var i = 0; i < 6; i++) {
        final learnedVal = behaviorInsights.axisScores[kTasteAxisLabels[i]] ?? 0.0;
        normalized[i] = (normalized[i] * 0.78) + (learnedVal * 0.22);
      }
    }
    final maxVal = normalized.reduce(math.max);
    final scale = maxVal > 0 ? (0.94 / maxVal) : 1.0;
    final scaled = normalized.map((v) => (v * scale).clamp(0.06, 0.98)).toList();

    final axes = List.generate(
      6,
      (i) => TasteAxisScore(label: kTasteAxisLabels[i], value: scaled[i]),
    );

    var dominantIdx = 0;
    for (var i = 1; i < 6; i++) {
      if (scaled[i] > scaled[dominantIdx]) dominantIdx = i;
    }
    final (archetypeTitle, archetypeDesc) = _archetypeForIndex(dominantIdx);

    final sortedGenres = genreWeights.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return TasteDnaProfile(
      axes: axes,
      archetypeTitle: archetypeTitle,
      archetypeDescription: archetypeDesc,
      calibrationLabel:
          'Calibrated from $totalRealCount ${totalRealCount == 1 ? 'title' : 'titles'}',
      analyzedEntries: totalRealCount,
      topGenres: sortedGenres.take(4).map((e) => e.key).toList(),
    );
  }

  // Implicit behavioral learning calibration when watchlist is empty
  if (behaviorInsights != null &&
      behaviorInsights.totalEvents > 0 &&
      behaviorInsights.axisScores.values.any((v) => v > 0)) {
    final values = List<double>.generate(6, (i) {
      final raw = behaviorInsights!.axisScores[kTasteAxisLabels[i]] ?? 0.08;
      return raw.clamp(0.08, 0.96);
    });
    var dominantIdx = 0;
    for (var i = 1; i < 6; i++) {
      if (values[i] > values[dominantIdx]) dominantIdx = i;
    }
    final (archetypeTitle, archetypeDesc) = _archetypeForIndex(dominantIdx);
    return TasteDnaProfile(
      axes: List.generate(
        6,
        (i) => TasteAxisScore(label: kTasteAxisLabels[i], value: values[i]),
      ),
      archetypeTitle: archetypeTitle,
      archetypeDescription: archetypeDesc,
      calibrationLabel: 'Learned from ${behaviorInsights.totalEvents} behavior signals',
      analyzedEntries: behaviorInsights.totalEvents,
      topGenres: behaviorInsights.topGenres.take(4).map((e) => e.name).toList(),
    );
  }

  // User-chosen seed calibration (when watchlist/ratings are still empty)
  if (seedAxes.isNotEmpty) {
    final values = List<double>.generate(6, (i) {
      final label = kTasteAxisLabels[i];
      if (seedAxes.contains(label)) {
        final rankBoost = 0.92 - (seedAxes.indexOf(label) * 0.10);
        return rankBoost.clamp(0.55, 0.95);
      }
      return 0.16;
    });

    final primaryIdx = kTasteAxisLabels.indexOf(seedAxes.first).clamp(0, 5);
    final (archetypeTitle, archetypeDesc) = _archetypeForIndex(primaryIdx);

    return TasteDnaProfile(
      axes: List.generate(
        6,
        (i) => TasteAxisScore(label: kTasteAxisLabels[i], value: values[i]),
      ),
      archetypeTitle: archetypeTitle,
      archetypeDescription: archetypeDesc,
      calibrationLabel:
          'Seeded from ${seedAxes.length} taste ${seedAxes.length == 1 ? 'pillar' : 'pillars'}',
      analyzedEntries: seedAxes.length,
      topGenres: seedAxes,
      isUsingSeedCalibration: true,
    );
  }

  // True uncalibrated empty state (no fake percentages!)
  return TasteDnaProfile(
    axes: kTasteAxisLabels
        .map((label) => TasteAxisScore(label: label, value: 0.0))
        .toList(),
    archetypeTitle: 'Not Calibrated Yet',
    archetypeDescription:
        'Add anime to your watchlist, submit 10-star ratings, or pick up to 3 preferred pillars below to build your real Taste DNA.',
    calibrationLabel: '0 tracked titles or ratings yet',
    analyzedEntries: 0,
    topGenres: const [],
    isUncalibrated: true,
  );
});
