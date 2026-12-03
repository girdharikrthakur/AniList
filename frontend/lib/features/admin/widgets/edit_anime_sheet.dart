import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class EditAnimeSheet extends ConsumerStatefulWidget {
  final AdminAnimeRowModel anime;

  const EditAnimeSheet({super.key, required this.anime});

  @override
  ConsumerState<EditAnimeSheet> createState() => _EditAnimeSheetState();
}

class _EditAnimeSheetState extends ConsumerState<EditAnimeSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Tab 0: Metadata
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

  // Lazy Detail Hydration for Tabs 1-3
  bool _loadingDetail = false;
  bool _detailLoaded = false;
  String? _detailError;
  AnimeDetailModel? _detail;

  // Tab 1: Continuation Bridge
  String _mangaSourceType = 'Manga';
  String _mangaVerificationSource = 'admin_verified';
  final TextEditingController _mangaStartChapterCtrl = TextEditingController();
  final TextEditingController _mangaStartVolumeCtrl = TextEditingController();
  final TextEditingController _mangaAdaptedRangeCtrl = TextEditingController();
  final TextEditingController _mangaSkippedNotesCtrl = TextEditingController();
  final TextEditingController _mangaNotesCtrl = TextEditingController();
  final TextEditingController _mangaReadUrlCtrl = TextEditingController();
  final TextEditingController _mangaSourceAnilistIdCtrl = TextEditingController();

  // Tab 2: Audio Tracks & Streaming Platforms
  final List<Map<String, dynamic>> _audioDrafts = [];
  String _newAudioLang = 'Hindi';
  String _newAudioStatus = 'SIMULDUB';
  final TextEditingController _newAudioPlatformCtrl = TextEditingController();

  final List<Map<String, dynamic>> _streamDrafts = [];
  final TextEditingController _newStreamSiteCtrl = TextEditingController();
  final TextEditingController _newStreamUrlCtrl = TextEditingController();
  final TextEditingController _newStreamRegionCtrl = TextEditingController(text: 'IN,GLOBAL');
  final TextEditingController _newStreamAudioCsvCtrl = TextEditingController(text: 'Hindi,Japanese');
  bool _newStreamFreeWithAds = false;

  // Tab 3: Episodes & Canon
  final TextEditingController _epNumberCtrl = TextEditingController();
  final TextEditingController _epTitleCtrl = TextEditingController();
  String _epCanonType = 'canon';

  static const _statuses = ['FINISHED', 'RELEASING', 'NOT_YET_RELEASED', 'CANCELLED', 'HIATUS'];
  static const _formats = ['TV', 'TV_SHORT', 'MOVIE', 'OVA', 'ONA', 'SPECIAL'];
  static const _sourceTypes = ['Manga', 'Light Novel', 'Web Novel', 'Webtoon', 'Visual Novel', 'Original'];
  static const _verificationOptions = ['admin_verified', 'anilist_relation', 'unverified'];
  static const _audioLanguages = ['Hindi', 'Tamil', 'Telugu', 'English', 'Japanese'];
  static const _dubStatuses = ['CONFIRMED', 'SIMULDUB', 'SUB', 'ORIGINAL', 'PARTIAL'];
  static const _canonTypes = ['canon', 'mixed_canon', 'anime_canon', 'filler', 'recap'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index > 0 && !_detailLoaded && !_loadingDetail) {
        _ensureDetailLoaded();
      }
    });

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
    _tabController.dispose();
    _romajiCtrl.dispose();
    _englishCtrl.dispose();
    _episodesCtrl.dispose();
    _yearCtrl.dispose();
    _scoreCtrl.dispose();
    _coverCtrl.dispose();
    _bannerCtrl.dispose();
    _mangaStartChapterCtrl.dispose();
    _mangaStartVolumeCtrl.dispose();
    _mangaAdaptedRangeCtrl.dispose();
    _mangaSkippedNotesCtrl.dispose();
    _mangaNotesCtrl.dispose();
    _mangaReadUrlCtrl.dispose();
    _mangaSourceAnilistIdCtrl.dispose();
    _newAudioPlatformCtrl.dispose();
    _newStreamSiteCtrl.dispose();
    _newStreamUrlCtrl.dispose();
    _newStreamRegionCtrl.dispose();
    _newStreamAudioCsvCtrl.dispose();
    _epNumberCtrl.dispose();
    _epTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _ensureDetailLoaded({bool force = false}) async {
    if (_loadingDetail) return;
    if (_detailLoaded && !force) return;
    setState(() {
      _loadingDetail = true;
      _detailError = null;
    });
    final detail = await ref
        .read(adminActionsProvider.notifier)
        .fetchAdminAnimeDetail(widget.anime.id);
    if (!mounted) return;
    if (detail == null) {
      setState(() {
        _loadingDetail = false;
        _detailError =
            ref.read(adminActionsProvider.notifier).lastError ??
                'Failed to load full curation data';
      });
      return;
    }
    _hydrateFromDetail(detail);
  }

  void _hydrateFromDetail(AnimeDetailModel detail) {
    setState(() {
      _detail = detail;
      _detailLoaded = true;
      _loadingDetail = false;
      _detailError = null;

      _mangaSourceType = _sourceTypes.contains(detail.mangaSourceType)
          ? detail.mangaSourceType!
          : 'Manga';
      _mangaVerificationSource =
          _verificationOptions.contains(detail.mangaVerificationSource)
              ? detail.mangaVerificationSource!
              : 'admin_verified';
      _mangaStartChapterCtrl.text = detail.mangaStartChapter ?? '';
      _mangaStartVolumeCtrl.text = detail.mangaStartVolume ?? '';
      _mangaAdaptedRangeCtrl.text = detail.mangaAdaptedRange ?? '';
      _mangaSkippedNotesCtrl.text = detail.mangaSkippedNotes ?? '';
      _mangaNotesCtrl.text = detail.mangaAdaptationNotes ?? '';
      _mangaReadUrlCtrl.text = detail.mangaReadUrl ?? '';
      _mangaSourceAnilistIdCtrl.text =
          detail.mangaSourceAnilistId?.toString() ?? '';

      _audioDrafts
        ..clear()
        ..addAll(detail.audioTracks.map((t) => {
              'language': t.language,
              'dub_status': t.dubStatus,
              'platform': t.platform,
            }));

      _streamDrafts
        ..clear()
        ..addAll(detail.streamingLinks.map((s) => {
              'site': s.site,
              'url': s.url,
              'type': s.type,
              'region_codes': s.regionCodes,
              'is_free_with_ads': s.isFreeWithAds,
              'audio_languages': s.audioLanguages,
            }));
    });
  }

  Future<void> _saveMetadata() async {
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

  Future<void> _saveContinuation() async {
    final sourceAlRaw = _mangaSourceAnilistIdCtrl.text.trim();
    final sourceAlId = sourceAlRaw.isEmpty ? null : int.tryParse(sourceAlRaw);
    if (sourceAlRaw.isNotEmpty && sourceAlId == null) {
      AniToast.warning(context, 'Source AniList ID must be a positive integer');
      return;
    }

    setState(() => _saving = true);
    final ok = await ref.read(adminActionsProvider.notifier).updateContinuation(
      widget.anime.id,
      {
        'manga_source_type': _mangaSourceType,
        'manga_start_chapter': _mangaStartChapterCtrl.text.trim().isEmpty
            ? null
            : _mangaStartChapterCtrl.text.trim(),
        'manga_start_volume': _mangaStartVolumeCtrl.text.trim().isEmpty
            ? null
            : _mangaStartVolumeCtrl.text.trim(),
        'manga_adapted_range': _mangaAdaptedRangeCtrl.text.trim().isEmpty
            ? null
            : _mangaAdaptedRangeCtrl.text.trim(),
        'manga_skipped_notes': _mangaSkippedNotesCtrl.text.trim().isEmpty
            ? null
            : _mangaSkippedNotesCtrl.text.trim(),
        'manga_adaptation_notes': _mangaNotesCtrl.text.trim().isEmpty
            ? null
            : _mangaNotesCtrl.text.trim(),
        'manga_read_url': _mangaReadUrlCtrl.text.trim().isEmpty
            ? null
            : _mangaReadUrlCtrl.text.trim(),
        'manga_source_anilist_id': sourceAlId,
        'manga_verification_source': _mangaVerificationSource,
      },
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      AniToast.success(context, 'Saved manga continuation guide');
      await _ensureDetailLoaded(force: true);
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Failed to save continuation',
      );
    }
  }

  Future<void> _saveAudioTracks() async {
    setState(() => _saving = true);
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .replaceAudioTracks(widget.anime.id, _audioDrafts);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      AniToast.success(context, 'Saved ${_audioDrafts.length} audio tracks');
      await _ensureDetailLoaded(force: true);
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Failed to save audio tracks',
      );
    }
  }

  Future<void> _saveStreamingLinks() async {
    setState(() => _saving = true);
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .replaceStreamingLinks(widget.anime.id, _streamDrafts);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      AniToast.success(context, 'Saved ${_streamDrafts.length} streaming links');
      await _ensureDetailLoaded(force: true);
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Failed to save streaming links',
      );
    }
  }

  Future<void> _upsertEpisode() async {
    final epNum = int.tryParse(_epNumberCtrl.text.trim());
    if (epNum == null || epNum < 1) {
      AniToast.warning(context, 'Episode number must be >= 1');
      return;
    }
    setState(() => _saving = true);
    final ok = await ref.read(adminActionsProvider.notifier).upsertAdminEpisode(
      widget.anime.id,
      {
        'number': epNum,
        if (_epTitleCtrl.text.trim().isNotEmpty) 'title': _epTitleCtrl.text.trim(),
        'canon_type': _epCanonType,
        'is_filler': _epCanonType == 'filler',
        'is_recap': _epCanonType == 'recap',
      },
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      _epNumberCtrl.clear();
      _epTitleCtrl.clear();
      AniToast.success(context, 'Saved Episode $epNum ($_epCanonType)');
      await _ensureDetailLoaded(force: true);
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Failed to save episode',
      );
    }
  }

  Future<void> _deleteEpisode(int episodeId) async {
    setState(() => _saving = true);
    final ok = await ref
        .read(adminActionsProvider.notifier)
        .deleteAdminEpisode(widget.anime.id, episodeId);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      AniToast.success(context, 'Removed episode entry');
      await _ensureDetailLoaded(force: true);
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ??
            'Failed to delete episode',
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

  Widget _buildDetailLoaderWrapper(Widget child) {
    if (_loadingDetail) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_detailError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_detailError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              AniButton.tonal(
                label: 'Retry',
                icon: Symbols.refresh,
                onPressed: () => _ensureDetailLoaded(force: true),
              ),
            ],
          ),
        ),
      );
    }
    return child;
  }

  Widget _buildMetadataTab() {
    return SingleChildScrollView(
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
                child: AniDropdownFormField<String>(
                  value: _status,
                  label: 'Status',
                  prefixIcon: Symbols.live_tv,
                  items: _statuses
                      .map((s) => AniDropdownItem(value: s, label: s))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AniDropdownFormField<String>(
                  value: _format,
                  label: 'Format',
                  prefixIcon: Symbols.category,
                  items: _formats
                      .map((f) => AniDropdownItem(value: f, label: f))
                      .toList(),
                  onChanged: (v) => setState(() => _format = v),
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
    );
  }

  Widget _buildContinuationTab() {
    return _buildDetailLoaderWrapper(
      SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: AniDropdownFormField<String>(
                    value: _mangaSourceType,
                    label: 'Source Type',
                    prefixIcon: Symbols.menu_book,
                    items: _sourceTypes
                        .map((s) => AniDropdownItem(value: s, label: s))
                        .toList(),
                    onChanged: (v) => setState(() => _mangaSourceType = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AniDropdownFormField<String>(
                    value: _mangaVerificationSource,
                    label: 'Verification',
                    prefixIcon: Symbols.verified,
                    items: _verificationOptions
                        .map((v) => AniDropdownItem(value: v, label: v))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _mangaVerificationSource = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _mangaStartChapterCtrl,
                    decoration: const InputDecoration(labelText: 'Start Chapter (e.g. 61)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _mangaStartVolumeCtrl,
                    decoration: const InputDecoration(labelText: 'Start Volume (e.g. 7)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _mangaAdaptedRangeCtrl,
                    decoration: const InputDecoration(labelText: 'Adapted Range (Ch. 1-60)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _mangaSourceAnilistIdCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Source AniList ID'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _mangaSkippedNotesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Skipped / Omitted Content Notes'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _mangaNotesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Adaptation Notes'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _mangaReadUrlCtrl,
              decoration: const InputDecoration(labelText: 'Official Read / Source URL'),
            ),
            const SizedBox(height: 16),
            AniButton.primary(
              label: 'Save Continuation Guide',
              icon: Symbols.bookmark_added,
              isFullWidth: true,
              isLoading: _saving,
              onPressed: _saving ? null : _saveContinuation,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioAndStreamsTab() {
    return _buildDetailLoaderWrapper(
      SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Regional & Original Audio Tracks',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < _audioDrafts.length; i++)
                  Chip(
                    label: Text(
                      '${_audioDrafts[i]['language']} · ${_audioDrafts[i]['dub_status']}'
                      '${(_audioDrafts[i]['platform'] ?? '').toString().isNotEmpty ? ' · ${_audioDrafts[i]['platform']}' : ''}',
                    ),
                    onDeleted: () => setState(() => _audioDrafts.removeAt(i)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: AniDropdownFormField<String>(
                    value: _newAudioLang,
                    label: 'Language',
                    items: _audioLanguages
                        .map((l) => AniDropdownItem(value: l, label: l))
                        .toList(),
                    onChanged: (v) => setState(() => _newAudioLang = v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AniDropdownFormField<String>(
                    value: _newAudioStatus,
                    label: 'Status',
                    items: _dubStatuses
                        .map((s) => AniDropdownItem(value: s, label: s))
                        .toList(),
                    onChanged: (v) => setState(() => _newAudioStatus = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newAudioPlatformCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Platform (e.g. Crunchyroll, Muse India)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AniButton.tonal(
                  size: AniButtonSize.small,
                  icon: Symbols.add,
                  label: 'Add Track',
                  onPressed: () {
                    setState(() {
                      _audioDrafts.removeWhere(
                        (e) =>
                            e['language'] == _newAudioLang &&
                            (e['platform'] ?? '') ==
                                _newAudioPlatformCtrl.text.trim(),
                      );
                      _audioDrafts.add({
                        'language': _newAudioLang,
                        'dub_status': _newAudioStatus,
                        'platform': _newAudioPlatformCtrl.text.trim(),
                      });
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            AniButton.primary(
              size: AniButtonSize.small,
              label: 'Save Audio Tracks',
              icon: Symbols.record_voice_over,
              isLoading: _saving,
              onPressed: _saving ? null : _saveAudioTracks,
            ),
            const Divider(height: 28),
            const Text(
              'Legal Streaming Platforms & Regions',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < _streamDrafts.length; i++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${_streamDrafts[i]['site']} '
                  '${_streamDrafts[i]['is_free_with_ads'] == true ? '(FREE)' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
                subtitle: Text(
                  '${_streamDrafts[i]['url']}\n'
                  'Regions: ${_streamDrafts[i]['region_codes'] ?? 'Global'} · '
                  'Audio: ${((_streamDrafts[i]['audio_languages'] as List?) ?? []).join(', ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: IconButton(
                  icon: const Icon(Symbols.delete, size: 18),
                  onPressed: () => setState(() => _streamDrafts.removeAt(i)),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newStreamSiteCtrl,
                    decoration: const InputDecoration(labelText: 'Platform Site'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _newStreamRegionCtrl,
                    decoration: const InputDecoration(labelText: 'Regions (IN,GLOBAL)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _newStreamUrlCtrl,
              decoration: const InputDecoration(labelText: 'https:// Legal Watch URL'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newStreamAudioCsvCtrl,
                    decoration: const InputDecoration(labelText: 'Audio CSV (Hindi,Japanese)'),
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Free (AVOD)', style: TextStyle(fontSize: 11.5)),
                    Switch(
                      value: _newStreamFreeWithAds,
                      onChanged: (v) => setState(() => _newStreamFreeWithAds = v),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                AniButton.tonal(
                  size: AniButtonSize.small,
                  icon: Symbols.add_link,
                  label: 'Add Platform',
                  onPressed: () {
                    final site = _newStreamSiteCtrl.text.trim();
                    final url = _newStreamUrlCtrl.text.trim();
                    if (site.isEmpty || !url.startsWith('https://')) {
                      AniToast.warning(
                        context,
                        'Provide platform name and an https:// URL',
                      );
                      return;
                    }
                    final langs = _newStreamAudioCsvCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList();
                    setState(() {
                      _streamDrafts.add({
                        'site': site,
                        'url': url,
                        'type': 'STREAMING',
                        'region_codes': _newStreamRegionCtrl.text.trim().isEmpty
                            ? null
                            : _newStreamRegionCtrl.text.trim(),
                        'is_free_with_ads': _newStreamFreeWithAds,
                        'audio_languages': langs,
                      });
                      _newStreamSiteCtrl.clear();
                      _newStreamUrlCtrl.clear();
                    });
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AniButton.primary(
                    size: AniButtonSize.small,
                    label: 'Save Streaming Links',
                    icon: Symbols.save,
                    isLoading: _saving,
                    onPressed: _saving ? null : _saveStreamingLinks,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEpisodesAndCanonTab() {
    final eps = _detail?.episodesList ?? const <EpisodeItemModel>[];
    final cb = _detail?.canonBreakdown;
    return _buildDetailLoaderWrapper(
      SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (cb != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(label: Text('Total: ${cb.totalEpisodes}')),
                  Chip(label: Text('Canon: ${cb.canonEpisodes}')),
                  Chip(label: Text('Mixed: ${cb.mixedCanonEpisodes}')),
                  Chip(label: Text('Filler: ${cb.fillerEpisodes}')),
                  Chip(label: Text('Recap: ${cb.recapEpisodes}')),
                  Chip(
                    label: Text('${cb.fillerPercentage.toStringAsFixed(0)}% Filler'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _epNumberCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Ep #'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AniDropdownFormField<String>(
                    value: _epCanonType,
                    label: 'Canon Type',
                    items: _canonTypes
                        .map((c) => AniDropdownItem(value: c, label: c.toUpperCase()))
                        .toList(),
                    onChanged: (v) => setState(() => _epCanonType = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _epTitleCtrl,
                    decoration: const InputDecoration(labelText: 'Episode Title (Optional)'),
                  ),
                ),
                const SizedBox(width: 8),
                AniButton.primary(
                  size: AniButtonSize.small,
                  icon: Symbols.save,
                  label: 'Upsert Ep',
                  isLoading: _saving,
                  onPressed: _saving ? null : _upsertEpisode,
                ),
              ],
            ),
            const Divider(height: 24),
            if (eps.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No episode records stored yet. Add episodes above.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: eps.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final ep = eps[idx];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Ep ${ep.number}${ep.title != null ? ' · ${ep.title}' : ''}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      ep.canonType.toUpperCase(),
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Symbols.delete, size: 18),
                      onPressed: _saving ? null : () => _deleteEpisode(ep.id),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 720),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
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
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabs: const [
                Tab(text: 'Metadata'),
                Tab(text: 'Continuation'),
                Tab(text: 'Audio & Streams'),
                Tab(text: 'Episodes & Canon'),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildMetadataTab(),
                  _buildContinuationTab(),
                  _buildAudioAndStreamsTab(),
                  _buildEpisodesAndCanonTab(),
                ],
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
                    onPressed: _saving ? null : _saveMetadata,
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
