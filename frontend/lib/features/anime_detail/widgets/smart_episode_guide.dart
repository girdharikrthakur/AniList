import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/anime_detail/models/episode_note_model.dart';
import 'package:anitrack/features/anime_detail/providers/episode_notes_provider.dart';
import 'package:anitrack/features/anime_detail/widgets/episode_note_sheet.dart';
import 'package:anitrack/features/anime_detail/widgets/episode_rating_modal.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/design_system/ani_dialog.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _EpisodeFilter { all, canon, filler, unwatched }

/// Smart Episode Guide powered by Kitsu stills & Jikan canon/filler flags.
/// Supports instant canon/filler/unwatched filtering, Auto-Advance Past Fillers mode,
/// and frosted episode detail modal with synopses.
class SmartEpisodeGuide extends ConsumerStatefulWidget {
  final AnimeDetailModel anime;
  final int currentProgress;
  final bool isInWatchlist;

  const SmartEpisodeGuide({
    super.key,
    required this.anime,
    this.currentProgress = 0,
    this.isInWatchlist = false,
  });

  @override
  ConsumerState<SmartEpisodeGuide> createState() => _SmartEpisodeGuideState();
}

class _SmartEpisodeGuideState extends ConsumerState<SmartEpisodeGuide> {
  _EpisodeFilter _filter = _EpisodeFilter.all;
  bool _isExpanded = false;
  bool _isRefreshingEpisodes = false;

