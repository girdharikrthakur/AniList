import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class AddCustomAnimeScreen extends ConsumerStatefulWidget {
  const AddCustomAnimeScreen({super.key});

  @override
  ConsumerState<AddCustomAnimeScreen> createState() => _AddCustomAnimeScreenState();
}

class _AddCustomAnimeScreenState extends ConsumerState<AddCustomAnimeScreen> {
  final _formKey = GlobalKey<FormState>();

  // Core Metadata
  final _titleRomajiController = TextEditingController();
  final _titleEnglishController = TextEditingController();
  final _titleNativeController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _episodesController = TextEditingController();
  final _durationController = TextEditingController();
  final _scoreController = TextEditingController();
  final _coverUrlController = TextEditingController();
  final _bannerUrlController = TextEditingController();

  // Release Dates & Seasonality
  final _startDateController = TextEditingController();
  final _endDateController = TextEditingController();
  final _seasonYearController = TextEditingController();

  // Studios & Tags
  final _studiosController = TextEditingController();
  final _tagsController = TextEditingController();

  // Manga / Adaptation Source Bridge
  final _mangaStartChapterController = TextEditingController();
  final _mangaStartVolumeController = TextEditingController();
  final _mangaAdaptedRangeController = TextEditingController();
  final _mangaSkippedNotesController = TextEditingController();
  final _mangaAdaptationNotesController = TextEditingController();
  final _mangaReadUrlController = TextEditingController();
  final _mangaSourceAnilistIdController = TextEditingController();
  String _mangaVerificationSource = 'admin_verified';

  // Franchise Relation Input
  final _relTitleController = TextEditingController();
  final _relYearController = TextEditingController();
  final _relOrderWeightController = TextEditingController(text: '1');

  String _format = 'TV';
  String _status = 'FINISHED';
  String? _season = 'SPRING';
  String _mangaSourceType = 'Manga';

  // Relation draft inputs
  String _relRelation = 'SEQUEL';
  String _relType = 'TV';
  bool _relIsCanon = true;

  final List<String> _selectedGenres = [];
  final List<Map<String, dynamic>> _relations = [];

  static const List<String> _formats = ['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'];
  static const List<String> _statuses = ['RELEASING', 'FINISHED', 'NOT_YET_RELEASED', 'CANCELLED', 'HIATUS'];
  static const List<String> _seasons = ['SPRING', 'SUMMER', 'FALL', 'WINTER'];
  static const List<String> _mangaSourceTypes = ['Manga', 'Light Novel', 'Webtoon', 'Visual Novel', 'Original'];
  static const List<String> _relationTypes = ['SEQUEL', 'PREQUEL', 'SIDE_STORY', 'SPIN_OFF', 'ALTERNATIVE', 'PARENT', 'SUMMARY'];

  static const List<String> _allGenres = [
    'Action', 'Adventure', 'Comedy', 'Drama', 'Fantasy',
    'Mystery', 'Psychological', 'Romance', 'Sci-Fi', 'Supernatural'
  ];

