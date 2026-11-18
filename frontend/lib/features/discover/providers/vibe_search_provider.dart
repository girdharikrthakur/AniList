import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/discover/models/vibe_search_model.dart';

final vibeSearchProvider = StateNotifierProvider<VibeSearchNotifier, AsyncValue<VibeSearchResponseModel?>>((ref) {
  final dio = ref.watch(dioProvider);
  return VibeSearchNotifier(dio);
});

class VibeSearchNotifier extends StateNotifier<AsyncValue<VibeSearchResponseModel?>> {
  final Dio _dio;

  VibeSearchNotifier(this._dio) : super(const AsyncValue.data(null));

  Future<void> searchVibe({
    required String prompt,
    List<String> moodTags = const [],
    double intensity = 0.5,
  }) async {
    state = const AsyncValue.loading();
    try {
      final res = await _dio.post(
        '/search/vibe',
        data: {
          'vibe': prompt,
          'mood_tags': moodTags,
          'intensity': intensity,
          'limit': 15,
        },
      );
      final model = VibeSearchResponseModel.fromJson(res.data as Map<String, dynamic>);
      state = AsyncValue.data(model);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  void clear() {
    state = const AsyncValue.data(null);
  }
}
