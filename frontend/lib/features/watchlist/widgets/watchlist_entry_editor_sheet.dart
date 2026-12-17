import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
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
        title: context.l10n.watchlistEditEntryTitle,
        subtitle: entry.anime.displayTitle,
        maxWidth: 480,
        child: WatchlistEntryEditorSheet(entry: entry),
      );
    }
    return AniBottomSheet.show<void>(
      context: context,
      icon: Symbols.tune,
      title: context.l10n.watchlistEditEntryTitle,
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
  late int _totalRewatches;
  late bool _isPrivate;
  DateTime? _startedAt;
  DateTime? _completedAt;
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
      key: 'REWATCHING',
      label: 'Rewatching',
      icon: Symbols.replay,
      color: AppColors.rewatching,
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
    _totalRewatches = widget.entry.totalRewatches;
    _isPrivate = widget.entry.isPrivate;
    _startedAt = widget.entry.startedAt;
    _completedAt = widget.entry.completedAt;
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

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Not set';
    final d = dt.toLocal();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pickDate({required bool isStart}) async {
    final current = isStart ? _startedAt : _completedAt;
    final picked = await showDatePicker(
      context: context,
      initialDate: current?.toLocal() ?? DateTime.now(),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final utcDate = DateTime.utc(picked.year, picked.month, picked.day);
      if (isStart) {
        _startedAt = utcDate;
      } else {
        _completedAt = utcDate;
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final notesText = _notesController.text.trim();
    final ok = await ref.read(watchlistProvider.notifier).updateEntry(
          widget.entry.animeId,
          status: _status,
          progress: _progress,
          totalRewatches: _totalRewatches,
          score: _score,
          clearScore: _score == null && widget.entry.score != null,
          notes: notesText,
          isPrivate: _isPrivate,
          startedAt: _startedAt,
          clearStartedAt: _startedAt == null && widget.entry.startedAt != null,
          completedAt: _completedAt,
          clearCompletedAt:
              _completedAt == null && widget.entry.completedAt != null,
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
      InAppNotification.error(
        context,
        ref.read(watchlistProvider.notifier).lastErrorMessage ??
            'Failed to update watchlist entry',
      );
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
      InAppNotification.error(
        context,
        ref.read(watchlistProvider.notifier).lastErrorMessage ??
            'Failed to remove entry',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalEps = widget.entry.anime.episodes;
    final availableEps = widget.entry.anime.effectiveAvailableEpisodes;
    final maxSelectable = availableEps != null
        ? math.max(availableEps, _progress)
        : (_progress + 24).clamp(24, 5000);
    final sliderMax = maxSelectable > 0 ? maxSelectable.toDouble() : 1.0;
    final canSlide = !_saving && maxSelectable > 0;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Text(
          l10n.searchStatusLabel,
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
            final chipRadius = AniSurfaceStyle.chipBorderRadiusOf(context);
            return Semantics(
              button: true,
              selected: isSel,
              label: '${opt.label} status',
              child: InkWell(
                borderRadius: chipRadius,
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
                  borderRadius: chipRadius,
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
                    Flexible(
                      child: Text(
                        opt.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          color: isSel ? opt.color : colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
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
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        l10n.watchlistEpisodeProgress,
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
                        tooltip: 'Decrease episode progress',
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
                        tooltip: 'Increase episode progress',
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              l10n.watchlistMyScore,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              _score != null
                  ? '${_score!.toStringAsFixed(0)} / 10'
                  : l10n.episodeNoteUnrated,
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
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: AppSurfaces.cardDecoration(
            context,
            radius: AniSurfaceStyle.panelRadiusOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    l10n.watchlistTotalRewatches,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton.filledTonal(
                        key: const Key('watchlist_rewatch_dec'),
                        tooltip: 'Decrease rewatches',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Symbols.remove, size: 16),
                        onPressed: !_saving && _totalRewatches > 0
                            ? () => setState(() => _totalRewatches--)
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '$_totalRewatches',
                          key: const Key('watchlist_rewatch_count'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        key: const Key('watchlist_rewatch_inc'),
                        tooltip: 'Increase rewatches',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Symbols.add, size: 16),
                        onPressed: !_saving
                            ? () => setState(() => _totalRewatches++)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildDateChip(
                    context,
                    key: const Key('watchlist_started_date_chip'),
                    label: 'Started: ${_formatDate(_startedAt)}',
                    hasValue: _startedAt != null,
                    onTap: _saving ? null : () => _pickDate(isStart: true),
                    onClear: _saving || _startedAt == null
                        ? null
                        : () => setState(() => _startedAt = null),
                  ),
                  _buildDateChip(
                    context,
                    key: const Key('watchlist_completed_date_chip'),
                    label: 'Completed: ${_formatDate(_completedAt)}',
                    hasValue: _completedAt != null,
                    onTap: _saving ? null : () => _pickDate(isStart: false),
                    onClear: _saving || _completedAt == null
                        ? null
                        : () => setState(() => _completedAt = null),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                key: const Key('watchlist_private_switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  l10n.watchlistPrivateEntry,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  l10n.watchlistPrivateEntrySub,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                value: _isPrivate,
                onChanged: _saving
                    ? null
                    : (val) => setState(() => _isPrivate = val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AniButton.ghost(
              icon: Symbols.delete,
              label: l10n.watchlistRemove,
              onPressed: _saving ? null : _remove,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AniButton.ghost(
                  label: l10n.cancel,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
                AniButton.primary(
                  icon: Symbols.check,
                  label: _saving ? l10n.watchlistSaving : l10n.save,
                  onPressed: _saving ? null : _save,
                ),
              ],
            ),
          ],
        ),
        ],
      ),
    );
  }

  Widget _buildDateChip(
    BuildContext context, {
    required Key key,
    required String label,
    required bool hasValue,
    VoidCallback? onTap,
    VoidCallback? onClear,
  }) {
    final cs = Theme.of(context).colorScheme;
    final radius = AniSurfaceStyle.chipBorderRadiusOf(context);
    return InkWell(
      key: key,
      borderRadius: radius,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: hasValue
              ? cs.primary.withValues(alpha: 0.12)
              : cs.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: radius,
          border: Border.all(
            color: hasValue
                ? cs.primary.withValues(alpha: 0.45)
                : cs.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.calendar_today,
              size: 14,
              color: hasValue ? cs.primary : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: hasValue ? FontWeight.w600 : FontWeight.w500,
                  color: hasValue ? cs.primary : cs.onSurfaceVariant,
                ),
              ),
            ),
            if (onClear != null) ...[
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: 'Clear $label',
                child: Tooltip(
                  message: 'Clear date',
                  child: InkWell(
                    onTap: onClear,
                    child: Icon(Symbols.close, size: 14, color: cs.primary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildScorePill(BuildContext context, double? val, String label) {
    final colorScheme = Theme.of(context).colorScheme;
    final isSel = _score == val;
    final chipRadius = AniSurfaceStyle.chipBorderRadiusOf(context);
    return Semantics(
      button: true,
      selected: isSel,
      label: val == null
          ? 'No score'
          : 'Score ${val.toStringAsFixed(0)} out of 10',
      child: InkWell(
        borderRadius: chipRadius,
        onTap: _saving ? null : () => setState(() => _score = val),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSel
                ? colorScheme.primary.withValues(alpha: 0.16)
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: chipRadius,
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
      ),
    );
  }
}
