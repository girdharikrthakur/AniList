import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/shared/widgets/creator_studio_card_exporter.dart';
import 'package:anitrack/features/reports/widgets/report_issue_dialog.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/in_app_trailer_dialog.dart';
import 'package:anitrack/features/anime_detail/widgets/anime_journey_receipt_modal.dart';
import 'package:anitrack/features/anime_detail/widgets/anime_detail_sidebar_section.dart';
import 'package:anitrack/features/anime_detail/widgets/binge_planner_card.dart';
import 'package:anitrack/features/anime_detail/widgets/cast_details_modal.dart';
import 'package:anitrack/features/anime_detail/widgets/franchise_timeline_graph.dart';
import 'package:anitrack/features/anime_detail/widgets/smart_episode_guide.dart';
import 'package:anitrack/features/anime_detail/widgets/source_material_bridge_card.dart';
import 'package:anitrack/features/anime_detail/widgets/theme_song_vault_card.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_horizontal_scroll_arrows.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/features/anime_detail/widgets/anitrack_rating_bar.dart';
import 'package:anitrack/shared/widgets/genre_chip.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class AnimeDetailScreen extends ConsumerStatefulWidget {
  final int animeId;
  final AnimeModel? initialAnime;
  final String? heroTag;

  const AnimeDetailScreen({
    super.key,
    required this.animeId,
    this.initialAnime,
    this.heroTag,
  });

  @override
  ConsumerState<AnimeDetailScreen> createState() => _AnimeDetailScreenState();
}

class _AnimeDetailScreenState extends ConsumerState<AnimeDetailScreen> {
  static final RegExp _htmlTagStripRegex = RegExp(r'<[^>]*>|&[^;]+;');
  final ScrollController _mobileScrollController = AniScrollController();
  final ScrollController _desktopScrollController = AniScrollController();
  bool _isSynopsisExpanded = false;
  bool _isRefreshing = false;
  String _selectedLanguage = 'Japanese';
  Color? _ambientColor;
  String? _extractedForUrl;
  bool _isTransitionSettled = false;
  bool _watchedRouteTransition = false;
  VoidCallback? _cancelTransitionWatch;
  final Set<int> _autoHealedAnimeIds = <int>{};
  Timer? _bgSyncRefreshTimer;
  int _bgSyncRefreshCount = 0;
  late final DateTime _openedAt;

