import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/community/models/tournament_model.dart';

final communityTournamentsProvider =
    FutureProvider<List<SeasonalTournamentModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tournaments');
  final list = res.data as List<dynamic>? ?? const [];
  return list
      .map((e) => SeasonalTournamentModel.fromJson(e as Map<String, dynamic>))
      .toList();
});

final seasonalTournamentProvider =
    FutureProvider<SeasonalTournamentModel>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tournaments/current');
  return SeasonalTournamentModel.fromJson(res.data as Map<String, dynamic>);
});

final seasonalTournamentByIdProvider =
    FutureProvider.family<SeasonalTournamentModel, String?>((ref, tournamentId) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/community/tournaments/current',
    queryParameters: {
      if (tournamentId != null && tournamentId.isNotEmpty) 'tournament_id': tournamentId,
    },
  );
  return SeasonalTournamentModel.fromJson(res.data as Map<String, dynamic>);
});

class TournamentActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;
  String? lastError;

  TournamentActionsNotifier(this._ref) : super(const AsyncValue.data(null));

  void _invalidateAll() {
    _ref.invalidate(seasonalTournamentProvider);
    _ref.invalidate(seasonalTournamentByIdProvider);
    _ref.invalidate(communityTournamentsProvider);
    _ref.invalidate(adminTournamentsProvider);
  }

  Future<bool> castVote({
    required String matchupId,
    required int animeId,
    String? tournamentId,
  }) async {
    state = const AsyncValue.loading();
    lastError = null;
    try {
      final dio = _ref.read(dioProvider);
      await dio.post(
        '/community/tournaments/matchups/vote',
        data: {
          'matchup_id': matchupId,
          'anime_id': animeId,
          if (tournamentId != null && tournamentId.isNotEmpty) 'tournament_id': tournamentId,
        },
      );
      state = const AsyncValue.data(null);
      _invalidateAll();
      return true;
    } catch (e, st) {
      lastError = e is DioException
          ? AppErrorFormatter.extractDetailMessage(e.response?.data)
          : null;
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<SeasonalTournamentModel?> createTournament({
    required String title,
    required String season,
    required int year,
    required String status,
    required List<int> animeIds,
  }) async {
    state = const AsyncValue.loading();
    lastError = null;
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.post(
        '/community/tournaments',
        data: {
          'title': title,
          'season': season,
          'year': year,
          'status': status,
          'anime_ids': animeIds,
        },
      );
      final created = SeasonalTournamentModel.fromJson(res.data as Map<String, dynamic>);
      state = const AsyncValue.data(null);
      _invalidateAll();
      return created;
    } catch (e, st) {
      lastError = e is DioException
          ? AppErrorFormatter.extractDetailMessage(e.response?.data)
          : 'Failed to start tournament';
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<SeasonalTournamentModel?> updateTournament(
    String tournamentId, {
    required String title,
    required String season,
    required int year,
    required String status,
    required List<int> animeIds,
  }) async {
    state = const AsyncValue.loading();
    lastError = null;
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.patch(
        '/community/tournaments/$tournamentId',
        data: {
          'title': title,
          'season': season,
          'year': year,
          'status': status,
          'anime_ids': animeIds,
        },
      );
      final updated = SeasonalTournamentModel.fromJson(res.data as Map<String, dynamic>);
      state = const AsyncValue.data(null);
      _invalidateAll();
      return updated;
    } catch (e, st) {
      lastError = e is DioException
          ? AppErrorFormatter.extractDetailMessage(e.response?.data)
          : 'Failed to update tournament';
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<SeasonalTournamentModel?> resetVotes(String tournamentId) async {
    state = const AsyncValue.loading();
    lastError = null;
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.post('/community/tournaments/$tournamentId/reset-votes');
      final updated = SeasonalTournamentModel.fromJson(res.data as Map<String, dynamic>);
      state = const AsyncValue.data(null);
      _invalidateAll();
      return updated;
    } catch (e, st) {
      lastError = e is DioException
          ? AppErrorFormatter.extractDetailMessage(e.response?.data)
          : 'Failed to reset votes';
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<bool> deleteTournament(String tournamentId) async {
    state = const AsyncValue.loading();
    lastError = null;
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete('/community/tournaments/$tournamentId');
      state = const AsyncValue.data(null);
      _invalidateAll();
      return true;
    } catch (e, st) {
      lastError = e is DioException
          ? AppErrorFormatter.extractDetailMessage(e.response?.data)
          : 'Failed to delete tournament';
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final tournamentActionsProvider =
    StateNotifierProvider<TournamentActionsNotifier, AsyncValue<void>>((ref) {
  return TournamentActionsNotifier(ref);
});
