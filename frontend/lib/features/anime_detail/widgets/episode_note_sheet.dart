import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/models/episode_note_model.dart';
import 'package:anitrack/features/anime_detail/providers/episode_notes_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class EpisodeNoteSheet extends ConsumerStatefulWidget {
  final int animeId;
  final int episodeNumber;
  final String? episodeTitle;
  final EpisodeNoteModel? existingNote;

  const EpisodeNoteSheet({
    super.key,
    required this.animeId,
    required this.episodeNumber,
    this.episodeTitle,
    this.existingNote,
  });

  static Future<void> show(
    BuildContext context, {
    required int animeId,
    required int episodeNumber,
    String? episodeTitle,
    EpisodeNoteModel? existingNote,
  }) {
    return showAniModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: EpisodeNoteSheet(
          animeId: animeId,
          episodeNumber: episodeNumber,
          episodeTitle: episodeTitle,
          existingNote: existingNote,
        ),
      ),
    );
  }

  @override
  ConsumerState<EpisodeNoteSheet> createState() => _EpisodeNoteSheetState();
}

class _EpisodeNoteSheetState extends ConsumerState<EpisodeNoteSheet> {
  late final TextEditingController _textCtrl;
  double? _rating;
  bool _isSpoiler = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.existingNote?.noteText ?? '');
    _rating = widget.existingNote?.rating;
    _isSpoiler = widget.existingNote?.isSpoiler ?? false;
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _rating == null) {
      InAppNotification.error(context, 'Please select a rating or enter notes before saving');
      return;
    }

    setState(() => _isSaving = true);
    final ok = await ref.read(episodeNotesActionsProvider.notifier).saveNote(
          animeId: widget.animeId,
          episodeNumber: widget.episodeNumber,
          noteText: text,
          rating: _rating,
          isSpoiler: _isSpoiler,
        );
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      InAppNotification.success(context, 'Episode ${widget.episodeNumber} updated!');
      Navigator.of(context).pop();
    } else {
      InAppNotification.error(context, 'Failed to save episode note');
    }
  }

  Future<void> _delete() async {
    final ok = await ref.read(episodeNotesActionsProvider.notifier).deleteNote(
          animeId: widget.animeId,
          episodeNumber: widget.episodeNumber,
        );
    if (!mounted) return;
    if (ok) {
      InAppNotification.success(context, 'Note deleted');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AniSurfaceStyle.sheetBorderRadiusOf(context),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                    context,
                    compact: true,
                  ),
                ),
                child: Icon(Symbols.edit_note, color: colorScheme.primary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Episode ${widget.episodeNumber} Notes',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (widget.episodeTitle != null)
                      Text(
                        widget.episodeTitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if (widget.existingNote != null)
                IconButton(
                  tooltip: 'Delete Note',
                  icon: const Icon(Symbols.delete_outline, color: Colors.redAccent),
                  onPressed: _delete,
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Quick Rating slider / selector
          Row(
            children: [
              Text(context.l10n.episodeNoteRatingLabel, style: theme.textTheme.labelMedium),
              const Spacer(),
              if (_rating != null)
                Text(
                  '${_rating!.toStringAsFixed(1)} / 10',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                )
              else
                Text(context.l10n.episodeNoteUnrated, style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant)),
            ],
          ),
          Slider(
            value: _rating ?? 8.0,
            min: 1.0,
            max: 10.0,
            divisions: 18,
            label: _rating?.toStringAsFixed(1) ?? '8.0',
            onChanged: (val) => setState(() => _rating = val),
          ),
          const SizedBox(height: 8),

          // Note text input
          AniInputScrollGuard(
            child: TextField(
              controller: _textCtrl,
              scrollPhysics: aniInputScrollPhysics,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Jot your live impressions, plot twists, theories, or favorite quotes...',
                border: OutlineInputBorder(
                  borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                ),
                filled: true,
                fillColor: colorScheme.surfaceContainerLow,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Spoiler toggle
          Row(
            children: [
              Checkbox(
                value: _isSpoiler,
                onChanged: (val) => setState(() => _isSpoiler = val ?? false),
              ),
              Text(context.l10n.episodeNoteSpoilerLabel, style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 16),

          // Save button
          Row(
            children: [
              Expanded(
                child: AniButton.primary(
                  label: widget.existingNote != null
                      ? context.l10n.episodeNoteUpdate
                      : context.l10n.episodeNoteSave,
                  icon: Symbols.save,
                  isLoading: _isSaving,
                  onPressed: _isSaving ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
