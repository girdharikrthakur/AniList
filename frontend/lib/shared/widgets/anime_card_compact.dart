import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

/// Shared standout clickable action buttons (Edit + Increment Episode) used on both
/// Watchlist List View and Grid View cards.
class WatchlistCardActionButtons extends StatelessWidget {
  final String title;
  final bool isAtMax;
  final VoidCallback? onEditEntry;
  final VoidCallback? onIncrementProgress;
  final bool compact;
  final bool showPlusOneLabel;

  const WatchlistCardActionButtons({
    super.key,
    required this.title,
    required this.isAtMax,
    this.onEditEntry,
    this.onIncrementProgress,
    this.compact = false,
    this.showPlusOneLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final buttonHeight = compact ? 26.0 : 34.0;
    final editWidth = compact ? 26.0 : 34.0;
    final radius = BorderRadius.circular(compact ? 7 : 9);

    final doneColor = AppColors.adaptAccent(context, Colors.green);
    final actionAccent = isAtMax ? doneColor : colorScheme.primary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onEditEntry != null)
          Semantics(
            button: true,
            label: 'Edit $title',
            child: Tooltip(
              message: 'Edit status, rating & progress',
              child: Material(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.75),
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: colorScheme.outlineVariant
                        .withValues(alpha: isDark ? 0.48 : 0.45),
                    width: 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onEditEntry,
                  hoverColor: colorScheme.primary.withValues(alpha: 0.12),
                  child: SizedBox(
                    width: editWidth,
                    height: buttonHeight,
                    child: Center(
                      child: Icon(
                        Symbols.tune,
                        size: compact ? 14 : 17,
                        color: colorScheme.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (onEditEntry != null && onIncrementProgress != null)
          SizedBox(width: compact ? 4 : 7),
        if (onIncrementProgress != null)
          Semantics(
            button: true,
            label: isAtMax
                ? '$title completed'
                : 'Increment episode for $title',
            child: Tooltip(
              message: isAtMax ? 'All episodes watched' : '+1 Episode',
              child: Material(
                color: actionAccent.withValues(alpha: isDark ? 0.22 : 0.15),
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: actionAccent.withValues(alpha: isAtMax ? 0.45 : 0.58),
                    width: 1.1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: isAtMax ? null : onIncrementProgress,
                  hoverColor: actionAccent.withValues(alpha: 0.26),
                  child: Container(
                    height: buttonHeight,
                    constraints: BoxConstraints(
                      minWidth: showPlusOneLabel && !isAtMax
                          ? (compact ? 38 : 46)
                          : (compact ? 26 : 36),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: showPlusOneLabel && !isAtMax
                          ? (compact ? 6 : 9)
                          : (compact ? 5 : 8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isAtMax ? Symbols.check : Symbols.add,
                          size: compact ? 14 : 17,
                          color: actionAccent,
                        ),
                        if (showPlusOneLabel && !isAtMax) ...[
                          const SizedBox(width: 2),
                          Text(
                            '1',
                            style: TextStyle(
                              fontSize: compact ? 10.5 : 12,
                              fontWeight: FontWeight.w800,
                              color: actionAccent,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AnimeCardCompact extends StatelessWidget {
  final AnimeModel anime;
  final int progress;
  final double? userScore;
  final String? statusLabel;
  final Color? statusColor;
  final VoidCallback? onTap;
  final VoidCallback? onIncrementProgress;
  final VoidCallback? onEditEntry;
  final String? heroTag;

  const AnimeCardCompact({
    super.key,
    required this.anime,
    this.progress = 0,
    this.userScore,
    this.statusLabel,
    this.statusColor,
    this.onTap,
    this.onIncrementProgress,
    this.onEditEntry,
    this.heroTag,
  });

  Widget _buildPosterThumbnail(ColorScheme colorScheme) {
    final image = anime.coverImageMedium != null
        ? CachedNetworkImage(
            imageUrl: anime.coverImageMedium!,
            memCacheWidth: 240,
            memCacheHeight: 340,
            fit: BoxFit.cover,
            placeholder: (context, url) => Container(
              color: colorScheme.surfaceContainerHighest,
            ),
            errorWidget: (context, url, error) => Container(
              color: colorScheme.surfaceContainerHighest,
              child: const Icon(Symbols.movie, size: 24),
            ),
          )
        : Container(
            color: colorScheme.surfaceContainerHighest,
            child: const Icon(Symbols.movie, size: 24),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 76,
        height: 108,
        child: heroTag != null ? Hero(tag: heroTag!, child: image) : image,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalEps = anime.episodes ?? 0;
    final availableEps = anime.effectiveAvailableEpisodes;
    final progressFraction =
        totalEps > 0 ? (progress / totalEps).clamp(0.0, 1.0) : 0.0;
    final isCompletedFull = totalEps > 0 && progress >= totalEps;
    final isAtMax = availableEps != null
        ? progress >= availableEps
        : isCompletedFull;
    final hasUserScore = userScore != null && userScore! > 0;
    final displayScore = hasUserScore ? userScore : anime.avgScore;
    final metaParts = [
      if (anime.format != null) AnimeL10nMapper.format(l10n, anime.format!),
      if (anime.seasonYear != null) '${anime.seasonYear}',
      if (anime.genres.isNotEmpty) AnimeL10nMapper.genre(l10n, anime.genres.first),
    ].join(' • ');

    return AniPressable(
      onTap: onTap,
      onLongPress: () => AnimeQuickPeekModal.show(context, anime: anime),
      onSecondaryTap: () => AnimeQuickPeekModal.show(context, anime: anime),
      child: GlassContainer(
        borderRadius: AppRadius.cardRadius,
        padding: EdgeInsets.zero,
        enableBlur: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
              _buildPosterThumbnail(colorScheme),
              const SizedBox(width: 14),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 108),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top row: Title + Meta on left; Status pill + Score Badge aligned right
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  anime.displayTitle,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    height: 1.2,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  metaParts,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 11.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (statusLabel != null || displayScore != null) ...[
                            const SizedBox(width: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (statusLabel != null)
                                  Builder(
                                    builder: (context) {
                                      final effectiveStatusColor =
                                          AppColors.adaptAccent(
                                        context,
                                        statusColor ?? colorScheme.primary,
                                      );
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: effectiveStatusColor
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: effectiveStatusColor
                                                .withValues(alpha: 0.35),
                                            width: 0.9,
                                          ),
                                        ),
                                        child: Text(
                                          statusLabel!,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: effectiveStatusColor,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                if (statusLabel != null && displayScore != null)
                                  const SizedBox(width: 8),
                                if (displayScore != null)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (hasUserScore)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 3),
                                          child: Icon(
                                            Symbols.person,
                                            size: 12,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                      ScoreBadge(score: displayScore, size: 28),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),

                      // Bottom row: Progress bar + fraction aligned cleanly with standout Edit / +1 buttons
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progressFraction,
                                minHeight: 6,
                                backgroundColor:
                                    colorScheme.surfaceContainerHighest,
                                color: isCompletedFull
                                    ? AppColors.adaptAccent(
                                        context,
                                        Colors.green,
                                      )
                                    : colorScheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '$progress / ${totalEps > 0 ? totalEps : "?"}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (onEditEntry != null ||
                              onIncrementProgress != null) ...[
                            if (context.getInheritedWidgetOfExactType<
                                    UncontrolledProviderScope>() !=
                                null) ...[
                              const SizedBox(width: 8),
                              AnimeReminderBellButton(
                                animeId: anime.id,
                                animeTitle: anime.displayTitle,
                                route: AppRoutes.animeDetailRoute(anime.id),
                              ),
                            ],
                            const SizedBox(width: 6),
                            WatchlistCardActionButtons(
                              title: anime.displayTitle,
                              isAtMax: isAtMax,
                              onEditEntry: onEditEntry,
                              onIncrementProgress: onIncrementProgress,
                              showPlusOneLabel: true,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}
