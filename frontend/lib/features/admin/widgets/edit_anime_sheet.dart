import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class EditAnimeSheet extends ConsumerStatefulWidget {
  final AdminAnimeRowModel anime;

  const EditAnimeSheet({super.key, required this.anime});

  @override
  ConsumerState<EditAnimeSheet> createState() => _EditAnimeSheetState();
}

class _EditAnimeSheetState extends ConsumerState<EditAnimeSheet> {
  late final TextEditingController _romajiCtrl;
  late final TextEditingController _englishCtrl;
  late final TextEditingController _episodesCtrl;
  late final TextEditingController _yearCtrl;
  late final TextEditingController _scoreCtrl;
  late final TextEditingController _coverCtrl;
  late final TextEditingController _bannerCtrl;
  late String _status;
  late String _format;
  bool _saving = false;

  static const _statuses = ['FINISHED', 'RELEASING', 'NOT_YET_RELEASED', 'CANCELLED', 'HIATUS'];
  static const _formats = ['TV', 'TV_SHORT', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'];

  @override
  void initState() {
    super.initState();
    final a = widget.anime;
    final normalizedScore = a.avgScore == null
        ? null
        : (a.avgScore! > 10.0 ? a.avgScore! / 10.0 : a.avgScore!);
    _romajiCtrl = TextEditingController(text: a.titleRomaji);
    _englishCtrl = TextEditingController(text: a.titleEnglish ?? '');
    _episodesCtrl = TextEditingController(text: a.episodes?.toString() ?? '');
    _yearCtrl = TextEditingController(text: a.seasonYear?.toString() ?? '');
    _scoreCtrl = TextEditingController(
      text: normalizedScore?.toStringAsFixed(1) ?? '',
    );
    _coverCtrl = TextEditingController(text: a.coverImageLarge ?? '');
    _bannerCtrl = TextEditingController(text: a.bannerImage ?? '');
    _status = _statuses.contains(a.status) ? a.status! : 'RELEASING';
    _format = _formats.contains(a.format) ? a.format! : 'TV';
  }

  @override
  void dispose() {
    _romajiCtrl.dispose();
    _englishCtrl.dispose();
    _episodesCtrl.dispose();
    _yearCtrl.dispose();
    _scoreCtrl.dispose();
    _coverCtrl.dispose();
    _bannerCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final romaji = _romajiCtrl.text.trim();
    if (romaji.isEmpty) {
      AniToast.warning(context, 'Romaji title cannot be empty');
      return;
    }

    int? episodes;
    final epRaw = _episodesCtrl.text.trim();
    if (epRaw.isNotEmpty) {
      episodes = int.tryParse(epRaw);
      if (episodes == null || episodes < 0) {
        AniToast.warning(context, 'Episodes must be a non-negative whole number');
        return;
      }
    }

    int? year;
    final yearRaw = _yearCtrl.text.trim();
    if (yearRaw.isNotEmpty) {
      year = int.tryParse(yearRaw);
      if (year == null || year < 1900 || year > 2100) {
        AniToast.warning(context, 'Year must be between 1900 and 2100');
        return;
      }
    }

    double? score;
    final scoreRaw = _scoreCtrl.text.trim();
    if (scoreRaw.isNotEmpty) {
      score = double.tryParse(scoreRaw);
      if (score == null || score < 0) {
        AniToast.warning(context, 'Score must be between 0.0 and 10.0');
        return;
      }
      if (score > 10.0) {
        score = (score / 10.0).clamp(0.0, 10.0);
      }
    }

    setState(() => _saving = true);
    final payload = <String, dynamic>{
      'title_romaji': romaji,
      'title_english': _englishCtrl.text.trim().isEmpty ? null : _englishCtrl.text.trim(),
      'status': _status,
      'format': _format,
      if (episodes != null || widget.anime.episodes != null) 'episodes': episodes,
      if (year != null || widget.anime.seasonYear != null) 'season_year': year,
      if (score != null || widget.anime.avgScore != null) 'avg_score': score,
      'cover_image_large': _coverCtrl.text.trim().isEmpty ? null : _coverCtrl.text.trim(),
      'banner_image': _bannerCtrl.text.trim().isEmpty ? null : _bannerCtrl.text.trim(),
    };
    final ok = await ref.read(adminActionsProvider.notifier).updateAnime(widget.anime.id, payload);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop('updated');
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to update anime',
      );
    }
  }

  Future<void> _delete() async {
    final confirm = await AniDialog.confirm(
      context: context,
      icon: Symbols.delete,
      title: 'Delete Anime Entry',
      message: 'Permanently delete "${widget.anime.displayTitle}" (#${widget.anime.id})?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirm || !mounted) return;
    setState(() => _saving = true);
    final ok = await ref.read(adminActionsProvider.notifier).deleteAnime(widget.anime.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop('deleted');
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to delete anime',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  const Icon(Symbols.edit_note, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Edit #${widget.anime.id} · ${widget.anime.displayTitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Symbols.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    TextField(
                      controller: _romajiCtrl,
                      decoration: const InputDecoration(labelText: 'Title (Romaji) *'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _englishCtrl,
                      decoration: const InputDecoration(labelText: 'Title (English)'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _status,
                            decoration: const InputDecoration(labelText: 'Status'),
                            items: _statuses
                                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _status = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _format,
                            decoration: const InputDecoration(labelText: 'Format'),
                            items: _formats
                                .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _format = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final epField = TextField(
                          controller: _episodesCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Episodes'),
                        );
                        final yearField = TextField(
                          controller: _yearCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Year'),
                        );
                        final scoreField = TextField(
                          controller: _scoreCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Avg Score (0-10)'),
                        );

                        if (constraints.maxWidth < 460) {
                          return Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(child: epField),
                                  const SizedBox(width: 12),
                                  Expanded(child: yearField),
                                ],
                              ),
                              const SizedBox(height: 12),
                              scoreField,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: epField),
                            const SizedBox(width: 12),
                            Expanded(child: yearField),
                            const SizedBox(width: 12),
                            Expanded(child: scoreField),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _coverCtrl,
                      decoration: const InputDecoration(labelText: 'Cover Image URL'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _bannerCtrl,
                      decoration: const InputDecoration(labelText: 'Banner Image URL'),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isMobile = constraints.maxWidth < 480;
                  final deleteBtn = AniButton.ghost(
                    onPressed: _saving ? null : _delete,
                    icon: Symbols.delete,
                    label: 'Delete',
                    customColor: theme.colorScheme.error,
                  );
                  final cancelBtn = AniButton.ghost(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    label: 'Cancel',
                  );
                  final saveBtn = AniButton.primary(
                    isFullWidth: isMobile,
                    onPressed: _saving ? null : _save,
                    icon: Symbols.save,
                    label: _saving ? 'Saving...' : 'Save Changes',
                    isLoading: _saving,
                  );

                  if (isMobile) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            deleteBtn,
                            cancelBtn,
                          ],
                        ),
                        const SizedBox(height: 8),
                        saveBtn,
                      ],
                    );
                  }

                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      deleteBtn,
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          cancelBtn,
                          const SizedBox(width: 8),
                          saveBtn,
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
