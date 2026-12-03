import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/anime_detail/models/anitrack_rating_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';

class AniTrackRatingState {
  final AniTrackRatingModel rating;
  final bool isLoading;
  final String? error;

  const AniTrackRatingState({
    required this.rating,
    this.isLoading = false,
    this.error,
  });

  AniTrackRatingState copyWith({
    AniTrackRatingModel? rating,
    bool? isLoading,
    String? error,
  }) {
    return AniTrackRatingState(
      rating: rating ?? this.rating,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AniTrackRatingNotifier extends StateNotifier<AniTrackRatingState> {
  final int animeId;
  final Dio dio;
  final Ref ref;

  AniTrackRatingNotifier({
    required this.animeId,
    required this.dio,
    required this.ref,
  }) : super(AniTrackRatingState(
          rating: AniTrackRatingModel(animeId: animeId),
        )) {
    loadRating();
  }

  String get _cacheKey => 'anitrack_rating_$animeId';

  Future<void> loadRating() async {
    final cache = ref.read(dataCacheServiceProvider);
    final rating = await cache.fetchWithTimestampCache<AniTrackRatingModel>(
      domain: CacheDomain.user,
      key: _cacheKey,
      networkFetch: () async {
        final res = await dio.get('/anime/$animeId/anitrack-rating');
        return res.data as Map<String, dynamic>;
      },
      parser: (raw) =>
          AniTrackRatingModel.fromJson(raw as Map<String, dynamic>),
      offlineFallback: () => state.rating,
    );
    if (!mounted) return;
    state = state.copyWith(rating: rating, isLoading: false);
  }

  Future<bool> rateAnime(int score) async {
    final authState = ref.read(authStateProvider);
    if (authState is! Authenticated) {
      return false;
    }

    state = state.copyWith(isLoading: true, error: null);

    final prevRating = state.rating;
    final int prevUserScore = prevRating.userRating ?? 0;
    final int prevCount = prevRating.totalRatings;
    final double currentAvg = prevRating.anitrackRating ?? score.toDouble();

    final int newCount = prevUserScore > 0 ? prevCount : prevCount + 1;
    final double newTotalSum = (currentAvg * prevCount) - prevUserScore + score;
    final double newAvg = double.parse(
        (newTotalSum / (newCount > 0 ? newCount : 1)).toStringAsFixed(1));

    state = state.copyWith(
      rating: prevRating.copyWith(
        anitrackRating: newAvg,
        totalRatings: newCount,
        userRating: score,
      ),
    );

    try {
      final res = await dio.post(
        '/anime/$animeId/anitrack-rating',
        data: {'rating': score},
      );
      if (res.statusCode == 200 && res.data != null) {
        final updated =
            AniTrackRatingModel.fromJson(res.data as Map<String, dynamic>);
        state = state.copyWith(rating: updated, isLoading: false);
        ref.read(analyticsServiceProvider).trackRating(animeId: animeId, score: score);
        final cache = ref.read(dataCacheServiceProvider);
        await cache.syncAfterLocalMutation(dio);
        await cache.writeEnvelope(CacheDomain.user, _cacheKey, updated.toJson());
        return true;
      }
    } catch (e) {
      state = state.copyWith(
        rating: prevRating,
        isLoading: false,
        error: 'Failed to submit rating. Please check your connection.',
      );
      return false;
    }
    return true;
  }

  Future<bool> removeRating() async {
    final authState = ref.read(authStateProvider);
    if (authState is! Authenticated) return false;

    state = state.copyWith(isLoading: true);
    final prevRating = state.rating;

    try {
      final res = await dio.delete('/anime/$animeId/anitrack-rating');
      if (res.statusCode == 200 && res.data != null) {
        final updated =
            AniTrackRatingModel.fromJson(res.data as Map<String, dynamic>);
        state = state.copyWith(rating: updated, isLoading: false);
        final cache = ref.read(dataCacheServiceProvider);
        await cache.syncAfterLocalMutation(dio);
        await cache.writeEnvelope(CacheDomain.user, _cacheKey, updated.toJson());
        return true;
      }
    } catch (_) {
      state = state.copyWith(rating: prevRating, isLoading: false);
    }
    return false;
  }
}

final anitrackRatingProvider = StateNotifierProvider.autoDispose.family<
    AniTrackRatingNotifier, AniTrackRatingState, int>(
  (ref, animeId) {
    final dio = ref.watch(dioProvider);
    return AniTrackRatingNotifier(
      animeId: animeId,
      dio: dio,
      ref: ref,
    );
  },
);
