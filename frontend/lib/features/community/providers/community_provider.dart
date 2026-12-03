import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';

typedef FeedQueryParams = ({
  String postType,
  String sort,
  String tag,
  String query,
  bool drafts,
  int page,
});

final feedPostsProvider = FutureProvider.family<FeedPostPaginationModel, FeedQueryParams>(
  (ref, params) async {
    final dio = ref.watch(dioProvider);
    final cache = ref.watch(dataCacheServiceProvider);
    final viewerId = ref.watch(currentUserProvider.select((u) => u?.id ?? 0));

    Future<Map<String, dynamic>> fetchRemote() async {
      final res = await dio.get(
        '/community/posts',
        queryParameters: {
          'post_type': params.postType,
          'sort': params.sort,
          if (params.tag.isNotEmpty && params.tag != 'All') 'tag': params.tag,
          if (params.query.trim().isNotEmpty) 'q': params.query.trim(),
          if (params.drafts) 'drafts': true,
          'page': params.page,
          'per_page': 20,
        },
      );
      return res.data as Map<String, dynamic>;
    }

    if (params.drafts) {
      return FeedPostPaginationModel.fromJson(await fetchRemote());
    }

    final key =
        'feed_u${viewerId}_${params.postType}_${params.sort}_${params.tag}_${params.query.trim().toLowerCase()}_p${params.page}';
    return cache.fetchWithTimestampCache<FeedPostPaginationModel>(
      domain: CacheDomain.community,
      key: key,
      networkFetch: fetchRemote,
      parser: (raw) =>
          FeedPostPaginationModel.fromJson(raw as Map<String, dynamic>),
    );
  },
);

final postDetailProvider = FutureProvider.autoDispose.family<PostDetailModel, int>(
  (ref, postId) async {
    final dio = ref.watch(dioProvider);
    final cache = ref.watch(dataCacheServiceProvider);
    final viewerId = ref.watch(currentUserProvider.select((u) => u?.id ?? 0));

    return cache.fetchWithTimestampCache<PostDetailModel>(
      domain: CacheDomain.community,
      key: 'post_detail_u${viewerId}_$postId',
      networkFetch: () async {
        final res = await dio.get('/community/posts/$postId');
        return res.data as Map<String, dynamic>;
      },
      parser: (raw) => PostDetailModel.fromJson(raw as Map<String, dynamic>),
    );
  },
);

class CommunityActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Dio _dio;
  final Ref _ref;

  CommunityActionsNotifier(this._dio, this._ref) : super(const AsyncValue.data(null));

  Future<void> _syncAndInvalidate([int? postId]) async {
    final cache = _ref.read(dataCacheServiceProvider);
    await cache.clearDomain(CacheDomain.community);
    await cache.syncAfterLocalMutation(_dio);
    _ref.invalidate(feedPostsProvider);
    if (postId != null) {
      _ref.invalidate(postDetailProvider(postId));
    }
  }

  /// Forces a clean network refresh across Feed and Social lists.
  Future<void> forceRefreshFeed() async {
    await _syncAndInvalidate();
  }

  Future<PostDetailModel?> createPost(Map<String, dynamic> payload) async {
    state = const AsyncValue.loading();
    try {
      final res = await _dio.post('/community/posts', data: payload);
      state = const AsyncValue.data(null);
      await _syncAndInvalidate();
      return PostDetailModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<PostDetailModel?> updatePost(int postId, Map<String, dynamic> payload) async {
    state = const AsyncValue.loading();
    try {
      final res = await _dio.patch('/community/posts/$postId', data: payload);
      state = const AsyncValue.data(null);
      await _syncAndInvalidate(postId);
      return PostDetailModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<bool> deletePost(int postId) async {
    try {
      await _dio.delete('/community/posts/$postId');
      await _ref
          .read(dataCacheServiceProvider)
          .deleteKey(CacheDomain.community, 'post_detail_$postId');
      await _syncAndInvalidate(postId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> toggleInteraction(
    int postId, {
    required String kind,
    String reactionType = 'heart',
  }) async {
    try {
      final res = await _dio.post(
        '/community/posts/$postId/interact',
        data: {'kind': kind, 'reaction_type': reactionType},
      );
      await _syncAndInvalidate(postId);
      return res.data as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<PostCommentModel?> addComment(
    int postId, {
    required String body,
    int? parentId,
  }) async {
    try {
      final res = await _dio.post(
        '/community/posts/$postId/comments',
        data: {'body': body, 'parent_id': ?parentId},
      );
      await _syncAndInvalidate(postId);
      return PostCommentModel.fromJson(res.data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<bool> deleteComment(int postId, int commentId) async {
    try {
      await _dio.delete('/community/comments/$commentId');
      await _syncAndInvalidate(postId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool?> toggleFollow(int userId, [int? postId]) async {
    try {
      final res = await _dio.post('/community/users/$userId/follow');
      await _syncAndInvalidate(postId);
      return (res.data as Map<String, dynamic>)['following'] as bool?;
    } catch (_) {
      return null;
    }
  }

  Future<String?> uploadImage(Uint8List bytes, String filename) async {
    try {
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post('/uploads/images', data: formData);
      return (res.data as Map<String, dynamic>)['url'] as String?;
    } catch (_) {
      return null;
    }
  }
}

final communityActionsProvider =
    StateNotifierProvider<CommunityActionsNotifier, AsyncValue<void>>(
  (ref) => CommunityActionsNotifier(ref.watch(dioProvider), ref),
);
