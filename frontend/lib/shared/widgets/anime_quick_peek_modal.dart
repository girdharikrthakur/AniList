import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/in_app_trailer_dialog.dart';

/// Contrasted Quick-Peek overlay for inspecting anime metadata and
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
      barrierColor: Colors.black.withValues(alpha: 0.66),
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
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 480;

    final detailAsync = ref.watch(animeDetailProvider(anime.id));
    final detail = detailAsync.valueOrNull;

    final watchlistState = ref.watch(watchlistProvider);
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final showReminderAction = ref.watch(
      featureFlagsProvider.select(
        (f) => f.isNotificationsEnabled && f.isNotificationCardBellEnabled,
      ),
    );

    WatchlistEntryModel? watchlistEntry;
    if (watchlistState is WatchlistLoaded) {
      final match = watchlistState.data.items.where((e) => e.animeId == anime.id);
      if (match.isNotEmpty) {
        watchlistEntry = match.first;
      }
    }

    final displayTitle = detail?.displayTitle ?? anime.displayTitle;
    final bannerUrl =
        detail?.bannerImage ??
        anime.bannerImage ??
        detail?.coverImageLarge ??
        anime.coverImageLarge;
    final coverUrl =
        detail?.coverImageLarge ??
        anime.coverImageLarge ??
        detail?.coverImageMedium ??
        anime.coverImageMedium;
    final rawDesc =
        detail?.description ?? anime.description ?? anime.shortDescription ?? '';
    final cleanDesc = _stripHtml(rawDesc);
    final genres =
        (detail?.genres.isNotEmpty ?? false) ? detail!.genres : anime.genres;
    final episodes = detail?.episodes ?? anime.episodes;
    final format = detail?.format ?? anime.format;
    final year = detail?.seasonYear ?? anime.seasonYear;
    final rawAvgScore = detail?.avgScore ?? anime.avgScore;
    final avgScore = rawAvgScore != null
        ? (rawAvgScore > 10 ? rawAvgScore / 10 : rawAvgScore)
        : null;
    final imdbRating = detail?.imdbRating;
    final imdbVotes = detail?.imdbVotes;
    final studioName = detail?.mainStudioName;
    final trailerUrl = detail?.trailerUrl;

    // Distinct tonal tiers for strong visual separation across dark & light presets.
    final dialogBg = isDark
        ? Color.alphaBlend(
            colorScheme.surfaceContainerLow.withValues(alpha: 0.92),
            theme.scaffoldBackgroundColor,
          )
        : colorScheme.surface;
    final panelBg = isDark
        ? colorScheme.surfaceContainer
        : colorScheme.surfaceContainerLow;
    final footerBg = isDark
        ? colorScheme.surfaceContainerLow
        : colorScheme.surfaceContainerLow;
    final cardBorderColor = isDark
        ? colorScheme.outlineVariant.withValues(alpha: 0.42)
        : colorScheme.outlineVariant.withValues(alpha: 0.34);

    final backdropHeight = isCompact ? 116.0 : 136.0;
    final posterTopOffset = isCompact ? 46.0 : 54.0;
    final posterWidth = isCompact ? 94.0 : 114.0;
    final posterHeight = isCompact ? 136.0 : 164.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 24,
        vertical: 28,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Container(
            key: const Key('anime_quick_peek_modal'),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: dialogBg,
              borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.45),
                width: 1.25,
              ),
              boxShadow: AppShadows.customGlow(
                context,
                color: Colors.black,
                alpha: isDark ? 0.62 : 0.22,
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hero Banner & Prominent Framed Poster Header
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: backdropHeight,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (bannerUrl != null)
                              AniNetworkImage(
                                imageUrl: bannerUrl,
                                memCacheWidth: 960,
                                fit: BoxFit.cover,
                                showRetryOnError: false,
                                errorWidget: Container(
                                  color: colorScheme.surfaceContainerHighest,
                                ),
                              )
                            else
                              Container(
                                color: colorScheme.surfaceContainerHighest,
                              ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.34),
                                    dialogBg.withValues(alpha: 0.72),
                                    dialogBg,
                                  ],
                                  stops: const [0.0, 0.72, 1.0],
                                ),
                              ),
                            ),
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Material(
                                color: Colors.black.withValues(alpha: 0.60),
                                shape: CircleBorder(
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.24),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: IconButton(
                                  constraints: const BoxConstraints.tightFor(
                                    width: 34,
                                    height: 34,
                                  ),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Symbols.close,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                  tooltip: l10n.quickPeekCloseTooltip,
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                        child: Padding(
                          padding: EdgeInsets.only(top: posterTopOffset),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Enlarged Framed Poster
                              Container(
                                width: posterWidth,
                                height: posterHeight,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  borderRadius:
                                      AniSurfaceStyle.mediaBorderRadiusOf(
                                        context,
                                      ),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.24)
                                        : colorScheme.outlineVariant
                                            .withValues(alpha: 0.65),
                                    width: 1.4,
                                  ),
                                  boxShadow: AppShadows.customGlow(
                                    context,
                                    color: Colors.black,
                                    alpha: isDark ? 0.55 : 0.22,
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ),
                                child: coverUrl != null
                                    ? AniNetworkImage(
                                        imageUrl: coverUrl,
                                        memCacheWidth: 320,
                                        fit: BoxFit.cover,
                                        showRetryOnError: false,
                                        errorWidget: Container(
                                          color: colorScheme
                                              .surfaceContainerHighest,
                                          child: const Icon(
                                            Symbols.movie,
                                            size: 32,
                                          ),
                                        ),
                                      )
                                    : Container(
                                        color:
                                            colorScheme.surfaceContainerHighest,
                                        child: const Icon(
                                          Symbols.movie,
                                          size: 32,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 16),

                              // Title & Meta seated cleanly below banner edge on contrasted dialogBg
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    top: (backdropHeight - posterTopOffset) + 10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        displayTitle,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontSize: isCompact ? 15.5 : 17.0,
                                              fontWeight: FontWeight.w800,
                                              height: 1.22,
                                              color: colorScheme.onSurface,
                                            ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 5,
                                        children: [
                                          if (format != null)
                                            _MetaPill(
                                              label: AnimeL10nMapper.format(
                                                l10n,
                                                format,
                                              ),
                                              accent: true,
                                            ),
                                          if (episodes != null)
                                            _MetaPill(
                                              label: l10n.epsShort(episodes),
                                            ),
                                          if (year != null)
                                            _MetaPill(label: '$year'),
                                          if (studioName != null &&
                                              studioName.isNotEmpty)
                                            _MetaPill(
                                              label: studioName,
                                              accent: true,
                                            ),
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
                    ],
                  ),

                  // Body Sections with Clear Tonal Contrast
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Equal-Width Grid Metrics Row
                        _buildMetricsGrid(
                          context,
                          ref,
                          l10n: l10n,
                          colorScheme: colorScheme,
                          isDark: isDark,
                          panelBg: panelBg,
                          borderColor: cardBorderColor,
                          avgScore: avgScore,
                          imdbRating: imdbRating,
                          imdbVotes: imdbVotes,
                          isLoadingDetails: detailAsync.isLoading,
                          detail: detail,
                        ),

                        if (genres.isNotEmpty || cleanDesc.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: panelBg,
                              borderRadius:
                                  AniSurfaceStyle.panelBorderRadiusOf(context),
                              border: Border.all(color: cardBorderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (genres.isNotEmpty) ...[
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: genres.take(6).map((g) {
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? colorScheme
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.72)
                                              : colorScheme.surface,
                                          borderRadius:
                                              AniSurfaceStyle.badgeBorderRadiusOf(
                                                context,
                                              ),
                                          border: Border.all(
                                            color: colorScheme.outlineVariant
                                                .withValues(
                                                  alpha: isDark ? 0.42 : 0.35,
                                                ),
                                          ),
                                        ),
                                        child: Text(
                                          AnimeL10nMapper.genre(l10n, g),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: colorScheme.onSurface,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                                if (genres.isNotEmpty && cleanDesc.isNotEmpty)
                                  const SizedBox(height: 10),
                                if (cleanDesc.isNotEmpty)
                                  Text(
                                    cleanDesc,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurface
                                          .withValues(alpha: 0.86),
                                      height: 1.48,
                                      fontSize: 12.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 12),

                        // Grid / SpaceBetween Watchlist Control Strip
                        _buildWatchlistControls(
                          context,
                          ref,
                          watchlistEntry: watchlistEntry,
                          totalEpisodes: episodes,
                          isAuthenticated: isAuthenticated,
                          colorScheme: colorScheme,
                          dialogBg: dialogBg,
                          isDark: isDark,
                        ),
                      ],
                    ),
                  ),

                  // Distinct Contrasted Footer with Grid / SpaceBetween Action Buttons
                  Container(
                    key: const Key('quick_peek_footer_actions'),
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                    decoration: BoxDecoration(
                      color: footerBg,
                      border: Border(
                        top: BorderSide(color: cardBorderColor),
                      ),
                    ),
                    child: _buildFooterActions(
                      context,
                      l10n: l10n,
                      trailerUrl: trailerUrl,
                      showReminderAction: showReminderAction,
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

  Widget _buildMetricsGrid(
    BuildContext context,
    WidgetRef ref, {
    required dynamic l10n,
    required ColorScheme colorScheme,
    required bool isDark,
    required Color panelBg,
    required Color borderColor,
    required double? avgScore,
    required double? imdbRating,
    required String? imdbVotes,
    required bool isLoadingDetails,
    required dynamic detail,
  }) {
    final dna = ref.watch(tasteDnaProvider);
    final match = dna.computeMatch(detail ?? anime);
    final scoreColor = AppColors.adaptAccent(
      context,
      avgScore != null && avgScore >= 7.5
          ? AppColors.highRating
          : AppColors.midRating,
    );
    final imdbColor = AppColors.adaptAccent(context, const Color(0xFFF5C518));
    final showRatingSlot = imdbRating != null || isLoadingDetails;

    final tiles = <Widget>[
      _QuickPeekMetricTile(
        icon: Symbols.leaderboard,
        accentColor: scoreColor,
        label: l10n.quickPeekScore,
        value: avgScore != null ? avgScore.toStringAsFixed(1) : '--',
        backgroundColor: panelBg,
        borderColor: borderColor,
        isDark: isDark,
      ),
      if (showRatingSlot)
        _QuickPeekMetricTile(
          icon: Symbols.analytics,
          accentColor: imdbColor,
          label: l10n.quickPeekRating,
          value: imdbRating != null
              ? (imdbVotes != null
                    ? '${imdbRating.toStringAsFixed(1)} ($imdbVotes)'
                    : imdbRating.toStringAsFixed(1))
              : '...',
          backgroundColor: panelBg,
          borderColor: borderColor,
          isDark: isDark,
        ),
      Tooltip(
        message: match.reason,
        child: _QuickPeekMetricTile(
          icon: Symbols.radar,
          accentColor: colorScheme.primary,
          label: l10n.quickPeekMatch,
          value: '${match.scorePercent}%',
          backgroundColor: panelBg,
          borderColor: borderColor,
          isDark: isDark,
        ),
      ),
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }

  Widget _buildFooterActions(
    BuildContext context, {
    required dynamic l10n,
    required String? trailerUrl,
    required bool showReminderAction,
  }) {
    final controlHeight = context.aniSpacing.controlHeightMd;
    final hasTrailer = trailerUrl != null && trailerUrl.isNotEmpty;

    final trailerBtn = hasTrailer
        ? AniButton.outline(
            icon: Symbols.play_circle,
            label: l10n.quickPeekTrailer,
            isFullWidth: true,
            onPressed: () => showInAppTrailerDialog(
              context,
              title: anime.displayTitle,
              trailerUrl: trailerUrl,
            ),
          )
        : null;

    final notifyBtn = showReminderAction
        ? AnimeReminderBellButton(
            animeId: anime.id,
            animeTitle: anime.displayTitle,
            route: AppRoutes.animeDetailRoute(anime.id),
            label: 'Notify',
            expandWidth: true,
            height: controlHeight,
          )
        : null;

    final fullDetailsBtn = AniButton.primary(
      icon: Symbols.open_in_new,
      label: l10n.quickPeekFullDetails,
      isFullWidth: true,
      onPressed: () {
        Navigator.of(context).pop();
        context.push(
          AppRoutes.animeDetailRoute(anime.id),
          extra: anime,
        );
      },
    );

    final secondaryButtons = <Widget>[
      ?trailerBtn,
      ?notifyBtn,
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final canFitThreeInRow =
            secondaryButtons.length < 2 || constraints.maxWidth >= 430;
        if (canFitThreeInRow) {
          final allButtons = <Widget>[
            ...secondaryButtons,
            fullDetailsBtn,
          ];
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < allButtons.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: allButtons[i]),
              ],
            ],
          );
        }

        // Narrow screen with 3 actions: 2-column grid row on top, full-width primary CTA below
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < secondaryButtons.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: secondaryButtons[i]),
                ],
              ],
            ),
            const SizedBox(height: 10),
            fullDetailsBtn,
          ],
        );
      },
    );
  }

  Widget _buildWatchlistControls(
    BuildContext context,
    WidgetRef ref, {
    required WatchlistEntryModel? watchlistEntry,
    required int? totalEpisodes,
    required bool isAuthenticated,
    required ColorScheme colorScheme,
    required Color dialogBg,
    required bool isDark,
  }) {
    final l10n = context.l10n;
    if (watchlistEntry == null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: AniButton.tonal(
              icon: Symbols.play_arrow,
              label: l10n.quickPeekStartWatching,
              isFullWidth: true,
              onPressed: () =>
                  _handleAdd(context, ref, 'WATCHING', isAuthenticated),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AniButton.outline(
              icon: Symbols.bookmark_add,
              label: l10n.watchlistPlanToWatch,
              isFullWidth: true,
              onPressed: () =>
                  _handleAdd(context, ref, 'PLAN_TO_WATCH', isAuthenticated),
            ),
          ),
        ],
      );
    }

    final statusColor = _statusColor(watchlistEntry.status);
    final totalLabel =
        totalEpisodes != null && totalEpisodes > 0 ? '$totalEpisodes' : '?';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: isDark ? 0.14 : 0.09),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(
          color: statusColor.withValues(alpha: isDark ? 0.48 : 0.40),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.18),
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  ),
                  child: Icon(
                    Symbols.bookmark_added,
                    size: 15,
                    color: statusColor,
                    fill: 1,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    AnimeL10nMapper.watchlistStatus(l10n, watchlistEntry.status),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: dialogBg,
              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.42),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Symbols.remove, size: 16),
                  tooltip: l10n.quickPeekDecrementEp,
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
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '${l10n.epShort(watchlistEntry.progress)} / $totalLabel',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Symbols.add,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  tooltip: l10n.quickPeekIncrementEp,
                  onPressed: (totalEpisodes == null ||
                          totalEpisodes == 0 ||
                          watchlistEntry.progress < totalEpisodes)
                      ? () async {
                          final nextEp = watchlistEntry.progress + 1;
                          await ref
                              .read(watchlistProvider.notifier)
                              .incrementProgress(anime.id);
                          if (!context.mounted) return;
                          InAppNotification.success(
                            context,
                            l10n.quickPeekEpisodeRecorded(nextEp),
                          );
                        }
                      : null,
                ),
              ],
            ),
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
    final l10n = context.l10n;
    if (!isAuthenticated) {
      Navigator.of(context).pop();
      InAppNotification.info(context, l10n.quickPeekSignInPrompt);
      context.push(AppRoutes.login);
      return;
    }

    final ok = await ref.read(watchlistProvider.notifier).addToWatchlist(
          animeId: anime.id,
          status: status,
          progress: 0,
        );
    if (!context.mounted) return;
    if (ok) {
      InAppNotification.success(
        context,
        l10n.quickPeekAddedTo(AnimeL10nMapper.watchlistStatus(l10n, status)),
      );
    } else {
      InAppNotification.error(context, l10n.quickPeekUpdateFailed);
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: accent
            ? colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.12)
            : (isDark
                ? colorScheme.surfaceContainerHigh
                : colorScheme.surfaceContainerLow),
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(
          color: accent
              ? colorScheme.primary.withValues(alpha: 0.45)
              : colorScheme.outlineVariant
                  .withValues(alpha: isDark ? 0.42 : 0.32),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: accent ? colorScheme.primary : colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _QuickPeekMetricTile extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String label;
  final String value;
  final Color backgroundColor;
  final Color borderColor;
  final bool isDark;

  const _QuickPeekMetricTile({
    required this.icon,
    required this.accentColor,
    required this.label,
    required this.value,
    required this.backgroundColor,
    required this.borderColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.36 : 0.30),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.max,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.18 : 0.14),
              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
            ),
            child: Icon(icon, size: 15, color: accentColor, fill: 1),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
