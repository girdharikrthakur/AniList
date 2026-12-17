import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/anime_detail/providers/episode_notes_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class EpisodeRatingModal extends ConsumerStatefulWidget {
  final int animeId;
  final int episodeNumber;
  final String? episodeTitle;
  final double? initialRating;

  const EpisodeRatingModal({
    super.key,
    required this.animeId,
    required this.episodeNumber,
    this.episodeTitle,
    this.initialRating,
  });

  static Future<void> show(
    BuildContext context, {
    required int animeId,
    required int episodeNumber,
    String? episodeTitle,
    double? initialRating,
  }) {
    return AniDialog.show<void>(
      context: context,
      maxWidth: 400,
      title: 'Rate Episode $episodeNumber',
      child: EpisodeRatingModal(
        animeId: animeId,
        episodeNumber: episodeNumber,
        episodeTitle: episodeTitle,
        initialRating: initialRating,
      ),
    );
  }

  @override
  ConsumerState<EpisodeRatingModal> createState() => _EpisodeRatingModalState();
}

class _EpisodeRatingModalState extends ConsumerState<EpisodeRatingModal> {
  late double _rating;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _rating = (widget.initialRating ?? 8.0).clamp(1.0, 10.0);
  }

  String _getRatingVerdict(double score) {
    if (score >= 9.5) return 'Masterpiece';
    if (score >= 8.5) return 'Amazing';
    if (score >= 7.5) return 'Great';
    if (score >= 6.5) return 'Good';
    if (score >= 5.5) return 'Fine';
    if (score >= 4.5) return 'Average';
    if (score >= 3.5) return 'Mediocre';
    return 'Terrible';
  }

  Future<void> _submit() async {
    setState(() => _isSaving = true);
    final ok = await ref.read(episodeNotesActionsProvider.notifier).rateEpisode(
          animeId: widget.animeId,
          episodeNumber: widget.episodeNumber,
          rating: _rating,
        );
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      InAppNotification.success(context, 'Rated Episode ${widget.episodeNumber}: ${_rating.toStringAsFixed(1)} / 10');
      Navigator.of(context).pop();
    } else {
      InAppNotification.error(context, 'Failed to save episode rating');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.episodeTitle != null && widget.episodeTitle!.trim().isNotEmpty) ...[
          Text(
            widget.episodeTitle!.trim(),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
        ],

        // Score display badge (Clean numerical pill, strictly no star shapes)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: 0.35),
            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
            border: Border.all(color: colorScheme.primary.withValues(alpha: 0.35)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    _rating.toStringAsFixed(1),
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: colorScheme.primary,
                    ),
                  ),
                  Text(
                    ' / 10',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: colorScheme.primary),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _getRatingVerdict(_rating),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.md),

        // 10 Interactive Numerical Rating Segments (Strictly no star shapes)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(10, (idx) {
            final segVal = idx + 1.0;
            final isSelected = _rating >= segVal;

            return Expanded(
              child: Semantics(
                button: true,
                selected: isSelected,
                label: 'Rate ${idx + 1} out of 10',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _rating = segVal),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  height: AppDimensions.controlSm,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerLow,
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : AppSurfaces.borderColor(context),
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '${idx + 1}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
          }),
        ),

        // Precision Slider (0.5 increments)
        Slider(
          value: _rating,
          min: 1.0,
          max: 10.0,
          divisions: 18,
          activeColor: colorScheme.primary,
          label: _rating.toStringAsFixed(1),
          onChanged: (val) => setState(() => _rating = val),
        ),

        const SizedBox(height: AppSpacing.md),

        // Action Buttons Row
        Row(
          children: [
            Expanded(
              child: AniButton.outline(
                label: 'Cancel',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AniButton.primary(
                label: 'Save Rating',
                icon: Symbols.check,
                isLoading: _isSaving,
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