  FeatureFlagsState get _flags => ref.watch(featureFlagsProvider);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isTransitionSettled || _watchedRouteTransition) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _isTransitionSettled = true;
      return;
    }
    _watchedRouteTransition = true;
    var initializing = true;
    _cancelTransitionWatch = watchRouteTransitionSettled(
      route: ModalRoute.of(context),
      onSettled: () {
        if (_isTransitionSettled) return;
        if (initializing) {
          _isTransitionSettled = true;
        } else if (mounted) {
          setState(() => _isTransitionSettled = true);
        }
      },
    );
    initializing = false;
  }

  Future<void> _silentAutoHeal(AnimeDetailModel anime) async {
    if (_isRefreshing) return;
    final cache = ref.read(dataCacheServiceProvider);
    final cooldownKey = 'heal_${anime.id}';
    if (cache.isActionOnCooldown(cooldownKey, const Duration(hours: 24))) {
      return;
    }
    await cache.markActionCooldown(cooldownKey);
    try {
      await forceRefreshAnimeDetail(ref, anime.id);
    } catch (_) {
      // Silent background repair: keep rendered data usable if offline or cooling down.
    }
  }

  void _scheduleBgSyncRefresh() {
    if (!mounted || _isRefreshing || _bgSyncRefreshCount >= 1) return;
    _bgSyncRefreshTimer?.cancel();
    _bgSyncRefreshTimer = Timer(const Duration(milliseconds: 1800), () async {
      if (!mounted || _isRefreshing || _bgSyncRefreshCount >= 1) return;
      _bgSyncRefreshCount += 1;
      try {
        final cache = ref.read(dataCacheServiceProvider);
        await cache.deleteKey(CacheDomain.catalog, 'detail_${widget.animeId}');
        await cache.syncAfterLocalMutation(ref.read(dioProvider));
        if (mounted) {
          ref.invalidate(animeDetailProvider(widget.animeId));
        }
      } catch (_) {
        // Silent best-effort refresh; keep current UI intact if offline.
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _openedAt = DateTime.now().toUtc();

    Future.microtask(() {
      if (!mounted) return;
      ref.read(analyticsServiceProvider).trackAnimeView(widget.animeId);
    });
  }

  @override
  void dispose() {
    _bgSyncRefreshTimer?.cancel();
    _bgSyncRefreshTimer = null;
    _cancelTransitionWatch?.call();
    _cancelTransitionWatch = null;
    _mobileScrollController.dispose();
    _desktopScrollController.dispose();
    final elapsedMs = DateTime.now().toUtc().difference(_openedAt).inMilliseconds;
    try {
      ref.read(analyticsServiceProvider).trackAnimeDwell(widget.animeId, elapsedMs);
    } catch (_) {}
    super.dispose();
  }

  Future<void> _refreshData(AnimeDetailModel anime) async {
    if (_isRefreshing) return;
    _bgSyncRefreshTimer?.cancel();
    setState(() => _isRefreshing = true);
    InAppNotification.refreshing(context);
    try {
      await forceRefreshAnimeDetail(ref, anime.id);
      if (mounted) {
        InAppNotification.success(context, 'Refreshed successfully');
      }
    } catch (e) {
      if (mounted) {
        InAppNotification.error(
          context,
          AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'anime'),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _advanceEpisodeSmart(BuildContext context, AnimeDetailModel anime, int currentProgress) async {
    final skipFiller = ref.read(skipFillerModeProvider);
    final episodesAsync = ref.read(animeEpisodesProvider(anime.id));
    final episodes = episodesAsync.valueOrNull ?? anime.episodesList;

    if (skipFiller && episodes.isNotEmpty) {
      final sorted = [...episodes]..sort((a, b) => a.number.compareTo(b.number));
      final nextCanon = sorted.where(
        (ep) => ep.number > currentProgress && !ep.isFiller && !ep.isRecap,
      );
      if (nextCanon.isNotEmpty) {
        final targetEp = nextCanon.first.number;
        final skipped = targetEp - currentProgress - 1;
        if (skipped > 0) {
          final ok = await ref
              .read(watchlistProvider.notifier)
              .updateProgress(anime.id, targetEp);
          if (!context.mounted) return;
          if (ok) {
            InAppNotification.info(
              context,
              'Skipped $skipped filler episode${skipped == 1 ? '' : 's'} -> Ep $targetEp',
            );
          } else {
            InAppNotification.error(
              context,
              ref.read(watchlistProvider.notifier).lastErrorMessage ??
                  'Could not update episode progress',
            );
          }
          return;
        }
      }
    }

    final ok = await ref.read(watchlistProvider.notifier).incrementProgress(anime.id);
    if (!context.mounted || ok) return;
    final errMsg = ref.read(watchlistProvider.notifier).lastErrorMessage;
    if (errMsg != null) {
      InAppNotification.error(context, errMsg);
    }
  }

  Widget _buildAudioTracksStrip(BuildContext context, AnimeDetailModel anime) {
    if (!_flags.isDetailSectionEnabled('audio_tracks')) {
      return const SizedBox.shrink();
    }
    final languages = anime.availableLanguages;
    if (languages.isEmpty && anime.audioTracks.isEmpty) {
      return const SizedBox.shrink();
    }
    final colorScheme = Theme.of(context).colorScheme;
    final statusByLang = <String, String>{};
    for (final tr in anime.audioTracks) {
      statusByLang.putIfAbsent(tr.language.toLowerCase(), () => tr.dubStatus);
    }

    final displayLangs = languages.isNotEmpty
        ? languages
        : anime.audioTracks.map((t) => t.language).toSet().toList();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.record_voice_over, size: 14, color: colorScheme.primary),
              const SizedBox(width: 4),
              Text(
                'Audio:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          ...displayLangs.map((lang) {
            final lower = lang.toLowerCase();
            final isIndianDub = lower == 'hindi' || lower == 'tamil' || lower == 'telugu';
            final dubStatus = statusByLang[lower];
            final label = dubStatus == 'SIMULDUB'
                ? '$lang · Simuldub'
                : (isIndianDub ? '$lang Dub' : lang);
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isIndianDub
                    ? colorScheme.primary.withValues(alpha: 0.14)
                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                border: Border.all(
                  color: isIndianDub
                      ? colorScheme.primary.withValues(alpha: 0.4)
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isIndianDub ? FontWeight.w700 : FontWeight.w600,
                  color: isIndianDub ? colorScheme.primary : colorScheme.onSurface,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTasteMatchBadge(BuildContext context, AnimeDetailModel anime, ColorScheme colorScheme) {
    final dna = ref.watch(tasteDnaProvider);
    final match = dna.computeMatch(anime);
    final badgeColor = match.scorePercent >= 88
        ? const Color(0xFF10B981)
        : (match.scorePercent >= 75 ? colorScheme.primary : const Color(0xFFF59E0B));

    return Tooltip(
      message: match.reason,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.14),
          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
          border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.radar, size: 14, color: badgeColor),
            const SizedBox(width: 4),
            Text(
              '${match.scorePercent}% Match',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 11.5,
                color: badgeColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _extractPalette(String? imageUrl) async {
    if (!_isTransitionSettled || imageUrl == null || imageUrl == _extractedForUrl) return;
    _extractedForUrl = imageUrl;

    final brightness = Theme.of(context).brightness;
    final cached = AmbientImagePaletteCache.getCached(imageUrl, brightness);
    if (cached != null) {
      setState(() => _ambientColor = cached.primary);
      return;
    }

    try {
      final palette = await AmbientImagePaletteCache.resolve(
        imageUrl,
        brightness: brightness,
      );
      if (palette != null && mounted && _extractedForUrl == imageUrl) {
        setState(() {
          _ambientColor = palette.primary;
        });
      }
    } catch (_) {}
  }

  Widget _buildDetailPosterHero({
    required BuildContext context,
    required String? imageUrl,
    required BorderRadius borderRadius,
    required List<BoxShadow> boxShadow,
    required int memCacheWidth,
    double? width,
    double? height,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final imageChild = imageUrl != null
        ? AniNetworkImage(
            imageUrl: imageUrl,
            memCacheWidth: memCacheWidth,
            height: height,
            fit: BoxFit.cover,
            useShimmerPlaceholder: widget.heroTag == null,
          )
        : Container(
            color: colorScheme.surfaceContainerHighest,
            height: height,
          );

    final Widget heroOrImage = widget.heroTag != null
        ? Hero(
            tag: widget.heroTag!,
            child: imageChild,
          )
        : imageChild;

    final Widget clipped = ClipRRect(
      borderRadius: borderRadius,
      child: width != null || height != null
          ? SizedBox(width: width, height: height, child: heroOrImage)
          : heroOrImage,
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: boxShadow,
      ),
      child: clipped,
    );
  }

  Widget _buildAppBarButton({
    required Widget icon,
    required String tooltip,
    required VoidCallback onPressed,
    required ColorScheme colorScheme,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.88),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }

  void _showSetProgressModal(
    BuildContext context,
    int animeId,
    int currentProgress,
    int? availableEpisodes, {
    int? totalEpisodes,
  }) {
    final l10n = context.l10n;
    int selectedVal = currentProgress;
    double sliderVal = currentProgress.toDouble();
    final maxSelectable = availableEpisodes != null
        ? (availableEpisodes > currentProgress ? availableEpisodes : currentProgress)
        : (currentProgress + 24).clamp(24, 5000);
    final sliderMax = maxSelectable > 0 ? maxSelectable.toDouble() : 1.0;
    final canSlide = maxSelectable > 0;

    AniDialog.show(
      context: context,
      icon: Symbols.edit_note,
      title: l10n.detailUpdateProgressTitle,
      subtitle: (totalEpisodes != null &&
              availableEpisodes != null &&
              availableEpisodes < totalEpisodes)
          ? 'Out of $availableEpisodes available ($totalEpisodes total)'
          : availableEpisodes != null
              ? 'Out of $availableEpisodes episodes'
              : 'Custom progress',
      maxWidth: 420,
      child: StatefulBuilder(
        builder: (dialogCtx, setModalState) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          return RepaintBoundary(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Episode $selectedVal ${availableEpisodes != null ? 'of $availableEpisodes' : ''}',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                SliderTheme(
                  data: SliderTheme.of(dialogCtx).copyWith(
                    trackHeight: 4.5,
                    tickMarkShape: SliderTickMarkShape.noTickMark,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                  ),
                  child: Slider(
                    value: sliderVal.clamp(0.0, sliderMax),
                    min: 0,
                    max: sliderMax,
                    onChanged: canSlide
                        ? (val) {
                            setModalState(() {
                              sliderVal = val;
                              selectedVal = val.round();
                            });
                          }
                        : null,
                    onChangeEnd: canSlide
                        ? (val) {
                            setModalState(() {
                              selectedVal = val.round();
                              sliderVal = selectedVal.toDouble();
                            });
                          }
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Decrease episode progress',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Symbols.remove, size: 16),
                      onPressed: selectedVal > 0
                          ? () => setModalState(() {
                                selectedVal--;
                                sliderVal = selectedVal.toDouble();
                              })
                          : null,
                    ),
                    const SizedBox(width: 14),
                    IconButton.filledTonal(
                      tooltip: 'Increase episode progress',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Symbols.add, size: 16),
                      onPressed: (availableEpisodes == null || selectedVal < availableEpisodes)
                          ? () => setModalState(() {
                                selectedVal++;
                                sliderVal = selectedVal.toDouble();
                              })
                          : null,
                    ),
                    if (availableEpisodes != null && availableEpisodes > 0) ...[
                      const SizedBox(width: 12),
                      AniButton.outline(
                        size: AniButtonSize.small,
                        label: 'All ($availableEpisodes)',
                        onPressed: () => setModalState(() {
                          selectedVal = availableEpisodes;
                          sliderVal = selectedVal.toDouble();
                        }),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
      actionsBuilder: (dialogCtx) => [
        AniButton.ghost(
          onPressed: () => AniDialog.pop(dialogCtx),
          label: l10n.cancel,
        ),
        AniButton.primary(
          onPressed: () async {
            final ok = await ref
                .read(watchlistProvider.notifier)
                .updateProgress(animeId, selectedVal);
            if (!dialogCtx.mounted) return;
            AniDialog.pop(dialogCtx);
            if (!context.mounted) return;
            if (ok) {
              InAppNotification.success(
                context,
                l10n.quickPeekEpisodeRecorded(selectedVal),
              );
            } else {
              InAppNotification.error(
                context,
                ref.read(watchlistProvider.notifier).lastErrorMessage ??
                    'Could not save episode progress',
              );
            }
          },
          label: l10n.detailSaveProgress,
        ),
      ],
    );
  }

  void _openScreenshotLightbox(BuildContext context, String imageUrl) {
    showAniDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.8),
      blurSigma: 16.0,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Center(
              child: ClipRRect(
                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                child: InteractiveViewer(
                  maxScale: 4.0,
                  child: AniNetworkImage(
                    imageUrl: imageUrl,
                    memCacheWidth: 1440,
                    fit: BoxFit.contain,
                    useShimmerPlaceholder: true,
                    showRetryOnError: true,
                    showRetryLabel: true,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton.filled(
                tooltip: 'Close image preview',
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Symbols.close, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _watchlistStatusColor(String status) {
    return switch (status) {
      'WATCHING' => AppColors.watching,
      'REWATCHING' => AppColors.rewatching,
      'PLAN_TO_WATCH' => AppColors.planToWatch,
      'COMPLETED' => AppColors.completed,
      'PAUSED' || 'ON_HOLD' => AppColors.paused,
      'DROPPED' => AppColors.dropped,
      _ => AppColors.planToWatch,
    };
  }

  Future<void> _showWatchlistModal(AnimeDetailModel anime) async {
    WatchlistEntryModel? currentEntry;
    final wlState = ref.read(watchlistProvider);
    if (wlState is WatchlistLoaded) {
      currentEntry = wlState.data.items.where((e) => e.animeId == anime.id).firstOrNull;
    } else if (wlState is WatchlistLoading && wlState.cachedData != null) {
      currentEntry = wlState.cachedData!.items.where((e) => e.animeId == anime.id).firstOrNull;
    }

    const options = <AniSelectionOption<String>>[
      (
        value: 'WATCHING',
        label: 'Watching',
        sublabel: 'Currently airing or binging episodes',
        icon: Symbols.play_circle,
      ),
      (
        value: 'REWATCHING',
        label: 'Rewatching',
        sublabel: 'Rewatching a completed series',
        icon: Symbols.replay,
      ),
      (
        value: 'PLAN_TO_WATCH',
        label: 'Plan to Watch',
        sublabel: 'Saved in your upcoming queue',
        icon: Symbols.bookmark,
      ),
      (
        value: 'COMPLETED',
        label: 'Completed',
        sublabel: 'Finished all episodes',
        icon: Symbols.check_circle,
      ),
      (
        value: 'PAUSED',
        label: 'Paused',
        sublabel: 'Paused for later viewing',
        icon: Symbols.pause_circle,
      ),
      (
        value: 'DROPPED',
        label: 'Dropped',
        sublabel: 'Discontinued watching',
        icon: Symbols.cancel,
      ),
    ];

    final subtitle = currentEntry != null
        ? 'Update status for "${anime.displayTitle}"'
        : 'Add "${anime.displayTitle}" to your watchlist';

    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;
    final selectedStatus = isWide
        ? await AniDialog.select<String>(
            context: context,
            icon: Symbols.bookmark,
            title: 'Watchlist Status',
            subtitle: subtitle,
            selectedValue: currentEntry?.status,
            optionColor: _watchlistStatusColor,
            options: options,
          )
        : await AniBottomSheet.show<String>(
            context: context,
            icon: Symbols.bookmark,
            title: 'Watchlist Status',
            subtitle: subtitle,
            initialChildSize: 0.55,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Builder(
                builder: (sheetCtx) => AniSelectionOptionList<String>(
                  options: options,
                  selectedValue: currentEntry?.status,
                  optionColor: _watchlistStatusColor,
                  onSelected: (value) => Navigator.of(sheetCtx).pop(value),
                ),
              ),
            ),
          );

    if (selectedStatus == null || !mounted) return;
    if (currentEntry != null && selectedStatus == currentEntry.status) return;

    final statusLabel = options.firstWhere((o) => o.value == selectedStatus).label;
    final isAuthenticated = ref.read(isAuthenticatedProvider);
    final success = currentEntry != null
        ? await ref.read(watchlistProvider.notifier).updateStatus(anime.id, selectedStatus)
        : await ref.read(watchlistProvider.notifier).addToWatchlist(
              animeId: anime.id,
              status: selectedStatus,
            );
    if (!mounted) return;
    if (success) {
      InAppNotification.success(
        context,
        currentEntry != null ? 'Updated status to $statusLabel' : 'Added to $statusLabel',
      );
    } else {
      InAppNotification.warning(
        context,
        isAuthenticated
            ? 'Could not update watchlist for "${anime.displayTitle}"'
            : 'Sign in to save anime to your cloud watchlist',
      );
    }
  }

  Widget _buildLanguageChip(String lang, String label, ColorScheme colorScheme) {
    final isSelected = _selectedLanguage.toLowerCase() == lang.toLowerCase();
    return AniFilterChip(
      isSelected: isSelected,
      label: label,
      icon: Symbols.translate,
      onTap: () => setState(() => _selectedLanguage = lang),
    );
  }

  Widget _buildSectionTitleRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Row(
            children: [
              Icon(icon, size: 20, color: colorScheme.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    );
  }

  Widget _buildSpecTile(BuildContext context, IconData icon, String label, String value) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: AppSurfaces.cardDecoration(context, radius: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 9.0,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.45,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 13.5, color: colorScheme.primary),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeySpecsGrid(
    BuildContext context,
    AnimeDetailModel anime, {
    required int columns,
    bool includeAired = false,
  }) {
    final l10n = context.l10n;
    final specs = <({IconData icon, String label, String value})>[
      if (anime.mainStudioName != null)
        (icon: Symbols.apartment, label: l10n.detailStudio, value: anime.mainStudioName!),
      if (anime.premieredMonthText != null)
        (icon: Symbols.calendar_month, label: l10n.detailPremiered, value: anime.premieredMonthText!),
      if (anime.finishedMonthText != null)
        (
          icon: anime.status?.toUpperCase() == 'FINISHED'
              ? Symbols.event_available
              : Symbols.radio_button_checked,
          label: anime.status?.toUpperCase() == 'FINISHED' ? l10n.statusFinished : l10n.searchStatusLabel,
          value: anime.finishedMonthText!,
        )
      else if (anime.status != null)
        (
          icon: Symbols.radio_button_checked,
          label: l10n.searchStatusLabel,
          value: AnimeL10nMapper.airingStatus(l10n, anime.status),
        ),
      if (anime.episodes != null)
        (icon: Symbols.video_library, label: l10n.detailEpisodes, value: l10n.epsShort(anime.episodes!)),
      if (anime.duration != null)
        (icon: Symbols.timer, label: l10n.detailDuration, value: '${anime.duration} mins'),
      if (anime.originalSource != null && anime.originalSource!.trim().isNotEmpty)
        (
          icon: Symbols.menu_book,
          label: l10n.detailSource,
          value: anime.originalSource!.replaceAll('_', ' '),
        ),
      if (anime.countryOfOrigin != null && anime.countryOfOrigin!.trim().isNotEmpty)
        (icon: Symbols.public, label: 'Country', value: anime.countryOfOrigin!),
      if ((anime.broadcastDay != null && anime.broadcastDay!.trim().isNotEmpty) ||
          (anime.broadcastTime != null && anime.broadcastTime!.trim().isNotEmpty))
        (
          icon: Symbols.schedule,
          label: 'Broadcast',
          value: [anime.broadcastDay, anime.broadcastTime]
              .where((v) => v != null && v.trim().isNotEmpty)
              .join(' '),
        ),
      if (includeAired && anime.airedString != null && anime.airedString!.isNotEmpty)
        (icon: Symbols.date_range, label: l10n.detailAiredPeriod, value: anime.airedString!),
    ];

    if (specs.isEmpty) return const SizedBox.shrink();

    final rows = <Widget>[];
    for (int i = 0; i < specs.length; i += columns) {
      final rowCells = <Widget>[];
      for (int c = 0; c < columns; c++) {
        if (c > 0) rowCells.add(const SizedBox(width: 6));
        if (i + c < specs.length) {
          final item = specs[i + c];
          rowCells.add(
            Expanded(
              child: _buildSpecTile(context, item.icon, item.label, item.value),
            ),
          );
        } else {
          rowCells.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      if (i > 0) rows.add(const SizedBox(height: 6));
      rows.add(
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rowCells,
        ),
      );
    }

    return Column(
      key: const ValueKey('detail_key_specs_grid'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  Widget _buildAlternativeTitlesSection(BuildContext context, AnimeDetailModel anime) {
    if (!_flags.isDetailSectionEnabled('alt_titles')) return const SizedBox.shrink();
    final primaryTitles = {
      anime.displayTitle.trim().toLowerCase(),
      if (anime.titleRomaji.trim().isNotEmpty) anime.titleRomaji.trim().toLowerCase(),
      if (anime.titleEnglish != null) anime.titleEnglish!.trim().toLowerCase(),
      if (anime.titleNative != null) anime.titleNative!.trim().toLowerCase(),
    };
    final altTitles = anime.synonyms
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && !primaryTitles.contains(s.toLowerCase()))
        .toList();
    if (altTitles.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitleRow(
            context,
            icon: Symbols.translate,
            title: 'Alternative Titles',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: altTitles.take(10).map((title) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: AppSurfaces.cardDecoration(context, radius: 6),
                child: Text(
                  title,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffSection(BuildContext context, AnimeDetailModel anime) {
    if (!_flags.isDetailSectionEnabled('staff') || anime.staff.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitleRow(
            context,
            icon: Symbols.badge,
            title: 'Staff & Creators',
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: AniHorizontalScrollArrows(
              arrowSize: 26,
              builder: (context, scrollCtrl) => ListView.separated(
                controller: scrollCtrl,
                scrollDirection: Axis.horizontal,
                itemCount: anime.staff.length.clamp(0, 16),
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final member = anime.staff[index];
                  return Container(
                    width: 185,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: AppSurfaces.panelDecoration(context),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: member.imageUrl != null
                                ? AniNetworkImage(
                                    imageUrl: member.imageUrl!,
                                    memCacheWidth: 80,
                                    fit: BoxFit.cover,
                                    showRetryOnError: false,
                                    placeholder: Container(color: colorScheme.surfaceContainerHighest),
                                    errorWidget: Container(
                                      color: colorScheme.surfaceContainerHighest,
                                      child: const Icon(Symbols.person, size: 18),
                                    ),
                                  )
                                : Container(
                                    color: colorScheme.surfaceContainerHighest,
                                    child: const Icon(Symbols.person, size: 18),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                member.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              if (member.role != null && member.role!.isNotEmpty)
                                Text(
                                  member.role!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchlistAndTrailerActions(
    BuildContext context,
    AnimeDetailModel anime,
    WatchlistEntryModel? entry, {
    bool stacked = false,
  }) {
    final l10n = context.l10n;
    final hasTrailer = _flags.isDetailSectionEnabled('trailer') &&
        anime.trailerUrl != null &&
        anime.trailerUrl!.isNotEmpty;
    final statusLabel = entry != null
        ? AnimeL10nMapper.watchlistStatus(l10n, entry.status)
        : l10n.detailAddToWatchlist;

    final watchlistButton = entry == null
        ? AniButton.primary(
            onPressed: () => _showWatchlistModal(anime),
            icon: Symbols.bookmark_add,
            label: l10n.detailAddToWatchlist,
            size: AniButtonSize.medium,
            isFullWidth: true,
          )
        : AniButton.tonal(
            onPressed: () => _showWatchlistModal(anime),
            icon: Symbols.check,
            trailingIcon: Symbols.edit,
            label: statusLabel,
            size: AniButtonSize.medium,
            isFullWidth: true,
          );

    Future<void> openTrailer() async {
      await showInAppTrailerDialog(
        context,
        title: anime.displayTitle,
        trailerUrl: anime.trailerUrl!,
      );
    }

    if (!hasTrailer) {
      return SizedBox(width: double.infinity, child: watchlistButton);
    }

    final trailerThumb = anime.trailerThumbnail;
    final hasTrailerThumb = trailerThumb != null && trailerThumb.isNotEmpty;
    final trailerButton = AniButton.outline(
      onPressed: openTrailer,
      icon: Symbols.smart_display,
      label: l10n.detailWatchTrailer,
      size: AniButtonSize.medium,
      isFullWidth: true,
    );

    final trailerPreview = hasTrailerThumb
        ? GestureDetector(
            onTap: openTrailer,
            child: ClipRRect(
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
              child: SizedBox(
                height: 112,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AniNetworkImage(
                      imageUrl: trailerThumb,
                      memCacheWidth: 480,
                      fit: BoxFit.cover,
                      showRetryOnError: false,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.black.withValues(alpha: 0.58),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: AniSurfaceStyle.toastBorderRadiusOf(context),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Symbols.play_arrow, color: Colors.white, size: 18),
                            const SizedBox(width: 4),
                            Text(
                              l10n.detailWatchTrailer,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        : null;

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          watchlistButton,
          const SizedBox(height: 10),
          if (trailerPreview != null) trailerPreview else trailerButton,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: watchlistButton),
            const SizedBox(width: 10),
            Expanded(child: trailerButton),
          ],
        ),
        if (trailerPreview != null) ...[
          const SizedBox(height: 10),
          trailerPreview,
        ],
      ],
    );
  }

  Widget _buildEpisodeProgressCard(
    BuildContext context,
    AnimeDetailModel anime,
    WatchlistEntryModel entry,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: AppSurfaces.cardDecoration(context, radius: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Symbols.playlist_play, size: 16, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Episode Progress',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              InkWell(
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                onTap: () => _showSetProgressModal(
                  context,
                  anime.id,
                  entry.progress,
                  anime.effectiveAvailableEpisodes,
                  totalEpisodes: anime.episodes,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${entry.progress} / ${anime.episodes ?? '?'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Symbols.edit, size: 14, color: colorScheme.primary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (anime.episodes != null && anime.episodes! > 0)
                        ? (entry.progress / anime.episodes!).clamp(0.0, 1.0)
                        : 0.0,
                    minHeight: 6,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                iconSize: 17,
                icon: const Icon(Symbols.add),
                tooltip: '+1 Episode',
                onPressed: () {
                  _advanceEpisodeSmart(context, anime, entry.progress);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUtilityActionsGrid(BuildContext context, AnimeDetailModel anime) {
    final actions = <Widget>[
      if (_flags.isFeatureEnabled('journey_receipt'))
        AniButton.tonal(
          size: AniButtonSize.small,
          label: 'Journey Receipt',
          icon: Symbols.receipt_long,
          isFullWidth: true,
          onPressed: () => AnimeJourneyReceiptModal.show(context, anime.id),
        ),
      if (_flags.isFeatureEnabled('calendar_sync') && anime.status == 'RELEASING')
        AniButton.outline(
          size: AniButtonSize.small,
          label: 'Calendar Sync',
          icon: Symbols.calendar_add_on,
          isFullWidth: true,
          onPressed: () {
            final title = Uri.encodeComponent('${anime.displayTitle} - Simulcast');
            final details = Uri.encodeComponent('Tracked on AniTrack: ${anime.displayTitle}');
            final gCalUrl = 'https://calendar.google.com/calendar/render?action=TEMPLATE&text=$title&details=$details';
            safeLaunchExternalUrl(
              gCalUrl,
              context: context,
              failureMessage: 'Could not open calendar link.',
            );
          },
        ),
      if (_flags.isFeatureEnabled('creator_studio'))
        AniButton.outline(
          size: AniButtonSize.small,
          label: 'Social Card',
          icon: Symbols.palette,
          isFullWidth: true,
          onPressed: () => CreatorStudioCardExporter.show(context, anime: anime),
        ),
    ];

    if (actions.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        if (actions.length == 1) {
          return actions.first;
        }
        if (constraints.maxWidth >= 460 || actions.length == 2) {
          final children = <Widget>[];
          for (int i = 0; i < actions.length; i++) {
            if (i > 0) children.add(const SizedBox(width: 10));
            children.add(Expanded(child: actions[i]));
          }
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: children,
          );
        }

        // Narrow screen with 3 buttons: 2-column grid + full-width bottom button
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: actions[0]),
                const SizedBox(width: 10),
                Expanded(child: actions[1]),
              ],
            ),
            const SizedBox(height: 10),
            actions[2],
          ],
        );
      },
    );
  }

  AnimeDetailModel _tempModelFromInitial() {
    final initial = widget.initialAnime!;
    return AnimeDetailModel(
      id: initial.id,
      anilistId: initial.anilistId,
      malId: initial.malId,
      titleRomaji: initial.titleRomaji,
      titleEnglish: initial.titleEnglish,
      titleNative: initial.titleNative,
      description: initial.shortDescription ?? initial.description,
      shortDescription: initial.shortDescription,
      coverImageLarge: initial.coverImageLarge ?? initial.coverImageMedium,
      coverImageMedium: initial.coverImageMedium,
      bannerImage: initial.bannerImage,
      status: initial.status,
      format: initial.format,
      episodes: initial.episodes,
      duration: initial.duration,
      season: initial.season,
      seasonYear: initial.seasonYear,
      avgScore: initial.avgScore,
      popularity: initial.popularity,
      genres: initial.genres,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(bgSyncHintSignalProvider, (prev, next) {
      if (prev != null && next != prev) {
        _scheduleBgSyncRefresh();
      }
    });
    final detailAsync = ref.watch(animeDetailProvider(widget.animeId));

    return AmbientGlassSurface(
      primaryAccent: _ambientColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 768.0;
          return detailAsync.when(
            skipLoadingOnReload: true,
            data: (anime) {
              final img = anime.coverImageLarge ?? anime.bannerImage;
              if (_isTransitionSettled && img != null && _extractedForUrl != img) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _extractPalette(img));
              }
              if (!_isRefreshing &&
                  anime.needsMetadataHeal &&
                  !_autoHealedAnimeIds.contains(anime.id)) {
                _autoHealedAnimeIds.add(anime.id);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _silentAutoHeal(anime);
                });
              }
              return isWide
                  ? _buildDesktopLayout(context, anime, availableWidth: constraints.maxWidth)
                  : _buildMobileLayout(context, anime);
            },
            loading: () {
              if (widget.initialAnime != null) {
                final tempModel = _tempModelFromInitial();
                return isWide
                    ? _buildDesktopLayout(
                        context,
                        tempModel,
                        isLoadingDeepData: true,
                        availableWidth: constraints.maxWidth,
                      )
                    : _buildMobileLayout(context, tempModel, isLoadingDeepData: true);
              }
              return ShimmerTickerScope(
                child: _buildDetailSkeleton(context, isWide),
              );
            },
            error: (err, _) {
              if (widget.initialAnime != null) {
                final tempModel = _tempModelFromInitial();
                return isWide
                    ? _buildDesktopLayout(
                        context,
                        tempModel,
                        isLoadingDeepData: false,
                        detailError: err,
                        availableWidth: constraints.maxWidth,
                      )
                    : _buildMobileLayout(
                        context,
                        tempModel,
                        isLoadingDeepData: false,
                        detailError: err,
                      );
              }

              return Scaffold(
                appBar: AppBar(
                  title: Text(context.l10n.detailTitle),
                  leading: IconButton(
                    icon: const Icon(Symbols.arrow_back),
                    tooltip: 'Back',
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(AppRoutes.discover);
                      }
                    },
                  ),
                ),
                body: ErrorStateWidget.fromError(
                  error: err,
                  subject: 'anime',
                  onRetry: () {
                    ref.invalidate(animeDetailProvider(widget.animeId));
                  },
                  secondaryLabel: context.l10n.detailBackToDiscover,
                  onSecondaryAction: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.discover);
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDetailSkeleton(BuildContext context, bool isWide) {
    if (isWide) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Symbols.arrow_back),
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 290,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ShimmerBox(width: 290, height: 410, borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context)),
                        const SizedBox(height: 16),
                        ShimmerBox(width: 290, height: 46, borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context)),
                        const SizedBox(height: 16),
                        SkeletonSurfaceCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  ShimmerBox(width: 72, height: 14, borderRadius: BorderRadius.circular(4)),
                                  ShimmerBox(width: 84, height: 14, borderRadius: BorderRadius.circular(4)),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  ShimmerBox(width: 64, height: 14, borderRadius: BorderRadius.circular(4)),
                                  ShimmerBox(width: 96, height: 14, borderRadius: BorderRadius.circular(4)),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  ShimmerBox(width: 80, height: 14, borderRadius: BorderRadius.circular(4)),
                                  ShimmerBox(width: 68, height: 14, borderRadius: BorderRadius.circular(4)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 32),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(width: double.infinity, height: 220, borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context)),
                        const SizedBox(height: 16),
                        ShimmerBox(width: 320, height: 32, borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            ShimmerBox(width: 60, height: 24, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                            const SizedBox(width: 8),
                            ShimmerBox(width: 90, height: 24, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                            const SizedBox(width: 8),
                            ShimmerBox(width: 80, height: 24, borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context)),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SkeletonSurfaceCard(
                          padding: EdgeInsets.all(context.aniSpacing.cardPad),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerBox(width: double.infinity, height: 13, borderRadius: BorderRadius.circular(4)),
                              const SizedBox(height: 8),
                              ShimmerBox(width: double.infinity, height: 13, borderRadius: BorderRadius.circular(4)),
                              const SizedBox(height: 8),
                              ShimmerBox(width: 260, height: 13, borderRadius: BorderRadius.circular(4)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        _buildCharacterSkeletonRow(itemWidth: 115),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: double.infinity, height: 200, borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context)),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 115, height: 168, borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShimmerBox(width: double.infinity, height: 24, borderRadius: BorderRadius.circular(4)),
                            const SizedBox(height: 8),
                            ShimmerBox(width: 120, height: 14, borderRadius: BorderRadius.circular(4)),
                            const SizedBox(height: 12),
                            ShimmerBox(width: 70, height: 20, borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(child: ShimmerBox(width: 340, height: 44, borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context))),
                  const SizedBox(height: 16),
                  SkeletonSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(width: double.infinity, height: 12, borderRadius: BorderRadius.circular(4)),
                        const SizedBox(height: 8),
                        ShimmerBox(width: double.infinity, height: 12, borderRadius: BorderRadius.circular(4)),
                        const SizedBox(height: 8),
                        ShimmerBox(width: 190, height: 12, borderRadius: BorderRadius.circular(4)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildCharacterSkeletonRow(itemWidth: 110),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGallerySkeletonRow({required double height, required double itemWidth}) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => SkeletonSurfaceCard(
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: ShimmerBox(
            width: itemWidth,
            height: height,
            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          ),
        ),
      ),
    );
  }

  Widget _buildCharacterSkeletonRow({required double itemWidth}) {
    return SizedBox(
      height: 160,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => SizedBox(
          width: itemWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerBox(
                width: itemWidth,
                height: 112,
                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
              ),
              const SizedBox(height: 8),
              ShimmerBox(width: itemWidth * 0.85, height: 12, borderRadius: BorderRadius.circular(4)),
              const SizedBox(height: 5),
              ShimmerBox(width: itemWidth * 0.55, height: 10, borderRadius: BorderRadius.circular(4)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailErrorBanner(BuildContext context, Object error) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final detailMessage = AppErrorFormatter.friendlyMessage(
      error,
      fallbackSubject: 'anime details',
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.25),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(
          color: colorScheme.error.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(Symbols.cloud_off, size: 18, color: colorScheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unable to refresh full details',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                Text(
                  detailMessage,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AniButton.tonal(
            size: AniButtonSize.small,
            icon: Symbols.refresh,
            label: 'Retry',
            onPressed: () => ref.invalidate(animeDetailProvider(widget.animeId)),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    AnimeDetailModel anime, {
    bool isLoadingDeepData = false,
    Object? detailError,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final watchlistState = ref.watch(watchlistProvider);
    WatchlistEntryModel? entry;
    if (watchlistState is WatchlistLoaded) {
      final idx = watchlistState.data.items.indexWhere((e) => e.animeId == anime.id);
      if (idx != -1) {
        entry = watchlistState.data.items[idx];
      }
    }

    return Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CustomScrollView(
            controller: _mobileScrollController,
            scrollCacheExtent: adaptiveScrollCacheExtent(
              mobileViewportFactor: 0.75,
              desktopViewportFactor: 1.5,
            ),
            slivers: [
              // 1. Collapsing Parallax Banner Header
              SliverAppBar(
                expandedHeight: 260,
                pinned: true,
                leading: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: _buildAppBarButton(
                    icon: Icon(Symbols.arrow_back, color: colorScheme.onSurface, size: 20),
                    tooltip: context.l10n.back,
                    onPressed: () => Navigator.of(context).maybePop(),
                    colorScheme: colorScheme,
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 4.0),
                    child: _buildAppBarButton(
                      icon: Icon(
                        _isRefreshing ? Symbols.progress_activity : Symbols.sync,
                        color: colorScheme.onSurface,
                        size: 20,
                      ),
                      tooltip: context.l10n.detailRefreshTooltip,
                      onPressed: () => _refreshData(anime),
                      colorScheme: colorScheme,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 4.0),
                    child: _buildAppBarButton(
                      icon: Icon(
                        Symbols.flag,
                        color: colorScheme.onSurface,
                        size: 19,
                      ),
                      tooltip: context.l10n.detailReportTooltip,
                      onPressed: () => ReportIssueDialog.show(
                        context,
                        initialCategory: 'data_error',
                        targetType: 'anime',
                        targetId: anime.id.toString(),
                        targetTitle: anime.displayTitle,
                        targetMetadata: {
                          'anime_id': anime.id,
                          'title': anime.displayTitle,
                          'anilist_id': anime.anilistId,
                          'mal_id': anime.malId,
                          'status': anime.status,
                          'format': anime.format,
                        },
                      ),
                      colorScheme: colorScheme,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 4.0),
                    child: AnimeReminderBellButton(
                      animeId: anime.id,
                      animeTitle: anime.displayTitle,
                      route: AppRoutes.animeDetailRoute(anime.id),
                      circularAppBar: true,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: _buildAppBarButton(
                      icon: Icon(
                        entry != null ? Symbols.bookmark_added : Symbols.bookmark_add,
                        color: entry != null ? colorScheme.primary : colorScheme.onSurface,
                        size: 20,
                      ),
                      tooltip: entry != null ? context.l10n.detailWatchlistStatus : context.l10n.detailAddToWatchlist,
                      onPressed: () => _showWatchlistModal(anime),
                      colorScheme: colorScheme,
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: anime.bannerImage != null
                            ? AniNetworkImage(
                                imageUrl: anime.bannerImage!,
                                memCacheWidth: 1080,
                                fit: BoxFit.cover,
                                fadeInDuration: const Duration(milliseconds: 250),
                                useShimmerPlaceholder: true,
                              )
                            : (anime.coverImageLarge != null
                                ? AniNetworkImage(
                                    imageUrl: anime.coverImageLarge!,
                                    memCacheWidth: 600,
                                    fit: BoxFit.cover,
                                    showRetryOnError: false,
                                  )
                                : Container(color: colorScheme.surfaceContainerHighest)),
                      ),

                      // Bottom edge fade scrim into page surface (avoids ShaderMask dstIn saveLayer)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  colorScheme.surface.withValues(alpha: 0.72),
                                  colorScheme.surface,
                                ],
                                stops: const [0.56, 0.88, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Subtle top vignette for back/action buttons legibility
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.center,
                              colors: [
                                Colors.black.withValues(alpha: 0.36),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Info Header (Poster + Title + Actions)
              SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: context.aniSpacing.pagePadH),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Poster Card with Hero
                        _buildDetailPosterHero(
                          context: context,
                          imageUrl: anime.coverImageLarge ?? anime.coverImageMedium,
                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                          boxShadow: AppShadows.elevation1(context),
                          memCacheWidth: 345,
                          width: 115,
                          height: 168,
                        ),
                        const SizedBox(width: 14),

                        // Title & Meta
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                anime.displayTitle,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  height: 1.2,
                                ),
                              ),
                              if (anime.titleNative != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  anime.titleNative!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),

                              // Format / Status / Release Year / Episodes
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (anime.format != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: colorScheme.primaryContainer,
                                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                      ),
                                      child: Text(
                                        anime.format!,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  if (anime.status != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: colorScheme.surfaceContainerHighest,
                                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                      ),
                                      child: Text(
                                        anime.status!.replaceAll('_', ' '),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  if (anime.releaseYearText != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: AppSurfaces.cardDecoration(context, radius: 6),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Symbols.calendar_today, size: 11, color: colorScheme.primary),
                                          const SizedBox(width: 4),
                                          Text(
                                            anime.releaseYearText!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: colorScheme.onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (anime.episodes != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: AppSurfaces.cardDecoration(context, radius: 6),
                                      child: Text(
                                        '${anime.episodes} eps',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    if (detailError != null) _buildDetailErrorBanner(context, detailError),

                    // Aligned Metrics Strip (Score + External Rating + Taste Match)
                    if (_flags.isDetailSectionEnabled('ratings')) ...[
                      if (anime.avgScore != null || anime.imdbRating != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: AppSurfaces.cardDecoration(context, radius: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (anime.avgScore != null)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ScoreBadge(score: anime.avgScore, size: 32),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Community Score',
                                          style: theme.textTheme.labelSmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontSize: 10,
                                          ),
                                        ),
                                        Text(
                                          '${(anime.avgScore! > 10 ? anime.avgScore! / 10 : anime.avgScore!).toStringAsFixed(1)} / 10',
                                          style: theme.textTheme.labelMedium?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                )
                              else
                                const SizedBox.shrink(),
                              Flexible(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.end,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (anime.imdbRating != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.15),
                                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                          border: Border.all(color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.45)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Symbols.leaderboard, size: 14, color: AppColors.adaptAccent(context, Colors.amber)),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Rating ${anime.imdbRating!.toStringAsFixed(1)}',
                                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: AppColors.adaptAccent(context, Colors.amber)),
                                            ),
                                            if (anime.imdbVotes != null) ...[
                                              const SizedBox(width: 4),
                                              Text(
                                                '(${anime.imdbVotes})',
                                                style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    _buildTasteMatchBadge(context, anime, colorScheme),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // AniTrack 10-Point Rating
                      AniTrackRatingBar(
                        animeId: anime.id,
                        animeTitle: anime.titleEnglish ?? anime.titleRomaji,
                        isCompact: true,
                      ),
                    ],
                    _buildAudioTracksStrip(context, anime),

                    const SizedBox(height: 14),

                    // Short synopsis preview (only shown if full description is absent to prevent repetition)
                    if (anime.description == null && anime.shortDescription != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: AppSurfaces.panelDecoration(context),
                        child: Text(
                          anime.shortDescription!,
                          style: theme.textTheme.bodySmall?.copyWith(height: 1.3),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Watchlist & Trailer Aligned Action Buttons
                    _buildWatchlistAndTrailerActions(context, anime, entry),
                    if (entry != null) ...[
                      const SizedBox(height: 10),
                      _buildEpisodeProgressCard(context, anime, entry),
                    ],

                    if (_flags.isFeatureEnabled('binge_planner')) ...[
                      const SizedBox(height: 14),
                      BingePlannerCard(
                        anime: anime,
                        currentProgress: entry?.progress ?? 0,
                      ),
                    ],

                    if (_flags.isDetailSectionEnabled('specs')) ...[
                      const SizedBox(height: 12),

                      // Structured 2-Column Compact Key Specs Grid
                      _buildKeySpecsGrid(context, anime, columns: 2),

                      const SizedBox(height: 12),

                      // Genres
                      if (anime.genres.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: anime.genres
                              .map((g) => GenreChip(label: AnimeL10nMapper.genre(context.l10n, g)))
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ] else
                      const SizedBox(height: 12),

                    _buildAlternativeTitlesSection(context, anime),

                    // Synopsis
                    if ((anime.description ?? anime.shortDescription) case final synopsisText?
                        when _flags.isDetailSectionEnabled('synopsis')) ...[
                      _buildSectionTitleRow(
                        context,
                        icon: Symbols.subject,
                        title: context.l10n.detailSynopsis,
                        trailing: InkWell(
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          onTap: () => setState(() => _isSynopsisExpanded = !_isSynopsisExpanded),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            child: Text(
                              _isSynopsisExpanded ? context.l10n.detailShowLess : context.l10n.detailReadMore,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      AnimatedCrossFade(
                        firstChild: Text(
                          synopsisText.replaceAll(RegExp(r'<[^>]*>|&[^;]+;'), ''),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        secondChild: Text(
                          synopsisText.replaceAll(RegExp(r'<[^>]*>|&[^;]+;'), ''),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        crossFadeState: _isSynopsisExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                        duration: const Duration(milliseconds: 250),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Tags Cloud
                    if (_flags.isDetailSectionEnabled('tags') && anime.tags.isNotEmpty) ...[
                      _buildSectionTitleRow(
                        context,
                        icon: Symbols.tag,
                        title: context.l10n.detailPopularTags,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: anime.tags.take(12).map((t) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: AppSurfaces.cardDecoration(context, radius: 6),
                          child: Text(
                            '#$t',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        )).toList(),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Screenshots & Gallery
                    if (_flags.isDetailSectionEnabled('gallery') &&
                        (anime.screenshots.isNotEmpty || isLoadingDeepData)) ...[
                      _buildSectionTitleRow(
                        context,
                        icon: Symbols.photo_library,
                        title: context.l10n.detailScreenshots,
                        trailing: anime.screenshots.isNotEmpty
                            ? Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withValues(alpha: 0.12),
                                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                ),
                                child: Text(
                                  '${anime.screenshots.length} stills',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 10),
                      if (anime.screenshots.isNotEmpty)
                        Builder(
                          builder: (context) {
                            final sc = ScreenContext.of(context);
                            final gap = sc.isMobile ? 8.0 : 10.0;
                            final shotW = sc.isMobile
                                ? sc.horizontalCardWidth(
                                    spacing: gap,
                                    minMobileWidth: 86,
                                    maxMobileWidth: 112,
                                  )
                                : 180.0;
                            return SizedBox(
                              height: sc.isMobile ? 84 : 110,
                              child: AniHorizontalScrollArrows(
                                arrowSize: 28,
                                builder: (context, scrollCtrl) => ListView.separated(
                                  controller: scrollCtrl,
                                  scrollDirection: Axis.horizontal,
                                itemCount: anime.screenshots.length,
                                separatorBuilder: (_, _) => SizedBox(width: gap),
                                itemBuilder: (context, index) {
                                  final shot = anime.screenshots[index];
                                  return Semantics(
                                    button: true,
                                    image: true,
                                    label: 'View gallery image ${index + 1}',
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        onTap: () => _openScreenshotLightbox(context, shot),
                                        child: ClipRRect(
                                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                          child: SizedBox(
                                            width: shotW,
                                            height: sc.isMobile ? 84 : 110,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                AniNetworkImage(
                                                  imageUrl: shot,
                                                  memCacheWidth: 420,
                                                  fit: BoxFit.cover,
                                                  useShimmerPlaceholder: true,
                                                  showRetryOnError: false,
                                                  placeholder: Container(color: colorScheme.surfaceContainerHighest),
                                                  errorWidget: Container(color: colorScheme.surfaceContainerHighest),
                                                ),
                                            Positioned(
                                              bottom: 6,
                                              right: 6,
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: BoxDecoration(
                                                  color: Colors.black54,
                                                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                                ),
                                                child: const Icon(Symbols.zoom_in, color: Colors.white, size: 14),
                                              ),
                                            ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                                },
                              ),
                              ),
                            );
                          },
                        )
                      else
                        _buildGallerySkeletonRow(
                          height: ScreenContext.of(context).isMobile ? 84 : 110,
                          itemWidth: ScreenContext.of(context).isMobile ? 96 : 180,
                        ),
                      const SizedBox(height: 20),
                    ],

                    // Streaming Links (streaming watch platforms only)
                    if (_flags.isDetailSectionEnabled('streaming') &&
                        anime.streamingLinks.any((s) => s.isWatchPlatform)) ...[
                      _WhereToWatchSection(
                        links: anime.streamingLinks.where((s) => s.isWatchPlatform).toList(),
                        animeId: anime.id,
                        animeTitle: anime.displayTitle,
                        initialEpisode: (entry?.progress ?? 0) + 1,
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Interactive Franchise Timeline & Watch Order
                    if (_flags.isFeatureEnabled('franchise_graph') &&
                        anime.animeWatchOrderRelations.isNotEmpty) ...[
                      FranchiseTimelineGraph(
                        anime: anime,
                        currentWatchlistEntry: entry,
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Multilingual Characters & Voice Actors
                    if (_flags.isDetailSectionEnabled('characters') &&
                        (anime.characters.isNotEmpty || isLoadingDeepData)) ...[
                      _buildSectionTitleRow(
                        context,
                        icon: Symbols.groups,
                        title: context.l10n.detailCharactersCast,
                        trailing: anime.characters.isNotEmpty
                            ? AniButton.ghost(
                                icon: Symbols.open_in_new,
                                label: context.l10n.detailFullCast(anime.characters.length),
                                size: AniButtonSize.small,
                                onPressed: () {
                                  CastDetailsModal.show(
                                    context,
                                    characters: anime.characters,
                                    availableLanguages: anime.availableLanguages.isNotEmpty
                                        ? anime.availableLanguages
                                        : anime.characters
                                            .expand((c) => c.voiceActors.map((v) => v.language))
                                            .where((l) => l.trim().isNotEmpty)
                                            .toSet()
                                            .toList(),
                                    animeTitle: anime.displayTitle,
                                  );
                                },
                              )
                            : null,
                      ),
                      const SizedBox(height: 8),

                      if (anime.characters.isNotEmpty) ...[
                        // Language Tabs Switcher (Only show languages that exist; hide if only 1)
                        Builder(
                          builder: (context) {
                            final availableLangs = anime.availableLanguages.isNotEmpty
                                ? anime.availableLanguages
                                : anime.characters
                                    .expand((c) => c.voiceActors.map((v) => v.language))
                                    .where((l) => l.trim().isNotEmpty)
                                    .toSet()
                                    .toList();

                            if (availableLangs.length <= 1) return const SizedBox.shrink();

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: availableLangs.map((lang) {
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _buildLanguageChip(lang, lang, colorScheme),
                                    );
                                  }).toList(),
                                ),
                              ),
                            );
                          },
                        ),

                        Builder(
                          builder: (context) {
                            final sc = ScreenContext.of(context);
                            final gap = sc.isMobile ? 8.0 : 12.0;
                            final cardW = sc.horizontalCardWidth(
                              spacing: gap,
                              minMobileWidth: 78,
                              maxMobileWidth: 108,
                              tabletWidth: 110,
                              desktopWidth: 110,
                            );
                            return SizedBox(
                              height: 175,
                              child: AniHorizontalScrollArrows(
                                arrowSize: 28,
                                builder: (context, scrollCtrl) => ListView.separated(
                                  controller: scrollCtrl,
                                  scrollDirection: Axis.horizontal,
                                itemCount: anime.characters.length,
                                separatorBuilder: (context, index) => SizedBox(width: gap),
                                itemBuilder: (context, index) {
                                  final char = anime.characters[index];
                                  final vaMatch = char.voiceActors.where(
                                    (v) => v.language.toLowerCase() == _selectedLanguage.toLowerCase(),
                                  );
                                  final hasMatch = vaMatch.isNotEmpty;
                                  final va = hasMatch
                                      ? vaMatch.first
                                      : (char.voiceActors.isNotEmpty ? char.voiceActors.first : null);

                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                        if (va == null) {
                                          InAppNotification.info(
                                            context,
                                            'No voice actor profile available for ${char.nameFull}',
                                          );
                                          return;
                                        }
                                        context.push(
                                          '/voice-actor/${Uri.encodeComponent(va.nameFull)}',
                                          extra: {
                                            'name': va.nameFull,
                                            'image': va.imageUrl ?? char.imageUrl,
                                          },
                                        );
                                      },
                                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                                      hoverColor: colorScheme.primary.withValues(alpha: 0.08),
                                      child: Container(
                                        width: cardW,
                                        padding: const EdgeInsets.all(7),
                                        decoration: AppSurfaces.panelDecoration(context),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(50),
                                          child: SizedBox(
                                            width: sc.isMobile ? 54 : 60,
                                            height: sc.isMobile ? 54 : 60,
                                            child: char.imageUrl != null
                                                ? AniNetworkImage(
                                                    imageUrl: char.imageUrl!,
                                                    memCacheWidth: 180,
                                                    fit: BoxFit.cover,
                                                    showRetryOnError: false,
                                                    errorWidget: Container(color: colorScheme.surfaceContainerHighest),
                                                  )
                                                : Container(color: colorScheme.surfaceContainerHighest),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          char.nameFull,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                                        ),
                                        const Spacer(),
                                        if (va != null) ...[
                                          Text(
                                            va.nameFull,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                              fontSize: 10,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: hasMatch
                                                  ? colorScheme.primaryContainer
                                                  : colorScheme.surfaceContainerHighest,
                                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                            ),
                                            child: Text(
                                              hasMatch ? _selectedLanguage : '${va.language} (Orig)',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w600,
                                                color: hasMatch
                                                    ? colorScheme.onPrimaryContainer
                                                    : colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ] else
                                          Text(
                                            'No voice credit',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                              fontSize: 9,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                                },
                              ),
                              ),
                            );
                          },
                        ),
                      ] else ...[
                        _buildCharacterSkeletonRow(
                          itemWidth: ScreenContext.of(context).isMobile ? 96 : 110,
                        ),
                      ],
                      const SizedBox(height: 20),
                    ],

                    // Theme Song Vault (OP / ED)
                    if (_flags.isFeatureEnabled('theme_vault') && anime.themes != null) ...[
                      ThemeSongVaultCard(
                        animeTitle: anime.displayTitle,
                        themes: anime.themes,
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Source Material Reading Bridge ("Where Anime Left Off")
                    if (_flags.isFeatureEnabled('manga_bridge') && anime.hasMangaBridge) ...[
                      SourceMaterialBridgeCard(anime: anime),
                      const SizedBox(height: 24),
                    ],

                    // Smart Episode Guide with Canon/Filler & Kitsu Stills
                    if (_flags.isDetailSectionEnabled('episode_guide')) ...[
                      SmartEpisodeGuide(
                        anime: anime,
                        currentProgress: entry?.progress ?? 0,
                        isInWatchlist: entry != null,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Fan Utilities: Aligned Flex Grid
                    _buildUtilityActionsGrid(context, anime),
                    const SizedBox(height: 20),

                    if (_flags.isDetailSectionEnabled('staff')) ...[
                      _buildStaffSection(context, anime),
                      const SizedBox(height: 20),
                    ],
                    AnimeDetailSidebarSection(
                      animeId: anime.id,
                      isDesktopSidebar: false,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _buildDesktopLayout(
    BuildContext context,
    AnimeDetailModel anime, {
    bool isLoadingDeepData = false,
    Object? detailError,
    double? availableWidth,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screenWidth = availableWidth ?? MediaQuery.sizeOf(context).width;
    final showRightSidebar = screenWidth >= 1120 && _flags.hasAnyDetailSidebarSection;
    final leftColWidth = showRightSidebar
        ? (screenWidth >= 1320 ? 270.0 : 244.0)
        : (screenWidth >= 980 ? 290.0 : 240.0);
    final posterHeight = showRightSidebar
        ? (screenWidth >= 1320 ? 380.0 : 345.0)
        : (screenWidth >= 980 ? 410.0 : 340.0);
    final rightSidebarWidth = screenWidth >= 1400 ? 245.0 : 228.0;

    final watchlistState = ref.watch(watchlistProvider);
    WatchlistEntryModel? entry;
    if (watchlistState is WatchlistLoaded) {
      final idx = watchlistState.data.items.indexWhere((e) => e.animeId == anime.id);
      if (idx != -1) {
        entry = watchlistState.data.items[idx];
      }
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(anime.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: Icon(
              _isRefreshing ? Symbols.progress_activity : Symbols.sync,
            ),
            tooltip: 'Refresh Details',
            onPressed: () => _refreshData(anime),
          ),
          IconButton(
            icon: const Icon(Symbols.flag),
            tooltip: 'Report Inaccurate Data or Issue',
            onPressed: () => ReportIssueDialog.show(
              context,
              initialCategory: 'data_error',
              targetType: 'anime',
              targetId: anime.id.toString(),
              targetTitle: anime.displayTitle,
              targetMetadata: {
                'anime_id': anime.id,
                'title': anime.displayTitle,
                'anilist_id': anime.anilistId,
                'mal_id': anime.malId,
                'status': anime.status,
                'format': anime.format,
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: AnimeReminderBellButton(
              animeId: anime.id,
              animeTitle: anime.displayTitle,
              route: AppRoutes.animeDetailRoute(anime.id),
              label: 'Notify',
            ),
          ),
          IconButton(
            icon: Icon(
              entry != null ? Symbols.bookmark_added : Symbols.bookmark_add,
              color: entry != null ? colorScheme.primary : null,
            ),
            tooltip: entry != null ? 'Watchlist Status' : 'Add to Watchlist',
            onPressed: () => _showWatchlistModal(anime),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left Column: Pinned rail (independently scrollable on short viewports)
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: SizedBox(
                  width: leftColWidth,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                    child: SingleChildScrollView(
                      primary: false,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      // Large Poster with Hero and Elevation
                      _buildDetailPosterHero(
                        context: context,
                        imageUrl: anime.coverImageLarge ?? anime.coverImageMedium,
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                        boxShadow: AppShadows.elevation2(context),
                        memCacheWidth: 600,
                        height: posterHeight,
                      ),
                      const SizedBox(height: 16),

                      // Watchlist & Trailer Stacked Full-Width Action Buttons
                      _buildWatchlistAndTrailerActions(context, anime, entry, stacked: true),
                      if (entry != null) ...[
                        const SizedBox(height: 10),
                        _buildEpisodeProgressCard(context, anime, entry),
                      ],
                      const SizedBox(height: 14),

                      // Score & Rating Matrix (Flex space-between aligned)
                      if (_flags.isDetailSectionEnabled('ratings')) ...[
                        if (anime.avgScore != null || anime.imdbRating != null) ...[
                          GlassContainer(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            enableBlur: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (anime.avgScore != null)
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ScoreBadge(score: anime.avgScore, size: 34),
                                          const SizedBox(width: 10),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Average Score',
                                                style: theme.textTheme.labelSmall?.copyWith(
                                                  color: colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                              Text(
                                                'Community',
                                                style: theme.textTheme.labelMedium?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '${(anime.avgScore! > 10 ? anime.avgScore! / 10 : anime.avgScore!).toStringAsFixed(1)} / 10',
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                if (anime.imdbRating != null) ...[
                                  if (anime.avgScore != null) const Divider(height: 18, thickness: 0.5),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Symbols.leaderboard, size: 16, color: AppColors.adaptAccent(context, Colors.amber)),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Rating',
                                            style: theme.textTheme.labelMedium?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.15),
                                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                          border: Border.all(color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.45)),
                                        ),
                                        child: Text(
                                          anime.imdbVotes != null
                                              ? '${anime.imdbRating!.toStringAsFixed(1)} (${anime.imdbVotes})'
                                              : anime.imdbRating!.toStringAsFixed(1),
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: AppColors.adaptAccent(context, Colors.amber)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 10),
                                _buildTasteMatchBadge(context, anime, colorScheme),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // AniTrack 10-Point Community & User Rating
                        AniTrackRatingBar(
                          animeId: anime.id,
                          animeTitle: anime.titleEnglish ?? anime.titleRomaji,
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Streaming Links Grid (streaming watch platforms only)
                      if (_flags.isDetailSectionEnabled('streaming') &&
                          anime.streamingLinks.any((s) => s.isWatchPlatform))
                        _WhereToWatchSection(
                          links: anime.streamingLinks.where((s) => s.isWatchPlatform).toList(),
                          animeId: anime.id,
                          animeTitle: anime.displayTitle,
                          initialEpisode: (entry?.progress ?? 0) + 1,
                          compact: true,
                        ),
                    ],
                  ),
                ),
                  ),
                ),
              ),

              const SizedBox(width: 24),

              // Center-Left Main Content Canvas
              Expanded(
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: SingleChildScrollView(
                    controller: _desktopScrollController,
                    padding: EdgeInsets.fromLTRB(
                      0,
                      16,
                      showRightSidebar ? 0 : 24,
                      24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      // Backdrop Banner if available
                      if (anime.bannerImage != null)
                        ClipRRect(
                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                          child: SizedBox(
                            height: 220,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AniNetworkImage(
                                  imageUrl: anime.bannerImage!,
                                  memCacheWidth: 1080,
                                  fit: BoxFit.cover,
                                  useShimmerPlaceholder: true,
                                ),
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Colors.black.withValues(alpha: 0.65),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),

                      if (detailError != null) _buildDetailErrorBanner(context, detailError),

                      // Title & Native
                      Text(
                        anime.displayTitle,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (anime.titleNative != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          anime.titleNative!,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Format / Status / Release Year / Episodes Meta Chips + Key Specs + Genres
                      if (_flags.isDetailSectionEnabled('specs')) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (anime.format != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer,
                                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                ),
                                child: Text(
                                  anime.format!,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colorScheme.onPrimaryContainer),
                                ),
                              ),
                            if (anime.status != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerHighest,
                                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                ),
                                child: Text(
                                  anime.status!.replaceAll('_', ' '),
                                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                                ),
                              ),
                            if (anime.releaseYearText != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: AppSurfaces.cardDecoration(context, radius: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Symbols.calendar_today, size: 13, color: colorScheme.primary),
                                    const SizedBox(width: 5),
                                    Text(
                                      anime.releaseYearText!,
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                            if (anime.episodes != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: AppSurfaces.cardDecoration(context, radius: 6),
                                child: Text(
                                  '${anime.episodes} Episodes',
                                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                                ),
                              ),
                          ],
                        ),
                      ],
                      _buildAudioTracksStrip(context, anime),
                      const SizedBox(height: 10),

                      if (_flags.isDetailSectionEnabled('specs')) ...[
                        // Structured 2/3/4-Column Compact Key Specs Grid Matrix
                        _buildKeySpecsGrid(
                          context,
                          anime,
                          columns: screenWidth >= 1050
                              ? 4
                              : (screenWidth >= 700 ? 3 : 2),
                          includeAired: true,
                        ),
                        const SizedBox(height: 12),

                        // Genres
                        if (anime.genres.isNotEmpty) ...[
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: anime.genres.map((g) => GenreChip(label: g)).toList(),
                          ),
                          const SizedBox(height: 18),
                        ],
                      ],

                      _buildAlternativeTitlesSection(context, anime),

                      // Synopsis
                      if ((anime.description ?? anime.shortDescription) case final synopsisText?
                          when _flags.isDetailSectionEnabled('synopsis')) ...[
                        _buildSectionTitleRow(
                          context,
                          icon: Symbols.subject,
                          title: 'Synopsis',
                          trailing: InkWell(
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            onTap: () => setState(() => _isSynopsisExpanded = !_isSynopsisExpanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Text(
                                _isSynopsisExpanded ? 'Show Less' : 'Read More',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        AnimatedCrossFade(
                          firstChild: Text(
                            synopsisText.replaceAll(_htmlTagStripRegex, ''),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          secondChild: Text(
                            synopsisText.replaceAll(_htmlTagStripRegex, ''),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          crossFadeState: _isSynopsisExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 250),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // Popular Tags Cloud
                      if (_flags.isDetailSectionEnabled('tags') && anime.tags.isNotEmpty) ...[
                        _buildSectionTitleRow(
                          context,
                          icon: Symbols.tag,
                          title: 'Popular Tags',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: anime.tags.take(16).map((t) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: AppSurfaces.cardDecoration(context, radius: 6),
                            child: Text(
                              '#$t',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          )).toList(),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Screenshots & Gallery
                      if (_flags.isDetailSectionEnabled('gallery') &&
                          (anime.screenshots.isNotEmpty || isLoadingDeepData)) ...[
                        _buildSectionTitleRow(
                          context,
                          icon: Symbols.photo_library,
                          title: 'Screenshots & Stills',
                          trailing: anime.screenshots.isNotEmpty
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                  ),
                                  child: Text(
                                    '${anime.screenshots.length} stills',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 10),
                        if (anime.screenshots.isNotEmpty)
                          SizedBox(
                            height: 130,
                            child: AniHorizontalScrollArrows(
                              arrowSize: 28,
                              builder: (context, scrollCtrl) => ListView.separated(
                                controller: scrollCtrl,
                                scrollDirection: Axis.horizontal,
                              itemCount: anime.screenshots.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final shot = anime.screenshots[index];
                                return Semantics(
                                  button: true,
                                  image: true,
                                  label: 'View gallery image ${index + 1}',
                                  child: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      onTap: () => _openScreenshotLightbox(context, shot),
                                      child: ClipRRect(
                                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                        child: SizedBox(
                                          width: 210,
                                          height: 130,
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              AniNetworkImage(
                                                imageUrl: shot,
                                                memCacheWidth: 420,
                                                fit: BoxFit.cover,
                                                showRetryOnError: false,
                                                errorWidget: Container(color: colorScheme.surfaceContainerHighest),
                                              ),
                                          Positioned(
                                            bottom: 6,
                                            right: 6,
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: Colors.black54,
                                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                              ),
                                              child: const Icon(Symbols.zoom_in, color: Colors.white, size: 14),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                              },
                            ),
                            ),
                          )
                        else
                          _buildGallerySkeletonRow(height: 130, itemWidth: 210),
                        const SizedBox(height: 24),
                      ],

                    // Interactive Franchise Timeline & Watch Order
                    if (_flags.isFeatureEnabled('franchise_graph') &&
                        anime.animeWatchOrderRelations.isNotEmpty) ...[
                      FranchiseTimelineGraph(
                        anime: anime,
                        currentWatchlistEntry: entry,
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Characters & Voice Cast
                    if (_flags.isDetailSectionEnabled('characters') &&
                        (anime.characters.isNotEmpty || isLoadingDeepData)) ...[
                      _buildSectionTitleRow(
                        context,
                        icon: Symbols.groups,
                        title: 'Characters & Voice Cast',
                        trailing: anime.characters.isNotEmpty
                            ? AniButton.ghost(
                                size: AniButtonSize.small,
                                icon: Symbols.open_in_new,
                                label: 'Full Cast (${anime.characters.length})',
                                onPressed: () {
                                  CastDetailsModal.show(
                                    context,
                                    characters: anime.characters,
                                    availableLanguages: anime.availableLanguages.isNotEmpty
                                        ? anime.availableLanguages
                                        : anime.characters
                                            .expand((c) => c.voiceActors.map((v) => v.language))
                                            .where((l) => l.trim().isNotEmpty)
                                            .toSet()
                                            .toList(),
                                    animeTitle: anime.displayTitle,
                                  );
                                },
                              )
                            : null,
                      ),
                      const SizedBox(height: 8),

                      if (anime.characters.isNotEmpty) ...[
                        // Language Tabs Switcher (Dynamic, hidden if only 1 language)
                        Builder(
                          builder: (context) {
                            final availableLangs = anime.availableLanguages.isNotEmpty
                                ? anime.availableLanguages
                                : anime.characters
                                    .expand((c) => c.voiceActors.map((v) => v.language))
                                    .where((l) => l.trim().isNotEmpty)
                                    .toSet()
                                    .toList();

                            if (availableLangs.length <= 1) return const SizedBox.shrink();

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: availableLangs.map((lang) {
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _buildLanguageChip(lang, lang, colorScheme),
                                    );
                                  }).toList(),
                                ),
                              ),
                            );
                          },
                        ),

                          SizedBox(
                            height: 175,
                            child: AniHorizontalScrollArrows(
                              arrowSize: 28,
                              builder: (context, scrollCtrl) => ListView.separated(
                                controller: scrollCtrl,
                                scrollDirection: Axis.horizontal,
                              itemCount: anime.characters.length,
                              separatorBuilder: (context, index) => const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final char = anime.characters[index];
                                final vaMatch = char.voiceActors.where(
                                  (v) => v.language.toLowerCase() == _selectedLanguage.toLowerCase(),
                                );
                                final hasMatch = vaMatch.isNotEmpty;
                                final va = hasMatch
                                    ? vaMatch.first
                                    : (char.voiceActors.isNotEmpty ? char.voiceActors.first : null);

                                return Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      if (va == null) {
                                        InAppNotification.info(
                                          context,
                                          'No voice actor profile available for ${char.nameFull}',
                                        );
                                        return;
                                      }
                                      context.push(
                                        '/voice-actor/${Uri.encodeComponent(va.nameFull)}',
                                        extra: {
                                          'name': va.nameFull,
                                          'image': va.imageUrl ?? char.imageUrl,
                                        },
                                      );
                                    },
                                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                                    hoverColor: colorScheme.primary.withValues(alpha: 0.08),
                                    child: Container(
                                      width: 115,
                                      padding: const EdgeInsets.all(8),
                                      decoration: AppSurfaces.panelDecoration(context),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(50),
                                        child: SizedBox(
                                          width: 60,
                                          height: 60,
                                          child: char.imageUrl != null
                                              ? AniNetworkImage(
                                                  imageUrl: char.imageUrl!,
                                                  memCacheWidth: 180,
                                                  fit: BoxFit.cover,
                                                  showRetryOnError: false,
                                                  errorWidget: Container(color: colorScheme.surfaceContainerHighest),
                                                )
                                              : Container(color: colorScheme.surfaceContainerHighest),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        char.nameFull,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                                      ),
                                      const Spacer(),
                                      if (va != null) ...[
                                        Text(
                                          va.nameFull,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.labelSmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontSize: 10,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: hasMatch
                                                ? colorScheme.primaryContainer
                                                : colorScheme.surfaceContainerHighest,
                                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                          ),
                                          child: Text(
                                            hasMatch ? _selectedLanguage : '${va.language} (Orig)',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w600,
                                              color: hasMatch
                                                  ? colorScheme.onPrimaryContainer
                                                  : colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ] else
                                        Text(
                                          'No voice credit',
                                          style: theme.textTheme.labelSmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontSize: 9,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                              },
                            ),
                            ),
                          ),
                        ] else ...[
                          _buildCharacterSkeletonRow(itemWidth: 115),
                        ],
                        const SizedBox(height: 24),
                      ],

                      // Binge Planner & Source Material Bridge (2-Column Bento Grid on Wide Viewports)
                      if (_flags.isFeatureEnabled('binge_planner') &&
                          _flags.isFeatureEnabled('manga_bridge') &&
                          anime.hasMangaBridge &&
                          screenWidth >= 1060) ...[
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: BingePlannerCard(
                                  anime: anime,
                                  currentProgress: entry?.progress ?? 0,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: SourceMaterialBridgeCard(anime: anime),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                      ] else ...[
                        if (_flags.isFeatureEnabled('binge_planner')) ...[
                          BingePlannerCard(
                            anime: anime,
                            currentProgress: entry?.progress ?? 0,
                          ),
                          const SizedBox(height: 24),
                        ],
                        if (_flags.isFeatureEnabled('manga_bridge') && anime.hasMangaBridge) ...[
                          SourceMaterialBridgeCard(anime: anime),
                          const SizedBox(height: 24),
                        ],
                      ],

                      // Theme Song Vault (OP / ED)
                      if (_flags.isFeatureEnabled('theme_vault') && anime.themes != null) ...[
                        ThemeSongVaultCard(
                          animeTitle: anime.displayTitle,
                          themes: anime.themes,
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Smart Episode Guide with Canon/Filler & Kitsu Stills
                      if (_flags.isDetailSectionEnabled('episode_guide')) ...[
                        SmartEpisodeGuide(
                          anime: anime,
                          currentProgress: entry?.progress ?? 0,
                          isInWatchlist: entry != null,
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Fan Utilities: Aligned Flex Grid
                      _buildUtilityActionsGrid(context, anime),
                      const SizedBox(height: 20),

                      if (_flags.isDetailSectionEnabled('staff'))
                        _buildStaffSection(context, anime),
                      if (!showRightSidebar && _flags.hasAnyDetailSidebarSection) ...[
                        const SizedBox(height: 20),
                        AnimeDetailSidebarSection(
                          animeId: anime.id,
                          isDesktopSidebar: false,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              ),
              if (showRightSidebar) ...[
                const SizedBox(width: 24),
                Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: SizedBox(
                    width: rightSidebarWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context)
                                .copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              primary: false,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: AnimeDetailSidebarSection(
                                animeId: anime.id,
                                isDesktopSidebar: true,
                                includeAd: false,
                              ),
                            ),
                          ),
                        ),
                        if (ref
                            .watch(featureFlagsProvider)
                            .isDetailSidebarAdEnabled)
                          const Padding(
                            key: ValueKey('desktop_fixed_bottom_right_ad'),
                            padding: EdgeInsets.only(top: 10, bottom: 14),
                            child: AnimeDetailSponsorAdCard(),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WhereToWatchSection extends StatelessWidget {
  final List<StreamingLinkModel> links;
  final int animeId;
  final String animeTitle;
  final int initialEpisode;
  final bool compact;

  const _WhereToWatchSection({
    required this.links,
    required this.animeId,
    required this.animeTitle,
    this.initialEpisode = 1,
    this.compact = false,
  });

  static Color _parseHexColor(String? hex, Color fallback) {
    if (hex == null) return fallback;
    final cleaned = hex.trim().replaceFirst('#', '');
    if (cleaned.length != 6 && cleaned.length != 8) return fallback;
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) return fallback;
    return Color(cleaned.length == 6 ? (0xFF000000 | parsed) : parsed);
  }

  Widget _buildPlatformIcon(BuildContext context, StreamingLinkModel s) {
    final colorScheme = Theme.of(context).colorScheme;
    final brandColor = _parseHexColor(s.color, colorScheme.primary);
    final iconSize = compact ? 20.0 : 22.0;
    final fallbackGlyphColor =
        brandColor.computeLuminance() > 0.65 ? Colors.black87 : Colors.white;
    final hasIconUrl = s.iconUrl != null && s.iconUrl!.trim().isNotEmpty;

    Widget fallbackIcon() => Icon(
          Symbols.play_circle,
          size: compact ? 13 : 14,
          color: fallbackGlyphColor,
        );

    return Container(
      width: iconSize,
      height: iconSize,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: brandColor,
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          width: 0.75,
        ),
      ),
      child: hasIconUrl
          ? AniNetworkImage(
              imageUrl: s.iconUrl!.trim(),
              memCacheWidth: 96,
              fit: BoxFit.contain,
              fadeInDuration: const Duration(milliseconds: 150),
              showRetryOnError: false,
              placeholder: fallbackIcon(),
              errorWidget: fallbackIcon(),
            )
          : fallbackIcon(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    const cols = 2;

    final rows = <Widget>[];
    for (int i = 0; i < links.length; i += cols) {
      final rowCells = <Widget>[];
      for (int c = 0; c < cols; c++) {
        if (c > 0) rowCells.add(const SizedBox(width: 8));
        if (i + c < links.length) {
          final s = links[i + c];
          rowCells.add(
            Expanded(
              child: InkWell(
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                onTap: () async {
                  await safeLaunchExternalUrl(
                    s.url,
                    context: context,
                    failureMessage: 'Could not open ${s.site}.',
                  );
                },
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 10 : 12,
                    vertical: compact ? 8 : 10,
                  ),
                  decoration: AppSurfaces.panelDecoration(context),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildPlatformIcon(context, s),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                s.site,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (s.isFreeWithAds) ...[
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withValues(alpha: 0.16),
                                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                ),
                                child: Text(
                                  'FREE',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Symbols.open_in_new,
                        size: 13,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        } else {
          rowCells.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      if (i > 0) rows.add(const SizedBox(height: 8));
      rows.add(
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: rowCells,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.live_tv, size: compact ? 18 : 20, color: colorScheme.primary),
                SizedBox(width: compact ? 6 : 8),
                Text(
                  'Where to Watch',
                  style: (compact ? theme.textTheme.titleSmall : theme.textTheme.titleMedium)
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Text(
              '${links.length}',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 8 : 10),
        ...rows,
      ],
    );
  }
}
