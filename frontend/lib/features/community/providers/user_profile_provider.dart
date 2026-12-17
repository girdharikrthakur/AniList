import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';

typedef ProfileTabQuery = ({
  String identifier,
  String tab,
  String query,
  int page,
});

typedef ProfileConnectionsQuery = ({
  String identifier,
  String tab,
  int page,
});

final userProfileTabProvider =
    FutureProvider.autoDispose.family<ProfileTabPageModel, ProfileTabQuery>(
  (ref, params) async {
    final dio = ref.watch(dioProvider);
    ref.watch(currentUserProvider.select((u) => u?.id ?? 0));
    final res = await dio.get(
      '/community/profiles/${Uri.encodeComponent(params.identifier)}/tabs',
      queryParameters: {
        'tab': params.tab,
        if (params.query.trim().isNotEmpty) 'q': params.query.trim(),
        'page': params.page,
        'per_page': 20,
      },
    );
    return ProfileTabPageModel.fromJson(res.data as Map<String, dynamic>);
  },
);

final userProfileConnectionsProvider = FutureProvider.autoDispose
    .family<ProfileConnectionsPageModel, ProfileConnectionsQuery>(
  (ref, params) async {
    final dio = ref.watch(dioProvider);
    ref.watch(currentUserProvider.select((u) => u?.id ?? 0));
    final res = await dio.get(
      '/community/profiles/${Uri.encodeComponent(params.identifier)}/connections',
      queryParameters: {
        'tab': params.tab,
        'page': params.page,
        'per_page': 20,
      },
    );
    return ProfileConnectionsPageModel.fromJson(res.data as Map<String, dynamic>);
  },
);

final suggestedCreatorsProvider =
    FutureProvider.autoDispose<List<SuggestedCreatorModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  ref.watch(currentUserProvider.select((u) => u?.id ?? 0));
  final res = await dio.get(
    '/community/creators/suggested',
    queryParameters: {'limit': 5},
  );
  final raw = res.data as List<dynamic>? ?? const [];
  return raw
      .whereType<Map<String, dynamic>>()
      .map(SuggestedCreatorModel.fromJson)
      .toList();
});

class UserProfileNotifier
    extends StateNotifier<AsyncValue<FullUserProfileModel>> {
  final Dio _dio;
  final Ref _ref;
  final String identifier;
  String? lastErrorMessage;

  UserProfileNotifier(this._dio, this._ref, this.identifier)
      : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      state = const AsyncValue.loading();
    }
    try {
      final res = await _dio.get(
        '/community/profiles/${Uri.encodeComponent(identifier)}',
      );
      if (!mounted) return;
      state = AsyncValue.data(
        FullUserProfileModel.fromJson(res.data as Map<String, dynamic>),
      );
    } catch (e, st) {
      if (!mounted) return;
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'user profile').message;
      state = AsyncValue.error(e, st);
    }
  }

  Future<bool?> toggleFollow() async {
    final current = state.valueOrNull;
    if (current == null) return null;
    lastErrorMessage = null;

    final nextFollowing = !current.viewerFollowing;
    final optimisticCount =
        (current.followersCount + (nextFollowing ? 1 : -1)).clamp(0, 1 << 30);

    state = AsyncValue.data(
      current.copyWith(
        viewerFollowing: nextFollowing,
        followersCount: optimisticCount,
      ),
    );

    try {
      final res = await _dio.post('/community/users/${current.id}/follow');
      final data = res.data as Map<String, dynamic>;
      final actualFollowing = data['following'] as bool? ?? nextFollowing;
      final actualCount =
          (data['followers_count'] as num?)?.toInt() ?? optimisticCount;
      if (!mounted) return actualFollowing;
      state = AsyncValue.data(
        current.copyWith(
          viewerFollowing: actualFollowing,
          followersCount: actualCount,
        ),
      );
      _ref.invalidate(feedPostsProvider);
      _ref.invalidate(suggestedCreatorsProvider);
      return actualFollowing;
    } catch (e) {
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'follow update').message;
      if (mounted) {
        state = AsyncValue.data(current);
      }
      return null;
    }
  }

  Future<bool?> toggleBlock({String? reason}) async {
    final current = state.valueOrNull;
    if (current == null) return null;
    lastErrorMessage = null;
    try {
      final res = await _dio.post(
        '/community/users/${current.id}/block',
        data: {
          if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        },
      );
      final blocked =
          (res.data as Map<String, dynamic>)['blocked'] as bool? ?? false;
      await load(silent: true);
      _ref.invalidate(feedPostsProvider);
      _ref.invalidate(blockedUsersProvider);
      _ref.invalidate(suggestedCreatorsProvider);
      return blocked;
    } catch (e) {
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'user block').message;
      return null;
    }
  }

  Future<FullUserProfileModel?> updateProfile(
    Map<String, dynamic> payload,
  ) async {
    lastErrorMessage = null;
    try {
      final res = await _dio.patch('/community/profiles/me', data: payload);
      final updated =
          FullUserProfileModel.fromJson(res.data as Map<String, dynamic>);
      if (mounted) {
        state = AsyncValue.data(updated);
      }
      _ref.invalidate(feedPostsProvider);
      return updated;
    } catch (e) {
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'profile update').message;
      return null;
    }
  }

  Future<FullUserProfileModel?> uploadBanner(
    Uint8List bytes,
    String filename,
  ) async {
    lastErrorMessage = null;
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final res = await _dio.post('/community/profiles/me/banner', data: form);
      final updated =
          FullUserProfileModel.fromJson(res.data as Map<String, dynamic>);
      if (mounted) {
        state = AsyncValue.data(updated);
      }
      return updated;
    } catch (e) {
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'banner upload').message;
      return null;
    }
  }

  Future<FullUserProfileModel?> removeBanner() async {
    lastErrorMessage = null;
    try {
      final res = await _dio.delete('/community/profiles/me/banner');
      final updated =
          FullUserProfileModel.fromJson(res.data as Map<String, dynamic>);
      if (mounted) {
        state = AsyncValue.data(updated);
      }
      return updated;
    } catch (e) {
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'banner removal').message;
      return null;
    }
  }

  Future<bool?> togglePinPost(int postId) async {
    final current = state.valueOrNull;
    lastErrorMessage = null;
    try {
      final res = await _dio.post('/community/posts/$postId/pin-to-profile');
      final data = res.data as Map<String, dynamic>;
      final pinned = data['pinned'] as bool? ?? false;
      await load(silent: true);
      if (current != null) {
        _ref.invalidate(userProfileTabProvider((
          identifier: current.username,
          tab: 'posts',
          query: '',
          page: 1,
        )));
      }
      return pinned;
    } catch (e) {
      lastErrorMessage =
          AppErrorFormatter.format(e, fallbackSubject: 'pin post').message;
      return null;
    }
  }
}

final userProfileControllerProvider = StateNotifierProvider.autoDispose
    .family<UserProfileNotifier, AsyncValue<FullUserProfileModel>, String>(
  (ref, identifier) {
    ref.watch(currentUserProvider.select((u) => u?.id ?? 0));
    return UserProfileNotifier(ref.watch(dioProvider), ref, identifier);
  },
);
