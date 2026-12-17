import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';

typedef TierListQueryParams = ({String scope, String sort, String query});

final filteredTierListsProvider =
    FutureProvider.family<List<CommunityTierListModel>, TierListQueryParams>(
  (ref, params) async {
    final dio = ref.watch(dioProvider);
    final res = await dio.get(
      '/community/tier-lists',
      queryParameters: {
        'scope': params.scope,
        if (params.scope == 'community') 'sort': params.sort,
        if (params.query.trim().isNotEmpty) 'q': params.query.trim(),
      },
    );
    final list = res.data as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(CommunityTierListModel.fromJson)
        .toList();
  },
);

final communityTierListsProvider =
    FutureProvider<List<CommunityTierListModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists', queryParameters: {'scope': 'community'});
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) => CommunityTierListModel.fromJson(e as Map<String, dynamic>)).toList();
});

final myTierListsProvider =
    FutureProvider<List<CommunityTierListModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists', queryParameters: {'scope': 'mine'});
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) => CommunityTierListModel.fromJson(e as Map<String, dynamic>)).toList();
});

final bookmarkedTierListsProvider =
    FutureProvider<List<CommunityTierListModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists', queryParameters: {'scope': 'bookmarked'});
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) => CommunityTierListModel.fromJson(e as Map<String, dynamic>)).toList();
});

final tierListCommentsProvider =
    FutureProvider.autoDispose.family<List<TierListCommentModel>, String>((ref, tierListId) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists/$tierListId/comments');
  final list = res.data as List<dynamic>? ?? const [];
  return list.whereType<Map<String, dynamic>>().map(TierListCommentModel.fromJson).toList();
});

class TierListActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;
  String? _lastErrorMessage;

  TierListActionsNotifier(this._ref) : super(const AsyncValue.data(null));

  String? get lastErrorMessage => _lastErrorMessage;

  void _invalidateLists() {
    _ref.invalidate(filteredTierListsProvider);
    _ref.invalidate(communityTierListsProvider);
    _ref.invalidate(myTierListsProvider);
    _ref.invalidate(bookmarkedTierListsProvider);
  }

  Future<CommunityTierListModel?> saveTierList({
    String? existingId,
    required String title,
    String? description,
    required String visibility,
    required List<TierRowModel> rows,
  }) async {
    _lastErrorMessage = null;
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      final payloadRows = rows.map((r) => {
        'tier': r.tier,
        'anime_ids': r.animes.map((a) => a.id).toList(),
      }).toList();

      final payload = {
        'title': title,
        'description': description,
        'visibility': visibility,
        'rows': payloadRows,
      };

      final res = existingId != null && existingId.isNotEmpty
          ? await dio.put('/community/tier-lists/$existingId', data: payload)
          : await dio.post('/community/tier-lists', data: payload);

      final saved = CommunityTierListModel.fromJson(res.data as Map<String, dynamic>);
      state = const AsyncValue.data(null);
      _invalidateLists();
      return saved;
    } on DioException catch (e, st) {
      _lastErrorMessage = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to save tier list.';
      state = AsyncValue.error(e, st);
      return null;
    } catch (e, st) {
      _lastErrorMessage = 'Failed to save tier list.';
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<bool> publishTierList({
    required String title,
    String? description,
    required List<TierRowModel> rows,
  }) async {
    final saved = await saveTierList(
      title: title,
      description: description,
      visibility: 'public',
      rows: rows,
    );
    return saved != null;
  }

  Future<bool> deleteTierList(String id) async {
    _lastErrorMessage = null;
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete('/community/tier-lists/$id');
      state = const AsyncValue.data(null);
      _invalidateLists();
      return true;
    } on DioException catch (e, st) {
      _lastErrorMessage = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to delete tier list.';
      state = AsyncValue.error(e, st);
      return false;
    } catch (e, st) {
      _lastErrorMessage = 'Failed to delete tier list.';
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<({int likesCount, int bookmarksCount, bool viewerLiked, bool viewerBookmarked})?>
      toggleInteraction(
    String tierListId, {
    required String kind,
  }) async {
    _lastErrorMessage = null;
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.post(
        '/community/tier-lists/$tierListId/interact',
        data: {'kind': kind},
      );
      final data = res.data as Map<String, dynamic>;
      _invalidateLists();
      return (
        likesCount: (data['likes_count'] as num?)?.toInt() ?? 0,
        bookmarksCount: (data['bookmarks_count'] as num?)?.toInt() ?? 0,
        viewerLiked: data['viewer_liked'] as bool? ?? false,
        viewerBookmarked: data['viewer_bookmarked'] as bool? ?? false,
      );
    } on DioException catch (e) {
      _lastErrorMessage = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to update tier list reaction.';
      return null;
    } catch (_) {
      _lastErrorMessage = 'Failed to update tier list reaction.';
      return null;
    }
  }

  Future<TierListCommentModel?> addComment(String tierListId, String body) async {
    _lastErrorMessage = null;
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.post(
        '/community/tier-lists/$tierListId/comments',
        data: {'body': body},
      );
      final item = TierListCommentModel.fromJson(res.data as Map<String, dynamic>);
      _ref.invalidate(tierListCommentsProvider(tierListId));
      _invalidateLists();
      return item;
    } on DioException catch (e) {
      _lastErrorMessage = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to post comment.';
      return null;
    } catch (_) {
      _lastErrorMessage = 'Failed to post comment.';
      return null;
    }
  }

  Future<CommunityTierListModel?> remixTierList(
    String tierListId, {
    String? title,
    String visibility = 'private',
  }) async {
    _lastErrorMessage = null;
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.post(
        '/community/tier-lists/$tierListId/remix',
        data: {
          if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
          'visibility': visibility,
        },
      );
      final remixed = CommunityTierListModel.fromJson(res.data as Map<String, dynamic>);
      _invalidateLists();
      return remixed;
    } on DioException catch (e) {
      _lastErrorMessage = AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to remix tier list.';
      return null;
    } catch (_) {
      _lastErrorMessage = 'Failed to remix tier list.';
      return null;
    }
  }
}

final tierListActionsProvider =
    StateNotifierProvider<TierListActionsNotifier, AsyncValue<void>>((ref) {
  return TierListActionsNotifier(ref);
});
