import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/goblin_conspiracy/models/goblin_conspiracy_models.dart';

final goblinConspiracyProvider =
    FutureProvider.autoDispose<GoblinConspiracyPublicData>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/goblin/conspiracy');
  final data = res.data;
  if (data == null) return const GoblinConspiracyPublicData();
  return GoblinConspiracyPublicData.fromJson(data);
});

class GoblinConspiracyActions {
  final Dio _dio;
  final Ref _ref;

  GoblinConspiracyActions(this._dio, this._ref);

  Future<({bool ok, bool isNewBest, int bestScore, String? error})> submitScore({
    required int caseId,
    required int score,
    required int elapsedSeconds,
    required int maxCombo,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/goblin/conspiracy/cases/$caseId/score',
        data: {
          'score': score.clamp(0, 100000),
          'elapsed_seconds': elapsedSeconds.clamp(0, 3600),
          'max_combo': maxCombo.clamp(0, 100),
        },
      );
      final body = res.data ?? const {};
      _ref.invalidate(goblinConspiracyProvider);
      return (
        ok: true,
        isNewBest: body['is_new_best'] == true,
        bestScore: (body['best_score'] as num?)?.toInt() ?? score,
        error: null,
      );
    } on DioException catch (e) {
      final detail = e.response?.data is Map ? e.response?.data['detail'] : null;
      return (
        ok: false,
        isNewBest: false,
        bestScore: score,
        error: detail?.toString() ?? 'Could not save score.',
      );
    } catch (_) {
      return (ok: false, isNewBest: false, bestScore: score, error: 'Could not save score.');
    }
  }

  Future<({int? credible, int? tinfoil, String? viewerVote, String? error})> voteStory({
    required int storyId,
    required String voteType,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/goblin/conspiracy/stories/$storyId/vote',
        data: {'vote_type': voteType},
      );
      final body = res.data ?? const {};
      _ref.invalidate(goblinConspiracyProvider);
      return (
        credible: (body['credible_votes'] as num?)?.toInt(),
        tinfoil: (body['tinfoil_votes'] as num?)?.toInt(),
        viewerVote: body['viewer_vote'] as String?,
        error: null,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        return (
          credible: null,
          tinfoil: null,
          viewerVote: null,
          error: 'Sign in to vote on intercepted memos.',
        );
      }
      final detail = e.response?.data is Map ? e.response?.data['detail'] : null;
      return (
        credible: null,
        tinfoil: null,
        viewerVote: null,
        error: detail?.toString() ?? 'Could not submit vote.',
      );
    } catch (_) {
      return (
        credible: null,
        tinfoil: null,
        viewerVote: null,
        error: 'Could not submit vote.',
      );
    }
  }
}

final goblinConspiracyActionsProvider = Provider<GoblinConspiracyActions>((ref) {
  return GoblinConspiracyActions(ref.watch(dioProvider), ref);
});
