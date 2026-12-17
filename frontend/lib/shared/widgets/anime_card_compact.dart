import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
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
    final incrementWidth = showPlusOneLabel
        ? (compact ? 38.0 : 46.0)
        : (compact ? 26.0 : 34.0);
    final radius = BorderRadius.circular(
      AniSurfaceStyle.buttonRadiusOf(context, compact: compact),
    );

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
                clipBehavior: PlatformGuard.cardClipBehavior,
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
                clipBehavior: PlatformGuard.cardClipBehavior,
                child: InkWell(
                  onTap: isAtMax ? null : onIncrementProgress,
                  hoverColor: actionAccent.withValues(alpha: 0.26),
                  child: SizedBox(
                    width: incrementWidth,
                    height: buttonHeight,
                    child: Center(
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
  final bool showProgress;
  final String? summaryText;
  final Widget? footerWidget;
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
    this.showProgress = true,
    this.summaryText,
    this.footerWidget,
    this.onTap,
    this.onIncrementProgress,
    this.onEditEntry,
    this.heroTag,
  });

  Widget _buildPosterThumbnail(
    BuildContext context,
    ColorScheme colorScheme, {
    required double thumbW,
    required double thumbH,
  }) {
    final imageUrl = anime.coverImageMedium ?? anime.coverImageLarge;
    final image = imageUrl != null
        ? AniNetworkImage(
            imageUrl: imageUrl,
            semanticLabel: '${anime.displayTitle} cover art',
            memCacheWidth: thumbW > 85 ? 280 : 240,
            fit: BoxFit.cover,
            showRetryOnError: false,
            placeholder: Container(
              color: colorScheme.surfaceContainerHighest,
            ),
            errorWidget: Container(
              color: colorScheme.surfaceContainerHighest,
              child: const Icon(Symbols.movie, size: 24),
            ),
          )
        : Container(
            color: colorScheme.surfaceContainerHighest,
            child: const Icon(Symbols.movie, size: 24),
          );

    return ClipRRect(
      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
      child: SizedBox(
        width: thumbW,
        height: thumbH,
        child: heroTag != null ? Hero(tag: heroTag!, child: image) : image,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final listSize = AniSurfaceStyle.listCardSizeOf(context);
    final isCompactList = listSize == 'compact';
    final isLargeList = listSize == 'large';
    final double thumbW = isCompactList ? 58.0 : (isLargeList ? 92.0 : 76.0);
    final double thumbH = isCompactList ? 82.0 : (isLargeList ? 132.0 : 108.0);
    final double padH = isCompactList ? 10.0 : (isLargeList ? 14.0 : AppSpacing.md);
    final double padV = isCompactList ? 8.0 : (isLargeList ? 14.0 : 12.0);
    final double thumbGap = isCompactList ? 10.0 : (isLargeList ? 16.0 : 14.0);
    final int summaryMaxLines = isCompactList ? 1 : (isLargeList ? 3 : 2);
    final double progressHeight = isCompactList ? 5.0 : (isLargeList ? 7.0 : 6.0);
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
        padding: EdgeInsets.zero,
        enableBlur: false,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: padH,
              vertical: padV,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
              _buildPosterThumbnail(
                context,
                colorScheme,
                thumbW: thumbW,
                thumbH: thumbH,
              ),
              SizedBox(width: thumbGap),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, cardInnerConstraints) {
                    final innerW = cardInnerConstraints.maxWidth;
                    final hasActions =
                        onEditEntry != null || onIncrementProgress != null;
                    final hasIncrementSlot = onIncrementProgress != null;
                    final hasProviderScope =
                        context.getInheritedWidgetOfExactType<
                                UncontrolledProviderScope>() !=
                            null;
                    final textScale =
                        MediaQuery.textScalerOf(context).scale(1);
                    final isNarrowCard = innerW < 290 ||
                        (innerW < 360 && textScale > 1.3);
                    final trailingScoreSlotW =
                        hasIncrementSlot ? (isCompactList ? 38.0 : 46.0) : null;

                    Widget? buildStatusPill() {
                      if (statusLabel == null) return null;
                      final effectiveStatusColor = AppColors.adaptAccent(
                        context,
                        statusColor ?? colorScheme.primary,
                      );
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: effectiveStatusColor.withValues(alpha: 0.14),
                          borderRadius:
                              AniSurfaceStyle.badgeBorderRadiusOf(context),
                          border: Border.all(
                            color: effectiveStatusColor.withValues(alpha: 0.35),
                            width: 0.9,
                          ),
                        ),
                        child: Text(
                          statusLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: effectiveStatusColor,
                          ),
                        ),
                      );
                    }

                    Widget? buildScoreRail() {
                      if (displayScore == null) return null;
                      final scoreContent = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasUserScore)
                            Padding(
                              padding: const EdgeInsets.only(right: 3),
                              child: Icon(
                                Symbols.person,
                                size: 12,
                                color: colorScheme.primary,
                              ),
                            ),
                          ScoreBadge(
                            score: displayScore,
                            size: isCompactList ? 24 : 28,
                          ),
                        ],
                      );
                      if (trailingScoreSlotW == null) return scoreContent;
                      return SizedBox(
                        width: trailingScoreSlotW,
                        child: Align(
                          alignment: Alignment.center,
                          child: scoreContent,
                        ),
                      );
                    }

                    final statusPill = buildStatusPill();
                    final scoreRail = buildScoreRail();

                    return ConstrainedBox(
                      constraints: BoxConstraints(minHeight: thumbH),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Top row: full flexible Title + Meta on left; pinned right rail for Score (& Status when wide)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          anime.displayTitle,
                                          style: (isLargeList
                                                  ? theme.textTheme.titleMedium
                                                  : theme.textTheme.titleSmall)
                                              ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            fontSize: isCompactList
                                                ? 13.0
                                                : (isLargeList ? 15.5 : null),
                                            height: 1.2,
                                          ),
                                          maxLines: isCompactList ? 1 : 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        SizedBox(
                                            height: isCompactList ? 2 : 3),
                                        Text(
                                          metaParts,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontSize: isCompactList
                                                ? 11.0
                                                : (isLargeList ? 12.5 : 11.5),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if ((!isNarrowCard && statusPill != null) ||
                                      scoreRail != null) ...[
                                    const SizedBox(width: 8),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        if (!isNarrowCard &&
                                            statusPill != null) ...[
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 102,
                                            ),
                                            child: statusPill,
                                          ),
                                          if (scoreRail != null)
                                            const SizedBox(width: 6),
                                        ],
                                        ?scoreRail,
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                              if (isNarrowCard && statusPill != null) ...[
                                const SizedBox(height: 5),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: statusPill,
                                ),
                              ],
                            ],
                          ),

                          if (summaryText != null &&
                              summaryText!.trim().isNotEmpty) ...[
                            SizedBox(height: isCompactList ? 4 : 6),
                            Text(
                              summaryText!.trim(),
                              maxLines: summaryMaxLines,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: isCompactList
                                    ? 11.0
                                    : (isLargeList ? 13.0 : null),
                                height: 1.35,
                              ),
                            ),
                          ],
                          if (footerWidget != null) ...[
                            SizedBox(height: isCompactList ? 6 : 8),
                            footerWidget!,
                          ] else if (showProgress) ...[
                            SizedBox(height: isCompactList ? 6 : 8),
                            Builder(
                              builder: (context) {
                                final progressRow = Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: progressFraction,
                                          minHeight: progressHeight,
                                          backgroundColor: colorScheme
                                              .surfaceContainerHighest,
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
                                    ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(minWidth: 50),
                                      child: Text(
                                        '$progress / ${totalEps > 0 ? totalEps : "?"}',
                                        maxLines: 1,
                                        textAlign: TextAlign.right,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: colorScheme.onSurfaceVariant,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );

                                if (!hasActions) return progressRow;

                                final actionButtons =
                                    WatchlistCardActionButtons(
                                  title: anime.displayTitle,
                                  isAtMax: isAtMax,
                                  compact: isCompactList,
                                  onEditEntry: onEditEntry,
                                  onIncrementProgress: onIncrementProgress,
                                  showPlusOneLabel: true,
                                );

                                final reminderBell = hasProviderScope
                                    ? AnimeReminderBellButton(
                                        animeId: anime.id,
                                        animeTitle: anime.displayTitle,
                                        height: isCompactList ? 26 : 34,
                                        route: AppRoutes.animeDetailRoute(
                                            anime.id),
                                      )
                                    : null;

                                if (isNarrowCard) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      progressRow,
                                      const SizedBox(height: 6),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          alignment: WrapAlignment.end,
                                          children: [
                                            ?reminderBell,
                                            actionButtons,
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                }

                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(child: progressRow),
                                    if (reminderBell != null) ...[
                                      const SizedBox(width: 8),
                                      reminderBell,
                                    ],
                                    const SizedBox(width: 6),
                                    actionButtons,
                                  ],
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            ),
          ),
        ),
    );
  }
}
