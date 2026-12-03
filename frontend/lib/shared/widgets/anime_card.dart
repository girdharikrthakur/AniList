import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class AnimeCard extends StatefulWidget {
  final AnimeModel anime;
  final VoidCallback? onTap;
  final String? heroTag;

  const AnimeCard({
    super.key,
    required this.anime,
    this.onTap,
    this.heroTag,
  });

  /// Computes the exact intrinsic height of an [AnimeCard] for a given width and text scale.
  static double computeHeight({
    required double cardWidth,
    double textScale = 1.0,
  }) {
    final isCompact = cardWidth < 120.0;
    final scale = textScale.clamp(1.0, 1.35);
    final gap1 = isCompact ? 5.0 : 8.0;
    final gap2 = isCompact ? 2.0 : 4.0;
    final titleHeight = (isCompact ? 32.0 : 38.0) * scale;
    final subtitleHeight = (isCompact ? 14.0 : 18.0) * scale;
    return (cardWidth * 1.5) + gap1 + titleHeight + gap2 + subtitleHeight + 2.0;
  }

  /// Computes the required height for a horizontal scrolling rail containing [AnimeCard]s,
  /// including top and bottom padding for hover elevation shadow clearance.
  static double computeRailHeight({
    required double cardWidth,
    double textScale = 1.0,
    double verticalPadding = 16.0,
  }) {
    return computeHeight(cardWidth: cardWidth, textScale: textScale) + verticalPadding;
  }

  @override
  State<AnimeCard> createState() => _AnimeCardState();
}

