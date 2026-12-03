import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/anime_detail/models/episode_note_model.dart';
import 'package:anitrack/features/anime_detail/models/journey_receipt_model.dart';

final animeEpisodeNotesProvider =
    FutureProvider.autoDispose.family<List<EpisodeNoteModel>, int>((ref, animeId) async {
  final isAuth = ref.watch(isAuthenticatedProvider);
  if (!isAuth) return const <EpisodeNoteModel>[];
  try {
    final dio = ref.watch(dioProvider);
    final res = await dio.get('/anime/$animeId/episodes/notes');
    final list = res.data as List<dynamic>;
    return list.map((e) => EpisodeNoteModel.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return const <EpisodeNoteModel>[];
  }
});

final animeJourneyReceiptProvider =
    FutureProvider.family<AnimeJourneyReceiptModel, int>((ref, animeId) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/anime/$animeId/journey-receipt');
  return AnimeJourneyReceiptModel.fromJson(res.data as Map<String, dynamic>);
});

class EpisodeNotesNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  EpisodeNotesNotifier(this._ref) : super(const AsyncValue.data(null));

  Future<bool> saveNote({
    required int animeId,
    required int episodeNumber,
    required String noteText,
    double? rating,
    bool isSpoiler = false,
  }) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.put(
        '/anime/$animeId/episodes/$episodeNumber/note',
        data: {
          'note_text': noteText,
          'rating': rating,
          'is_spoiler': isSpoiler,
        },
      );
      state = const AsyncValue.data(null);
      _ref.invalidate(animeEpisodeNotesProvider(animeId));
      _ref.invalidate(animeJourneyReceiptProvider(animeId));
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> rateEpisode({
    required int animeId,
    required int episodeNumber,
    required double rating,
  }) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.put(
        '/anime/$animeId/episodes/$episodeNumber/rating',
        data: {'rating': rating},
      );
      state = const AsyncValue.data(null);
      _ref.invalidate(animeEpisodeNotesProvider(animeId));
      _ref.invalidate(animeJourneyReceiptProvider(animeId));
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> deleteNote({
    required int animeId,
    required int episodeNumber,
  }) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete('/anime/$animeId/episodes/$episodeNumber/note');
      state = const AsyncValue.data(null);
      _ref.invalidate(animeEpisodeNotesProvider(animeId));
      _ref.invalidate(animeJourneyReceiptProvider(animeId));
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final episodeNotesActionsProvider =
    StateNotifierProvider<EpisodeNotesNotifier, AsyncValue<void>>((ref) {
  return EpisodeNotesNotifier(ref);
});
