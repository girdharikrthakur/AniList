import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class AddCustomAnimeScreen extends ConsumerStatefulWidget {
  const AddCustomAnimeScreen({super.key});

  @override
  ConsumerState<AddCustomAnimeScreen> createState() => _AddCustomAnimeScreenState();
}

class _AddCustomAnimeScreenState extends ConsumerState<AddCustomAnimeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleRomajiController = TextEditingController();
  final _titleEnglishController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _episodesController = TextEditingController();
  final _durationController = TextEditingController();
  final _scoreController = TextEditingController();
  final _coverUrlController = TextEditingController();

  String _format = 'TV';
  String _status = 'FINISHED';
  final List<String> _selectedGenres = [];

  static const List<String> _formats = ['TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'];
  static const List<String> _statuses = ['RELEASING', 'FINISHED', 'NOT_YET_RELEASED'];
  static const List<String> _allGenres = [
    'Action', 'Adventure', 'Comedy', 'Drama', 'Fantasy',
    'Mystery', 'Psychological', 'Romance', 'Sci-Fi', 'Supernatural'
  ];

  @override
  void dispose() {
    _titleRomajiController.dispose();
    _titleEnglishController.dispose();
    _descriptionController.dispose();
    _episodesController.dispose();
    _durationController.dispose();
    _scoreController.dispose();
    _coverUrlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final rawScore = _scoreController.text.trim();
    double? parsedScore = rawScore.isEmpty ? null : double.tryParse(rawScore);
    if (parsedScore != null && parsedScore > 10.0) {
      parsedScore = (parsedScore / 10.0).clamp(0.0, 10.0);
    }

    final payload = <String, dynamic>{
      'title_romaji': _titleRomajiController.text.trim(),
      if (_titleEnglishController.text.trim().isNotEmpty)
        'title_english': _titleEnglishController.text.trim(),
      if (_descriptionController.text.trim().isNotEmpty)
        'description': _descriptionController.text.trim(),
      'format': _format,
      'status': _status,
      if (_episodesController.text.trim().isNotEmpty)
        'episodes': int.parse(_episodesController.text.trim()),
      if (_durationController.text.trim().isNotEmpty)
        'duration': int.parse(_durationController.text.trim()),
      'avg_score': ?parsedScore,
      if (_coverUrlController.text.trim().isNotEmpty)
        'cover_image_large': _coverUrlController.text.trim(),
      'genres': _selectedGenres,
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
              TextFormField(
                controller: _titleRomajiController,
                decoration: const InputDecoration(
                  labelText: 'Romaji Title (Required) *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Title is required' : null,
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _titleEnglishController,
                decoration: const InputDecoration(
                  labelText: 'English Title (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              // Format & Status Row
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _format,
                      decoration: const InputDecoration(labelText: 'Format', border: OutlineInputBorder()),
                      items: _formats.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                      onChanged: (v) => setState(() => _format = v!),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _status,
                      decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                      items: _statuses.map((s) => DropdownMenuItem(value: s, child: Text(s.replaceAll('_', ' ')))).toList(),
                      onChanged: (v) => setState(() => _status = v!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Episodes & Duration & Score Row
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
                    decoration: const InputDecoration(labelText: 'Score (0-10)', border: OutlineInputBorder()),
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
              const SizedBox(height: 16),

              TextFormField(
                controller: _coverUrlController,
                decoration: const InputDecoration(
                  labelText: 'Cover Image URL',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _descriptionController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Synopsis / Description',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),

              const Text('Genres', style: TextStyle(fontWeight: FontWeight.bold)),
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
              const SizedBox(height: 32),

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
