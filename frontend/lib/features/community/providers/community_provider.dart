import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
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

typedef HashtagFeedQueryParams = ({
  String postType,
  String sort,
  String tag,
  String query,
  String hashtag,
  int page,
});

Future<FeedPostPaginationModel> _fetchFeedPage(
  Ref ref, {
  required String postType,
  required String sort,
  required String tag,
  required String query,
  required bool drafts,
  required int page,
  String hashtag = '',
}) async {
  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);
  final viewerId = ref.watch(currentUserProvider.select((u) => u?.id ?? 0));
  final cleanHashtag = hashtag.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();

  Future<Map<String, dynamic>> fetchRemote() async {
    final res = await dio.get(
      '/community/posts',
      queryParameters: {
        'post_type': postType,
        'sort': sort,
        if (tag.isNotEmpty && tag != 'All') 'tag': tag,
        if (cleanHashtag.isNotEmpty) 'hashtag': cleanHashtag,
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (drafts) 'drafts': true,
        'page': page,
        'per_page': 20,
      },
    );
    return res.data as Map<String, dynamic>;
  }

  if (drafts || cleanHashtag.isNotEmpty) {
    return FeedPostPaginationModel.fromJson(await fetchRemote());
  }

  final key =
      'feed_u${viewerId}_${postType}_${sort}_${tag}_${query.trim().toLowerCase()}_p$page';
  return cache.fetchWithTimestampCache<FeedPostPaginationModel>(
    domain: CacheDomain.community,
    key: key,
    networkFetch: fetchRemote,
    parser: (raw) =>
        FeedPostPaginationModel.fromJson(raw as Map<String, dynamic>),
  );
}

final feedPostsProvider = FutureProvider.family<FeedPostPaginationModel, FeedQueryParams>(
  (ref, params) => _fetchFeedPage(
    ref,
    postType: params.postType,
    sort: params.sort,
    tag: params.tag,
    query: params.query,
    drafts: params.drafts,
    page: params.page,
  ),
);

final hashtagFeedPostsProvider =
    FutureProvider.autoDispose.family<FeedPostPaginationModel, HashtagFeedQueryParams>(
  (ref, params) => _fetchFeedPage(
    ref,
    postType: params.postType,
    sort: params.sort,
    tag: params.tag,
    query: params.query,
    drafts: false,
    page: params.page,
    hashtag: params.hashtag,
  ),
);

/// In-memory instant patch overlay so edited posts appear immediately across
/// Feed, Post Detail, and User Profile screens before background cache re-sync completes.
final patchedPostsProvider =
    StateProvider<Map<int, PostDetailModel>>((ref) => const {});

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

final blockedUsersProvider = FutureProvider<List<BlockedUserModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  final res = await dio.get('/community/blocks');
  final raw = res.data as List<dynamic>? ?? const [];
  return raw.whereType<Map<String, dynamic>>().map(BlockedUserModel.fromJson).toList();
});

final publicCreatorProfileProvider =
    FutureProvider.autoDispose.family<PublicCreatorProfileModel, String>(
  (ref, identifier) async {
    final dio = ref.watch(dioProvider);
    final res = await dio.get('/community/profiles/${Uri.encodeComponent(identifier)}');
    return PublicCreatorProfileModel.fromJson(res.data as Map<String, dynamic>);
  },
);

final communityDiscoverSidebarProvider =
    FutureProvider.autoDispose.family<CommunitySidebarModel, int?>(
  (ref, postId) async {
    final dio = ref.watch(dioProvider);
    final viewerId = ref.watch(currentUserProvider.select((u) => u?.id ?? 0));
    final cache = ref.watch(dataCacheServiceProvider);
    return cache.fetchWithTimestampCache<CommunitySidebarModel>(
      domain: CacheDomain.community,
      key: 'community_sidebar_u${viewerId}_p${postId ?? 0}',
      networkFetch: () async {
        final res = await dio.get(
          '/community/discover-sidebar',
          queryParameters: {
            'post_id': ?postId,
          },
        );
        return res.data as Map<String, dynamic>;
      },
      parser: (raw) => CommunitySidebarModel.fromJson(raw as Map<String, dynamic>),
    );
  },
);

class CommunityActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Dio _dio;
  final Ref _ref;
  String? _lastErrorMessage;
  int? _lastErrorStatusCode;

  CommunityActionsNotifier(this._dio, this._ref) : super(const AsyncValue.data(null));

  String? get lastErrorMessage => _lastErrorMessage;
  int? get lastErrorStatusCode => _lastErrorStatusCode;

  void _recordError(Object e, String subject) {
    _lastErrorStatusCode = e is DioException ? e.response?.statusCode : null;
    _lastErrorMessage = AppErrorFormatter.format(e, fallbackSubject: subject).message;
  }

  Future<void> _syncAndInvalidate([
    int? postId,
    bool clearPostPatch = false,
  ]) async {
    if (clearPostPatch && postId != null) {
      final prevMap = _ref.read(patchedPostsProvider);
      if (prevMap.containsKey(postId)) {
        final nextMap = Map<int, PostDetailModel>.from(prevMap)..remove(postId);
        _ref.read(patchedPostsProvider.notifier).state = nextMap;
      }
    }
    try {
      final cache = _ref.read(dataCacheServiceProvider);
      await cache.clearDomain(CacheDomain.community);
      unawaited(cache.syncAfterLocalMutation(_dio).catchError((_) {}));
    } catch (_) {
      // Cache layer errors must not invalidate successful network mutations.
    }
    _ref.invalidate(feedPostsProvider);
    _ref.invalidate(hashtagFeedPostsProvider);
    if (postId != null) {
      _ref.invalidate(postDetailProvider(postId));
    }
  }

  /// Forces a clean network refresh across Feed and Social lists.
  Future<void> forceRefreshFeed() async {
    _ref.read(patchedPostsProvider.notifier).state = const {};
    await _syncAndInvalidate();
  }

  Future<PostDetailModel?> createPost(Map<String, dynamic> payload) async {
    _lastErrorMessage = null;
    state = const AsyncValue.loading();
    try {
      final res = await _dio.post('/community/posts', data: payload);
      state = const AsyncValue.data(null);
      await _syncAndInvalidate();
      return PostDetailModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e, st) {
      _recordError(e, 'post creation');
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<PostDetailModel?> updatePost(int postId, Map<String, dynamic> payload) async {
    _lastErrorMessage = null;
    state = const AsyncValue.loading();
    try {
      final res = await _dio.patch('/community/posts/$postId', data: payload);
      final updated = PostDetailModel.fromJson(res.data as Map<String, dynamic>);
      // Patch instantly in memory so Feed, Detail, and Profile update on the very next frame
      final prevMap = _ref.read(patchedPostsProvider);
      _ref.read(patchedPostsProvider.notifier).state = {
        ...prevMap,
        postId: updated,
      };
      state = const AsyncValue.data(null);
      unawaited(_syncAndInvalidate(postId));
      return updated;
    } catch (e, st) {
      _recordError(e, 'post update');
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<bool> deletePost(int postId) async {
    _lastErrorMessage = null;
    try {
      final viewerId = _ref.read(currentUserProvider)?.id ?? 0;
      await _dio.delete('/community/posts/$postId');
      await _ref
          .read(dataCacheServiceProvider)
          .deleteKey(CacheDomain.community, 'post_detail_u${viewerId}_$postId');
      final prevMap = _ref.read(patchedPostsProvider);
      if (prevMap.containsKey(postId)) {
        final nextMap = Map<int, PostDetailModel>.from(prevMap)..remove(postId);
        _ref.read(patchedPostsProvider.notifier).state = nextMap;
      }
      await _syncAndInvalidate(postId);
      return true;
    } catch (e) {
      _recordError(e, 'post deletion');
      return false;
    }
  }

  Future<Map<String, dynamic>?> toggleInteraction(
    int postId, {
    required String kind,
    String reactionType = 'heart',
  }) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.post(
        '/community/posts/$postId/interact',
        data: {'kind': kind, 'reaction_type': reactionType},
      );
      final data = res.data as Map<String, dynamic>;
      final prevMap = _ref.read(patchedPostsProvider);
      final existing = prevMap[postId];
      if (existing != null) {
        _ref.read(patchedPostsProvider.notifier).state = {
          ...prevMap,
          postId: existing.copyWithInteractions(
            likesCount: (data['likes_count'] as num?)?.toInt(),
            bookmarksCount: (data['bookmarks_count'] as num?)?.toInt(),
            repostsCount: (data['reposts_count'] as num?)?.toInt(),
            viewerLiked: data['viewer_liked'] as bool?,
            viewerReaction: data['viewer_reaction']?.toString(),
            viewerBookmarked: data['viewer_bookmarked'] as bool?,
            viewerReposted: data['viewer_reposted'] as bool?,
          ),
        };
      }
      await _syncAndInvalidate(postId);
      return data;
    } catch (e) {
      _recordError(e, 'post reaction');
      return null;
    }
  }

  Future<PostCommentModel?> addComment(
    int postId, {
    String body = '',
    int? parentId,
    String? mediaUrl,
    String? mediaType,
    int? linkedAnimeId,
  }) async {
    _lastErrorMessage = null;
    final cleanMediaUrl = mediaUrl?.trim();
    final effectiveMediaUrl =
        (cleanMediaUrl != null && cleanMediaUrl.isNotEmpty) ? cleanMediaUrl : null;
    final cleanMediaType = mediaType?.trim();
    final effectiveMediaType =
        (effectiveMediaUrl != null && cleanMediaType != null && cleanMediaType.isNotEmpty)
            ? cleanMediaType
            : null;
    try {
      final res = await _dio.post(
        '/community/posts/$postId/comments',
        data: {
          'body': body,
          'parent_id': ?parentId,
          'media_url': ?effectiveMediaUrl,
          'media_type': ?effectiveMediaType,
          'linked_anime_id': ?linkedAnimeId,
        },
      );
      await _syncAndInvalidate(postId, true);
      return PostCommentModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      _recordError(e, 'comment');
      return null;
    }
  }

  Future<bool> deleteComment(int postId, int commentId) async {
    _lastErrorMessage = null;
    try {
      await _dio.delete('/community/comments/$commentId');
      await _syncAndInvalidate(postId, true);
      return true;
    } catch (e) {
      _recordError(e, 'comment deletion');
      return false;
    }
  }

  Future<bool?> toggleFollow(int userId, [int? postId]) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.post('/community/users/$userId/follow');
      await _syncAndInvalidate(postId);
      return (res.data as Map<String, dynamic>)['following'] as bool?;
    } catch (e) {
      _recordError(e, 'follow update');
      return null;
    }
  }

  Future<String?> uploadImage(Uint8List bytes, String filename) async {
    _lastErrorMessage = null;
    try {
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post('/uploads/images', data: formData);
      return (res.data as Map<String, dynamic>)['url'] as String?;
    } catch (e) {
      _recordError(e, 'image upload');
      return null;
    }
  }

  Future<({String url, String mediaType})?> uploadMedia(Uint8List bytes, String filename) async {
    _lastErrorMessage = null;
    try {
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post('/uploads/media', data: formData);
      final data = res.data as Map<String, dynamic>;
      final url = data['url'] as String?;
      if (url == null || url.isEmpty) return null;
      return (
        url: url,
        mediaType: (data['media_type'] as String?) ?? 'image',
      );
    } catch (e) {
      _recordError(e, 'media upload');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchMediaLibrary({String? kind}) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.get(
        '/uploads/media-library',
        queryParameters: {
          if (kind != null && kind.isNotEmpty) 'kind': kind,
        },
      );
      final data = res.data as Map<String, dynamic>;
      return (data['items'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e) {
      _recordError(e, 'media library');
      return const [];
    }
  }

  Future<GifSearchResultModel> searchGifs({
    String query = '',
    int page = 1,
    int limit = 24,
  }) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.get(
        '/community/gifs',
        queryParameters: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          'page': page,
          'limit': limit,
        },
      );
      final data = res.data as Map<String, dynamic>;
      return GifSearchResultModel.fromJson(data);
    } catch (e) {
      _recordError(e, 'GIF search');
      return GifSearchResultModel(
        configured: true,
        provider: 'klipy',
        items: const [],
        page: page,
        hasNext: false,
        message: _lastErrorMessage ?? 'Unable to search GIFs right now.',
      );
    }
  }

  Future<OgLinkPreviewModel?> unfurlLink(String url) async {
    _lastErrorMessage = null;
    _lastErrorStatusCode = null;
    try {
      final res = await _dio.post('/community/unfurl-link', data: {'url': url});
      return OgLinkPreviewModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      _recordError(e, 'link preview');
      return null;
    }
  }

  Future<PaginatedCommentsModel?> loadMoreComments(
    int postId, {
    int limit = 50,
    required int offset,
  }) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.get(
        '/community/posts/$postId/comments',
        queryParameters: {'limit': limit, 'offset': offset},
      );
      return PaginatedCommentsModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      _recordError(e, 'comments');
      return null;
    }
  }

  Future<({int commentId, int likesCount, bool viewerLiked})?> toggleCommentLike(
    int postId,
    int commentId,
  ) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.post('/community/comments/$commentId/like');
      final data = res.data as Map<String, dynamic>;
      await _syncAndInvalidate(postId, true);
      return (
        commentId: (data['comment_id'] as num?)?.toInt() ?? commentId,
        likesCount: (data['likes_count'] as num?)?.toInt() ?? 0,
        viewerLiked: data['viewer_liked'] as bool? ?? false,
      );
    } catch (e) {
      _recordError(e, 'comment like');
      return null;
    }
  }

  Future<PostCommentModel?> editComment(
    int postId,
    int commentId,
    String body,
  ) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.patch(
        '/community/comments/$commentId',
        data: {'body': body},
      );
      await _syncAndInvalidate(postId, true);
      return PostCommentModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      _recordError(e, 'comment update');
      return null;
    }
  }

  Future<({int commentId, bool isPinned})?> togglePinComment(
    int postId,
    int commentId,
  ) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.post('/community/comments/$commentId/pin');
      final data = res.data as Map<String, dynamic>;
      await _syncAndInvalidate(postId, true);
      return (
        commentId: (data['comment_id'] as num?)?.toInt() ?? commentId,
        isPinned: data['is_pinned'] as bool? ?? false,
      );
    } catch (e) {
      _recordError(e, 'pin comment');
      return null;
    }
  }

  Future<PollModel?> votePoll(
    String pollId,
    List<int> optionIds, {
    int? postId,
  }) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.post(
        '/community/polls/$pollId/vote',
        data: {'option_ids': optionIds},
      );
      final updated = PollModel.fromJson(res.data as Map<String, dynamic>);
      unawaited(_syncAndInvalidate(postId));
      return updated;
    } catch (e) {
      _recordError(e, 'poll vote');
      return null;
    }
  }

  Future<bool?> toggleBlockUser(int userId, {String? reason}) async {
    _lastErrorMessage = null;
    try {
      final res = await _dio.post(
        '/community/users/$userId/block',
        data: {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()},
      );
      final blocked = (res.data as Map<String, dynamic>)['blocked'] as bool? ?? false;
      await _syncAndInvalidate();
      _ref.invalidate(blockedUsersProvider);
      _ref.invalidate(publicCreatorProfileProvider(userId.toString()));
      return blocked;
    } catch (e) {
      _recordError(e, 'user block');
      return null;
    }
  }

  Future<bool> submitAbuseReport({
    required String title,
    required String description,
    required String targetType,
    required String targetId,
    String severity = 'medium',
    String? activeRoute,
    Map<String, dynamic>? targetMetadata,
  }) async {
    _lastErrorMessage = null;
    try {
      await _dio.post(
        '/reports',
        data: {
          'category': 'content_violation',
          'title': title,
          'description': description,
          'severity': severity,
          'target_type': targetType,
          'target_id': targetId,
          'target_metadata': ?targetMetadata,
          'active_route': ?activeRoute,
        },
      );
      return true;
    } catch (e) {
      _recordError(e, 'report submission');
      return false;
    }
  }
}

final communityActionsProvider =
    StateNotifierProvider<CommunityActionsNotifier, AsyncValue<void>>(
  (ref) => CommunityActionsNotifier(ref.watch(dioProvider), ref),
);