class _AnimeCardState extends State<AnimeCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final anime = widget.anime;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isCompact = width < 120.0;
        final badgeOffset = isCompact ? 5.0 : 8.0;
        final badgePaddingH = isCompact ? 4.0 : 6.0;
        final badgePaddingV = isCompact ? 1.0 : 2.0;
        final badgeFontSize = isCompact ? 8.5 : 10.0;
        final scoreBadgeSize = isCompact ? 22.0 : 28.0;
        final gap1 = isCompact ? 5.0 : 8.0;
        final gap2 = isCompact ? 2.0 : 4.0;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        final titleHeight = (isCompact ? 32.0 : 38.0) * textScale;
        final subtitleHeight = (isCompact ? 14.0 : 18.0) * textScale;

        final posterStack = Stack(
          fit: StackFit.expand,
          children: [
            if (anime.coverImageLarge != null || anime.coverImageMedium != null)
              CachedNetworkImage(
                imageUrl: anime.coverImageLarge ?? anime.coverImageMedium!,
                memCacheWidth: 360,
                memCacheHeight: 540,
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  color: colorScheme.surfaceContainerHighest,
                ),
                errorWidget: (context, url, error) => _buildPlaceholder(colorScheme),
              )
            else
              _buildPlaceholder(colorScheme),

            // Gradient overlay at top & bottom
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.4),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.7),
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),

            // Top Format Badge (e.g. TV, MOVIE)
            if (anime.format != null)
              Positioned(
                top: badgeOffset,
                left: badgeOffset,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: badgePaddingH,
                    vertical: badgePaddingV,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    AnimeL10nMapper.format(l10n, anime.format!),
                    style: TextStyle(
                      fontSize: badgeFontSize,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

            // Bottom Rating Badge
            if (anime.avgScore != null)
              Positioned(
                bottom: badgeOffset,
                right: badgeOffset,
                child: ScoreBadge(score: anime.avgScore, size: scoreBadgeSize),
              )
            else if (anime.status == 'NOT_YET_RELEASED' || anime.releaseTag != null)
              Positioned(
                bottom: badgeOffset,
                right: badgeOffset,
                child: _buildUpcomingReleaseBadge(context, anime, isCompact),
              ),

            // Episode Count badge
            if (anime.episodes != null)
              Positioned(
                bottom: badgeOffset,
                left: badgeOffset,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: badgePaddingH,
                    vertical: badgePaddingV,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    l10n.epsShort(anime.episodes!),
                    style: TextStyle(
                      fontSize: badgeFontSize,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

            // Regional / Dub Audio Availability Badge (HI, TA, TE, EN)
            if (anime.regionalDubCodes.isNotEmpty)
              Positioned(
                bottom: anime.episodes != null ? (badgeOffset + badgeFontSize + 10) : badgeOffset,
                left: badgeOffset,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: badgePaddingH,
                    vertical: badgePaddingV,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    anime.regionalDubCodes.take(3).join(' · '),
                    style: TextStyle(
                      fontSize: isCompact ? 7.5 : 8.5,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onPrimary,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),

            // Top-right Reminder Bell (always visible if subscribed, else on hover) & Quick-Peek trigger
            Positioned(
              top: badgeOffset,
              right: badgeOffset,
              child: context.getInheritedWidgetOfExactType<UncontrolledProviderScope>() !=
                      null
                  ? Consumer(
                      builder: (context, ref, _) {
                        final isSub = ref.watch(
                          animeNotificationSubsProvider
                              .select((s) => s.isSubscribed(anime.id)),
                        );
                        if (!_isHovered && !isSub) {
                          return const SizedBox.shrink();
                        }
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimeReminderBellButton(
                              animeId: anime.id,
                              animeTitle: anime.displayTitle,
                              route: AppRoutes.animeDetailRoute(anime.id),
                              compact: true,
                            ),
                            if (_isHovered) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message: l10n.quickPeek,
                                child: Material(
                                  color: Colors.black.withValues(alpha: 0.68),
                                  shape: const CircleBorder(),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => AnimeQuickPeekModal.show(
                                      context,
                                      anime: anime,
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.all(isCompact ? 4.0 : 5.5),
                                      child: Icon(
                                        Symbols.visibility,
                                        size: isCompact ? 13 : 15,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    )
                  : (_isHovered
                      ? Tooltip(
                          message: l10n.quickPeek,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.68),
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () =>
                                  AnimeQuickPeekModal.show(context, anime: anime),
                              child: Padding(
                                padding: EdgeInsets.all(isCompact ? 4.0 : 5.5),
                                child: Icon(
                                  Symbols.visibility,
                                  size: isCompact ? 13 : 15,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink()),
            ),
          ],
        );

        final ratingStr = anime.avgScore != null
            ? ', Rating ${(anime.avgScore! / 10).toStringAsFixed(1)}'
            : '';
        final semanticText = '${anime.displayTitle}, ${anime.format ?? "Anime"}$ratingStr';

        return Semantics(
          label: semanticText,
          button: true,
          child: RepaintBoundary(
            child: MouseRegion(
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            cursor: SystemMouseCursors.click,
            child: AniPressable(
            onTap: widget.onTap,
            onLongPress: () => AnimeQuickPeekModal.show(context, anime: anime),
            onSecondaryTap: () => AnimeQuickPeekModal.show(context, anime: anime),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Poster Image (Locked Aspect Ratio 2:3)
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.cardRadius,
                      border: _isHovered
                          ? Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.72),
                              width: 1.0,
                            )
                          : null,
                      boxShadow: _isHovered
                          ? [
                              BoxShadow(
                                color: colorScheme.primary.withValues(alpha: 0.24),
                                blurRadius: 16,
                                spreadRadius: 0,
                                offset: const Offset(0, 6),
                              ),
                              ...AppShadows.elevation2(context, accentColor: colorScheme.primary),
                            ]
                          : AppShadows.elevation1(context),
                    ),
                    child: ClipRRect(
                      borderRadius: AppRadius.cardRadius,
                      child: widget.heroTag != null
                          ? Hero(
                              tag: widget.heroTag!,
                              child: posterStack,
                            )
                          : posterStack,
                    ),
                  ),
                ),

                SizedBox(height: gap1),

                  // Title (Fixed height for uniform 2-line alignment)
                  SizedBox(
                    height: titleHeight,
                    child: Text(
                      anime.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: isCompact
                          ? theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                              fontSize: 11,
                            )
                          : theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                    ),
                  ),

                  SizedBox(height: gap2),

                  // Genres / Year (Fixed height for uniform 1-line alignment)
                  SizedBox(
                    height: subtitleHeight,
                    child: Text(
                      [
                        if (anime.seasonYear != null) anime.seasonYear.toString(),
                        if (anime.genres.isNotEmpty) AnimeL10nMapper.genre(l10n, anime.genres.first),
                      ].join(' • '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: isCompact ? 9.5 : 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  }

  Widget _buildPlaceholder(ColorScheme colorScheme) {
    final title = widget.anime.displayTitle;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.surfaceContainerHighest,
            colorScheme.surfaceContainer,
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.movie,
              size: 26,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 4),
            Text(
              title.isNotEmpty ? title[0] : 'A',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpcomingReleaseBadge(BuildContext context, AnimeModel anime, bool isCompact) {
    final l10n = context.l10n;
    final tag = anime.computedReleaseTag;
    final isProd = tag == 'In Production';
    final isAnnounced = tag == 'Just Announced';
    final displayTag = isProd
        ? l10n.releaseTagInProduction
        : (isAnnounced ? l10n.releaseTagJustAnnounced : tag);

    final Color bgColor;
    final Color textColor = Colors.white;
    final IconData icon;

    if (isProd) {
      bgColor = AppColors.adaptAccent(context, const Color(0xFFD97706)).withValues(alpha: 0.90);
      icon = Symbols.video_settings;
    } else if (isAnnounced) {
      bgColor = AppColors.adaptAccent(context, const Color(0xFF0284C7)).withValues(alpha: 0.90);
      icon = Symbols.campaign;
    } else {
      bgColor = AppColors.adaptAccent(context, const Color(0xFF059669)).withValues(alpha: 0.90);
      icon = Symbols.calendar_today;
    }

    final fontSize = isCompact ? 8.0 : 9.5;
    final iconSize = isCompact ? 9.0 : 11.0;
    final padH = isCompact ? 3.5 : 5.5;
    final padV = isCompact ? 1.5 : 2.5;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: textColor),
          const SizedBox(width: 3),
          Text(
            displayTag,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: textColor,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}
