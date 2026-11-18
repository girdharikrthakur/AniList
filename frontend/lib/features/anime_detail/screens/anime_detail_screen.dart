import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/admin/widgets/creator_studio_card_exporter.dart';
import 'package:anitrack/features/reports/widgets/report_issue_dialog.dart';
import 'package:anitrack/features/anime_detail/widgets/anime_journey_receipt_modal.dart';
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

class _AnimeDetailScreenState extends ConsumerState<AnimeDetailScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceCtrl;
  late final Animation<double> _contentFadeAnim;
  late final Animation<Offset> _contentSlideAnim;

  bool _isSynopsisExpanded = false;
  bool _isRefreshing = false;
  String _selectedLanguage = 'Japanese';
  Color? _ambientColor;
  String? _extractedForUrl;
  final Set<int> _autoHealedAnimeIds = <int>{};
  late final DateTime _openedAt;

  FeatureFlagsState get _flags => ref.watch(featureFlagsProvider);

  Future<void> _silentAutoHeal(AnimeDetailModel anime) async {
    if (_isRefreshing) return;
    try {
      await forceRefreshAnimeDetail(ref, anime.id);
    } catch (_) {
      // Silent background repair: keep rendered data usable if offline or cooling down.
    }
  }

  @override
  void initState() {
    super.initState();
    _openedAt = DateTime.now().toUtc();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _contentFadeAnim = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.0, 0.9, curve: AppMotion.iosDefaultCurve),
    );
    _contentSlideAnim = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.0, 0.9, curve: AppMotion.iosSpringCurve),
      ),
    );
    _entranceCtrl.forward(from: 0.0);

    Future.microtask(() {
      if (!mounted) return;
      ref.read(analyticsServiceProvider).trackAnimeView(widget.animeId);
    });
  }

  @override
  void didUpdateWidget(covariant AnimeDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animeId != widget.animeId) {
      _entranceCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    final elapsedMs = DateTime.now().toUtc().difference(_openedAt).inMilliseconds;
    try {
      ref.read(analyticsServiceProvider).trackAnimeDwell(widget.animeId, elapsedMs);
    } catch (_) {}
    super.dispose();
  }

  Future<void> _refreshData(AnimeDetailModel anime) async {
    if (_isRefreshing) return;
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

  void _advanceEpisodeSmart(BuildContext context, AnimeDetailModel anime, int currentProgress) {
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
          ref.read(watchlistProvider.notifier).updateProgress(anime.id, targetEp);
          AniToast.info(
            context,
            'Skipped $skipped filler episode${skipped == 1 ? '' : 's'} -> Ep $targetEp',
          );
          return;
        }
      }
    }

    ref.read(watchlistProvider.notifier).incrementProgress(anime.id);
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
          borderRadius: BorderRadius.circular(6),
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
    if (imageUrl == null || imageUrl == _extractedForUrl) return;
    _extractedForUrl = imageUrl;
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(imageUrl),
        size: const Size(120, 180),
        maximumColorCount: 8,
      );
      final color = palette.vibrantColor?.color ??
          palette.dominantColor?.color ??
          palette.lightVibrantColor?.color;
      if (color != null && mounted) {
        setState(() {
          _ambientColor = color;
        });
      }
    } catch (_) {}
  }

  void _showSetProgressModal(BuildContext context, int animeId, int currentProgress, int? totalEpisodes) {
    int selectedVal = currentProgress;
    final maxEps = (totalEpisodes != null && totalEpisodes > 0) ? totalEpisodes : 200;

    AniDialog.show(
      context: context,
      icon: Symbols.edit_note,
      title: 'Update Episode Progress',
      subtitle: totalEpisodes != null ? 'Out of $totalEpisodes episodes' : 'Custom progress',
      maxWidth: 420,
      child: StatefulBuilder(
        builder: (dialogCtx, setModalState) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Episode $selectedVal ${totalEpisodes != null ? 'of $totalEpisodes' : ''}',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Slider(
                value: selectedVal.toDouble().clamp(0.0, maxEps.toDouble()),
                min: 0,
                max: maxEps.toDouble(),
                divisions: maxEps > 0 ? maxEps : 1,
                label: '$selectedVal',
                onChanged: (val) {
                  setModalState(() {
                    selectedVal = val.round();
                  });
                },
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Symbols.remove, size: 16),
                    onPressed: selectedVal > 0
                        ? () => setModalState(() => selectedVal--)
                        : null,
                  ),
                  const SizedBox(width: 14),
                  IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Symbols.add, size: 16),
                    onPressed: (totalEpisodes == null || selectedVal < totalEpisodes)
                        ? () => setModalState(() => selectedVal++)
                        : null,
                  ),
                  if (totalEpisodes != null && totalEpisodes > 0) ...[
                    const SizedBox(width: 12),
                    AniButton.outline(
                      size: AniButtonSize.small,
                      label: 'All ($totalEpisodes)',
                      onPressed: () => setModalState(() => selectedVal = totalEpisodes),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      ),
      actions: [
        AniButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          label: 'Cancel',
        ),
        AniButton.primary(
          onPressed: () {
            ref.read(watchlistProvider.notifier).updateProgress(animeId, selectedVal);
            Navigator.of(context).pop();
            AniToast.success(context, 'Progress updated to Episode $selectedVal');
          },
          label: 'Save Progress',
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
                borderRadius: BorderRadius.circular(16),
                child: InteractiveViewer(
                  maxScale: 4.0,
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton.filled(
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

  Future<void> _handleWatchlistModalSelect(
    AnimeDetailModel anime,
    String statusKey,
    String statusLabel,
  ) async {
    Navigator.of(context).pop();
    final isAuthenticated = ref.read(isAuthenticatedProvider);
    final success = await ref
        .read(watchlistProvider.notifier)
        .addToWatchlist(animeId: anime.id, status: statusKey);
    if (!mounted) return;
    if (success) {
      AniToast.success(context, 'Added to $statusLabel');
    } else {
      AniToast.warning(
        context,
        isAuthenticated
            ? 'Could not update watchlist for "${anime.displayTitle}"'
            : 'Sign in to save anime to your cloud watchlist',
      );
    }
  }

  void _showWatchlistModal(AnimeDetailModel anime) {
    Widget buildContent(BuildContext context) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Add "${anime.displayTitle}" to Watchlist',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Symbols.movie, color: AppColors.watching),
              title: const Text('Watching'),
              onTap: () => _handleWatchlistModalSelect(anime, 'WATCHING', 'Watching'),
            ),
            ListTile(
              leading: const Icon(Symbols.bookmark, color: AppColors.planToWatch),
              title: const Text('Plan to Watch'),
              onTap: () => _handleWatchlistModalSelect(
                anime,
                'PLAN_TO_WATCH',
                'Plan to Watch',
              ),
            ),
            ListTile(
              leading: const Icon(Symbols.check_circle, color: AppColors.completed),
              title: const Text('Completed'),
              onTap: () => _handleWatchlistModalSelect(anime, 'COMPLETED', 'Completed'),
            ),
          ],
        ),
      );
    }

    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;

    if (isWide) {
      AniDialog.show(
        context: context,
        icon: Symbols.bookmark,
        title: 'Watchlist Status',
        maxWidth: 380,
        child: buildContent(context),
      );
    } else {
      AniBottomSheet.show(
        context: context,
        icon: Symbols.bookmark,
        title: 'Watchlist Status',
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: buildContent(context),
        ),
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

  Widget _buildSpecItem(BuildContext context, IconData icon, String label, String value) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: colorScheme.primary),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: 9.5,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDesktopSpecRow(BuildContext context, IconData icon, String label, String value) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(animeDetailProvider(widget.animeId));
    final isWide = MediaQuery.sizeOf(context).width >= 768.0;

    return detailAsync.when(
      data: (anime) {
        final img = anime.coverImageLarge ?? anime.bannerImage;
        if (img != null && _extractedForUrl != img) {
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
        final content = isWide
            ? _buildDesktopLayout(context, anime)
            : _buildMobileLayout(context, anime);
        return FadeTransition(
          opacity: _contentFadeAnim,
          child: SlideTransition(
            position: _contentSlideAnim,
            child: content,
          ),
        );
      },
      loading: () {
        if (widget.initialAnime != null) {
          final tempModel = AnimeDetailModel(
            id: widget.initialAnime!.id,
            anilistId: widget.initialAnime!.anilistId,
            malId: widget.initialAnime!.malId,
            titleRomaji: widget.initialAnime!.titleRomaji,
            titleEnglish: widget.initialAnime!.titleEnglish,
            titleNative: widget.initialAnime!.titleNative,
            description: widget.initialAnime!.shortDescription ?? widget.initialAnime!.description,
            shortDescription: widget.initialAnime!.shortDescription,
            coverImageLarge: widget.initialAnime!.coverImageLarge,
            coverImageMedium: widget.initialAnime!.coverImageMedium,
            bannerImage: widget.initialAnime!.bannerImage,
            status: widget.initialAnime!.status,
            format: widget.initialAnime!.format,
            episodes: widget.initialAnime!.episodes,
            duration: widget.initialAnime!.duration,
            season: widget.initialAnime!.season,
            seasonYear: widget.initialAnime!.seasonYear,
            avgScore: widget.initialAnime!.avgScore,
            popularity: widget.initialAnime!.popularity,
            genres: widget.initialAnime!.genres,
          );
          return isWide
              ? _buildDesktopLayout(context, tempModel, isLoadingDeepData: true)
              : _buildMobileLayout(context, tempModel, isLoadingDeepData: true);
        }
        return _buildDetailSkeleton(context, isWide);
      },
      error: (err, _) {
        if (widget.initialAnime != null) {
          final tempModel = AnimeDetailModel(
            id: widget.initialAnime!.id,
            anilistId: widget.initialAnime!.anilistId,
            malId: widget.initialAnime!.malId,
            titleRomaji: widget.initialAnime!.titleRomaji,
            titleEnglish: widget.initialAnime!.titleEnglish,
            titleNative: widget.initialAnime!.titleNative,
            description: widget.initialAnime!.shortDescription ?? widget.initialAnime!.description,
            shortDescription: widget.initialAnime!.shortDescription,
            coverImageLarge: widget.initialAnime!.coverImageLarge,
            coverImageMedium: widget.initialAnime!.coverImageMedium,
            bannerImage: widget.initialAnime!.bannerImage,
            status: widget.initialAnime!.status,
            format: widget.initialAnime!.format,
            episodes: widget.initialAnime!.episodes,
            duration: widget.initialAnime!.duration,
            season: widget.initialAnime!.season,
            seasonYear: widget.initialAnime!.seasonYear,
            avgScore: widget.initialAnime!.avgScore,
            popularity: widget.initialAnime!.popularity,
            genres: widget.initialAnime!.genres,
          );
          return isWide
              ? _buildDesktopLayout(context, tempModel, isLoadingDeepData: true)
              : _buildMobileLayout(context, tempModel, isLoadingDeepData: true);
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Anime Details'),
            leading: IconButton(
              icon: const Icon(Symbols.arrow_back),
              onPressed: () {
                if (Navigator.of(context).canPop()) {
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
            secondaryLabel: 'Back to Discover',
            onSecondaryAction: () {
              if (Navigator.of(context).canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.discover);
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildDetailSkeleton(BuildContext context, bool isWide) {
    if (isWide) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Symbols.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 290,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ShimmerBox(width: 290, height: 410, borderRadius: BorderRadius.circular(16)),
                        const SizedBox(height: 16),
                        ShimmerBox(width: 290, height: 46, borderRadius: BorderRadius.circular(12)),
                        const SizedBox(height: 16),
                        SkeletonSurfaceCard(
                          borderRadius: BorderRadius.circular(12),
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
                        ShimmerBox(width: double.infinity, height: 220, borderRadius: BorderRadius.circular(16)),
                        const SizedBox(height: 16),
                        ShimmerBox(width: 320, height: 32, borderRadius: BorderRadius.circular(6)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            ShimmerBox(width: 60, height: 24, borderRadius: BorderRadius.circular(6)),
                            const SizedBox(width: 8),
                            ShimmerBox(width: 90, height: 24, borderRadius: BorderRadius.circular(6)),
                            const SizedBox(width: 8),
                            ShimmerBox(width: 80, height: 24, borderRadius: BorderRadius.circular(6)),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SkeletonSurfaceCard(
                          borderRadius: BorderRadius.circular(14),
                          padding: const EdgeInsets.all(16),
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
                  ShimmerBox(width: double.infinity, height: 200, borderRadius: BorderRadius.circular(16)),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 115, height: 168, borderRadius: BorderRadius.circular(12)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShimmerBox(width: double.infinity, height: 24, borderRadius: BorderRadius.circular(4)),
                            const SizedBox(height: 8),
                            ShimmerBox(width: 120, height: 14, borderRadius: BorderRadius.circular(4)),
                            const SizedBox(height: 12),
                            ShimmerBox(width: 70, height: 20, borderRadius: BorderRadius.circular(4)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(child: ShimmerBox(width: 340, height: 44, borderRadius: BorderRadius.circular(12))),
                  const SizedBox(height: 16),
                  SkeletonSurfaceCard(
                    borderRadius: BorderRadius.circular(12),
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
          borderRadius: BorderRadius.circular(10),
          child: ShimmerBox(
            width: itemWidth,
            height: height,
            borderRadius: BorderRadius.circular(10),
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
                borderRadius: BorderRadius.circular(12),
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

  Widget _buildMobileLayout(BuildContext context, AnimeDetailModel anime, {bool isLoadingDeepData = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final watchlistState = ref.watch(watchlistProvider);
    WatchlistEntryModel? entry;
    if (watchlistState is WatchlistLoaded) {
      final idx = watchlistState.data.items.indexWhere((e) => e.animeId == anime.id);
      if (idx != -1) {
        entry = watchlistState.data.items[idx];
      }
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CustomScrollView(
            scrollCacheExtent: const ScrollCacheExtent.viewport(2.0),
            slivers: [
              // 1. Collapsing Parallax Banner Header
              SliverAppBar(
                expandedHeight: 260,
                pinned: true,
                leading: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: ClipOval(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Material(
                        color: colorScheme.surface.withValues(alpha: 0.72),
                        shape: const CircleBorder(),
                        child: IconButton(
                          icon: Icon(Symbols.arrow_back, color: colorScheme.onSurface, size: 20),
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ),
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 4.0),
                    child: ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Material(
                          color: colorScheme.surface.withValues(alpha: 0.72),
                          shape: const CircleBorder(),
                          child: IconButton(
                            icon: Icon(
                              _isRefreshing ? Symbols.progress_activity : Symbols.sync,
                              color: colorScheme.onSurface,
                              size: 20,
                            ),
                            tooltip: 'Refresh Details',
                            onPressed: () => _refreshData(anime),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 4.0),
                    child: ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Material(
                          color: colorScheme.surface.withValues(alpha: 0.72),
                          shape: const CircleBorder(),
                          child: IconButton(
                            icon: Icon(
                              Symbols.flag,
                              color: colorScheme.onSurface,
                              size: 19,
                            ),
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
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Material(
                          color: colorScheme.surface.withValues(alpha: 0.72),
                          shape: const CircleBorder(),
                          child: IconButton(
                            icon: Icon(
                              entry != null ? Symbols.bookmark_added : Symbols.bookmark_add,
                              color: entry != null ? colorScheme.primary : colorScheme.onSurface,
                              size: 20,
                            ),
                            tooltip: entry != null ? 'Watchlist Status' : 'Add to Watchlist',
                            onPressed: () => _showWatchlistModal(anime),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (anime.bannerImage != null)
                        CachedNetworkImage(
                          imageUrl: anime.bannerImage!,
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => Container(color: colorScheme.surfaceContainerHighest),
                        )
                      else if (anime.coverImageLarge != null)
                        CachedNetworkImage(
                          imageUrl: anime.coverImageLarge!,
                          fit: BoxFit.cover,
                        )
                      else
                        Container(color: colorScheme.surfaceContainerHighest),

                      // Dark gradient overlay
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.35),
                                Colors.transparent,
                                theme.scaffoldBackgroundColor,
                              ],
                              stops: const [0.0, 0.45, 1.0],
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
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Poster Card with Hero
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: AppRadius.cardRadius,
                            boxShadow: AppShadows.elevation1(context),
                          ),
                          child: ClipRRect(
                            borderRadius: AppRadius.cardRadius,
                            child: SizedBox(
                              width: 115,
                              height: 168,
                              child: widget.heroTag != null
                                  ? Hero(
                                      tag: widget.heroTag!,
                                      child: anime.coverImageLarge != null
                                          ? CachedNetworkImage(
                                              imageUrl: anime.coverImageLarge!,
                                              fit: BoxFit.cover,
                                            )
                                          : Container(color: colorScheme.surfaceContainerHighest),
                                    )
                                  : (anime.coverImageLarge != null
                                      ? CachedNetworkImage(
                                          imageUrl: anime.coverImageLarge!,
                                          fit: BoxFit.cover,
                                        )
                                      : Container(color: colorScheme.surfaceContainerHighest)),
                            ),
                          ),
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
                                        borderRadius: BorderRadius.circular(4),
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
                                        borderRadius: BorderRadius.circular(4),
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
                                      decoration: BoxDecoration(
                                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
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
                                    Text(
                                      '${anime.episodes} eps',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),

                              const SizedBox(height: 10),

                              // Score Badge & IMDb Rating
                              Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (anime.avgScore != null)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ScoreBadge(score: anime.avgScore, size: 30),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Average Score',
                                          style: theme.textTheme.labelMedium?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  if (anime.imdbRating != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Symbols.leaderboard, size: 14, color: Colors.amber),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Rating ${anime.imdbRating!.toStringAsFixed(1)}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Colors.amber),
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
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // AniTrack 10-Star Rating
                    AniTrackRatingBar(
                      animeId: anime.id,
                      animeTitle: anime.titleEnglish ?? anime.titleRomaji,
                      isCompact: true,
                    ),

                    const SizedBox(height: 14),

                    // Short synopsis preview (only shown if full description is absent to prevent repetition)
                    if (anime.description == null && anime.shortDescription != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          anime.shortDescription!,
                          style: theme.textTheme.bodySmall?.copyWith(height: 1.3),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Watchlist & Trailer Action Buttons
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Column(
                          children: [
                            // Watchlist & Trailer Action Buttons
                            if (anime.trailerUrl != null && anime.trailerUrl!.isNotEmpty) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: entry == null
                                        ? AniButton.primary(
                                            onPressed: () => _showWatchlistModal(anime),
                                            icon: Symbols.bookmark_add,
                                            label: 'Add to Watchlist',
                                            size: AniButtonSize.medium,
                                          )
                                        : AniButton.tonal(
                                            onPressed: () => _showWatchlistModal(anime),
                                            icon: Symbols.check,
                                            label: '${entry.status.replaceAll('_', ' ')} (Change)',
                                            size: AniButtonSize.medium,
                                          ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AniButton.outline(
                                      onPressed: () async {
                                        final uri = Uri.tryParse(anime.trailerUrl!);
                                        if (uri != null) {
                                          try {
                                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                                          } catch (_) {}
                                        }
                                      },
                                      icon: Symbols.smart_display,
                                      label: 'Watch Trailer',
                                      size: AniButtonSize.medium,
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              SizedBox(
                                width: double.infinity,
                                child: entry == null
                                    ? AniButton.primary(
                                        onPressed: () => _showWatchlistModal(anime),
                                        icon: Symbols.bookmark_add,
                                        label: 'Add to Watchlist',
                                        size: AniButtonSize.large,
                                      )
                                    : AniButton.tonal(
                                        onPressed: () => _showWatchlistModal(anime),
                                        icon: Symbols.check,
                                        label: '${entry.status.replaceAll('_', ' ')} (Change)',
                                        size: AniButtonSize.medium,
                                      ),
                              ),
                            ],
                            if (entry != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Episode Progress',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => _showSetProgressModal(context, anime.id, entry!.progress, anime.episodes),
                                          child: Row(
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
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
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
                                        const SizedBox(width: 8),
                                        IconButton.filledTonal(
                                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                          padding: EdgeInsets.zero,
                                          iconSize: 16,
                                          icon: const Icon(Symbols.add),
                                          tooltip: '+1 Episode',
                                          onPressed: () {
                                            _advanceEpisodeSmart(context, anime, entry!.progress);
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    if (_flags.isFeatureEnabled('binge_planner')) ...[
                      const SizedBox(height: 14),
                      BingePlannerCard(
                        anime: anime,
                        currentProgress: entry?.progress ?? 0,
                      ),
                    ],

                    const SizedBox(height: 14),

                    // Key Specs Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceAround,
                        children: [
                          if (anime.mainStudioName != null)
                            _buildSpecItem(context, Symbols.apartment, 'Studio', anime.mainStudioName!),
                          if (anime.premieredMonthText != null)
                            _buildSpecItem(context, Symbols.calendar_month, 'Premiered', anime.premieredMonthText!),
                          if (anime.finishedMonthText != null)
                            _buildSpecItem(
                              context,
                              anime.status?.toUpperCase() == 'FINISHED'
                                  ? Symbols.event_available
                                  : Symbols.radio_button_checked,
                              anime.status?.toUpperCase() == 'FINISHED' ? 'Finished' : 'Status',
                              anime.finishedMonthText!,
                            ),
                          if (anime.duration != null)
                            _buildSpecItem(context, Symbols.timer, 'Duration', '${anime.duration} mins'),
                          if (anime.source != null)
                            _buildSpecItem(context, Symbols.menu_book, 'Source', anime.source!.replaceAll('_', ' ')),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Genres
                    if (anime.genres.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: anime.genres.map((g) => GenreChip(label: g)).toList(),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Synopsis
                    if ((anime.description ?? anime.shortDescription) case final synopsisText?) ...[
                      Text(
                        'Synopsis',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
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
                      InkWell(
                        onTap: () => setState(() => _isSynopsisExpanded = !_isSynopsisExpanded),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            _isSynopsisExpanded ? 'Show Less' : 'Read More',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Tags Cloud
                    if (anime.tags.isNotEmpty) ...[
                      Text(
                        'Popular Tags',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: anime.tags.take(12).map((t) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDark ? colorScheme.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Text(
                            '#$t',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isDark ? colorScheme.onSurfaceVariant : const Color(0xFF334155),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        )).toList(),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Screenshots & Gallery
                    if (anime.screenshots.isNotEmpty || isLoadingDeepData) ...[
                      Row(
                        children: [
                          Icon(Symbols.photo_library, size: 20, color: colorScheme.primary),
                          const SizedBox(width: 8),
                          Text(
                            anime.screenshots.isNotEmpty
                                ? 'Screenshots & Stills (${anime.screenshots.length})'
                                : 'Screenshots & Stills',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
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
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: anime.screenshots.length,
                                separatorBuilder: (_, _) => SizedBox(width: gap),
                                itemBuilder: (context, index) {
                                  final shot = anime.screenshots[index];
                                  return GestureDetector(
                                    onTap: () => _openScreenshotLightbox(context, shot),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: SizedBox(
                                        width: shotW,
                                        height: sc.isMobile ? 84 : 110,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            CachedNetworkImage(
                                              imageUrl: shot,
                                              fit: BoxFit.cover,
                                              placeholder: (_, _) => Container(color: colorScheme.surfaceContainerHighest),
                                              errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
                                            ),
                                            Positioned(
                                              bottom: 6,
                                              right: 6,
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: BoxDecoration(
                                                  color: Colors.black54,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Icon(Symbols.zoom_in, color: Colors.white, size: 14),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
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
                    if (anime.streamingLinks.any((s) => s.isWatchPlatform)) ...[
                      _WhereToWatchSection(
                        links: anime.streamingLinks.where((s) => s.isWatchPlatform).toList(),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Interactive Franchise Timeline & Watch Order
                    if (_flags.isFeatureEnabled('franchise_graph') && anime.relations.isNotEmpty) ...[
                      FranchiseTimelineGraph(
                        anime: anime,
                        currentWatchlistEntry: entry,
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Multilingual Characters & Voice Actors
                    if (anime.characters.isNotEmpty || isLoadingDeepData) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Symbols.groups, size: 20, color: colorScheme.primary),
                              const SizedBox(width: 8),
                              Text(
                                'Characters & Voice Cast',
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          if (anime.characters.isNotEmpty)
                            AniButton.ghost(
                              icon: Symbols.open_in_new,
                              label: 'Full Cast (${anime.characters.length})',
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
                            ),
                        ],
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
                              child: ListView.separated(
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
                                        final target = va?.nameFull ?? char.nameFull;
                                        context.push(
                                          '/voice-actor/${Uri.encodeComponent(target)}',
                                          extra: {
                                            'name': va?.nameFull ?? char.nameFull,
                                            'image': va?.imageUrl ?? char.imageUrl,
                                          },
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(12),
                                      hoverColor: colorScheme.primary.withValues(alpha: 0.08),
                                      child: Container(
                                        width: cardW,
                                        padding: const EdgeInsets.all(7),
                                        decoration: BoxDecoration(
                                          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                                          ),
                                        ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(50),
                                          child: SizedBox(
                                            width: sc.isMobile ? 54 : 60,
                                            height: sc.isMobile ? 54 : 60,
                                            child: char.imageUrl != null
                                                ? CachedNetworkImage(
                                                    imageUrl: char.imageUrl!,
                                                    fit: BoxFit.cover,
                                                    errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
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
                                              borderRadius: BorderRadius.circular(4),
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
                    if (anime.themes != null) ...[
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
                    SmartEpisodeGuide(
                      anime: anime,
                      currentProgress: entry?.progress ?? 0,
                      isInWatchlist: entry != null,
                    ),
                    const SizedBox(height: 16),

                    // Fan Utilities: Journey Receipt & Airing Calendar Sync
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        if (_flags.isFeatureEnabled('journey_receipt'))
                          AniButton.tonal(
                            size: AniButtonSize.small,
                            label: 'Watch Journey Receipt',
                            icon: Symbols.receipt_long,
                            onPressed: () => AnimeJourneyReceiptModal.show(context, anime.id),
                          ),
                        if (_flags.isFeatureEnabled('calendar_sync') && anime.status == 'RELEASING')
                          AniButton.outline(
                            size: AniButtonSize.small,
                            label: 'Add Airing to Calendar',
                            icon: Symbols.calendar_add_on,
                            onPressed: () {
                              final title = Uri.encodeComponent('${anime.displayTitle} - Simulcast');
                              final details = Uri.encodeComponent('Tracked on AniTrack: ${anime.displayTitle}');
                              final gCalUrl = 'https://calendar.google.com/calendar/render?action=TEMPLATE&text=$title&details=$details';
                              launchUrl(Uri.parse(gCalUrl), mode: LaunchMode.externalApplication);
                            },
                          ),
                        if (_flags.isFeatureEnabled('creator_studio'))
                          AniButton.outline(
                            size: AniButtonSize.small,
                            label: 'Create Social Card',
                            icon: Symbols.palette,
                            onPressed: () => CreatorStudioCardExporter.show(context, anime: anime),
                          ),
                      ],
                    ),
                    const SizedBox(height: 32),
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

  Widget _buildDesktopLayout(BuildContext context, AnimeDetailModel anime, {bool isLoadingDeepData = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final leftColWidth = screenWidth >= 1000 ? 290.0 : 250.0;
    final posterHeight = screenWidth >= 1000 ? 410.0 : 355.0;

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
            icon: const Icon(Symbols.bookmark_add),
            tooltip: 'Add to Watchlist',
            onPressed: () => _showWatchlistModal(anime),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_ambientColor != null)
            Positioned(
              top: -60,
              left: 0,
              right: 0,
              height: 420,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.0, -0.6),
                      radius: 1.1,
                      colors: [
                        _ambientColor!.withValues(alpha: 0.24),
                        _ambientColor!.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Poster & Quick Action Card
                SizedBox(
                  width: leftColWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Large Poster with Hero and Elevation
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: AppShadows.elevation2(context),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: widget.heroTag != null
                              ? Hero(
                                  tag: widget.heroTag!,
                                  child: anime.coverImageLarge != null
                                      ? CachedNetworkImage(
                                          imageUrl: anime.coverImageLarge!,
                                          memCacheWidth: 600,
                                          memCacheHeight: 900,
                                          height: posterHeight,
                                          fit: BoxFit.cover,
                                          placeholder: (context, url) => Container(color: colorScheme.surfaceContainerHighest, height: posterHeight),
                                          errorWidget: (context, url, error) => Container(color: colorScheme.surfaceContainerHighest, height: posterHeight),
                                        )
                                      : Container(color: colorScheme.surfaceContainerHighest, height: posterHeight),
                                )
                              : (anime.coverImageLarge != null
                                  ? CachedNetworkImage(
                                      imageUrl: anime.coverImageLarge!,
                                      memCacheWidth: 600,
                                      memCacheHeight: 900,
                                      height: posterHeight,
                                      fit: BoxFit.cover,
                                      placeholder: (context, url) => Container(color: colorScheme.surfaceContainerHighest, height: posterHeight),
                                      errorWidget: (context, url, error) => Container(color: colorScheme.surfaceContainerHighest, height: posterHeight),
                                    )
                                  : Container(color: colorScheme.surfaceContainerHighest, height: posterHeight)),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Watchlist Action & Progress Section
                      if (anime.trailerUrl != null && anime.trailerUrl!.isNotEmpty) ...[
                        Row(
                          children: [
                            Expanded(
                              child: entry == null
                                  ? AniButton.primary(
                                      onPressed: () => _showWatchlistModal(anime),
                                      icon: Symbols.bookmark_add,
                                      label: 'Add to Watchlist',
                                      size: AniButtonSize.medium,
                                    )
                                  : AniButton.tonal(
                                      onPressed: () => _showWatchlistModal(anime),
                                      icon: Symbols.check,
                                      label: '${entry.status.replaceAll('_', ' ')} (Change)',
                                      size: AniButtonSize.medium,
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AniButton.outline(
                                onPressed: () async {
                                  final uri = Uri.tryParse(anime.trailerUrl!);
                                  if (uri != null) {
                                    try {
                                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                                    } catch (_) {}
                                  }
                                },
                                icon: Symbols.smart_display,
                                label: 'Watch Trailer',
                                size: AniButtonSize.medium,
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        SizedBox(
                          width: double.infinity,
                          child: entry == null
                              ? AniButton.primary(
                                  onPressed: () => _showWatchlistModal(anime),
                                  icon: Symbols.bookmark_add,
                                  label: 'Add to Watchlist',
                                  size: AniButtonSize.large,
                                )
                              : AniButton.tonal(
                                  onPressed: () => _showWatchlistModal(anime),
                                  icon: Symbols.check,
                                  label: '${entry.status.replaceAll('_', ' ')} (Change)',
                                  size: AniButtonSize.medium,
                                ),
                        ),
                      ],
                      if (entry != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Episode Progress',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _showSetProgressModal(context, anime.id, entry!.progress, anime.episodes),
                                    child: Row(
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
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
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
                                  const SizedBox(width: 8),
                                  IconButton.filledTonal(
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    padding: EdgeInsets.zero,
                                    iconSize: 16,
                                    icon: const Icon(Symbols.add),
                                    tooltip: '+1 Episode',
                                    onPressed: () {
                                      _advanceEpisodeSmart(context, anime, entry!.progress);
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Score & Rating
                      if (anime.avgScore != null || anime.imdbRating != null)
                        GlassContainer(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          borderRadius: BorderRadius.circular(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (anime.avgScore != null)
                                Row(
                                  children: [
                                    ScoreBadge(score: anime.avgScore, size: 36),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Average Score',
                                          style: theme.textTheme.labelMedium?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        Text(
                                          '${(anime.avgScore! > 10 ? anime.avgScore! / 10 : anime.avgScore!).toStringAsFixed(1)} / 10 Community Rating',
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              if (anime.imdbRating != null) ...[
                                if (anime.avgScore != null) const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Symbols.leaderboard, size: 16, color: Colors.amber),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Rating ${anime.imdbRating!.toStringAsFixed(1)}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.amber),
                                      ),
                                      if (anime.imdbVotes != null) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          '(${anime.imdbVotes} votes)',
                                          style: TextStyle(fontSize: 10.5, color: colorScheme.onSurfaceVariant),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              _buildTasteMatchBadge(context, anime, colorScheme),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),

                      // AniTrack 10-Star Community & User Rating
                      AniTrackRatingBar(
                        animeId: anime.id,
                        animeTitle: anime.titleEnglish ?? anime.titleRomaji,
                      ),

                      if (_flags.isFeatureEnabled('binge_planner')) ...[
                        const SizedBox(height: 16),
                        BingePlannerCard(
                          anime: anime,
                          currentProgress: entry?.progress ?? 0,
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Key Specs Glass Box
                      GlassContainer(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        borderRadius: BorderRadius.circular(12),
                        child: Column(
                          children: [
                            if (anime.mainStudioName != null) ...[
                              _buildDesktopSpecRow(context, Symbols.apartment, 'Studio', anime.mainStudioName!),
                              const Divider(height: 14, thickness: 0.5),
                            ],
                            if (anime.premieredMonthText != null) ...[
                              _buildDesktopSpecRow(context, Symbols.calendar_month, 'Premiered', anime.premieredMonthText!),
                              const Divider(height: 14, thickness: 0.5),
                            ],
                            if (anime.finishedMonthText != null) ...[
                              _buildDesktopSpecRow(
                                context,
                                anime.status?.toUpperCase() == 'FINISHED'
                                    ? Symbols.event_available
                                    : Symbols.radio_button_checked,
                                anime.status?.toUpperCase() == 'FINISHED' ? 'Finished' : 'Status',
                                anime.finishedMonthText!,
                              ),
                              const Divider(height: 14, thickness: 0.5),
                            ],
                            if (anime.airedString != null && anime.airedString!.isNotEmpty) ...[
                              _buildDesktopSpecRow(context, Symbols.date_range, 'Aired Period', anime.airedString!),
                              const Divider(height: 14, thickness: 0.5),
                            ],
                            if (anime.duration != null) ...[
                              _buildDesktopSpecRow(context, Symbols.timer, 'Duration', '${anime.duration} mins / ep'),
                              if (anime.source != null) const Divider(height: 14, thickness: 0.5),
                            ],
                            if (anime.source != null)
                              _buildDesktopSpecRow(context, Symbols.menu_book, 'Source', anime.source!.replaceAll('_', ' ')),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Streaming Links (streaming watch platforms only)
                      if (anime.streamingLinks.any((s) => s.isWatchPlatform))
                        _WhereToWatchSection(
                          links: anime.streamingLinks.where((s) => s.isWatchPlatform).toList(),
                          compact: true,
                        ),
                    ],
                  ),
                ),

                const SizedBox(width: 32),

                // Right Main Content Canvas
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Backdrop Banner if available
                      if (anime.bannerImage != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SizedBox(
                            height: 220,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: anime.bannerImage!,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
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

                      // Format / Status / Release Year / Episodes Meta Chips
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
                                borderRadius: BorderRadius.circular(6),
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
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                anime.status!.replaceAll('_', ' '),
                                style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                              ),
                            ),
                          if (anime.releaseYearText != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(6),
                              ),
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
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${anime.episodes} Episodes',
                                style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Genres
                      if (anime.genres.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: anime.genres.map((g) => GenreChip(label: g)).toList(),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // Synopsis
                      if (anime.description != null) ...[
                        Text(
                          'Synopsis',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        AnimatedCrossFade(
                          firstChild: Text(
                            anime.description!.replaceAll(RegExp(r'<[^>]*>|&[^;]+;'), ''),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          secondChild: Text(
                            anime.description!.replaceAll(RegExp(r'<[^>]*>|&[^;]+;'), ''),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          crossFadeState: _isSynopsisExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 250),
                        ),
                        InkWell(
                          onTap: () => setState(() => _isSynopsisExpanded = !_isSynopsisExpanded),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              _isSynopsisExpanded ? 'Show Less' : 'Read More',
                              style: TextStyle(color: colorScheme.primary, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Popular Tags Cloud
                      if (anime.tags.isNotEmpty) ...[
                        Text(
                          'Popular Tags',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: anime.tags.take(16).map((t) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isDark ? colorScheme.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              '#$t',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isDark ? colorScheme.onSurfaceVariant : const Color(0xFF334155),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          )).toList(),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Screenshots & Gallery
                      if (anime.screenshots.isNotEmpty || isLoadingDeepData) ...[
                        Row(
                          children: [
                            Icon(Symbols.photo_library, size: 20, color: colorScheme.primary),
                            const SizedBox(width: 8),
                            Text(
                              anime.screenshots.isNotEmpty
                                  ? 'Screenshots & Stills (${anime.screenshots.length})'
                                  : 'Screenshots & Stills',
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (anime.screenshots.isNotEmpty)
                          SizedBox(
                            height: 130,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: anime.screenshots.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final shot = anime.screenshots[index];
                                return GestureDetector(
                                  onTap: () => _openScreenshotLightbox(context, shot),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 210,
                                      height: 130,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          CachedNetworkImage(
                                            imageUrl: shot,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
                                          ),
                                          Positioned(
                                            bottom: 6,
                                            right: 6,
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: Colors.black54,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Icon(Symbols.zoom_in, color: Colors.white, size: 14),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          )
                        else
                          _buildGallerySkeletonRow(height: 130, itemWidth: 210),
                        const SizedBox(height: 24),
                      ],

                    // Interactive Franchise Timeline & Watch Order
                    if (_flags.isFeatureEnabled('franchise_graph') && anime.relations.isNotEmpty) ...[
                      FranchiseTimelineGraph(
                        anime: anime,
                        currentWatchlistEntry: entry,
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Characters & Voice Cast
                    if (anime.characters.isNotEmpty || isLoadingDeepData) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Icon(Symbols.groups, size: 20, color: colorScheme.primary),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Characters & Voice Cast',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (anime.characters.isNotEmpty)
                            AniButton.ghost(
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
                            ),
                        ],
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
                            child: ListView.separated(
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
                                      final target = va?.nameFull ?? char.nameFull;
                                      context.push(
                                        '/voice-actor/${Uri.encodeComponent(target)}',
                                        extra: {
                                          'name': va?.nameFull ?? char.nameFull,
                                          'image': va?.imageUrl ?? char.imageUrl,
                                        },
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    hoverColor: colorScheme.primary.withValues(alpha: 0.08),
                                    child: Container(
                                      width: 115,
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                                        ),
                                      ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(50),
                                        child: SizedBox(
                                          width: 60,
                                          height: 60,
                                          child: char.imageUrl != null
                                              ? CachedNetworkImage(
                                                  imageUrl: char.imageUrl!,
                                                  fit: BoxFit.cover,
                                                  errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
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
                                            borderRadius: BorderRadius.circular(4),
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
                        ] else ...[
                          _buildCharacterSkeletonRow(itemWidth: 115),
                        ],
                        const SizedBox(height: 24),
                      ],

                      // Episodes List
                      // Theme Song Vault (OP / ED)
                      if (_flags.isFeatureEnabled('theme_vault') && anime.themes != null) ...[
                        ThemeSongVaultCard(
                          animeTitle: anime.displayTitle,
                          themes: anime.themes,
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Source Material Reading Bridge ("Where Anime Left Off")
                      if (_flags.isFeatureEnabled('manga_bridge') && anime.hasMangaBridge) ...[
                        SourceMaterialBridgeCard(anime: anime),
                        const SizedBox(height: 24),
                      ],

                      // Smart Episode Guide with Canon/Filler & Kitsu Stills
                      SmartEpisodeGuide(
                        anime: anime,
                        currentProgress: entry?.progress ?? 0,
                        isInWatchlist: entry != null,
                      ),
                      const SizedBox(height: 16),

                      // Fan Utilities: Journey Receipt & Airing Calendar Sync
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          if (_flags.isFeatureEnabled('journey_receipt'))
                            AniButton.tonal(
                              size: AniButtonSize.small,
                              label: 'Watch Journey Receipt',
                              icon: Symbols.receipt_long,
                              onPressed: () => AnimeJourneyReceiptModal.show(context, anime.id),
                            ),
                          if (_flags.isFeatureEnabled('calendar_sync') && anime.status == 'RELEASING')
                            AniButton.outline(
                              size: AniButtonSize.small,
                              label: 'Add Airing to Calendar',
                              icon: Symbols.calendar_add_on,
                              onPressed: () {
                                final title = Uri.encodeComponent('${anime.displayTitle} - Simulcast');
                                final details = Uri.encodeComponent('Tracked on AniTrack: ${anime.displayTitle}');
                                final gCalUrl = 'https://calendar.google.com/calendar/render?action=TEMPLATE&text=$title&details=$details';
                                launchUrl(Uri.parse(gCalUrl), mode: LaunchMode.externalApplication);
                              },
                            ),
                          if (_flags.isFeatureEnabled('creator_studio'))
                            AniButton.outline(
                              size: AniButtonSize.small,
                              label: 'Create Social Card',
                              icon: Symbols.palette,
                              onPressed: () => CreatorStudioCardExporter.show(context, anime: anime),
                            ),
                        ],
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }
}

class _WhereToWatchSection extends StatelessWidget {
  final List<StreamingLinkModel> links;
  final bool compact;

  const _WhereToWatchSection({
    required this.links,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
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
        SizedBox(height: compact ? 8 : 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: links.map((s) {
            return AniFilterChip(
              icon: Symbols.play_circle,
              label: s.site,
              isSelected: false,
              onTap: () async {
                final uri = Uri.tryParse(s.url);
                if (uri != null) {
                  try {
                    final launched = await launchUrl(
                      uri,
                      mode: LaunchMode.externalApplication,
                    );
                    if (!launched && context.mounted) {
                      AniToast.warning(context, 'Could not open ${s.site}');
                    }
                  } catch (e) {
                    if (context.mounted) {
                      AniToast.error(context, 'Failed to open link: $e');
                    }
                  }
                }
              },
            );
          }).toList(),
        ),
      ],
    );
  }
}
