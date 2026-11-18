import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/router/routes.dart';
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