  Future<void> _handleRefreshEpisodes() async {
    if (_isRefreshingEpisodes) return;
    setState(() => _isRefreshingEpisodes = true);
    InAppNotification.refreshing(context);
    try {
      await forceRefreshEpisodes(ref, widget.anime.id);
      if (mounted) {
        InAppNotification.success(context, 'Episode guide refreshed');
      }
    } catch (_) {
      if (mounted) {
        InAppNotification.warning(context, 'Could not refresh episode details');
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshingEpisodes = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final episodesAsync = ref.watch(animeEpisodesProvider(widget.anime.id));
    final skipFiller = ref.watch(skipFillerModeProvider);

    final List<EpisodeItemModel> resolvedEpisodes = episodesAsync.when(
      data: (list) => list.isNotEmpty ? list : widget.anime.episodesList,
      loading: () => widget.anime.episodesList,
      error: (_, _) => widget.anime.episodesList,
    );

    if (episodesAsync.isLoading && resolvedEpisodes.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Symbols.video_library, size: 20, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Smart Episode Guide',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...List.generate(
            3,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ShimmerBox(
                width: double.infinity,
                height: 64,
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              ),
            ),
          ),
        ],
      );
    }

    if (resolvedEpisodes.isEmpty) {
      return const SizedBox.shrink();
    }

    final breakdown = widget.anime.canonBreakdown;
    final mixedCount = breakdown != null && breakdown.totalEpisodes > 0
        ? breakdown.mixedCanonEpisodes
        : resolvedEpisodes.where((e) => e.canonType == 'MIXED_CANON').length;
    final recapCount = breakdown != null && breakdown.totalEpisodes > 0
        ? breakdown.recapEpisodes
        : resolvedEpisodes.where((e) => e.isRecap || e.canonType == 'RECAP').length;
    final pureFillerCount = breakdown != null && breakdown.totalEpisodes > 0
        ? breakdown.fillerEpisodes
        : resolvedEpisodes
            .where((e) => (e.isFiller || e.canonType == 'FILLER') && !e.isRecap && e.canonType != 'RECAP')
            .length;
    final fillerCount = resolvedEpisodes
        .where((e) => e.isFiller || e.isRecap || e.canonType == 'FILLER' || e.canonType == 'RECAP')
        .length;
    final canonCount = breakdown != null && breakdown.totalEpisodes > 0
        ? breakdown.canonEpisodes
        : (resolvedEpisodes.length - fillerCount - mixedCount).clamp(0, resolvedEpisodes.length);
    final fillerPct = breakdown != null && breakdown.totalEpisodes > 0
        ? breakdown.fillerPercentage
        : (resolvedEpisodes.isNotEmpty ? (fillerCount / resolvedEpisodes.length) * 100.0 : 0.0);
    final unwatchedEpisodes = widget.isInWatchlist && widget.currentProgress > 0
        ? resolvedEpisodes.where((e) => e.number > widget.currentProgress).toList()
        : const <EpisodeItemModel>[];
    final showUnwatchedFilter =
        unwatchedEpisodes.isNotEmpty && unwatchedEpisodes.length < resolvedEpisodes.length;
    final hasIncompleteMetadata = resolvedEpisodes.every(
      (e) =>
          e.thumbnailUrl == null &&
          (e.title == null ||
              e.title!.trim().isEmpty ||
              e.title!.trim().toLowerCase() == 'episode ${e.number}'),
    );

    final effectiveFilter = switch (_filter) {
      _EpisodeFilter.canon || _EpisodeFilter.filler when fillerCount == 0 => _EpisodeFilter.all,
      _EpisodeFilter.unwatched when !showUnwatchedFilter => _EpisodeFilter.all,
      _ => _filter,
    };

    final filtered = switch (effectiveFilter) {
      _EpisodeFilter.all => resolvedEpisodes,
      _EpisodeFilter.canon => resolvedEpisodes.where((e) => !e.isFiller && !e.isRecap).toList(),
      _EpisodeFilter.filler => resolvedEpisodes.where((e) => e.isFiller || e.isRecap).toList(),
      _EpisodeFilter.unwatched => unwatchedEpisodes,
    };

    const previewLimit = 6;
    final visibleList = _isExpanded ? filtered : filtered.take(previewLimit).toList();

    final notesAsync = ref.watch(animeEpisodeNotesProvider(widget.anime.id));
    final notesList = notesAsync.valueOrNull ?? const <EpisodeNoteModel>[];
    final notesMap = {for (final n in notesList) n.episodeNumber: n};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header + Refresh / Auto-Skip Toggle
        Row(
          children: [
            Icon(Symbols.video_library, size: 20, color: colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Episode Guide (${resolvedEpisodes.length})',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (hasIncompleteMetadata)
              IconButton(
                tooltip: 'Fetch episode titles & thumbnails',
                onPressed: _isRefreshingEpisodes ? null : _handleRefreshEpisodes,
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                icon: _isRefreshingEpisodes
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.primary,
                        ),
                      )
                    : Icon(Symbols.refresh, size: 18, color: colorScheme.primary),
              ),
            if (fillerCount > 0)
              Tooltip(
                message: 'Automatically skip filler & recap episodes when advancing progress',
                child: InkWell(
                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                  onTap: () {
                    final next = !skipFiller;
                    ref.read(skipFillerModeProvider.notifier).setEnabled(next);
                    InAppNotification.info(
                      context,
                      next ? 'Auto-skip fillers enabled' : 'Auto-skip fillers disabled',
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: skipFiller
                          ? colorScheme.primary.withValues(alpha: 0.16)
                          : AppSurfaces.panelFill(context),
                      borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                      border: Border.all(
                        color: skipFiller
                            ? colorScheme.primary.withValues(alpha: 0.45)
                            : AppSurfaces.borderColor(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Symbols.fast_forward,
                          size: 14,
                          color: skipFiller ? colorScheme.primary : colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Skip Fillers',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: skipFiller ? colorScheme.primary : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 10),

        // Filter Chips Row (only show Canon/Filler filters when fillers actually exist)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _FilterChip(
              label: 'All (${resolvedEpisodes.length})',
              selected: effectiveFilter == _EpisodeFilter.all,
              onTap: () => setState(() => _filter = _EpisodeFilter.all),
            ),
            if (fillerCount > 0 || mixedCount > 0) ...[
              _FilterChip(
                label: 'Manga Canon ($canonCount)',
                selected: effectiveFilter == _EpisodeFilter.canon,
                accentColor: AppColors.watching,
                onTap: () => setState(() => _filter = _EpisodeFilter.canon),
              ),
              if (mixedCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.planToWatch.withValues(alpha: 0.12),
                    borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                    border: Border.all(
                      color: AppColors.planToWatch.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Mixed Canon ($mixedCount)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.adaptAccent(context, AppColors.planToWatch),
                    ),
                  ),
                ),
              if (fillerCount > 0)
                _FilterChip(
                  label: recapCount > 0
                      ? 'Filler ($pureFillerCount) · Recap ($recapCount)'
                      : 'Filler ($fillerCount)',
                  selected: effectiveFilter == _EpisodeFilter.filler,
                  accentColor: AppColors.planToWatch,
                  onTap: () => setState(() => _filter = _EpisodeFilter.filler),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: AppSurfaces.panelDecoration(context, radius: 16),
                child: Text(
                  '${fillerPct.toStringAsFixed(0)}% Filler',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ] else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.watching.withValues(alpha: 0.12),
                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                  border: Border.all(color: AppColors.watching.withValues(alpha: 0.35)),
                ),
                child: const Text(
                  'All Canon (No Fillers)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.watching,
                  ),
                ),
              ),
            if (showUnwatchedFilter)
              _FilterChip(
                label: 'Unwatched (${unwatchedEpisodes.length})',
                selected: effectiveFilter == _EpisodeFilter.unwatched,
                accentColor: colorScheme.primary,
                onTap: () => setState(() => _filter = _EpisodeFilter.unwatched),
              ),
          ],
        ),

        const SizedBox(height: 10),

        // Episode Cards with filter/expand transition
        AniContentSwitcher(
          duration: AppMotion.selectionDuration,
          child: Column(
            key: ValueKey('${effectiveFilter.name}|$_isExpanded|${visibleList.length}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (visibleList.isEmpty)
                GlassContainer(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      'No episodes match this filter.',
                      style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12.5),
                    ),
                  ),
                )
              else
                ...visibleList.map((ep) {
                  final isWatched = widget.isInWatchlist && ep.number <= widget.currentProgress;
                  final note = notesMap[ep.number];
                  return _EpisodeRowCard(
                    episode: ep,
                    isWatched: isWatched,
                    note: note,
                    onRateTap: () => EpisodeRatingModal.show(
                      context,
                      animeId: widget.anime.id,
                      episodeNumber: ep.number,
                      episodeTitle: ep.title,
                      initialRating: note?.rating,
                    ),
                    onNoteTap: () => EpisodeNoteSheet.show(
                      context,
                      animeId: widget.anime.id,
                      episodeNumber: ep.number,
                      episodeTitle: ep.title,
                      existingNote: note,
                    ),
                    onTap: () => _showEpisodeDetailModal(context, ep, isWatched, note),
                  );
                }),
            ],
          ),
        ),

        // Expand / Collapse Button
        if (filtered.length > previewLimit) ...[
          const SizedBox(height: 6),
          Center(
            child: AniButton.ghost(
              icon: _isExpanded ? Symbols.expand_less : Symbols.expand_more,
              label: _isExpanded
                  ? 'Show Fewer Episodes'
                  : 'Show All ${filtered.length} Episodes',
              onPressed: () => setState(() => _isExpanded = !_isExpanded),
            ),
          ),
        ],
      ],
    );
  }

  void _showEpisodeDetailModal(BuildContext context, EpisodeItemModel ep, bool isWatched, EpisodeNoteModel? note) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final badgeLabel = switch (ep.canonType) {
      'RECAP' => 'RECAP',
      'FILLER' => 'FILLER',
      'MIXED_CANON' => 'MIXED CANON',
      _ => ep.isRecap ? 'RECAP' : (ep.isFiller ? 'FILLER' : 'MANGA CANON'),
    };
    final badgeColor = switch (badgeLabel) {
      'RECAP' => AppColors.dropped,
      'FILLER' => AppColors.planToWatch,
      'MIXED CANON' => Colors.amber.shade700,
      _ => AppColors.watching,
    };

    AniDialog.show(
      context: context,
      icon: Symbols.movie,
      title: 'Episode ${ep.number}',
      subtitle: ep.title ?? 'Episode ${ep.number}',
      maxWidth: 480,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ep.thumbnailUrl != null) ...[
            ClipRRect(
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: AniNetworkImage(
                  imageUrl: ep.thumbnailUrl!,
                  memCacheWidth: 720,
                  fit: BoxFit.cover,
                  errorWidget: Container(
                    color: colorScheme.surfaceContainerHighest,
                    child: const Icon(Symbols.image_not_supported, size: 32),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.16),
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ),
              if (note?.rating != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.16),
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    border: Border.all(color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    '${note!.rating!.toStringAsFixed(1)} / 10',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.adaptAccent(context, Colors.amber),
                    ),
                  ),
                ),
              if (ep.airDate != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: AppSurfaces.panelDecoration(context, radius: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Symbols.calendar_today, size: 12, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        ep.airDate!,
                        style: TextStyle(fontSize: 10.5, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            (ep.synopsis != null && ep.synopsis!.trim().isNotEmpty)
                ? ep.synopsis!.trim()
                : 'No episode synopsis available yet.',
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.5,
              fontSize: 12.5,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actionsBuilder: (dialogCtx) => [
        AniButton.ghost(
          onPressed: () => AniDialog.pop(dialogCtx),
          label: 'Close',
        ),
        AniButton.tonal(
          icon: Symbols.rate_review,
          label: note?.rating != null ? 'Rated ${note!.rating!.toStringAsFixed(1)} / 10' : 'Rate Episode',
          onPressed: () {
            AniDialog.pop(dialogCtx);
            EpisodeRatingModal.show(
              context,
              animeId: widget.anime.id,
              episodeNumber: ep.number,
              episodeTitle: ep.title,
              initialRating: note?.rating,
            );
          },
        ),
        if (widget.isInWatchlist)
          AniButton.primary(
            icon: isWatched ? Symbols.check_circle : Symbols.done_all,
            label: isWatched ? 'Already Watched (Ep ${ep.number})' : 'Mark Up to Ep ${ep.number}',
            onPressed: isWatched
                ? null
                : () async {
                    final ok = await ref
                        .read(watchlistProvider.notifier)
                        .updateProgress(widget.anime.id, ep.number);
                    if (!dialogCtx.mounted) return;
                    AniDialog.pop(dialogCtx);
                    if (!context.mounted) return;
                    if (ok) {
                      InAppNotification.success(
                        context,
                        'Progress updated to Episode ${ep.number}',
                      );
                    } else {
                      InAppNotification.error(
                        context,
                        ref.read(watchlistProvider.notifier).lastErrorMessage ??
                            'Failed to update progress',
                      );
                    }
                  },
          ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? accentColor;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeColor = accentColor ?? colorScheme.primary;

    final chipRadius = AniSurfaceStyle.chipBorderRadiusOf(context);
    return InkWell(
      borderRadius: chipRadius,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.selectionDuration,
        curve: AppMotion.enterCurve,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.16)
              : AppSurfaces.panelFill(context),
          borderRadius: chipRadius,
          border: Border.all(
            color: selected
                ? activeColor.withValues(alpha: 0.55)
                : AppSurfaces.borderColor(context),
          ),
        ),
        child: AnimatedDefaultTextStyle(
          duration: AppMotion.selectionDuration,
          curve: AppMotion.enterCurve,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? activeColor : colorScheme.onSurfaceVariant,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

class _EpisodeRowCard extends StatelessWidget {
  final EpisodeItemModel episode;
  final bool isWatched;
  final EpisodeNoteModel? note;
  final VoidCallback? onRateTap;
  final VoidCallback? onNoteTap;
  final VoidCallback onTap;

  const _EpisodeRowCard({
    required this.episode,
    required this.isWatched,
    this.note,
    this.onRateTap,
    this.onNoteTap,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bool isFillerOrRecap = episode.isFiller || episode.isRecap;
    final String statusLabel = episode.isRecap ? 'RECAP' : (episode.isFiller ? 'FILLER' : 'CANON');
    final Color statusColor = episode.isRecap
        ? AppColors.dropped
        : (episode.isFiller ? AppColors.planToWatch : AppColors.watching);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassContainer(
        padding: EdgeInsets.zero,
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        enableBlur: false,
        customBorder: isWatched
            ? Border.all(color: colorScheme.primary.withValues(alpha: 0.35))
            : null,
        child: InkWell(
          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                // Thumbnail (16:9 Kitsu episode still or episode number placeholder)
                ClipRRect(
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                    context,
                    compact: true,
                  ),
                  child: SizedBox(
                    width: 88,
                    height: 50,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (episode.thumbnailUrl != null)
                          AniNetworkImage(
                            imageUrl: episode.thumbnailUrl!,
                            memCacheWidth: 240,
                            fit: BoxFit.cover,
                            showRetryOnError: false,
                            errorWidget: _buildEpNumberBox(colorScheme),
                          )
                        else
                          _buildEpNumberBox(colorScheme),
                        Positioned(
                          bottom: 3,
                          left: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            ),
                            child: Text(
                              'EP ${episode.number}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Title & Date
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        episode.title?.isNotEmpty == true
                            ? episode.title!
                            : 'Episode ${episode.number}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: isWatched ? colorScheme.primary : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (note?.rating != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.16),
                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                border: Border.all(color: AppColors.adaptAccent(context, Colors.amber).withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                note!.rating!.toStringAsFixed(1),
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.adaptAccent(context, Colors.amber),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (episode.airDate != null) ...[
                            Text(
                              episode.airDate!,
                              style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.14),
                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                              border: Border.all(
                                color: statusColor.withValues(alpha: isFillerOrRecap ? 0.45 : 0.25),
                              ),
                            ),
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (onRateTap != null)
                  IconButton(
                    icon: Icon(
                      Symbols.rate_review,
                      size: 18,
                      color: note?.rating != null
                          ? Colors.amber
                          : colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                    tooltip: note?.rating != null
                        ? 'Rated ${note!.rating!.toStringAsFixed(1)} / 10'
                        : 'Rate Episode',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: onRateTap,
                  ),

                if (onNoteTap != null)
                  IconButton(
                    icon: Icon(
                      note != null ? Symbols.edit_note : Symbols.note_add,
                      size: 20,
                      color: note != null
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                    tooltip: note != null ? 'Edit Episode Note' : 'Add Note',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: onNoteTap,
                  ),

                if (isWatched)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Symbols.check_circle,
                      size: 18,
                      color: colorScheme.primary,
                      fill: 1,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Symbols.chevron_right,
                      size: 18,
                      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEpNumberBox(ColorScheme colorScheme) {
    return Container(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
      child: Center(
        child: Icon(Symbols.play_circle, size: 22, color: colorScheme.onSurfaceVariant),
      ),
    );
  }
}
