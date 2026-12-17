import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/shared/design_system/ani_dialog.dart';
import 'package:anitrack/shared/models/anime_model.dart';

/// Navigation helpers that route directly to detail pages, allowing destination
/// screens to handle data loading and full-screen error states with a retry
/// button natively rather than blocking navigation with modal dialog popups.
class GuardedNavigation {
  GuardedNavigation._();

  /// Opens [AppRoutes.animeDetailRoute] passing [initialAnime] or hero metadata if available.
  /// If the server is unreachable or loading fails, the anime detail screen renders
  /// a responsive full-screen error view with a "Try Again" button.
  static Future<void> openAnimeDetail(
    BuildContext context,
    WidgetRef ref, {
    required int animeId,
    AnimeModel? initialAnime,
    String? heroTag,
    String? fallbackExternalUrl,
  }) async {
    if (!context.mounted) return;
    await context.push(
      AppRoutes.animeDetailRoute(animeId),
      extra: initialAnime != null
          ? (heroTag != null
              ? <String, dynamic>{'anime': initialAnime, 'heroTag': heroTag}
              : initialAnime)
          : (heroTag != null ? <String, dynamic>{'heroTag': heroTag} : null),
    );
  }

  /// Opens anime detail strictly by upstream [anilistId], resolving the local DB ID
  /// via `/anime/by-anilist/{anilistId}` to prevent ID namespace collisions.
  static Future<void> openAnimeDetailByAnilistId(
    BuildContext context,
    WidgetRef ref, {
    required int anilistId,
    AnimeModel? initialAnime,
    String? heroTag,
    String? fallbackExternalUrl,
  }) async {
    if (!context.mounted) return;
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/anime/by-anilist/$anilistId');
      final resolvedId = (res.data is Map && res.data['id'] is int)
          ? res.data['id'] as int
          : null;
      if (resolvedId != null && resolvedId > 0 && context.mounted) {
        await openAnimeDetail(
          context,
          ref,
          animeId: resolvedId,
          initialAnime: initialAnime,
          heroTag: heroTag,
          fallbackExternalUrl: fallbackExternalUrl,
        );
        return;
      }
    } catch (_) {
      // Fallback if network or resolution fails
    }
    if (fallbackExternalUrl != null && fallbackExternalUrl.isNotEmpty) {
      await safeLaunchExternalUrl(fallbackExternalUrl);
    }
  }

  /// Resolves an anime node (by AniList ID, MAL ID, and/or title) purely in-app
  /// via `/anime/resolve`, navigating to [AppRoutes.animeDetailRoute] if found
  /// without ever launching an external web browser.
  static Future<bool> resolveAndOpenAnimeDetail(
    BuildContext context,
    WidgetRef ref, {
    int? anilistId,
    int? malId,
    String? title,
  }) async {
    if (!context.mounted) return false;
    final query = <String, dynamic>{
      if (anilistId != null && anilistId > 0) 'anilist_id': anilistId,
      if (malId != null && malId > 0) 'mal_id': malId,
      if (title != null && title.trim().isNotEmpty && title.trim().toLowerCase() != 'unknown')
        'title': title.trim(),
    };
    if (query.isEmpty) return false;

    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/anime/resolve', queryParameters: query);
      final resolvedId = (res.data is Map && res.data['id'] is int)
          ? res.data['id'] as int
          : null;
      if (resolvedId != null && resolvedId > 0 && context.mounted) {
        await openAnimeDetail(context, ref, animeId: resolvedId);
        return true;
      }
    } catch (_) {
      // Caller handles user-facing in-app notification without kicking out to browser.
    }
    return false;
  }

  /// Opens [AppRoutes.postDetailRoute] directly.
  /// If loading fails, the post detail screen displays a full-screen error view
  /// with a "Try Again" button.
  static Future<void> openPostDetail(
    BuildContext context,
    WidgetRef ref, {
    required int postId,
  }) async {
    if (!context.mounted) return;
    await context.push(AppRoutes.postDetailRoute(postId));
  }

  /// Opens [AppRoutes.userProfileRoute] for an author or creator identifier (`username` or `id`),
  /// respecting the `community_public_profiles_enabled` kill switch.
  static Future<void> openUserProfile(
    BuildContext context,
    WidgetRef ref, {
    required String identifier,
  }) async {
    if (!context.mounted) return;
    if (!ref.read(featureFlagsProvider).isCommunityPublicProfilesEnabled) {
      return;
    }
    final clean = identifier.trim().replaceFirst(RegExp(r'^@+'), '');
    if (clean.isEmpty) return;
    await context.push(AppRoutes.userProfileRoute(clean));
  }

  /// Navigates to the Community feed pre-filtered by a clicked #hashtag.
  static void openCommunityHashtag(BuildContext context, String tag) {
    final clean = tag.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();
    if (clean.isEmpty || !context.mounted) return;
    context.go('${AppRoutes.community}?tab=social&hashtag=${Uri.encodeQueryComponent(clean)}');
  }

  /// Legacy helper preserved for backwards compatibility.
  /// Instead of popping the active screen, prefer rendering the full-screen
  /// [ErrorStateWidget] with a prominent retry button.
  @Deprecated('Render full-screen ErrorStateWidget with onRetry instead of popping to dialog')
  static void popAndShowErrorDialog({
    required BuildContext context,
    required Object error,
    String? fallbackSubject,
  }) {
    if (!context.mounted) return;
    AniDialog.error(
      context: context,
      error: error,
      fallbackSubject: fallbackSubject,
    );
  }
}
