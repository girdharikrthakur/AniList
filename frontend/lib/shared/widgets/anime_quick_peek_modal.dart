import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/models/anime_model.dart';

/// Frosted glass Quick-Peek overlay for inspecting anime metadata and
/// performing instant watchlist actions without leaving the current screen.
class AnimeQuickPeekModal extends ConsumerWidget {
  final AnimeModel anime;

  const AnimeQuickPeekModal({
    super.key,
    required this.anime,
  });

  static Future<void> show(BuildContext context, {required AnimeModel anime}) {
    return showAniDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      blurSigma: 16.0,
      builder: (ctx) => AnimeQuickPeekModal(anime: anime),
    );
  }

  static String _stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&#39;', "'")
        .trim();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final detailAsync = ref.watch(animeDetailProvider(anime.id));
    final detail = detailAsync.valueOrNull;

    final watchlistState = ref.watch(watchlistProvider);
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    WatchlistEntryModel? watchlistEntry;
    if (watchlistState is WatchlistLoaded) {
      final match = watchlistState.data.items.where((e) => e.animeId == anime.id);
      if (match.isNotEmpty) {
        watchlistEntry = match.first;
      }
    }

    final displayTitle = detail?.displayTitle ?? anime.displayTitle;
    final bannerUrl = detail?.bannerImage ?? anime.bannerImage ?? detail?.coverImageLarge ?? anime.coverImageLarge;
    final coverUrl = detail?.coverImageLarge ?? anime.coverImageLarge ?? detail?.coverImageMedium ?? anime.coverImageMedium;
    final rawDesc = detail?.description ?? anime.description ?? anime.shortDescription ?? '';
    final cleanDesc = _stripHtml(rawDesc);
    final genres = (detail?.genres.isNotEmpty ?? false) ? detail!.genres : anime.genres;
    final episodes = detail?.episodes ?? anime.episodes;
    final format = detail?.format ?? anime.format;
    final year = detail?.seasonYear ?? anime.seasonYear;
    final avgScore = detail?.avgScore ?? anime.avgScore;
    final imdbRating = detail?.imdbRating;
    final imdbVotes = detail?.imdbVotes;
    final studioName = detail?.mainStudioName;
    final trailerUrl = detail?.trailerUrl;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.surfaceContainerHigh.withValues(alpha: 0.94)
                  : colorScheme.surface.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.35),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.2),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hero Banner & Floating Cover Header
                  SizedBox(
                    height: 184,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (bannerUrl != null)
                          CachedNetworkImage(
                            imageUrl: bannerUrl,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Container(
                              color: colorScheme.surfaceContainerHighest,
                            ),
                          )
                        else
                          Container(color: colorScheme.surfaceContainerHighest),

                        // Frosted Gradient Scrim
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.25),
                                (isDark ? colorScheme.surfaceContainerHigh : colorScheme.surface).withValues(alpha: 0.95),
                              ],
                              stops: const [0.15, 1.0],
                            ),
                          ),
                        ),

                        // Top-right Close button
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: IconButton(
                              icon: const Icon(Symbols.close, size: 18, color: Colors.white),
                              tooltip: 'Close quick peek',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ),
                        ),

                        // Cover & Title Strip
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 10,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // Poster
                              Container(
                                width: 82,
                                height: 118,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.45),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: coverUrl != null
                                    ? CachedNetworkImage(
                                        imageUrl: coverUrl,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, _, _) => Container(
                                          color: colorScheme.surfaceContainerHighest,
                                          child: const Icon(Symbols.movie, size: 28),
                                        ),
                                      )
                                    : Container(
                                        color: colorScheme.surfaceContainerHighest,
                                        child: const Icon(Symbols.movie, size: 28),
                                      ),
                              ),
                              const SizedBox(width: 14),
                              // Title & Meta
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      displayTitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (format != null) _MetaPill(label: format),
                                        if (episodes != null) _MetaPill(label: '$episodes Eps'),
                                        if (year != null) _MetaPill(label: '$year'),
                                        if (studioName != null) _MetaPill(label: studioName, accent: true),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Body Content
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Ratings Bar
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (avgScore != null)
                              _RatingBadge(
                                icon: Symbols.leaderboard,
                                iconColor: const Color(0xFFFBBF24),
                                label: 'Score',
                                value: avgScore.toStringAsFixed(1),
                              ),
                            if (imdbRating != null)
                              _RatingBadge(
                                icon: Symbols.analytics,
                                iconColor: const Color(0xFFF5C518),
                                label: 'Rating',
                                value: imdbVotes != null
                                    ? '${imdbRating.toStringAsFixed(1)} ($imdbVotes)'
                                    : imdbRating.toStringAsFixed(1),
                              ),
                            Builder(
                              builder: (context) {
                                final dna = ref.watch(tasteDnaProvider);
                                final match = dna.computeMatch(detail ?? anime);
                                return Tooltip(
                                  message: match.reason,
                                  child: _RatingBadge(
                                    icon: Symbols.radar,
                                    iconColor: colorScheme.primary,
                                    label: 'Match',
                                    value: '${match.scorePercent}%',
                                  ),
                                );
                              },
                            ),
                            if (detailAsync.isLoading && imdbRating == null)
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary.withValues(alpha: 0.7),
                                ),
                              ),
                          ],
                        ),

                        if (genres.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: genres.take(5).map((g) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Text(
                                  g,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],

                        if (cleanDesc.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            cleanDesc,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              height: 1.45,
                              fontSize: 12.5,
                            ),
                          ),
                        ],

                        const SizedBox(height: 14),
                        const Divider(height: 1),
                        const SizedBox(height: 12),

                        // Quick Watchlist Management Strip
                        _buildWatchlistControls(
                          context,
                          ref,
                          watchlistEntry: watchlistEntry,
                          totalEpisodes: episodes,
                          isAuthenticated: isAuthenticated,
                          colorScheme: colorScheme,
                        ),

                        const SizedBox(height: 14),

                        // Footer Action Buttons
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (trailerUrl != null && trailerUrl.isNotEmpty)
                              AniButton.ghost(
                                icon: Symbols.play_circle,
                                label: 'Trailer',
                                onPressed: () async {
                                  final uri = Uri.tryParse(trailerUrl);
                                  if (uri != null) {
                                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                                  }
                                },
                              )
                            else
                              const SizedBox.shrink(),
                            AniButton.primary(
                              icon: Symbols.open_in_new,
                              label: 'Full Details',
                              onPressed: () {
                                Navigator.of(context).pop();
                                context.push(AppRoutes.animeDetailRoute(anime.id), extra: anime);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWatchlistControls(
    BuildContext context,
    WidgetRef ref, {
    required WatchlistEntryModel? watchlistEntry,
    required int? totalEpisodes,
    required bool isAuthenticated,
    required ColorScheme colorScheme,
  }) {
    if (watchlistEntry == null) {
      return Row(
        children: [
          Expanded(
            child: AniButton.tonal(
              icon: Symbols.play_arrow,
              label: 'Start Watching',
              onPressed: () => _handleAdd(context, ref, 'WATCHING', isAuthenticated),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AniButton.ghost(
              icon: Symbols.bookmark_add,
              label: 'Plan to Watch',
              onPressed: () => _handleAdd(context, ref, 'PLAN_TO_WATCH', isAuthenticated),
            ),
          ),
        ],
      );
    }

    final statusColor = _statusColor(watchlistEntry.status);
    final totalLabel = totalEpisodes != null && totalEpisodes > 0 ? '$totalEpisodes' : '?';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Symbols.bookmark_added, size: 16, color: statusColor, fill: 1),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              watchlistEntry.status.replaceAll('_', ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            icon: const Icon(Symbols.remove, size: 16),
            tooltip: 'Decrement episode',
            onPressed: watchlistEntry.progress > 0
                ? () {
                    ref.read(watchlistProvider.notifier).updateProgress(
                          anime.id,
                          watchlistEntry.progress - 1,
                        );
                  }
                : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              'Ep ${watchlistEntry.progress} / $totalLabel',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            icon: Icon(Symbols.add, size: 16, color: colorScheme.primary),
            tooltip: 'Increment episode',
            onPressed: (totalEpisodes == null || totalEpisodes == 0 || watchlistEntry.progress < totalEpisodes)
                ? () async {
                    final nextEp = watchlistEntry.progress + 1;
                    await ref.read(watchlistProvider.notifier).incrementProgress(anime.id);
                    if (!context.mounted) return;
                    InAppNotification.success(context, 'Episode $nextEp recorded');
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _handleAdd(
    BuildContext context,
    WidgetRef ref,
    String status,
    bool isAuthenticated,
  ) async {
    if (!isAuthenticated) {
      Navigator.of(context).pop();
      InAppNotification.info(context, 'Sign in to add anime to your watchlist');
      context.push(AppRoutes.login);
      return;
    }

    final ok = await ref.read(watchlistProvider.notifier).addToWatchlist(
          animeId: anime.id,
          status: status,
          progress: status == 'WATCHING' ? 0 : 0,
        );
    if (!context.mounted) return;
    if (ok) {
      InAppNotification.success(context, 'Added to ${status.replaceAll('_', ' ').toLowerCase()}');
    } else {
      InAppNotification.error(context, 'Could not update watchlist');
    }
  }

  Color _statusColor(String status) {
    return switch (status.toUpperCase()) {
      'WATCHING' => AppColors.watching,
      'COMPLETED' => AppColors.completed,
      'PLAN_TO_WATCH' => AppColors.planToWatch,
      'DROPPED' => AppColors.dropped,
      'PAUSED' || 'ON_HOLD' => AppColors.paused,
      _ => AppColors.rewatching,
    };
  }
}

class _MetaPill extends StatelessWidget {
  final String label;
  final bool accent;

  const _MetaPill({required this.label, this.accent = false});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent
            ? colorScheme.primary.withValues(alpha: 0.16)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: accent
              ? colorScheme.primary.withValues(alpha: 0.4)
              : colorScheme.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: accent ? colorScheme.primary : colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _RatingBadge({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: iconColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor, fill: 1),
          const SizedBox(width: 5),
          Text(
            '$label ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
