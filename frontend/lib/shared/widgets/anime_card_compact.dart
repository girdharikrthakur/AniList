import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class AnimeCardCompact extends StatelessWidget {
  final AnimeModel anime;
  final int progress;
  final VoidCallback? onTap;
  final VoidCallback? onIncrementProgress;
  final String? heroTag;

  const AnimeCardCompact({
    super.key,
    required this.anime,
    this.progress = 0,
    this.onTap,
    this.onIncrementProgress,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalEps = anime.episodes ?? 0;
    final progressFraction = totalEps > 0 ? (progress / totalEps).clamp(0.0, 1.0) : 0.0;

    return AniPressable(
      onTap: onTap,
      onLongPress: () => AnimeQuickPeekModal.show(context, anime: anime),
      onSecondaryTap: () => AnimeQuickPeekModal.show(context, anime: anime),
      child: GlassContainer(
        borderRadius: AppRadius.cardRadius,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            children: [
              // Poster thumbnail with Hero transition
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: SizedBox(
                  width: 50,
                  height: 72,
                  child: heroTag != null
                      ? Hero(
                          tag: heroTag!,
                          child: anime.coverImageMedium != null
                              ? CachedNetworkImage(
                                  imageUrl: anime.coverImageMedium!,
                                  memCacheWidth: 150,
                                  memCacheHeight: 220,
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) => Container(
                                    color: colorScheme.surfaceContainerHighest,
                                  ),
                                  errorWidget: (context, url, error) => Container(
                                    color: colorScheme.surfaceContainerHighest,
                                    child: const Icon(Symbols.movie, size: 20),
                                  ),
                                )
                              : Container(
                                  color: colorScheme.surfaceContainerHighest,
                                  child: const Icon(Symbols.movie, size: 20),
                                ),
                        )
                      : anime.coverImageMedium != null
                          ? CachedNetworkImage(
                              imageUrl: anime.coverImageMedium!,
                              memCacheWidth: 150,
                              memCacheHeight: 220,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                color: colorScheme.surfaceContainerHighest,
                              ),
                              errorWidget: (context, url, error) => Container(
                                color: colorScheme.surfaceContainerHighest,
                                child: const Icon(Symbols.movie, size: 20),
                              ),
                            )
                          : Container(
                              color: colorScheme.surfaceContainerHighest,
                              child: const Icon(Symbols.movie, size: 20),
                            ),
                ),
              ),

              const SizedBox(width: 14),

              // Details & Progress
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      anime.displayTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (anime.format != null) anime.format!,
                        if (anime.seasonYear != null) '${anime.seasonYear}',
                        if (anime.genres.isNotEmpty) anime.genres.first,
                      ].join(' • '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),

                    // Progress Bar
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progressFraction,
                              minHeight: 6,
                              backgroundColor: colorScheme.surfaceContainerHighest,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '$progress / ${totalEps > 0 ? totalEps : "?"}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              // Quick action: +1 Episode button & score badge
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (anime.avgScore != null) ...[
                    ScoreBadge(score: anime.avgScore, size: 26),
                    const SizedBox(height: 6),
                  ],
                  if (onIncrementProgress != null)
                    IconButton.filledTonal(
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      onPressed: onIncrementProgress,
                      icon: const Icon(Symbols.add),
                      tooltip: '+1 Episode',
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
