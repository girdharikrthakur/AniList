import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

/// Quick editor modal for a single watchlist entry (status, progress, personal score, notes, remove).
class WatchlistEntryEditorSheet extends ConsumerStatefulWidget {
  final WatchlistEntryModel entry;

  const WatchlistEntryEditorSheet({
    super.key,
    required this.entry,
  });

  static Future<void> show(BuildContext context, WatchlistEntryModel entry) {
    final isWide = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;
    if (isWide) {
      return AniDialog.show<void>(
        context: context,
        icon: Symbols.tune,
        title: 'Edit Watchlist Entry',
        subtitle: entry.anime.displayTitle,
        maxWidth: 480,
        child: WatchlistEntryEditorSheet(entry: entry),
      );
    }
    return AniBottomSheet.show<void>(
      context: context,
      icon: Symbols.tune,
      title: 'Edit Watchlist Entry',
      subtitle: entry.anime.displayTitle,
      initialChildSize: 0.72,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: WatchlistEntryEditorSheet(entry: entry),
      ),
    );
  }

  @override
  ConsumerState<WatchlistEntryEditorSheet> createState() =>
      _WatchlistEntryEditorSheetState();
}

class _WatchlistEntryEditorSheetState
    extends ConsumerState<WatchlistEntryEditorSheet> {
  late String _status;
  late int _progress;
  late final ValueNotifier<double> _sliderProgress;
  double? _score;
  late final TextEditingController _notesController;
  bool _saving = false;

  static const _statusOptions = <({
    String key,
    String label,
    IconData icon,
    Color color,
  })>[
    (
      key: 'WATCHING',
      label: 'Watching',
      icon: Symbols.play_circle,
      color: AppColors.watching,
    ),
    (
      key: 'PLAN_TO_WATCH',
      label: 'Plan to Watch',
      icon: Symbols.bookmark,
      color: AppColors.planToWatch,
    ),
    (
      key: 'COMPLETED',
      label: 'Completed',
      icon: Symbols.check_circle,
      color: AppColors.completed,
    ),
    (
      key: 'PAUSED',
      label: 'Paused',
      icon: Symbols.pause_circle,
      color: AppColors.paused,
    ),
    (
      key: 'DROPPED',
      label: 'Dropped',
      icon: Symbols.cancel,
      color: AppColors.dropped,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _status = widget.entry.status == 'ON_HOLD' ? 'PAUSED' : widget.entry.status;
    _progress = widget.entry.progress;
    _sliderProgress = ValueNotifier<double>(_progress.toDouble());
    _score = (widget.entry.score != null && widget.entry.score! > 0)
        ? widget.entry.score
        : null;
    _notesController = TextEditingController(text: widget.entry.notes ?? '');
  }

  @override
  void dispose() {
    _sliderProgress.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _setProgress(int next) {
    _progress = next;
    _sliderProgress.value = next.toDouble();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final notesText = _notesController.text.trim();
    final ok = await ref.read(watchlistProvider.notifier).updateEntry(
          widget.entry.animeId,
          status: _status,
          progress: _progress,
          score: _score,
          clearScore: _score == null && widget.entry.score != null,
          notes: notesText,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (ok) {
      Navigator.of(context).pop();
      InAppNotification.success(
        context,
        'Updated "${widget.entry.anime.displayTitle}"',
      );
    } else {
      InAppNotification.error(context, 'Failed to update watchlist entry');
    }
  }

  Future<void> _remove() async {
    final confirmed = await AniDialog.confirm(
      context: context,
      icon: Symbols.delete,
      title: 'Remove from Watchlist?',
      message:
          'Remove "${widget.entry.anime.displayTitle}" and its progress from your list?',
      confirmLabel: 'Remove',
      cancelLabel: 'Keep',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    final ok = await ref
        .read(watchlistProvider.notifier)
        .removeFromWatchlist(widget.entry.animeId);
    if (!mounted) return;
    setState(() => _saving = false);

    if (ok) {
      Navigator.of(context).pop();
      InAppNotification.info(
        context,
        'Removed "${widget.entry.anime.displayTitle}" from watchlist',
      );
    } else {
      InAppNotification.error(context, 'Failed to remove entry');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalEps = widget.entry.anime.episodes;
    final availableEps = widget.entry.anime.effectiveAvailableEpisodes;
    final maxSelectable = availableEps != null
        ? math.max(availableEps, _progress)
        : (_progress + 24).clamp(24, 5000);
    final sliderMax = maxSelectable > 0 ? maxSelectable.toDouble() : 1.0;
    final canSlide = !_saving && maxSelectable > 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Status',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _statusOptions.map((opt) {
            final isSel = _status == opt.key;
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _saving
                  ? null
                  : () {
                      setState(() {
                        _status = opt.key;
                        if (opt.key == 'COMPLETED' &&
                            availableEps != null &&
                            availableEps > 0) {
                          _setProgress(availableEps);
                        }
                      });
                    },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: isSel
                      ? opt.color.withValues(alpha: 0.16)
                      : colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSel
                        ? opt.color.withValues(alpha: 0.55)
                        : colorScheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      opt.icon,
                      size: 15,
                      color: isSel ? opt.color : colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      opt.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        color: isSel ? opt.color : colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        RepaintBoundary(
          child: ValueListenableBuilder<double>(
            valueListenable: _sliderProgress,
            builder: (context, rawSliderVal, _) {
              final displayEp = rawSliderVal.round().clamp(0, maxSelectable);
              final progressSummary = (totalEps != null &&
                      totalEps > 0 &&
                      availableEps != null &&
                      availableEps < totalEps)
                  ? '$displayEp / $availableEps avail ($totalEps total)'
                  : availableEps != null
                      ? '$displayEp / $availableEps'
                      : '$displayEp eps';
              final canIncrement = !_saving &&
                  (availableEps == null || displayEp < availableEps);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Episode Progress',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        progressSummary,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Symbols.remove, size: 16),
                        onPressed: !_saving && displayEp > 0
                            ? () => _setProgress(displayEp - 1)
                            : null,
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 4.5,
                            tickMarkShape: SliderTickMarkShape.noTickMark,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 8,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 16,
                            ),
                          ),
                          child: Slider(
                            key: const Key('watchlist_entry_progress_slider'),
                            value: rawSliderVal.clamp(0.0, sliderMax),
                            min: 0,
                            max: sliderMax,
                            onChanged: canSlide
                                ? (val) {
                                    _sliderProgress.value = val;
                                    _progress = val.round();
                                  }
                                : null,
                            onChangeEnd: canSlide
                                ? (val) => _setProgress(val.round())
                                : null,
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Symbols.add, size: 16),
                        onPressed: canIncrement
                            ? () => _setProgress(displayEp + 1)
                            : null,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'My Score',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              _score != null ? '${_score!.toStringAsFixed(0)} / 10' : 'Unrated',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: _score != null
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _buildScorePill(context, null, 'None'),
            for (int s = 1; s <= 10; s++)
              _buildScorePill(context, s.toDouble(), '$s'),
          ],
        ),
        const SizedBox(height: 16),
        AniTextField(
          controller: _notesController,
          maxLines: 2,
          hintText: 'Personal notes (optional)',
          prefixIcon: Symbols.edit_note,
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            AniButton.ghost(
              icon: Symbols.delete,
              label: 'Remove',
              onPressed: _saving ? null : _remove,
            ),
            const Spacer(),
            AniButton.ghost(
              label: 'Cancel',
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            AniButton.primary(
              icon: Symbols.check,
              label: _saving ? 'Saving...' : 'Save',
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildScorePill(BuildContext context, double? val, String label) {
    final colorScheme = Theme.of(context).colorScheme;
    final isSel = _score == val;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: _saving ? null : () => setState(() => _score = val),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSel
              ? colorScheme.primary.withValues(alpha: 0.16)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSel
                ? colorScheme.primary.withValues(alpha: 0.55)
                : colorScheme.outlineVariant.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
            color: isSel ? colorScheme.primary : colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
