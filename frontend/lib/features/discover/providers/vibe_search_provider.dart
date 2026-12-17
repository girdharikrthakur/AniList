import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/discover/models/vibe_search_model.dart';

final vibeSearchProvider = StateNotifierProvider<VibeSearchNotifier, AsyncValue<VibeSearchResponseModel?>>((ref) {
  final dio = ref.watch(dioProvider);
  return VibeSearchNotifier(ref, dio);
});

class VibeSearchNotifier extends StateNotifier<AsyncValue<VibeSearchResponseModel?>> {
  final Ref _ref;
  final Dio _dio;

  VibeSearchNotifier(this._ref, this._dio) : super(const AsyncValue.data(null));

  Future<void> searchVibe({
    required String prompt,
    List<String> moodTags = const [],
    double intensity = 0.5,
  }) async {
    state = const AsyncValue.loading();
    try {
      final filter18Plus = _ref.read(userPreferencesProvider).filter18Plus;
      final res = await _dio.post(
        '/search/vibe',
        data: {
          'vibe': prompt,
          'mood_tags': moodTags,
          'intensity': intensity,
          'limit': 15,
          'filter_18_plus': filter18Plus,
        },
      );
      final model = VibeSearchResponseModel.fromJson(res.data as Map<String, dynamic>);
      final filtered = filter18Plus
          ? VibeSearchResponseModel(
              interpretedVibe: model.interpretedVibe,
              dominantGenres: model.dominantGenres,
              matchedTags: model.matchedTags,
              results: model.results.where((r) => !r.anime.is18Plus).toList(),
            )
          : model;
      state = AsyncValue.data(filtered);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  void clear() {
    state = const AsyncValue.data(null);
  }
}