  @override
  void dispose() {
    _titleRomajiController.dispose();
    _titleEnglishController.dispose();
    _titleNativeController.dispose();
    _descriptionController.dispose();
    _episodesController.dispose();
    _durationController.dispose();
    _scoreController.dispose();
    _coverUrlController.dispose();
    _bannerUrlController.dispose();
    _startDateController.dispose();
    _endDateController.dispose();
    _seasonYearController.dispose();
    _studiosController.dispose();
    _tagsController.dispose();
    _mangaStartChapterController.dispose();
    _mangaStartVolumeController.dispose();
    _mangaAdaptedRangeController.dispose();
    _mangaSkippedNotesController.dispose();
    _mangaAdaptationNotesController.dispose();
    _mangaReadUrlController.dispose();
    _mangaSourceAnilistIdController.dispose();
    _relTitleController.dispose();
    _relYearController.dispose();
    _relOrderWeightController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(1960),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      final yyyy = picked.year.toString().padLeft(4, '0');
      final mm = picked.month.toString().padLeft(2, '0');
      final dd = picked.day.toString().padLeft(2, '0');
      controller.text = '$yyyy-$mm-$dd';
    }
  }

  void _handleAddRelation() {
    final title = _relTitleController.text.trim();
    if (title.isEmpty) {
      AniToast.error(context, 'Please enter a related anime title');
      return;
    }

    final year = int.tryParse(_relYearController.text.trim());
    final weight = int.tryParse(_relOrderWeightController.text.trim()) ?? 1;

    setState(() {
      _relations.add({
        'relation': _relRelation,
        'title': title,
        'type': _relType,
        'season_year': ?year,
        'story_order_weight': weight,
        'is_canon': _relIsCanon,
      });
      _relTitleController.clear();
      _relYearController.clear();
      _relOrderWeightController.text = '${weight + 1}';
    });
  }

  void _handleRemoveRelation(int index) {
    setState(() {
      _relations.removeAt(index);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final rawScore = _scoreController.text.trim();
    double? parsedScore = rawScore.isEmpty ? null : double.tryParse(rawScore);
    if (parsedScore != null && parsedScore > 10.0) {
      parsedScore = (parsedScore / 10.0).clamp(0.0, 10.0);
    }

    final yearText = _seasonYearController.text.trim();
    final parsedYear = yearText.isNotEmpty ? int.tryParse(yearText) : null;

    final studiosList = _studiosController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final tagsList = _tagsController.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    final payload = <String, dynamic>{
      'title_romaji': _titleRomajiController.text.trim(),
      if (_titleEnglishController.text.trim().isNotEmpty)
        'title_english': _titleEnglishController.text.trim(),
      if (_titleNativeController.text.trim().isNotEmpty)
        'title_native': _titleNativeController.text.trim(),
      if (_descriptionController.text.trim().isNotEmpty)
        'description': _descriptionController.text.trim(),
      'format': _format,
      'status': _status,
      if (_episodesController.text.trim().isNotEmpty)
        'episodes': int.parse(_episodesController.text.trim()),
      if (_durationController.text.trim().isNotEmpty)
        'duration': int.parse(_durationController.text.trim()),
      'avg_score': ?parsedScore,
      if (_startDateController.text.trim().isNotEmpty)
        'start_date': _startDateController.text.trim(),
      if (_endDateController.text.trim().isNotEmpty)
        'end_date': _endDateController.text.trim(),
      if (_season != null && _season!.isNotEmpty)
        'season': _season,
      'season_year': ?parsedYear,
      if (_coverUrlController.text.trim().isNotEmpty)
        'cover_image_large': _coverUrlController.text.trim(),
      if (_bannerUrlController.text.trim().isNotEmpty)
        'banner_image': _bannerUrlController.text.trim(),
      if (_mangaSourceType.isNotEmpty)
        'manga_source_type': _mangaSourceType,
      if (_mangaStartChapterController.text.trim().isNotEmpty)
        'manga_start_chapter': _mangaStartChapterController.text.trim(),
      if (_mangaStartVolumeController.text.trim().isNotEmpty)
        'manga_start_volume': _mangaStartVolumeController.text.trim(),
      if (_mangaAdaptedRangeController.text.trim().isNotEmpty)
        'manga_adapted_range': _mangaAdaptedRangeController.text.trim(),
      if (_mangaSkippedNotesController.text.trim().isNotEmpty)
        'manga_skipped_notes': _mangaSkippedNotesController.text.trim(),
      if (_mangaAdaptationNotesController.text.trim().isNotEmpty)
        'manga_adaptation_notes': _mangaAdaptationNotesController.text.trim(),
      if (_mangaReadUrlController.text.trim().isNotEmpty)
        'manga_read_url': _mangaReadUrlController.text.trim(),
      if (int.tryParse(_mangaSourceAnilistIdController.text.trim()) != null)
        'manga_source_anilist_id':
            int.parse(_mangaSourceAnilistIdController.text.trim()),
      'manga_verification_source': _mangaVerificationSource,
      'genres': _selectedGenres,
      if (studiosList.isNotEmpty) 'studios': studiosList,
      if (tagsList.isNotEmpty) 'tags': tagsList,
      if (_relations.isNotEmpty) 'relations': _relations,
    };

    final ok = await ref.read(adminActionsProvider.notifier).createCustomAnime(payload);
    if (!mounted) return;
    if (ok) {
      AniToast.success(context, 'Custom anime created successfully!');
      Navigator.of(context).pop();
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to create custom anime',
      );
    }
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actionState = ref.watch(adminActionsProvider);
    final isLoading = actionState.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Custom Anime'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Section 1: Basic Information
              _buildSectionHeader('Basic Information', Symbols.movie),
              TextFormField(
                controller: _titleRomajiController,
                decoration: const InputDecoration(
                  labelText: 'Romaji Title (Required) *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Romaji title is required' : null,
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _titleEnglishController,
                      decoration: const InputDecoration(
                        labelText: 'English Title (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _titleNativeController,
                      decoration: const InputDecoration(
                        labelText: 'Native / JP Title (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Format & Status Row
              Row(
                children: [
                  Expanded(
                    child: AniDropdownFormField<String>(
                      value: _format,
                      label: 'Format',
                      prefixIcon: Symbols.category,
                      items: _formats.map((f) => AniDropdownItem(value: f, label: f)).toList(),
                      onChanged: (v) => setState(() => _format = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AniDropdownFormField<String>(
                      value: _status,
                      label: 'Status',
                      prefixIcon: Symbols.live_tv,
                      items: _statuses
                          .map((s) => AniDropdownItem(value: s, label: s.replaceAll('_', ' ')))
                          .toList(),
                      onChanged: (v) => setState(() => _status = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Episodes, Duration & Score Row
              LayoutBuilder(
                builder: (context, constraints) {
                  final epField = TextFormField(
                    controller: _episodesController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Episodes', border: OutlineInputBorder()),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final parsed = int.tryParse(trimmed);
                      if (parsed == null || parsed < 0) return 'Invalid';
                      return null;
                    },
                  );
                  final durField = TextFormField(
                    controller: _durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Mins / Ep', border: OutlineInputBorder()),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final parsed = int.tryParse(trimmed);
                      if (parsed == null || parsed <= 0) return 'Invalid';
                      return null;
                    },
                  );
                  final scoreField = TextFormField(
                    controller: _scoreController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Score (0.0-10.0)', border: OutlineInputBorder()),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final parsed = double.tryParse(trimmed);
                      if (parsed == null || parsed < 0 || parsed > 10) return '0.0 - 10.0';
                      return null;
                    },
                  );
                  if (constraints.maxWidth < 420) {
                    return Column(
                      children: [
                        epField,
                        const SizedBox(height: 12),
                        durField,
                        const SizedBox(height: 12),
                        scoreField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: epField),
                      const SizedBox(width: 12),
                      Expanded(child: durField),
                      const SizedBox(width: 12),
                      Expanded(child: scoreField),
                    ],
                  );
                },
              ),

              // Section 2: Release Schedule & Seasonality
              _buildSectionHeader('Release Schedule & Seasonality', Symbols.calendar_today),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _startDateController,
                      readOnly: true,
                      onTap: () => _pickDate(_startDateController),
                      decoration: const InputDecoration(
                        labelText: 'Start Release Date',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Symbols.calendar_month, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _endDateController,
                      readOnly: true,
                      onTap: () => _pickDate(_endDateController),
                      decoration: const InputDecoration(
                        labelText: 'End Release Date',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Symbols.calendar_month, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: AniDropdownFormField<String>(
                      value: _season,
                      label: 'Premier Season',
                      hint: 'Select season',
                      prefixIcon: Symbols.wb_sunny,
                      items: _seasons.map((s) => AniDropdownItem(value: s, label: s)).toList(),
                      onChanged: (v) => setState(() => _season = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _seasonYearController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Season Year (e.g. 2024)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final trimmed = v?.trim() ?? '';
                        if (trimmed.isEmpty) return null;
                        final parsed = int.tryParse(trimmed);
                        if (parsed == null || parsed < 1960 || parsed > 2035) return '1960-2035';
                        return null;
                      },
                    ),
                  ),
                ],
              ),

              // Section 3: Media Assets & Metadata
              _buildSectionHeader('Media Assets & Synopsis', Symbols.image),
              TextFormField(
                controller: _coverUrlController,
                decoration: const InputDecoration(
                  labelText: 'Cover Image URL',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _bannerUrlController,
                decoration: const InputDecoration(
                  labelText: 'Banner Image URL (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _studiosController,
                decoration: const InputDecoration(
                  labelText: 'Animation Studios (Comma-separated, e.g. MAPPA, Wit Studio)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: 'Custom Tags (Comma-separated, e.g. Shounen, Dark Fantasy)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _descriptionController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Synopsis / Description',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              const Text('Genres', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _allGenres.map((g) {
                  final isSel = _selectedGenres.contains(g);
                  return AniFilterChip(
                    label: g,
                    isSelected: isSel,
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedGenres.add(g);
                        } else {
                          _selectedGenres.remove(g);
                        }
                      });
                    },
                  );
                }).toList(),
              ),

              // Section 4: Franchise Watch Order & Relations
              _buildSectionHeader('Franchise Watch Order & Relations', Symbols.schema),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: AniDropdownFormField<String>(
                            value: _relRelation,
                            label: 'Relation',
                            prefixIcon: Symbols.account_tree,
                            items: _relationTypes
                                .map((r) => AniDropdownItem(value: r, label: r))
                                .toList(),
                            onChanged: (v) => setState(() => _relRelation = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: AniDropdownFormField<String>(
                            value: _relType,
                            label: 'Type',
                            items: _formats
                                .map((t) => AniDropdownItem(value: t, label: t))
                                .toList(),
                            onChanged: (v) => setState(() => _relType = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    TextFormField(
                      controller: _relTitleController,
                      decoration: const InputDecoration(
                        labelText: 'Related Anime Title',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _relYearController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Year', border: OutlineInputBorder()),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _relOrderWeightController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Watch Order #', border: OutlineInputBorder()),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Row(
                          children: [
                            const Text('Canon:', style: TextStyle(fontSize: 12)),
                            Switch(
                              value: _relIsCanon,
                              onChanged: (v) => setState(() => _relIsCanon = v),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Align(
                      alignment: Alignment.centerRight,
                      child: AniButton.outline(
                        label: 'Add Relation',
                        icon: Symbols.add,
                        size: AniButtonSize.small,
                        onPressed: _handleAddRelation,
                      ),
                    ),

                    if (_relations.isNotEmpty) ...[
                      const Divider(height: 24),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _relations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, idx) {
                          final r = _relations[idx];
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${r['relation']} → ${r['title']}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                      ),
                                      Text(
                                        'Order #${r['story_order_weight']} • ${r['type']} • ${r['is_canon'] ? "Canon" : "Non-Canon"}${r['season_year'] != null ? " (${r['season_year']})" : ""}',
                                        style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.outline),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Symbols.close, size: 16),
                                  onPressed: () => _handleRemoveRelation(idx),
                                  tooltip: 'Remove',
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),

              // Section 5: Manga / Novel Adaptation Bridge
              _buildSectionHeader('Manga / Novel Adaptation Bridge', Symbols.book),
              AniDropdownFormField<String>(
                value: _mangaSourceType,
                label: 'Source Material Type',
                prefixIcon: Symbols.menu_book,
                items: _mangaSourceTypes
                    .map((m) => AniDropdownItem(value: m, label: m))
                    .toList(),
                onChanged: (v) => setState(() => _mangaSourceType = v),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _mangaStartChapterController,
                      decoration: const InputDecoration(
                        labelText: 'Continues At Chapter',
                        border: OutlineInputBorder(),
                        hintText: 'e.g. Ch. 102',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _mangaStartVolumeController,
                      decoration: const InputDecoration(
                        labelText: 'Continues At Volume',
                        border: OutlineInputBorder(),
                        hintText: 'e.g. Vol. 12',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _mangaAdaptedRangeController,
                      decoration: const InputDecoration(
                        labelText: 'Adapted Range (e.g. Ch. 1 - 60)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _mangaSourceAnilistIdController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Source AniList Manga ID',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _mangaSkippedNotesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Skipped / Omitted Chapters Notes (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _mangaAdaptationNotesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Adaptation Notes (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),

              AniDropdownFormField<String>(
                value: _mangaVerificationSource,
                label: 'Continuation Verification',
                prefixIcon: Symbols.verified,
                items: const [
                  AniDropdownItem(value: 'admin_verified', label: 'Verified by Admin'),
                  AniDropdownItem(value: 'anilist_relation', label: 'Linked from AniList'),
                  AniDropdownItem(value: 'unverified', label: 'Unverified'),
                ],
                onChanged: (v) => setState(() => _mangaVerificationSource = v),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _mangaReadUrlController,
                decoration: const InputDecoration(
                  labelText: 'Official Source / Purchase URL (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              AniButton.primary(
                label: 'Save Anime to Database',
                icon: Symbols.save,
                isLoading: isLoading,
                size: AniButtonSize.large,
                isFullWidth: true,
                onPressed: isLoading ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
