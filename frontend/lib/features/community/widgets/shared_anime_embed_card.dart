import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Rich embedded anime showcase card used in posts, post details, composer preview, and chats.
/// Portrait cover is sized >= 2x the sidebar thumbnail (`40x54`) -> `88x124` on posts and `80x112`
/// in compact chat bubbles, displaying format, season/year, episodes, genres, and synopsis.
class SharedAnimeEmbedCard extends ConsumerWidget {
  final LinkedAnimeSnippetModel anime;
  final Color? accentColor;
  final bool compact;
  final String headerLabel;
  final VoidCallback? onTapOverride;

  const SharedAnimeEmbedCard({
    super.key,
    required this.anime,
    this.accentColor,
    this.compact = false,
    this.headerLabel = 'TAGGED ANIME',
    this.onTapOverride,
  });

  static Color _scoreBadgeColor(BuildContext context, double score) {
    final s = score > 10 ? score / 10.0 : score;
    if (s >= 8.0) return AppColors.adaptAccent(context, const Color(0xFF10B981));
    if (s >= 6.5) return AppColors.adaptAccent(context, const Color(0xFF06B6D4));
    if (s >= 5.0) return AppColors.adaptAccent(context, const Color(0xFFF59E0B));
    return Theme.of(context).colorScheme.error;
  }

  String _formatSeasonYear() {
    final season = (anime.season ?? '').trim();
    final year = anime.seasonYear;
    if (season.isEmpty && year == null) return '';
    if (season.isEmpty) return '$year';
    final cleanSeason = season[0].toUpperCase() + season.substring(1).toLowerCase();
    return year != null ? '$cleanSeason $year' : cleanSeason;
  }

  String _formatStatusLabel() {
    final raw = (anime.status ?? '').trim().toUpperCase();
    if (raw.isEmpty) return '';
    return switch (raw) {
      'RELEASING' => 'Airing',
      'FINISHED' => 'Completed',
      'NOT_YET_RELEASED' => 'Upcoming',
      'CANCELLED' => 'Cancelled',
      'HIATUS' => 'Hiatus',
      _ => raw[0] + raw.substring(1).toLowerCase(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = accentColor ?? cs.primary;
    final coverUrl = resolveCommunityMediaUrl(anime.coverImageLarge);
    final double coverW = compact ? 80 : 88;
    final double coverH = compact ? 112 : 124;

    final metaParts = <String>[
      if ((anime.format ?? '').trim().isNotEmpty) anime.format!.trim(),
      if (_formatSeasonYear().isNotEmpty) _formatSeasonYear(),
      if (anime.episodes != null && anime.episodes! > 0) '${anime.episodes} ep',
      if (_formatStatusLabel().isNotEmpty) _formatStatusLabel(),
    ];
    final genres = anime.genres.take(compact ? 2 : 3).toList();
    final scoreValue = anime.avgScore;
    final scoreColor = scoreValue != null ? _scoreBadgeColor(context, scoreValue) : accent;

    return InkWell(
      key: ValueKey('shared_anime_embed_${anime.id}'),
      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
      onTap: onTapOverride ??
          () => GuardedNavigation.openAnimeDetail(
                context,
                ref,
                animeId: anime.id,
              ),
      child: Container(
        padding: EdgeInsets.all(compact ? 10 : 12),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow.withValues(alpha: 0.78),
          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
          border: Border.all(
            color: accent.withValues(alpha: 0.24),
            width: 1,
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cover Portrait (>= 80x112 chat, >= 88x124 posts)
              ClipRRect(
                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                child: SizedBox(
                  width: coverW,
                  height: coverH,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (coverUrl != null)
                        AniNetworkImage(
                          imageUrl: coverUrl,
                          semanticLabel: '${anime.displayTitle} cover art',
                          width: coverW,
                          height: coverH,
                          memCacheWidth: 240,
                          fit: BoxFit.cover,
                          showRetryOnError: false,
                          errorWidget: Container(
                            color: accent.withValues(alpha: 0.14),
                            child: Icon(Symbols.movie, size: 28, color: accent),
                          ),
                        )
                      else
                        Container(
                          color: accent.withValues(alpha: 0.14),
                          child: Icon(Symbols.movie, size: 28, color: accent),
                        ),
                      if (scoreValue != null)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.78),
                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                              border: Border.all(
                                color: scoreColor.withValues(alpha: 0.75),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              scoreValue.toStringAsFixed(1),
                              style: TextStyle(
                                color: scoreColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              // Details Column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                ),
                                child: Text(
                                  headerLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Symbols.open_in_new,
                              size: 14,
                              color: cs.onSurfaceVariant,
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          anime.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 13.5 : 14.5,
                            height: 1.2,
                            color: cs.onSurface,
                          ),
                        ),
                        if (metaParts.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            metaParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontSize: compact ? 11 : 11.5,
                            ),
                          ),
                        ],
                        if ((anime.shortDescription ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            anime.shortDescription!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurface.withValues(alpha: 0.78),
                              fontSize: compact ? 11 : 12,
                              height: 1.32,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (genres.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          for (final g in genres)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(alpha: 0.72),
                                borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                border: Border.all(
                                  color: cs.outlineVariant.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Text(
                                g,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
