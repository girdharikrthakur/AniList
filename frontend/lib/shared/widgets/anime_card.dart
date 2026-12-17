import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/scroll_activity_guard.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class AnimeCard extends StatefulWidget {
  final AnimeModel anime;
  final VoidCallback? onTap;
  final String? heroTag;
  final double? cardWidth;
  final bool coverOnly;
  final bool showDetailsOnHover;
  final bool showNewEpisodeOverlay;

  const AnimeCard({
    super.key,
    required this.anime,
    this.onTap,
    this.heroTag,
    this.cardWidth,
    this.coverOnly = false,
    this.showDetailsOnHover = false,
    this.showNewEpisodeOverlay = false,
  });

  static ({
    double padBottom,
    double gap1,
    double gap2,
    double titleHeight,
    double subtitleHeight,
    double titleFontSize,
    double titleLineHeight,
    double subtitleFontSize,
    double subtitleLineHeight,
  }) _footerMetrics({
    required bool isCompact,
    required double textScale,
  }) {
    final scale = textScale.clamp(1.0, 1.35);
    return (
      padBottom: isCompact ? 8.0 : 10.5,
      gap1: isCompact ? 6.5 : 9.0,
      gap2: isCompact ? 3.5 : 5.0,
      titleHeight: (isCompact ? 25.0 : 30.0) * scale,
      subtitleHeight: (isCompact ? 13.5 : 15.5) * scale,
      titleFontSize: isCompact ? 10.5 : 12.0,
      titleLineHeight: isCompact ? 1.15 : 1.20,
      subtitleFontSize: isCompact ? 9.0 : 10.5,
      subtitleLineHeight: 1.2,
    );
  }

  /// Computes the exact intrinsic height of an [AnimeCard] for a given width and text scale.
  static double computeHeight({
    required double cardWidth,
    double textScale = 1.0,
    bool coverOnly = false,
  }) {
    final posterWidth = (cardWidth - 2.0).clamp(0.0, double.infinity);
    if (coverOnly) {
      return (posterWidth * 1.5) + 2.0;
    }
    final isCompact = cardWidth < 120.0;
    final m = _footerMetrics(isCompact: isCompact, textScale: textScale);
    return (posterWidth * 1.5) +
        2.0 +
        m.gap1 +
        m.titleHeight +
        m.gap2 +
        m.subtitleHeight +
        m.padBottom +
        2.0;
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
    final hasProviderScope =
        context.getInheritedWidgetOfExactType<UncontrolledProviderScope>() !=
            null;
    final enableInteractiveHover =
        PlatformGuard.enableHoverEffects || widget.showDetailsOnHover;

    Widget buildForWidth(double width) {
        final isCompact = width < 120.0;
        final badgeOffset = isCompact ? 5.0 : 8.0;
        final badgePaddingH = isCompact ? 4.0 : 6.0;
        final badgePaddingV = isCompact ? 1.0 : 2.0;
        final badgeFontSize = isCompact ? 10.0 : 10.5;
        final scoreBadgeSize = isCompact ? 26.0 : 28.0;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        final m = AnimeCard._footerMetrics(isCompact: isCompact, textScale: textScale);

        final preferredCoverUrl = isCompact
            ? (anime.coverImageMedium ?? anime.coverImageLarge)
            : (anime.coverImageLarge ?? anime.coverImageMedium);
        final cardMemCacheWidth = PlatformGuard.resolvedCardMemCacheWidth(
          width,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          compact: isCompact,
        );
        final posterStack = Stack(
          fit: StackFit.expand,
          children: [
            if (preferredCoverUrl != null)
              AniNetworkImage(
                imageUrl: preferredCoverUrl,
                excludeFromSemantics: true,
                memCacheWidth: cardMemCacheWidth,
                fit: BoxFit.cover,
                showRetryOnError: false,
                placeholder: Container(
                  color: colorScheme.surfaceContainerHighest,
                ),
                errorWidget: _buildPlaceholder(colorScheme),
              )
            else
              _buildPlaceholder(colorScheme),

            if (!widget.coverOnly) ...[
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

              // Top-left Format Badge & Fixed Cover Dub Language Badge Row
              Positioned(
                top: badgeOffset,
                left: badgeOffset,
                child: _buildTopLeftOverlayRow(
                  context,
                  anime: anime,
                  hasProviderScope: hasProviderScope,
                  badgePaddingH: badgePaddingH,
                  badgePaddingV: badgePaddingV,
                  badgeFontSize: badgeFontSize,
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

              // Episode Count badge (or freshly dropped EP X · age pill on New Episodes rail)
              if (widget.showNewEpisodeOverlay && anime.latestEpisode != null)
                Positioned(
                  bottom: badgeOffset,
                  left: badgeOffset,
                  right: (anime.avgScore != null ||
                          anime.status == 'NOT_YET_RELEASED' ||
                          anime.releaseTag != null)
                      ? scoreBadgeSize + badgeOffset + 4
                      : badgeOffset,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: badgePaddingH,
                        vertical: badgePaddingV,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.65),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        !isCompact && anime.latestEpisodeAgeShort != null
                            ? 'EP ${anime.latestEpisode} · ${anime.latestEpisodeAgeShort}'
                            : 'EP ${anime.latestEpisode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: badgeFontSize,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                )
              else if (anime.episodes != null || (anime.effectiveAvailableEpisodes ?? 0) > 0)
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
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    ),
                    child: Text(
                      l10n.epsShort(
                        anime.episodes ?? anime.effectiveAvailableEpisodes!,
                      ),
                      style: TextStyle(
                        fontSize: badgeFontSize,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ] else if (widget.showDetailsOnHover && _isHovered) ...[
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.12),
                          Colors.black.withValues(alpha: 0.56),
                          Colors.black.withValues(alpha: 0.92),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (anime.avgScore != null) ...[
                            ScoreBadge(score: anime.avgScore, size: 26),
                            const SizedBox(height: 5),
                          ],
                          Text(
                            anime.displayTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              height: 1.18,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (anime.format != null) anime.format!,
                              if (anime.seasonYear != null) anime.seasonYear.toString(),
                              if (anime.episodes != null ||
                                  (anime.effectiveAvailableEpisodes ?? 0) > 0)
                                l10n.epsShort(
                                  anime.episodes ?? anime.effectiveAvailableEpisodes!,
                                ),
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (anime.genres.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              anime.genres
                                  .take(2)
                                  .map((g) => AnimeL10nMapper.genre(l10n, g))
                                  .join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],

            // Top-right NEW Episode Badge + Reminder Bell / Quick-Peek stacked cleanly below it
            Positioned(
              top: badgeOffset,
              right: badgeOffset,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!widget.coverOnly &&
                      widget.showNewEpisodeOverlay &&
                      anime.isNewEpisode)
                    Container(
                      key: ValueKey<String>('anime_new_badge_${anime.id}'),
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 5.0 : 6.5,
                        vertical: isCompact ? 1.5 : 2.0,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Text(
                        'NEW',
                        style: TextStyle(
                          fontSize: isCompact ? 7.5 : 9.0,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: colorScheme.onPrimary,
                          height: 1.1,
                        ),
                      ),
                    ),
                  hasProviderScope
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
                                      clipBehavior: PlatformGuard.cardClipBehavior,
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
                                clipBehavior: PlatformGuard.cardClipBehavior,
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
                ],
              ),
            ),
          ],
        );

        final ratingStr = anime.avgScore != null
            ? ', Rating ${(anime.avgScore! / 10).toStringAsFixed(1)}'
            : '';
        final semanticText = '${anime.displayTitle}, ${anime.format ?? "Anime"}$ratingStr';

        final isDark = theme.brightness == Brightness.dark;
        final padH = isCompact ? 8.0 : 10.0;
        final outerRadius = isCompact
            ? AniSurfaceStyle.mediaRadiusOf(context)
            : AniSurfaceStyle.cardRadiusOf(context);
        final restingBorderColor = isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.black.withValues(alpha: 0.14);

        final cardDecoration = BoxDecoration(
          gradient: AppSurfaces.cardGradient(context, hovered: _isHovered),
          borderRadius: BorderRadius.circular(outerRadius),
          border: Border.all(
            color: _isHovered
                ? colorScheme.primary.withValues(alpha: 0.72)
                : restingBorderColor,
            width: 1.0,
          ),
          boxShadow: _isHovered && !PlatformGuard.useLightweightShadows
              ? [
                  ...AppShadows.customGlow(
                    context,
                    color: colorScheme.primary,
                    alpha: 0.16,
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : (PlatformGuard.useLightweightShadows
                  ? const <BoxShadow>[]
                  : AppShadows.elevation1(context)),
        );

        final posterContent = widget.heroTag != null
            ? Hero(
                tag: widget.heroTag!,
                child: posterStack,
              )
            : posterStack;

        final clippedBody = ClipRRect(
          borderRadius: BorderRadius.circular(
            AniSurfaceStyle.innerRadius(outerRadius),
          ),
          clipBehavior: PlatformGuard.cardClipBehavior,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Poster Image spans exact container width without two-pass AspectRatio dry layout,
              // flexing cleanly if a grid slot enforces tight fractional height bounds.
              if (width.isFinite && width > 0)
                Flexible(
                  fit: FlexFit.loose,
                  child: SizedBox(
                    width: width,
                    height: width * 1.5,
                    child: posterContent,
                  ),
                )
              else
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: posterContent,
                ),

              if (!widget.coverOnly)
                Padding(
                  padding: EdgeInsets.fromLTRB(padH, m.gap1, padH, m.padBottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Title (Fixed height for uniform 2-line alignment)
                      SizedBox(
                        height: m.titleHeight,
                        child: Text(
                          anime.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: (isCompact
                                  ? theme.textTheme.labelMedium
                                  : theme.textTheme.titleSmall)
                              ?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: m.titleLineHeight,
                            fontSize: m.titleFontSize,
                          ),
                        ),
                      ),

                      SizedBox(height: m.gap2),

                      // Genres / Year (Fixed height for uniform 1-line alignment)
                      SizedBox(
                        height: m.subtitleHeight,
                        child: Text(
                          [
                            if (anime.seasonYear != null) anime.seasonYear.toString(),
                            if (anime.genres.isNotEmpty) AnimeL10nMapper.genre(l10n, anime.genres.first),
                          ].join(' • '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: m.subtitleFontSize,
                            height: m.subtitleLineHeight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );

        final pressable = AniPressable(
            onTap: widget.onTap,
            onLongPress: () => AnimeQuickPeekModal.show(context, anime: anime),
            onSecondaryTap: () => AnimeQuickPeekModal.show(context, anime: anime),
            child: DecoratedBox(
              decoration: cardDecoration,
              child: clippedBody,
            ),
          );

        return Semantics(
          label: semanticText,
          button: true,
          child: !enableInteractiveHover
              ? pressable
              : MouseRegion(
                  onEnter: (_) {
                    if (ScrollActivityGuard.isScrolling) return;
                    if (!_isHovered) setState(() => _isHovered = true);
                  },
                  onExit: (_) {
                    if (_isHovered) setState(() => _isHovered = false);
                  },
                  cursor: SystemMouseCursors.click,
                  child: pressable,
                ),
        );
    }

    if (widget.cardWidth != null) {
      return buildForWidth(widget.cardWidth!);
    }

    return LayoutBuilder(
      builder: (context, constraints) => buildForWidth(constraints.maxWidth),
    );
  }

  Widget _buildTopLeftOverlayRow(
    BuildContext context, {
    required AnimeModel anime,
    required bool hasProviderScope,
    required double badgePaddingH,
    required double badgePaddingV,
    required double badgeFontSize,
  }) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;

    Widget buildRow(String coverDubPref) {
      final dubCodes = anime.coverDubCodes(coverDubPref);
      if (anime.format == null && dubCodes.isEmpty) {
        return const SizedBox.shrink();
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (anime.format != null)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: badgePaddingH,
                vertical: badgePaddingV,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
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
          if (anime.format != null && dubCodes.isNotEmpty)
            const SizedBox(width: 4),
          if (dubCodes.isNotEmpty)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: badgePaddingH,
                vertical: badgePaddingV,
              ),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.92),
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
              ),
              child: Text(
                dubCodes.join(' · '),
                style: TextStyle(
                  fontSize: badgeFontSize,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onPrimary,
                  letterSpacing: 0.3,
                ),
              ),
            ),
        ],
      );
    }

    if (!hasProviderScope) {
      return buildRow('all');
    }
    return Consumer(
      builder: (context, ref, _) {
        final coverDubPref = ref.watch(
          userPreferencesProvider.select((p) => p.coverDubLanguage),
        );
        return buildRow(coverDubPref);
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
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        boxShadow: AppShadows.customGlow(
          context,
          color: Colors.black,
          alpha: 0.4,
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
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
