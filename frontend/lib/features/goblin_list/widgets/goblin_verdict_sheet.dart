import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/goblin_list/models/goblin_list_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/goblin_icons.dart';

/// Displays the full Goblin Council editorial verdict for a curated pick.
Future<void> showGoblinVerdictSheet(
  BuildContext context,
  WidgetRef ref,
  GoblinListEntryModel entry,
) {
  return showAniModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final cs = theme.colorScheme;
      final emerald = AppColors.adaptAccent(sheetCtx, const Color(0xFF10B981));
      final amber = AppColors.adaptAccent(sheetCtx, const Color(0xFFF59E0B));
      final bingeHrs = entry.bingeMinutesEstimate != null
          ? (entry.bingeMinutesEstimate! / 60).toStringAsFixed(1)
          : null;

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(sheetCtx, compact: true),
                    child: SizedBox(
                      width: 82,
                      height: 118,
                      child: (entry.animeCover != null && entry.animeCover!.isNotEmpty)
                          ? AniNetworkImage(
                              imageUrl: entry.animeCover!,
                              fit: BoxFit.cover,
                              memCacheWidth: 220,
                            )
                          : Container(
                              color: cs.surfaceContainerHighest,
                              child: const Icon(Symbols.movie),
                            ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: emerald.withValues(alpha: 0.14),
                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(sheetCtx),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GoblinCrestIcon(size: 13, color: emerald),
                                  const SizedBox(width: 4),
                                  Text(
                                    entry.customBadge?.isNotEmpty == true
                                        ? entry.customBadge!
                                        : entry.categoryLabel.toUpperCase(),
                                    style: TextStyle(
                                      color: emerald,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: amber.withValues(alpha: 0.14),
                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(sheetCtx),
                              ),
                              child: Text(
                                'CHAOS ${entry.chaosScore}',
                                style: TextStyle(
                                  color: amber,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          entry.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: 4,
                          children: [
                            if (entry.animeFormat != null)
                              Text(
                                entry.animeFormat!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            if (entry.animeEpisodes != null)
                              Text(
                                '${entry.animeEpisodes} EP',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            if (entry.animeScore != null)
                              Text(
                                'Score ${entry.animeScore!.toStringAsFixed(1)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            if (bingeHrs != null)
                              Text(
                                '~$bingeHrs hrs binge',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: AniSurfaceStyle.panelBorderRadiusOf(sheetCtx),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GOBLIN COUNCIL VERDICT · ${entry.weekLabel}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: emerald,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      entry.goblinVerdict,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                    ),
                  ],
                ),
              ),
              if (entry.animeGenres.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final genre in entry.animeGenres)
                      AniFilterChip(
                        label: genre,
                        height: 26,
                        onTap: () {},
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: AniButton.ghost(
                      label: 'Close',
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: AniButton.primary(
                      icon: Symbols.arrow_forward,
                      label: 'Open Anime Details',
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        GuardedNavigation.openAnimeDetail(
                          context,
                          ref,
                          animeId: entry.animeId,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
