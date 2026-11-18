import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/tournament_model.dart';

final seasonalTournamentProvider =
    FutureProvider<SeasonalTournamentModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tournaments/current');
  return SeasonalTournamentModel.fromJson(res.data as Map<String, dynamic>);
});

class TournamentActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  TournamentActionsNotifier(this._ref) : super(const AsyncValue.data(null));

  Future<bool> castVote({
    required String matchupId,
    required int animeId,
  }) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.post(
        '/community/tournaments/matchups/vote',
        data: {
          'matchup_id': matchupId,
          'anime_id': animeId,
        },
      );
      state = const AsyncValue.data(null);
      _ref.invalidate(seasonalTournamentProvider);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final tournamentActionsProvider =
    StateNotifierProvider<TournamentActionsNotifier, AsyncValue<void>>((ref) {
  return TournamentActionsNotifier(ref);
});
