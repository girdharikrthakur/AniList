import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/services/social_draft_storage.dart';
import 'package:anitrack/features/community/widgets/og_link_preview_card.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/features/community/widgets/social_composer_view.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class PostEditorScreen extends ConsumerStatefulWidget {
  final int? editPostId;
  final String initialPostType;
  final String? initialTitle;
  final String? initialBody;
  final String? initialCategoryTag;
  final int? initialLinkedAnimeId;
  final String? initialLinkedAnimeTitle;

  const PostEditorScreen({
    super.key,
    this.editPostId,
    this.initialPostType = 'social',
    this.initialTitle,
    this.initialBody,
    this.initialCategoryTag,
    this.initialLinkedAnimeId,
    this.initialLinkedAnimeTitle,
  });

  @override
  ConsumerState<PostEditorScreen> createState() => _PostEditorScreenState();
}

class _PostEditorScreenState extends ConsumerState<PostEditorScreen> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _coverCtrl = TextEditingController();
  final TextEditingController _sourceCtrl = TextEditingController();
  final TextEditingController _sourceUrlCtrl = TextEditingController();
  final TextEditingController _socialBodyCtrl = TextEditingController();
  final TextEditingController _socialYoutubeCtrl = TextEditingController();
  final TextEditingController _socialSpoilerTitleCtrl = TextEditingController();
  final TextEditingController _socialSpoilerTextCtrl = TextEditingController();
  final TextEditingController _socialSpoilerLabelCtrl = TextEditingController();
  late String _postType;
  String _categoryTag = 'Discussion';
  PostStyleModel _style = const PostStyleModel();
  int? _linkedAnimeId;
  String? _linkedAnimeTitle;
  LinkedAnimeSnippetModel? _linkedAnimeSnippet;
  bool _isPinned = false;

  final List<ContentBlockModel> _blocks = [];
  final List<PostMediaSlide> _socialMediaSlides = [];
  final List<OgLinkPreviewModel> _socialOgEmbeds = [];
  bool _socialShowYoutubeInput = false;
  bool _socialSpoilerEnabled = false;
  bool _socialSpoilerShield = false;
  bool _socialPollEnabled = false;
  bool _pollAllowMultiple = false;
  bool _pollBlindUntilVoted = false;
  final TextEditingController _pollQuestionCtrl = TextEditingController();
  final List<TextEditingController> _pollOptionCtrls = [
    TextEditingController(),
    TextEditingController(),
  ];
  bool _loadingExisting = false;
  Object? _loadExistingError;
  bool _saving = false;
  bool _mobilePreview = false;
  bool _unfurlingLink = false;
  Future<void>? _inflightUnfurlFuture;
  String? _detectedUrlCandidate;
  String? _detectedUrlBlockId;
  String? _scheduledAutoUnfurlUrl;
  String _lastObservedSocialBody = '';
  final Set<String> _dismissedUrls = <String>{};
  final Set<String> _attemptedAutoUnfurlUrls = <String>{};
  final Map<String, DateTime> _transientUnfurlCooldowns = <String, DateTime>{};
  final Map<String, Set<String>> _ogSourceUrlsByCanonical = <String, Set<String>>{};
  SocialComposerDraft? _restorableDraft;
  Timer? _draftSaveTimer;
  Timer? _autoUnfurlTimer;
  String _initialSnapshot = '';

  String _computeSnapshot() {
    return jsonEncode({
      'postType': _postType,
      'title': _titleCtrl.text.trim(),
      'cover': _coverCtrl.text.trim(),
      'source': _sourceCtrl.text.trim(),
      'sourceUrl': _sourceUrlCtrl.text.trim(),
      'tag': _categoryTag,
      'style': _style.toJson(),
      'animeId': _linkedAnimeId,
      'pinned': _isPinned,
      'blocks': _blocks.map((b) => b.toJson()).toList(),
      'socialBody': _socialBodyCtrl.text.trim(),
      'socialSlides': _socialMediaSlides.map((s) => s.toJson()).toList(),
      'socialOgEmbeds': _socialOgEmbeds.map((e) => e.url).toList(),
      'socialYoutube': _socialYoutubeCtrl.text.trim(),
      'socialSpoilerEnabled': _socialSpoilerEnabled,
      'socialSpoilerTitle': _socialSpoilerTitleCtrl.text.trim(),
      'socialSpoilerText': _socialSpoilerTextCtrl.text.trim(),
      'socialSpoilerShield': _socialSpoilerShield,
      'socialSpoilerLabel': _socialSpoilerLabelCtrl.text.trim(),
      'socialPollEnabled': _socialPollEnabled,
      'pollQuestion': _pollQuestionCtrl.text.trim(),
    });
  }

  static const _accents = [
    ('indigo', 'Indigo', Color(0xFF6366F1)),
    ('cyan', 'Cyan', Color(0xFF06B6D4)),
    ('amber', 'Amber', Color(0xFFF59E0B)),
    ('rose', 'Rose', Color(0xFFF43F5E)),
    ('emerald', 'Emerald', Color(0xFF10B981)),
  ];

  static const _tags = [
    'Discussion',
    'News',
    'Announcement',
    'Review',
    'Recommendation',
    'Episode',
    'Showcase',
  ];

  static const _socialTags = [
    'Discussion',
    'Review',
    'Recommendation',
    'Episode',
    'Showcase',
  ];

  @override
  void initState() {
    super.initState();
    _postType = widget.initialPostType == 'news' ? 'news' : 'social';
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _titleCtrl.text = widget.initialTitle!;
    }
    if (widget.initialCategoryTag != null && _tags.contains(widget.initialCategoryTag)) {
      _categoryTag = widget.initialCategoryTag!;
    } else if (_postType == 'news') {
      _categoryTag = 'News';
    }
    _linkedAnimeId = widget.initialLinkedAnimeId;
    _linkedAnimeTitle = widget.initialLinkedAnimeTitle;

    Future.microtask(() {
      if (!mounted) return;
      try {
        ref.read(analyticsServiceProvider).track(
          'post_editor_open',
          category: 'community',
          screen: '/post-editor',
          animeId: _linkedAnimeId,
          properties: {'post_type': _postType},
        );
      } catch (_) {}
    });

    if (widget.editPostId != null) {
      _socialBodyCtrl.addListener(_onSocialBodyControllerChanged);
      _loadExistingPost(widget.editPostId!);
    } else {
      final initialBody = widget.initialBody ?? '';
      _socialBodyCtrl.text = initialBody;
      _lastObservedSocialBody = initialBody;
      _socialBodyCtrl.addListener(_onSocialBodyControllerChanged);
      _blocks.add(ContentBlockModel(
        id: _newId(),
        type: 'paragraph',
        text: initialBody,
      ));
      _initialSnapshot = _computeSnapshot();
      _syncLinkDetection(updateState: false);
      if (_postType != 'news') {
        _checkRestorableLocalDraft();
      }
    }
  }

  Future<void> _checkRestorableLocalDraft() async {
    final draft = await SocialDraftStorage.loadDraft();
    if (!mounted || draft == null) return;
    if (_computeSnapshot() == _initialSnapshot) {
      setState(() => _restorableDraft = draft);
    }
  }

  void _restoreLocalDraft() {
    final draft = _restorableDraft;
    if (draft == null) return;
    _titleCtrl.text = draft.title;
    _socialBodyCtrl.text = draft.body;
    _lastObservedSocialBody = draft.body;
    _socialYoutubeCtrl.text = draft.youtubeUrl;
    _socialSpoilerTitleCtrl.text = draft.spoilerTitle;
    _socialSpoilerTextCtrl.text = draft.spoilerText;
    _socialSpoilerLabelCtrl.text = draft.spoilerLabel;
    _pollQuestionCtrl.text = draft.pollQuestion;
    while (_pollOptionCtrls.length < draft.pollOptions.length) {
      _pollOptionCtrls.add(TextEditingController());
    }
    for (int i = 0; i < _pollOptionCtrls.length; i++) {
      _pollOptionCtrls[i].text = i < draft.pollOptions.length ? draft.pollOptions[i] : '';
    }
    setState(() {
      if (_socialTags.contains(draft.categoryTag)) {
        _categoryTag = draft.categoryTag;
      }
      _linkedAnimeSnippet = draft.linkedAnime;
      _linkedAnimeId = draft.linkedAnime?.id;
      _linkedAnimeTitle = draft.linkedAnime?.displayTitle;
      _socialMediaSlides
        ..clear()
        ..addAll(draft.slides.take(10));
      _socialOgEmbeds
        ..clear()
        ..addAll(draft.ogEmbeds.take(3));
      _socialShowYoutubeInput = draft.youtubeUrl.trim().isNotEmpty;
      _socialSpoilerEnabled = draft.spoilerEnabled;
      _socialSpoilerShield = draft.spoilerShield;
      _socialPollEnabled = draft.pollEnabled;
      _pollAllowMultiple = draft.pollAllowMultiple;
      _pollBlindUntilVoted = draft.pollBlindUntilVoted;
      _restorableDraft = null;
    });
    _syncLinkDetection();
    InAppNotification.success(context, 'Restored your saved local draft.');
  }

  void _onSocialBodyControllerChanged() {
    final current = _socialBodyCtrl.text;
    if (current == _lastObservedSocialBody) return;
    _lastObservedSocialBody = current;
    if (_postType == 'news') return;
    _syncLinkDetection(scheduleDraft: true, forceRebuild: true);
  }

  void _onSocialChanged() {
    _lastObservedSocialBody = _socialBodyCtrl.text;
    _syncLinkDetection(scheduleDraft: true, forceRebuild: true);
  }

  bool _isAutoUnfurlSuppressed(String url) {
    if (_dismissedUrls.contains(url) || _attemptedAutoUnfurlUrls.contains(url)) {
      return true;
    }
    final cooldownUntil = _transientUnfurlCooldowns[url];
    if (cooldownUntil != null) {
      if (DateTime.now().isBefore(cooldownUntil)) {
        return true;
      }
      _transientUnfurlCooldowns.remove(url);
    }
    return false;
  }

  ({
    String? bannerUrl,
    String? bannerBlockId,
    String? autoUrl,
    String? autoBlockId,
  }) _scanDetectedLinkCandidates() {
    final flags = ref.read(featureFlagsProvider);
    if (!flags.isCommunityLinkPreviewsEnabled) {
      return (bannerUrl: null, bannerBlockId: null, autoUrl: null, autoBlockId: null);
    }

    String? bannerUrl;
    String? bannerBlockId;
    String? autoUrl;
    String? autoBlockId;

    if (_postType == 'news') {
      final embedCount = _blocks.where((b) => b.type == 'embed').length;
      if (embedCount >= 3) {
        return (bannerUrl: null, bannerBlockId: null, autoUrl: null, autoBlockId: null);
      }
      for (final b in _blocks) {
        if (b.type != 'paragraph' && b.type != 'quote') continue;
        final text = _blockTextCtrls[b.id]?.text ?? b.text ?? '';
        for (final url in extractPreviewableUrls(text)) {
          if (_dismissedUrls.contains(url) || _isUrlAlreadyAttachedAsOg(url)) continue;
          if (bannerUrl == null) {
            bannerUrl = url;
            bannerBlockId = b.id;
          }
          if (autoUrl == null && !_isAutoUnfurlSuppressed(url)) {
            autoUrl = url;
            autoBlockId = b.id;
            break;
          }
        }
        if (autoUrl != null) break;
      }
      return (
        bannerUrl: autoUrl ?? bannerUrl,
        bannerBlockId: autoUrl != null ? autoBlockId : bannerBlockId,
        autoUrl: autoUrl,
        autoBlockId: autoBlockId,
      );
    }

    if (_socialOgEmbeds.length >= 3) {
      return (bannerUrl: null, bannerBlockId: null, autoUrl: null, autoBlockId: null);
    }
    final activeYtId = extractYouTubeId(_socialYoutubeCtrl.text.trim());
    for (final url in extractPreviewableUrls(_socialBodyCtrl.text)) {
      final rawYtId = extractYouTubeId(url);
      if (rawYtId != null && activeYtId != null && rawYtId == activeYtId) continue;
      if (_dismissedUrls.contains(url) || _isUrlAlreadyAttachedAsOg(url)) continue;
      bannerUrl ??= url;
      if (autoUrl == null && !_isAutoUnfurlSuppressed(url)) {
        autoUrl = url;
        break;
      }
    }
    return (
      bannerUrl: autoUrl ?? bannerUrl,
      bannerBlockId: null,
      autoUrl: autoUrl,
      autoBlockId: null,
    );
  }

  void _syncLinkDetection({
    bool updateState = true,
    bool scheduleDraft = false,
    bool forceRebuild = false,
  }) {
    final scan = _scanDetectedLinkCandidates();
    final candidateChanged =
        _detectedUrlCandidate != scan.bannerUrl || _detectedUrlBlockId != scan.bannerBlockId;
    if (candidateChanged || forceRebuild) {
      if (updateState && mounted) {
        setState(() {
          _detectedUrlCandidate = scan.bannerUrl;
          _detectedUrlBlockId = scan.bannerBlockId;
        });
      } else {
        _detectedUrlCandidate = scan.bannerUrl;
        _detectedUrlBlockId = scan.bannerBlockId;
      }
    }

    final autoCandidate = scan.autoUrl;
    if (autoCandidate != null && !_unfurlingLink) {
      final alreadyScheduled =
          (_autoUnfurlTimer?.isActive ?? false) && _scheduledAutoUnfurlUrl == autoCandidate;
      if (!alreadyScheduled) {
        _autoUnfurlTimer?.cancel();
        _scheduledAutoUnfurlUrl = autoCandidate;
        final scheduledBlockId = scan.autoBlockId;
        _autoUnfurlTimer = Timer(
          const Duration(milliseconds: 650),
          () => _autoUnfurlCandidate(autoCandidate, sourceBlockId: scheduledBlockId),
        );
      }
    } else if (autoCandidate == null) {
      _autoUnfurlTimer?.cancel();
      _scheduledAutoUnfurlUrl = null;
    }

    if (scheduleDraft && widget.editPostId == null && _postType != 'news') {
      _draftSaveTimer?.cancel();
      _draftSaveTimer = Timer(const Duration(milliseconds: 700), _persistSocialDraft);
    }
  }

  bool _isUrlAlreadyAttachedAsOg(String rawUrl) {
    final normalized = normalizeHttpUrl(rawUrl) ?? rawUrl.trim();
    final rawYtId = extractYouTubeId(normalized);
    if (_postType == 'news') {
      for (final b in _blocks) {
        if (b.type == 'embed' && (b.url ?? '').trim().isNotEmpty) {
          final embedUrl = b.url!.trim();
          if (embedUrl == normalized) return true;
          if (rawYtId != null && extractYouTubeId(embedUrl) == rawYtId) return true;
          final tracked = _ogSourceUrlsByCanonical[embedUrl];
          if (tracked != null && tracked.contains(normalized)) return true;
        }
        if (b.type == 'youtube' && rawYtId != null && extractYouTubeId(b.url) == rawYtId) {
          return true;
        }
      }
      return false;
    }
    if (_socialOgEmbeds.any((e) {
      if (e.url == normalized) return true;
      if (rawYtId != null && extractYouTubeId(e.url) == rawYtId) return true;
      return false;
    })) {
      return true;
    }
    for (final entry in _ogSourceUrlsByCanonical.entries) {
      if (entry.value.contains(normalized) &&
          _socialOgEmbeds.any((e) => e.url == entry.key)) {
        return true;
      }
    }
    return false;
  }

  bool _editorTextContainsUrl(String normalizedUrl, {String? sourceBlockId}) {
    if (_postType == 'news') {
      if (sourceBlockId != null) {
        final idx = _blocks.indexWhere((b) => b.id == sourceBlockId);
        if (idx >= 0) {
          final text = _blockTextCtrls[sourceBlockId]?.text ?? _blocks[idx].text ?? '';
          if (extractPreviewableUrls(text).contains(normalizedUrl)) return true;
        }
      }
      for (final b in _blocks) {
        if (b.type != 'paragraph' && b.type != 'quote') continue;
        final text = _blockTextCtrls[b.id]?.text ?? b.text ?? '';
        if (extractPreviewableUrls(text).contains(normalizedUrl)) return true;
      }
      return false;
    }
    return extractPreviewableUrls(_socialBodyCtrl.text).contains(normalizedUrl);
  }

  Future<void> _autoUnfurlCandidate(String url, {String? sourceBlockId}) async {
    _scheduledAutoUnfurlUrl = null;
    if (!mounted) return;
    final flags = ref.read(featureFlagsProvider);
    final currentEmbedCount = _postType == 'news'
        ? _blocks.where((b) => b.type == 'embed').length
        : _socialOgEmbeds.length;
    if (!flags.isCommunityLinkPreviewsEnabled || currentEmbedCount >= 3) {
      return;
    }
    if (_dismissedUrls.contains(url) || _isUrlAlreadyAttachedAsOg(url)) return;
    if (!_editorTextContainsUrl(url, sourceBlockId: sourceBlockId)) return;
    await _attachSiteLink(
      url,
      silentOnFailure: true,
      insertAfterBlockId: sourceBlockId,
    );
  }

  Future<void> _persistSocialDraft() async {
    final draft = SocialComposerDraft(
      title: _titleCtrl.text,
      body: _socialBodyCtrl.text,
      categoryTag: _categoryTag,
      linkedAnime: _linkedAnimeSnippet,
      slides: List<PostMediaSlide>.from(_socialMediaSlides),
      youtubeUrl: _socialYoutubeCtrl.text,
      ogEmbeds: List<OgLinkPreviewModel>.from(_socialOgEmbeds),
      spoilerEnabled: _socialSpoilerEnabled,
      spoilerTitle: _socialSpoilerTitleCtrl.text,
      spoilerText: _socialSpoilerTextCtrl.text,
      spoilerShield: _socialSpoilerShield,
      spoilerLabel: _socialSpoilerLabelCtrl.text,
      pollEnabled: _socialPollEnabled,
      pollQuestion: _pollQuestionCtrl.text,
      pollOptions: _pollOptionCtrls.map((c) => c.text).toList(),
      pollAllowMultiple: _pollAllowMultiple,
      pollBlindUntilVoted: _pollBlindUntilVoted,
      updatedAtIso: DateTime.now().toIso8601String(),
    );
    await SocialDraftStorage.saveDraft(draft);
  }

  String _newId() => 'b_${DateTime.now().microsecondsSinceEpoch}_${_blocks.length}';

  final Map<String, TextEditingController> _blockTextCtrls = {};
  final Map<String, TextEditingController> _blockImageCtrls = {};

  TextEditingController _ctrlForBlock(ContentBlockModel block) {
    final existing = _blockTextCtrls[block.id];
    if (existing != null) {
      if (existing.text != (block.text ?? '')) {
        existing.text = block.text ?? '';
      }
      return existing;
    }
    final ctrl = TextEditingController(text: block.text ?? '');
    ctrl.addListener(() => _onEditorialBlockControllerChanged(block.id, ctrl));
    _blockTextCtrls[block.id] = ctrl;
    return ctrl;
  }

  void _onEditorialBlockControllerChanged(String blockId, TextEditingController ctrl) {
    final idx = _blocks.indexWhere((b) => b.id == blockId);
    if (idx < 0) return;
    final block = _blocks[idx];
    if ((block.text ?? '') == ctrl.text) return;
    setState(() {
      _blocks[idx] = block.copyWith(text: ctrl.text);
    });
    if (_postType == 'news') {
      _syncLinkDetection();
    }
  }

  TextEditingController _ctrlForImageUrl(ContentBlockModel block) {
    final existing = _blockImageCtrls[block.id];
    if (existing != null) {
      if (existing.text != (block.url ?? '')) {
        existing.text = block.url ?? '';
      }
      return existing;
    }
    final ctrl = TextEditingController(text: block.url ?? '');
    _blockImageCtrls[block.id] = ctrl;
    return ctrl;
  }

  void _wrapSelection(int index, String prefix, String suffix, String placeholder) {
    if (index < 0 || index >= _blocks.length) return;
    final block = _blocks[index];
    final ctrl = _ctrlForBlock(block);
    final text = ctrl.text;
    final sel = ctrl.selection;
    final start = sel.isValid && sel.start >= 0 ? sel.start : text.length;
    final end = sel.isValid && sel.end >= start ? sel.end : start;
    final selected = text.substring(start, end);
    final inner = selected.isEmpty ? placeholder : selected;
    final nextText = text.replaceRange(start, end, '$prefix$inner$suffix');
    ctrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + inner.length,
      ),
    );
    setState(() => _blocks[index] = block.copyWith(text: nextText));
  }

  void _duplicateBlock(int index) {
    final src = _blocks[index];
    final copyId = '${_newId()}_dup';
    setState(() {
      _blocks.insert(
        index + 1,
        src.copyWith(
          id: copyId,
          scores: src.scores != null ? Map<String, double>.from(src.scores!) : null,
        ),
      );
    });
  }

  ({int words, int minutes}) _computeReadingStats({required bool isEditorialMode}) {
    final buf = StringBuffer(_titleCtrl.text);
    if (isEditorialMode) {
      for (final b in _blocks) {
        if ((b.text ?? '').isNotEmpty) buf.write(' ${b.text}');
        if ((b.caption ?? '').isNotEmpty) buf.write(' ${b.caption}');
      }
    } else {
      if (_socialBodyCtrl.text.trim().isNotEmpty) buf.write(' ${_socialBodyCtrl.text}');
      if (_socialSpoilerEnabled && _socialSpoilerTextCtrl.text.trim().isNotEmpty) {
        buf.write(' ${_socialSpoilerTextCtrl.text}');
      }
    }
    final words = buf
        .toString()
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final minutes = words == 0 ? 1 : (words / 200).ceil().clamp(1, 60);
    return (words: words, minutes: minutes);
  }

  void _populateSocialFieldsFromBlocks(List<ContentBlockModel> sourceBlocks, String fallbackBody) {
    final paragraphs = <String>[];
    _socialMediaSlides.clear();
    _socialOgEmbeds.clear();
    String ytUrl = '';
    _socialSpoilerEnabled = false;
    _socialSpoilerTitleCtrl.clear();
    _socialSpoilerTextCtrl.clear();
    _socialSpoilerShield = _style.spoilerShield;
    _socialSpoilerLabelCtrl.text = _style.spoilerLabel ?? '';

    for (final b in sourceBlocks) {
      if ((b.type == 'paragraph' || b.type == 'quote') && (b.text ?? '').trim().isNotEmpty) {
        paragraphs.add(b.text!.trim());
      } else if (b.type == 'gallery' || b.type == 'image' || b.type == 'video') {
        final extracted = extractMediaSlidesFromBlocks([b]);
        for (final s in extracted) {
          if (_socialMediaSlides.length < 10) {
            _socialMediaSlides.add(s);
          }
        }
      } else if (b.type == 'embed') {
        final og = OgLinkPreviewModel.fromBlock(b);
        if (og != null && _socialOgEmbeds.length < 3) {
          _socialOgEmbeds.add(og);
        }
      } else if (b.type == 'youtube' && ytUrl.isEmpty && (b.url ?? '').trim().isNotEmpty) {
        ytUrl = b.url!.trim();
      } else if (b.type == 'spoiler' && !_socialSpoilerEnabled) {
        _socialSpoilerEnabled = true;
        _socialSpoilerTitleCtrl.text = b.title ?? '';
        _socialSpoilerTextCtrl.text = b.text ?? '';
      }
    }
    if (paragraphs.isNotEmpty) {
      _socialBodyCtrl.text = paragraphs.join('\n\n');
    } else if (fallbackBody.trim().isNotEmpty) {
      _socialBodyCtrl.text = fallbackBody.trim();
    }
    if (_socialMediaSlides.isEmpty && _coverCtrl.text.trim().isNotEmpty) {
      final url = _coverCtrl.text.trim();
      _socialMediaSlides.add(PostMediaSlide(
        id: 'cover_slide_0',
        kind: PostMediaSlide.inferMediaKind(url),
        url: url,
      ));
    }
    _socialYoutubeCtrl.text = ytUrl;
    _socialShowYoutubeInput = ytUrl.isNotEmpty;
  }

  List<ContentBlockModel> _buildSocialBlocks() {
    final blocks = <ContentBlockModel>[];
    final body = _socialBodyCtrl.text.trim();
    if (body.isNotEmpty) {
      blocks.add(ContentBlockModel(id: 'social_p_0', type: 'paragraph', text: body));
    }
    if (_socialMediaSlides.length == 1) {
      final slide = _socialMediaSlides.first;
      if (slide.kind == 'video') {
        blocks.add(ContentBlockModel(
          id: slide.id,
          type: 'video',
          url: slide.url,
          caption: slide.caption,
          attributes: {
            if (slide.posterUrl != null) 'poster': slide.posterUrl,
            if (slide.altText != null && slide.altText!.trim().isNotEmpty)
              'alt_text': slide.altText!.trim(),
          },
        ));
      } else {
        blocks.add(ContentBlockModel(
          id: slide.id,
          type: 'image',
          url: slide.url,
          caption: slide.caption,
          aspectRatio: '16:9',
          attributes: {
            if (slide.altText != null && slide.altText!.trim().isNotEmpty)
              'alt_text': slide.altText!.trim(),
          },
        ));
      }
    } else if (_socialMediaSlides.length > 1) {
      blocks.add(ContentBlockModel(
        id: 'social_gallery_0',
        type: 'gallery',
        attributes: {
          'items': _socialMediaSlides.take(10).map((s) => s.toJson()).toList(),
        },
      ));
    }
    for (int i = 0; i < _socialOgEmbeds.length && i < 3; i++) {
      final e = _socialOgEmbeds[i];
      blocks.add(ContentBlockModel(
        id: 'social_og_$i',
        type: 'embed',
        url: e.url,
        title: e.title,
        attributes: e.toBlockAttributes(),
      ));
    }
    final ytUrl = _socialYoutubeCtrl.text.trim();
    if (ytUrl.isNotEmpty) {
      blocks.add(ContentBlockModel(
        id: 'social_yt_0',
        type: 'youtube',
        url: ytUrl,
        videoId: extractYouTubeId(ytUrl),
      ));
    }
    if (_socialSpoilerEnabled && _socialSpoilerTextCtrl.text.trim().isNotEmpty) {
      blocks.add(ContentBlockModel(
        id: 'social_sp_0',
        type: 'spoiler',
        title: _socialSpoilerTitleCtrl.text.trim().isEmpty
            ? 'Spoiler Warning'
            : _socialSpoilerTitleCtrl.text.trim(),
        text: _socialSpoilerTextCtrl.text.trim(),
      ));
    }
    return blocks;
  }

  Future<void> _loadExistingPost(int postId) async {
    setState(() {
      _loadingExisting = true;
      _loadExistingError = null;
    });
    try {
      final post = await ref.read(postDetailProvider(postId).future);
      if (!mounted) return;
      _titleCtrl.text = post.title ?? '';
      _coverCtrl.text = post.coverImageUrl ?? '';
      _sourceCtrl.text = post.sourceName ?? '';
      _sourceUrlCtrl.text = post.sourceUrl ?? '';
      _postType = post.postType;
      _categoryTag = post.categoryTag;
      _style = post.style;
      _linkedAnimeSnippet = post.linkedAnime;
      _linkedAnimeId = post.linkedAnime?.id;
      _linkedAnimeTitle = post.linkedAnime?.displayTitle;
      _isPinned = post.isPinned;
      _blocks.clear();
      if (post.contentBlocks.isNotEmpty) {
        _blocks.addAll(post.contentBlocks);
      } else if (post.body.isNotEmpty) {
        _blocks.add(ContentBlockModel(id: _newId(), type: 'paragraph', text: post.body));
      }
      _populateSocialFieldsFromBlocks(_blocks, post.body);
      _lastObservedSocialBody = _socialBodyCtrl.text;
      _initialSnapshot = _computeSnapshot();
      _syncLinkDetection();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadExistingError = e);
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  @override
  void dispose() {
    _socialBodyCtrl.removeListener(_onSocialBodyControllerChanged);
    _draftSaveTimer?.cancel();
    _autoUnfurlTimer?.cancel();
    _titleCtrl.dispose();
    _coverCtrl.dispose();
    _sourceCtrl.dispose();
    _sourceUrlCtrl.dispose();
    _socialBodyCtrl.dispose();
    _socialYoutubeCtrl.dispose();
    _socialSpoilerTitleCtrl.dispose();
    _socialSpoilerTextCtrl.dispose();
    _socialSpoilerLabelCtrl.dispose();
    _pollQuestionCtrl.dispose();
    for (final c in _pollOptionCtrls) {
      c.dispose();
    }
    for (final c in _blockTextCtrls.values) {
      c.dispose();
    }
    for (final c in _blockImageCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickAndUploadImage() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return null;
      final file = picked.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        if (mounted) {
          InAppNotification.warning(
            context,
            'Could not read the selected image. Please try another file.',
          );
        }
        return null;
      }
      final uploaded = await ref
          .read(communityActionsProvider.notifier)
          .uploadImage(bytes, file.name);
      if (uploaded == null && mounted) {
        InAppNotification.error(
          context,
          'Image upload failed (max 8 MB PNG/JPG/WEBP/GIF).',
        );
      }
      return uploaded;
    } catch (_) {
      if (mounted) {
        InAppNotification.error(
          context,
          'Unable to open image picker. Please check media permissions.',
        );
      }
      return null;
    }
  }

  Future<AnimeModel?> _pickAnimeFromCatalog() {
    return AnimeCatalogPickerDialog.show(
      context,
      ref,
      title: 'Attach Anime from AniTrack',
    );
  }

  void _addBlock(String type) {
    setState(() {
      switch (type) {
        case 'heading':
          _blocks.add(ContentBlockModel(id: _newId(), type: 'heading', level: 2, text: ''));
        case 'image':
          _blocks.add(ContentBlockModel(id: _newId(), type: 'image', url: '', caption: '', aspectRatio: '16:9'));
        case 'youtube':
          _blocks.add(ContentBlockModel(id: _newId(), type: 'youtube', url: '', caption: ''));
        case 'quote':
          _blocks.add(ContentBlockModel(id: _newId(), type: 'quote', text: '', accent: _style.accent));
        case 'spoiler':
          _blocks.add(ContentBlockModel(id: _newId(), type: 'spoiler', title: 'Episode Spoiler', text: ''));
        case 'rating_card':
          _blocks.add(ContentBlockModel(
            id: _newId(),
            type: 'rating_card',
            title: 'My Breakdown',
            scores: const {'Story': 9.0, 'Animation': 9.5, 'Soundtrack': 8.5},
          ));
        case 'divider':
          _blocks.add(ContentBlockModel(id: _newId(), type: 'divider'));
        default:
          _blocks.add(ContentBlockModel(id: _newId(), type: 'paragraph', text: ''));
      }
    });
  }

  Future<void> _addAnimeBlock() async {
    final picked = await _pickAnimeFromCatalog();
    if (picked == null || !mounted) return;
    final snippet = LinkedAnimeSnippetModel.fromAnime(picked);
    setState(() {
      _blocks.add(ContentBlockModel(
        id: _newId(),
        type: 'anime_card',
        animeId: picked.id,
        animeTitle: picked.displayTitle,
        animeCover: picked.coverImageLarge ?? picked.coverImageMedium,
        animeScore: picked.avgScore,
        attributes: {
          if (snippet.format != null) 'format': snippet.format,
          if (snippet.season != null) 'season': snippet.season,
          if (snippet.seasonYear != null) 'season_year': snippet.seasonYear,
          if (snippet.episodes != null) 'episodes': snippet.episodes,
          if (snippet.status != null) 'status': snippet.status,
          if (snippet.genres.isNotEmpty) 'genres': snippet.genres,
          if (snippet.shortDescription != null) 'short_description': snippet.shortDescription,
        },
      ));
    });
  }

  Future<void> _addSiteLinkBlock() async {
    final urlCtrl = TextEditingController();
    final target = await showAniDialog<String>(
      context: context,
      builder: (ctx) => AniDialog(
        title: 'Attach Site Link Card',
        icon: Symbols.link,
        actions: [
          AniButton.ghost(label: 'Cancel', onPressed: () => Navigator.of(ctx).pop()),
          AniButton.primary(
            label: 'Fetch Preview',
            onPressed: () {
              final raw = urlCtrl.text.trim();
              if (raw.isEmpty) return;
              Navigator.of(ctx).pop(raw);
            },
          ),
        ],
        child: AniTextField(
          controller: urlCtrl,
          hintText: 'https://example.com/article',
          prefixIcon: Symbols.link,
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 200), urlCtrl.dispose);
    if (target == null || !mounted) return;
    await _attachSiteLink(target, silentOnFailure: false);
  }

  Future<void> _attachSocialSiteLink(
    String url, {
    bool silentOnFailure = false,
  }) =>
      _attachSiteLink(url, silentOnFailure: silentOnFailure);

  Future<void> _attachSiteLink(
    String rawUrl, {
    bool silentOnFailure = false,
    String? insertAfterBlockId,
  }) async {
    if (_unfurlingLink) return;
    final run = _executeAttachSiteLink(
      rawUrl,
      silentOnFailure: silentOnFailure,
      insertAfterBlockId: insertAfterBlockId,
    );
    _inflightUnfurlFuture = run;
    try {
      await run;
    } finally {
      if (identical(_inflightUnfurlFuture, run)) {
        _inflightUnfurlFuture = null;
      }
    }
  }

  Future<void> _executeAttachSiteLink(
    String rawUrl, {
    bool silentOnFailure = false,
    String? insertAfterBlockId,
  }) async {
    final url = normalizeHttpUrl(rawUrl) ?? rawUrl.trim();
    if (url.isEmpty) return;

    final isEditorial = _postType == 'news';
    final embedCount = isEditorial
        ? _blocks.where((b) => b.type == 'embed').length
        : _socialOgEmbeds.length;
    if (embedCount >= 3) {
      if (!silentOnFailure) {
        InAppNotification.info(context, 'You can attach up to 3 site preview cards per post.');
      }
      return;
    }

    if (!silentOnFailure) {
      _transientUnfurlCooldowns.remove(url);
      _dismissedUrls.remove(url);
    }

    setState(() => _unfurlingLink = true);
    final actions = ref.read(communityActionsProvider.notifier);
    OgLinkPreviewModel? og;
    try {
      og = await actions.unfurlLink(url);
      if (!mounted) return;
      if (og == null) {
        final code = actions.lastErrorStatusCode;
        final isPermanentRejection =
            code == 400 || code == 403 || code == 404 || code == 422;
        if (isPermanentRejection) {
          _attemptedAutoUnfurlUrls.add(url);
        } else {
          _transientUnfurlCooldowns[url] = DateTime.now().add(const Duration(seconds: 15));
        }
        if (!silentOnFailure) {
          InAppNotification.error(
            context,
            actions.lastErrorMessage ?? 'Could not preview that URL.',
          );
        }
        return;
      }

      _attemptedAutoUnfurlUrls.add(url);
      _transientUnfurlCooldowns.remove(url);
      final resolvedOg = og;
      setState(() {
        _ogSourceUrlsByCanonical.putIfAbsent(resolvedOg.url, () => <String>{}).add(url);
        if (isEditorial) {
          final exists = _blocks.any((b) => b.type == 'embed' && b.url == resolvedOg.url);
          if (!exists) {
            final embedBlock = ContentBlockModel(
              id: _newId(),
              type: 'embed',
              url: resolvedOg.url,
              title: resolvedOg.title,
              attributes: resolvedOg.toBlockAttributes(),
            );
            final anchorIdx = insertAfterBlockId != null
                ? _blocks.indexWhere((b) => b.id == insertAfterBlockId)
                : -1;
            if (anchorIdx >= 0 && anchorIdx < _blocks.length) {
              _blocks.insert(anchorIdx + 1, embedBlock);
            } else {
              _blocks.add(embedBlock);
            }
          }
        } else {
          if (!_socialOgEmbeds.any((e) => e.url == resolvedOg.url)) {
            _socialOgEmbeds.add(resolvedOg);
          }
        }
        if (_detectedUrlCandidate == url) {
          _detectedUrlCandidate = null;
          _detectedUrlBlockId = null;
        }
      });
    } finally {
      if (mounted) {
        if (_unfurlingLink) {
          setState(() => _unfurlingLink = false);
        }
        _syncLinkDetection();
      }
    }
  }

  Future<void> _openAddSocialLinkDialog() async {
    if (_socialOgEmbeds.length >= 3) {
      InAppNotification.info(context, 'You can attach up to 3 site preview cards.');
      return;
    }
    final urlCtrl = TextEditingController();
    final target = await showAniDialog<String>(
      context: context,
      builder: (ctx) => AniDialog(
        title: 'Attach Website Link Preview',
        icon: Symbols.link,
        actions: [
          AniButton.ghost(label: 'Cancel', onPressed: () => Navigator.of(ctx).pop()),
          AniButton.primary(
            label: 'Fetch Preview',
            onPressed: () {
              final raw = urlCtrl.text.trim();
              if (raw.isEmpty) return;
              Navigator.of(ctx).pop(raw);
            },
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Paste any public webpage URL to generate an Open Graph preview card.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 10),
            AniTextField(
              controller: urlCtrl,
              hintText: 'https://myanimelist.net/anime/...',
              prefixIcon: Symbols.link,
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 200), urlCtrl.dispose);
    if (target == null || target.isEmpty || !mounted) return;
    await _attachSocialSiteLink(target);
  }

  Future<void> _openAddSocialVideoDialog() async {
    if (_socialMediaSlides.length >= 10) {
      InAppNotification.info(context, 'Carousel limit of 10 media slides reached.');
      return;
    }
    final actions = ref.read(communityActionsProvider.notifier);
    final urlCtrl = TextEditingController();
    bool uploading = false;

    final addedUrl = await showAniDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => AniDialog(
          title: 'Attach Video Clip',
          icon: Symbols.videocam,
          actions: [
            AniButton.ghost(
              label: 'Cancel',
              onPressed: () => Navigator.of(modalCtx).pop(),
            ),
            AniButton.primary(
              label: 'Attach URL',
              onPressed: () {
                final valid = resolveCommunityMediaUrl(urlCtrl.text.trim());
                if (valid == null) {
                  InAppNotification.error(modalCtx, 'Enter a valid https:// or /media/ video URL.');
                  return;
                }
                Navigator.of(modalCtx).pop(valid);
              },
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AniButton.tonal(
                isFullWidth: true,
                isLoading: uploading,
                icon: Symbols.upload,
                label: 'Upload Video (.mp4 / .webm, max 50 MB)',
                onPressed: uploading
                    ? null
                    : () async {
                        try {
                          final picked = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['mp4', 'webm'],
                            withData: true,
                          );
                          final file = picked?.files.first;
                          final bytes = file?.bytes;
                          if (file == null || bytes == null) return;
                          setModalState(() => uploading = true);
                          final res = await actions.uploadMedia(bytes, file.name);
                          if (!modalCtx.mounted) return;
                          setModalState(() => uploading = false);
                          if (res != null) {
                            Navigator.of(modalCtx).pop(res.url);
                          } else {
                            InAppNotification.error(
                              modalCtx,
                              actions.lastErrorMessage ?? 'Video upload failed.',
                            );
                          }
                        } catch (_) {
                          if (modalCtx.mounted) {
                            setModalState(() => uploading = false);
                            InAppNotification.error(modalCtx, 'Could not read video file.');
                          }
                        }
                      },
              ),
              const SizedBox(height: 12),
              AniTextField(
                controller: urlCtrl,
                hintText: 'Or paste direct .mp4 / .webm video URL...',
                prefixIcon: Symbols.link,
              ),
            ],
          ),
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 200), urlCtrl.dispose);
    if (addedUrl != null && addedUrl.isNotEmpty && mounted) {
      setState(() {
        _socialMediaSlides.add(PostMediaSlide(
          id: 'vid_${DateTime.now().microsecondsSinceEpoch}',
          kind: 'video',
          url: addedUrl,
        ));
      });
      _onSocialChanged();
    }
  }

  Future<void> _editSlideCaptionDialog(int index) async {
    if (index < 0 || index >= _socialMediaSlides.length) return;
    final slide = _socialMediaSlides[index];
    final capCtrl = TextEditingController(text: slide.caption ?? '');
    final altCtrl = TextEditingController(text: slide.altText ?? '');
    final saved = await showAniDialog<bool>(
      context: context,
      builder: (ctx) => AniDialog(
        title: 'Slide Caption & Alt Text',
        icon: Symbols.subtitles,
        actions: [
          AniButton.ghost(label: 'Cancel', onPressed: () => Navigator.of(ctx).pop(false)),
          AniButton.primary(label: 'Save', onPressed: () => Navigator.of(ctx).pop(true)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AniTextField(
              controller: capCtrl,
              labelText: 'Caption (Optional)',
              hintText: 'Shown below carousel slide...',
            ),
            const SizedBox(height: 10),
            AniTextField(
              controller: altCtrl,
              labelText: 'Alt Text (Accessibility)',
              hintText: 'Describe this image for screen readers...',
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _socialMediaSlides[index] = slide.copyWith(
          caption: capCtrl.text.trim(),
          altText: altCtrl.text.trim(),
        );
      });
      _onSocialChanged();
    }
    Future.delayed(const Duration(milliseconds: 200), () {
      capCtrl.dispose();
      altCtrl.dispose();
    });
  }

  Future<void> _openAddSocialImageDialog() async {
    if (_socialMediaSlides.length >= 10) {
      InAppNotification.info(context, 'You can attach up to 10 carousel items per post.');
      return;
    }
    final remainingSlots = 10 - _socialMediaSlides.length;
    final actions = ref.read(communityActionsProvider.notifier);
    final urlCtrl = TextEditingController();
    bool uploading = false;

    final result = await showAniDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => AniDialog(
          title: 'Add Photos or Animated GIFs ($remainingSlots left)',
          icon: Symbols.photo_library,
          actions: [
            AniButton.ghost(
              label: 'Cancel',
              onPressed: () => Navigator.of(modalCtx).pop(),
            ),
            AniButton.primary(
              label: 'Add URL',
              onPressed: () {
                final raw = urlCtrl.text.trim();
                if (raw.isEmpty) return;
                final valid = resolveCommunityMediaUrl(raw);
                if (valid == null) {
                  InAppNotification.error(modalCtx, 'Enter a valid http(s) or /media/ image URL.');
                  return;
                }
                Navigator.of(modalCtx).pop([valid]);
              },
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AniButton.tonal(
                isFullWidth: true,
                isLoading: uploading,
                icon: Symbols.upload,
                label: 'Select Photos / GIFs from Device (Multi-Select)',
                onPressed: uploading
                    ? null
                    : () async {
                        try {
                          final picked = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif'],
                            allowMultiple: true,
                            withData: true,
                          );
                          if (picked == null || picked.files.isEmpty) return;
                          setModalState(() => uploading = true);
                          final uploadedUrls = <String>[];
                          for (final f in picked.files.take(remainingSlots)) {
                            final bytes = f.bytes;
                            if (bytes == null) continue;
                            final u = await actions.uploadImage(bytes, f.name);
                            if (u != null && u.isNotEmpty) {
                              uploadedUrls.add(u);
                            }
                          }
                          if (!modalCtx.mounted) return;
                          setModalState(() => uploading = false);
                          if (uploadedUrls.isNotEmpty) {
                            Navigator.of(modalCtx).pop(uploadedUrls);
                          } else {
                            InAppNotification.error(
                              modalCtx,
                              actions.lastErrorMessage ??
                                  'Upload failed (max 10 MB PNG/JPG/WEBP/GIF).',
                            );
                          }
                        } catch (_) {
                          if (modalCtx.mounted) {
                            setModalState(() => uploading = false);
                            InAppNotification.error(modalCtx, 'Unable to read selected images.');
                          }
                        }
                      },
              ),
              const SizedBox(height: 12),
              AniTextField(
                controller: urlCtrl,
                hintText: 'Or paste https:// image or .gif URL...',
                prefixIcon: Symbols.link,
              ),
            ],
          ),
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 200), urlCtrl.dispose);
    if (result != null && result.isNotEmpty && mounted) {
      setState(() {
        for (final u in result) {
          if (_socialMediaSlides.length < 10) {
            _socialMediaSlides.add(PostMediaSlide(
              id: 'slide_${DateTime.now().microsecondsSinceEpoch}_${_socialMediaSlides.length}',
              kind: PostMediaSlide.inferMediaKind(u),
              url: u,
            ));
          }
        }
      });
      _onSocialChanged();
    }
  }

  Future<void> _submit({required String status, required bool isEditorialMode}) async {
    if (!isEditorialMode) {
      final ytUrl = _socialYoutubeCtrl.text.trim();
      if (ytUrl.isNotEmpty && extractYouTubeId(ytUrl) == null) {
        InAppNotification.error(
          context,
          'Enter a valid YouTube link (watch, shorts, or youtu.be).',
        );
        return;
      }
      final hasText = _titleCtrl.text.trim().isNotEmpty || _socialBodyCtrl.text.trim().isNotEmpty;
      final hasMedia =
          _socialMediaSlides.isNotEmpty || _socialOgEmbeds.isNotEmpty || ytUrl.isNotEmpty;
      final hasSpoiler = _socialSpoilerEnabled && _socialSpoilerTextCtrl.text.trim().isNotEmpty;
      final cleanPollOpts = _pollOptionCtrls
          .map((c) => c.text.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (_socialPollEnabled && widget.editPostId == null) {
        if (_pollQuestionCtrl.text.trim().length < 2 || cleanPollOpts.length < 2) {
          InAppNotification.warning(
            context,
            'Polls require a question and at least 2 options.',
          );
          return;
        }
      }
      if (!hasText && !hasMedia && !hasSpoiler && !_socialPollEnabled) {
        InAppNotification.warning(
          context,
          'Write something or attach a photo, poll, YouTube clip, or spoiler note first.',
        );
        return;
      }
    } else {
      final hasTitle = _titleCtrl.text.trim().isNotEmpty;
      final hasContent = _blocks.any(
        (b) =>
            (b.text ?? '').trim().isNotEmpty ||
            (b.url ?? '').trim().isNotEmpty ||
            b.animeId != null ||
            (b.scores?.isNotEmpty ?? false),
      );
      if (!hasTitle && !hasContent) {
        InAppNotification.warning(context, 'Add a headline or at least one text/media block first.');
        return;
      }
    }

    _autoUnfurlTimer?.cancel();
    _scheduledAutoUnfurlUrl = null;
    if (_inflightUnfurlFuture != null) {
      await _inflightUnfurlFuture;
      if (!mounted) return;
    }
    final pendingScan = _scanDetectedLinkCandidates();
    if (pendingScan.autoUrl != null) {
      await _attachSiteLink(
        pendingScan.autoUrl!,
        silentOnFailure: true,
        insertAfterBlockId: pendingScan.autoBlockId,
      );
      if (!mounted) return;
    }

    final effectiveBlocks = isEditorialMode ? _blocks : _buildSocialBlocks();
    final payload = isEditorialMode
        ? <String, dynamic>{
            if (widget.editPostId == null) 'post_type': _postType,
            'status': status,
            'title': _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            'content_blocks': effectiveBlocks.map((b) => b.toJson()).toList(),
            'style': _style.toJson(),
            'cover_image_url': _coverCtrl.text.trim().isEmpty ? null : _coverCtrl.text.trim(),
            'category_tag': _categoryTag,
            'source_name': _sourceCtrl.text.trim().isEmpty ? null : _sourceCtrl.text.trim(),
            'source_url': _sourceUrlCtrl.text.trim().isEmpty ? null : _sourceUrlCtrl.text.trim(),
            'linked_anime_id': _linkedAnimeId,
            'is_pinned': _isPinned,
          }
        : <String, dynamic>{
            if (widget.editPostId == null) 'post_type': 'social',
            'status': status,
            'title': _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
            'body': _socialBodyCtrl.text.trim(),
            'content_blocks': effectiveBlocks.map((b) => b.toJson()).toList(),
            'style': _style
                .copyWith(
                  spoilerShield: _socialSpoilerShield,
                  spoilerLabel: _socialSpoilerLabelCtrl.text.trim(),
                )
                .toJson(),
            'category_tag': _socialTags.contains(_categoryTag) ? _categoryTag : 'Discussion',
            'linked_anime_id': _linkedAnimeId,
            if (widget.editPostId == null && _socialPollEnabled)
              'poll': {
                'question': _pollQuestionCtrl.text.trim(),
                'allow_multiple': _pollAllowMultiple,
                'blind_until_voted': _pollBlindUntilVoted,
                'options': _pollOptionCtrls
                    .map((c) => c.text.trim())
                    .where((s) => s.isNotEmpty)
                    .map((label) => {'label': label})
                    .toList(),
              },
          };

    setState(() => _saving = true);
    final notifier = ref.read(communityActionsProvider.notifier);
    final saved = widget.editPostId != null
        ? await notifier.updatePost(widget.editPostId!, payload)
        : await notifier.createPost(payload);
    if (!mounted) return;
    setState(() => _saving = false);

    if (saved == null) {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ??
            (isEditorialMode
                ? 'Could not save post. Add a title or at least one text/media block.'
                : 'Could not save post. Write something or attach an image/video.'),
      );
      return;
    }

    if (saved.status == 'published') {
      try {
        ref.read(analyticsServiceProvider).track(
          'post_publish',
          category: 'community',
          screen: '/post-editor',
          postId: saved.id,
          animeId: _linkedAnimeId,
          properties: {'post_type': isEditorialMode ? _postType : 'social'},
        );
      } catch (_) {}
    }

    _initialSnapshot = _computeSnapshot();
    if (widget.editPostId == null && !isEditorialMode) {
      await SocialDraftStorage.clearDraft();
      if (!mounted) return;
    }

    final feedbackMsg = saved.status == 'draft'
        ? 'Draft saved!'
        : saved.status == 'pending_review'
            ? 'Submitted for moderator review.'
            : (widget.editPostId != null ? 'Post updated!' : 'Post published!');
    InAppNotification.success(context, feedbackMsg);
    if (widget.editPostId != null && context.canPop()) {
      context.pop(true);
    } else {
      context.pushReplacement(AppRoutes.postDetailRoute(saved.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final currentUser = authState is Authenticated ? authState.user : null;
    final canPublishEditorial = currentUser?.canPublishPosts ?? false;
    final isEditorialMode = canPublishEditorial && _postType == 'news';
    final width = MediaQuery.sizeOf(context).width;
    final isSplitDesktop = width >= 1080;

    if (_loadingExisting) {
      return ShimmerPostDetailPage(
        title: isEditorialMode
            ? (widget.editPostId != null ? 'Edit Editorial Post' : 'Editorial Post Studio')
            : (widget.editPostId != null ? 'Edit Post' : 'Create Post'),
      );
    }

    if (_loadExistingError != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.communityEditPostTitle),
          leading: IconButton(
            icon: const Icon(Symbols.arrow_back),
            tooltip: 'Back',
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.feed);
              }
            },
          ),
        ),
        body: ErrorStateWidget.fromError(
          error: _loadExistingError!,
          subject: 'post draft',
          onRetry: () {
            if (widget.editPostId != null) {
              _loadExistingPost(widget.editPostId!);
            }
          },
          secondaryLabel: 'Back to Feed',
          onSecondaryAction: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.feed);
            }
          },
        ),
      );
    }

    final stats = _computeReadingStats(isEditorialMode: isEditorialMode);
    final hasUnsavedContent = !_saving && _computeSnapshot() != _initialSnapshot;
    final screenTitle = isEditorialMode
        ? (widget.editPostId != null ? 'Edit Editorial Post' : 'Editorial Post Studio')
        : (widget.editPostId != null ? 'Edit Post' : 'Create Post');

    return PopScope(
      canPop: !hasUnsavedContent,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await AniDialog.confirm(
          context: context,
          icon: Symbols.warning,
          title: 'Discard unsaved draft?',
          message: 'You have unsaved changes in this post. Leave without publishing?',
          confirmLabel: 'Discard',
          cancelLabel: 'Keep Editing',
          isDestructive: true,
        );
        if (discard == true && context.mounted) {
          try {
            ref.read(analyticsServiceProvider).track(
              'post_discard',
              category: 'community',
              screen: '/post-editor',
              animeId: _linkedAnimeId,
              properties: {'post_type': isEditorialMode ? _postType : 'social'},
            );
          } catch (_) {}
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(isEditorialMode ? AppRoutes.feed : AppRoutes.social);
          }
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              screenTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              isEditorialMode
                  ? '${stats.words} words · ~${stats.minutes} min read'
                  : '${stats.words} words',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          if (!isSplitDesktop)
            IconButton(
              tooltip: _mobilePreview ? 'Back to Editor' : 'Live Preview',
              icon: Icon(_mobilePreview ? Symbols.edit : Symbols.visibility),
              onPressed: () => setState(() => _mobilePreview = !_mobilePreview),
            ),
          AniButton.ghost(
            size: AniButtonSize.small,
            onPressed: _saving ? null : () => _submit(status: 'draft', isEditorialMode: isEditorialMode),
            label: width < 520 ? 'Draft' : 'Save Draft',
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: AniButton.primary(
              size: AniButtonSize.small,
              isLoading: _saving,
              onPressed: _saving
                  ? null
                  : () => _submit(status: 'published', isEditorialMode: isEditorialMode),
              icon: isEditorialMode ? Symbols.publish : Symbols.send,
              label: _saving
                  ? 'Saving'
                  : (widget.editPostId != null
                      ? (width < 520 ? 'Save' : 'Update Post')
                      : (isEditorialMode ? 'Publish' : 'Post')),
            ),
          ),
        ],
      ),
      body: isEditorialMode
          ? (isSplitDesktop
              ? Row(
                  children: [
                    Expanded(flex: 6, child: _buildComposerPane(theme, cs, canPublishEditorial)),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 5, child: _buildPreviewPane(theme, cs)),
                  ],
                )
              : (_mobilePreview
                  ? _buildPreviewPane(theme, cs)
                  : _buildComposerPane(theme, cs, canPublishEditorial)))
          : SocialComposerView(
              currentUser: currentUser,
              titleController: _titleCtrl,
              bodyController: _socialBodyCtrl,
              youtubeController: _socialYoutubeCtrl,
              spoilerTitleController: _socialSpoilerTitleCtrl,
              spoilerTextController: _socialSpoilerTextCtrl,
              spoilerLabelController: _socialSpoilerLabelCtrl,
              categoryTag: _socialTags.contains(_categoryTag) ? _categoryTag : 'Discussion',
              tags: _socialTags,
              onCategoryChanged: (v) {
                setState(() => _categoryTag = v);
                _onSocialChanged();
              },
              mediaSlides: _socialMediaSlides,
              onAddImagePressed: _openAddSocialImageDialog,
              showVideoButton:
                  ref.watch(featureFlagsProvider.select((f) => f.isCommunityVideoPostsEnabled)),
              onAddVideoPressed: _openAddSocialVideoDialog,
              onRemoveMediaSlide: (idx) {
                setState(() {
                  if (idx >= 0 && idx < _socialMediaSlides.length) {
                    _socialMediaSlides.removeAt(idx);
                  }
                });
                _onSocialChanged();
              },
              onMoveMediaSlide: (from, to) {
                if (from < 0 ||
                    from >= _socialMediaSlides.length ||
                    to < 0 ||
                    to >= _socialMediaSlides.length) {
                  return;
                }
                setState(() {
                  final item = _socialMediaSlides.removeAt(from);
                  _socialMediaSlides.insert(to, item);
                });
                _onSocialChanged();
              },
              onEditSlideCaption: _editSlideCaptionDialog,
              showYoutubeInput: _socialShowYoutubeInput,
              onToggleYoutubeInput: () {
                setState(() => _socialShowYoutubeInput = !_socialShowYoutubeInput);
                _onSocialChanged();
              },
              onClearYoutube: () {
                setState(() {
                  _socialYoutubeCtrl.clear();
                  _socialShowYoutubeInput = false;
                });
                _onSocialChanged();
              },
              showLinkPreviewButton:
                  ref.watch(featureFlagsProvider.select((f) => f.isCommunityLinkPreviewsEnabled)),
              unfurlingLink: _unfurlingLink,
              ogEmbeds: _socialOgEmbeds,
              onAddLinkPressed: _openAddSocialLinkDialog,
              onRemoveOgEmbed: (idx) {
                setState(() {
                  if (idx >= 0 && idx < _socialOgEmbeds.length) {
                    final removed = _socialOgEmbeds.removeAt(idx);
                    _dismissedUrls.add(removed.url);
                    final sources = _ogSourceUrlsByCanonical.remove(removed.url);
                    if (sources != null) {
                      _dismissedUrls.addAll(sources);
                    }
                  }
                });
                _onSocialChanged();
              },
              detectedUrlCandidate: _detectedUrlCandidate,
              onAttachDetectedUrl: _detectedUrlCandidate == null
                  ? null
                  : () => _attachSocialSiteLink(_detectedUrlCandidate!),
              onDismissDetectedUrl: _detectedUrlCandidate == null
                  ? null
                  : () {
                      setState(() {
                        _dismissedUrls.add(_detectedUrlCandidate!);
                        _detectedUrlCandidate = null;
                        _detectedUrlBlockId = null;
                      });
                      _syncLinkDetection();
                    },
              spoilerEnabled: _socialSpoilerEnabled,
              onToggleSpoiler: () {
                setState(() {
                  _socialSpoilerEnabled = !_socialSpoilerEnabled;
                  if (!_socialSpoilerEnabled) {
                    _socialSpoilerTitleCtrl.clear();
                    _socialSpoilerTextCtrl.clear();
                  }
                });
                _onSocialChanged();
              },
              spoilerShieldEnabled: _socialSpoilerShield,
              onSpoilerShieldChanged: (v) {
                setState(() => _socialSpoilerShield = v);
                _onSocialChanged();
              },
              showPollButton: widget.editPostId == null &&
                  ref.watch(featureFlagsProvider.select((f) => f.isCommunityPollsEnabled)),
              pollEnabled: _socialPollEnabled,
              onTogglePoll: () {
                setState(() {
                  _socialPollEnabled = !_socialPollEnabled;
                });
                _onSocialChanged();
              },
              pollQuestionController: _pollQuestionCtrl,
              pollOptionControllers: _pollOptionCtrls,
              onAddPollOption: () {
                if (_pollOptionCtrls.length < 6) {
                  setState(() => _pollOptionCtrls.add(TextEditingController()));
                  _onSocialChanged();
                }
              },
              onRemovePollOption: (idx) {
                if (_pollOptionCtrls.length > 2 && idx >= 0 && idx < _pollOptionCtrls.length) {
                  setState(() {
                    final removed = _pollOptionCtrls.removeAt(idx);
                    removed.dispose();
                  });
                  _onSocialChanged();
                }
              },
              pollAllowMultiple: _pollAllowMultiple,
              onPollAllowMultipleChanged: (v) {
                setState(() => _pollAllowMultiple = v);
                _onSocialChanged();
              },
              pollBlindUntilVoted: _pollBlindUntilVoted,
              onPollBlindChanged: (v) {
                setState(() => _pollBlindUntilVoted = v);
                _onSocialChanged();
              },
              linkedAnime: _linkedAnimeSnippet,
              linkedAnimeTitle: _linkedAnimeTitle,
              onPickAnime: () async {
                final picked = await _pickAnimeFromCatalog();
                if (!mounted) return;
                if (picked != null) {
                  setState(() {
                    _linkedAnimeId = picked.id;
                    _linkedAnimeTitle = picked.displayTitle;
                    _linkedAnimeSnippet = LinkedAnimeSnippetModel.fromAnime(picked);
                  });
                  _onSocialChanged();
                }
              },
              onClearAnime: () {
                setState(() {
                  _linkedAnimeId = null;
                  _linkedAnimeTitle = null;
                  _linkedAnimeSnippet = null;
                });
                _onSocialChanged();
              },
              restorableDraft: _restorableDraft,
              onRestoreDraft: _restoreLocalDraft,
              onDismissRestorableDraft: () {
                setState(() => _restorableDraft = null);
                SocialDraftStorage.clearDraft();
              },
              onChanged: _onSocialChanged,
              isSplitDesktop: isSplitDesktop,
              showMobilePreview: _mobilePreview,
            ),
      ),
    );
  }

  Widget _buildComposerPane(ThemeData theme, ColorScheme cs, bool isStaff) {
    final accentColor = resolvePostAccentColor(_style.accent, cs);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Style & Post Configuration Card
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Customize Appearance & Metadata',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (isStaff && widget.editPostId == null)
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'social', label: Text('Social Post')),
                            ButtonSegment(value: 'news', label: Text('Official News')),
                          ],
                          selected: {_postType},
                          onSelectionChanged: (s) {
                            setState(() => _postType = s.first);
                            _syncLinkDetection();
                          },
                        ),
                      AniDropdown<String>(
                        width: 180,
                        value: _tags.contains(_categoryTag) ? _categoryTag : 'Discussion',
                        prefixIcon: Symbols.label,
                        items: _tags
                            .map((t) => AniDropdownItem(value: t, label: t))
                            .toList(),
                        onChanged: (v) => setState(() => _categoryTag = v),
                      ),
                      AniDropdown<String>(
                        width: 175,
                        value: _style.fontStyle,
                        prefixIcon: Symbols.text_fields,
                        items: const [
                          AniDropdownItem(value: 'sans', label: 'Modern Sans'),
                          AniDropdownItem(value: 'serif', label: 'Editorial Serif'),
                          AniDropdownItem(value: 'mono', label: 'Tech Mono'),
                        ],
                        onChanged: (v) => setState(() => _style = _style.copyWith(fontStyle: v)),
                      ),
                      AniDropdown<String>(
                        width: 165,
                        value: _style.layout,
                        prefixIcon: Symbols.view_agenda,
                        items: const [
                          AniDropdownItem(value: 'editorial', label: 'Editorial'),
                          AniDropdownItem(value: 'showcase', label: 'Showcase'),
                          AniDropdownItem(value: 'thread', label: 'Thread'),
                        ],
                        onChanged: (v) => setState(() => _style = _style.copyWith(layout: v)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Accent:', style: theme.textTheme.labelMedium),
                      for (final a in _accents)
                        InkWell(
                          onTap: () => setState(() => _style = _style.copyWith(accent: a.$1)),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: a.$3,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _style.accent == a.$1 ? theme.colorScheme.onSurface : Colors.transparent,
                                width: 2.5,
                              ),
                              boxShadow: _style.accent == a.$1
                                  ? [BoxShadow(color: a.$3.withValues(alpha: 0.6), blurRadius: 8)]
                                  : null,
                            ),
                          ),
                        ),
                      AniButton.outline(
                        size: AniButtonSize.small,
                        onPressed: () async {
                          final picked = await _pickAnimeFromCatalog();
                          if (!mounted) return;
                          if (picked != null) {
                            setState(() {
                              _linkedAnimeId = picked.id;
                              _linkedAnimeTitle = picked.displayTitle;
                            });
                          }
                        },
                        icon: Symbols.movie,
                        label: _linkedAnimeTitle ?? 'Tag Anime',
                      ),
                      if (_linkedAnimeId != null)
                        IconButton(
                          tooltip: 'Remove Tagged Anime',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Symbols.close, size: 16),
                          onPressed: () => setState(() {
                            _linkedAnimeId = null;
                            _linkedAnimeTitle = null;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AniInputScrollGuard(
                    child: TextField(
                      controller: _titleCtrl,
                      scrollPhysics: aniInputScrollPhysics,
                      onChanged: (_) => setState(() {}),
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      decoration: const InputDecoration(
                        labelText: 'Headline / Post Title',
                        hintText: 'Write an engaging title...',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 240,
                        child: AniInputScrollGuard(
                          child: TextField(
                            controller: _coverCtrl,
                            scrollPhysics: aniInputScrollPhysics,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Cover Banner Image URL (Optional)',
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                      AniButton.tonal(
                        size: AniButtonSize.small,
                        onPressed: () async {
                          final url = await _pickAndUploadImage();
                          if (url != null && mounted) {
                            setState(() => _coverCtrl.text = url);
                          }
                        },
                        icon: Symbols.upload,
                        label: 'Upload Cover',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 200,
                        child: AniInputScrollGuard(
                          child: TextField(
                            controller: _sourceCtrl,
                            scrollPhysics: aniInputScrollPhysics,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Source Attribution (Optional)',
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 240,
                        child: AniInputScrollGuard(
                          child: TextField(
                            controller: _sourceUrlCtrl,
                            scrollPhysics: aniInputScrollPhysics,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Source URL (Optional)',
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                      if (isStaff)
                        AniFilterChip(
                          icon: Symbols.push_pin,
                          label: 'Pin Post',
                          isSelected: _isPinned,
                          onTap: () => setState(() => _isPinned = !_isPinned),
                        ),
                    ],
                  ),
                ],
              ),
          ),

          const SizedBox(height: 16),

          // Add Block Toolbar
          GlassContainer(
            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
            gradient: AppSurfaces.panelGradient(context, accentColor: accentColor),
            padding: const EdgeInsets.all(10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _AddBlockChip(label: '+ Text', icon: Symbols.notes, onTap: () => _addBlock('paragraph')),
                _AddBlockChip(label: '+ Heading', icon: Symbols.title, onTap: () => _addBlock('heading')),
                _AddBlockChip(label: '+ Image', icon: Symbols.image, onTap: () => _addBlock('image')),
                _AddBlockChip(label: '+ YouTube', icon: Symbols.smart_display, onTap: () => _addBlock('youtube')),
                _AddBlockChip(label: '+ Quote', icon: Symbols.format_quote, onTap: () => _addBlock('quote')),
                _AddBlockChip(label: '+ Spoiler', icon: Symbols.visibility_off, onTap: () => _addBlock('spoiler')),
                _AddBlockChip(label: '+ Anime Card', icon: Symbols.movie, onTap: _addAnimeBlock),
                if (ref.watch(featureFlagsProvider.select((f) => f.isCommunityLinkPreviewsEnabled)))
                  _AddBlockChip(label: '+ Site Link Card', icon: Symbols.link, onTap: _addSiteLinkBlock),
                _AddBlockChip(label: '+ Scorecard', icon: Symbols.analytics, onTap: () => _addBlock('rating_card')),
                _AddBlockChip(label: '+ Divider', icon: Symbols.horizontal_rule, onTap: () => _addBlock('divider')),
              ],
            ),
          ),

          if (_detectedUrlCandidate != null &&
              ref.watch(featureFlagsProvider.select((f) => f.isCommunityLinkPreviewsEnabled))) ...[
            const SizedBox(height: 12),
            DetectedLinkBanner(
              url: _detectedUrlCandidate!,
              isLoading: _unfurlingLink,
              onAttach: () => _attachSiteLink(
                _detectedUrlCandidate!,
                insertAfterBlockId: _detectedUrlBlockId,
              ),
              onDismiss: () {
                setState(() {
                  _dismissedUrls.add(_detectedUrlCandidate!);
                  _detectedUrlCandidate = null;
                  _detectedUrlBlockId = null;
                });
                _syncLinkDetection();
              },
            ),
          ],

          const SizedBox(height: 16),

          // Block Editors
          for (int i = 0; i < _blocks.length; i++) ...[
            _buildBlockEditorCard(i, _blocks[i], theme, cs, accentColor),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildBlockEditorCard(
    int index,
    ContentBlockModel block,
    ThemeData theme,
    ColorScheme cs,
    Color accentColor,
  ) {
    void replace(ContentBlockModel updated) => setState(() => _blocks[index] = updated);

    return GlassContainer(
      key: ValueKey(block.id),
      padding: const EdgeInsets.all(14),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  ),
                  child: Text(
                    block.type.toUpperCase(),
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: accentColor),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Move Up',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Symbols.arrow_upward, size: 17),
                  onPressed: index > 0
                      ? () => setState(() {
                            final item = _blocks.removeAt(index);
                            _blocks.insert(index - 1, item);
                          })
                      : null,
                ),
                IconButton(
                  tooltip: 'Move Down',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Symbols.arrow_downward, size: 17),
                  onPressed: index < _blocks.length - 1
                      ? () => setState(() {
                            final item = _blocks.removeAt(index);
                            _blocks.insert(index + 1, item);
                          })
                      : null,
                ),
                IconButton(
                  tooltip: 'Duplicate Block',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Symbols.content_copy, size: 17),
                  onPressed: () => _duplicateBlock(index),
                ),
                IconButton(
                  tooltip: 'Delete Block',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Symbols.delete_outline, size: 18, color: cs.error),
                  onPressed: _blocks.length > 1
                      ? () {
                          setState(() {
                            final removed = _blocks.removeAt(index);
                            if (removed.type == 'embed' && (removed.url ?? '').trim().isNotEmpty) {
                              final removedUrl = removed.url!.trim();
                              _dismissedUrls.add(removedUrl);
                              final sources = _ogSourceUrlsByCanonical.remove(removedUrl);
                              if (sources != null) {
                                _dismissedUrls.addAll(sources);
                              }
                            }
                            _blockTextCtrls.remove(removed.id)?.dispose();
                            _blockImageCtrls.remove(removed.id)?.dispose();
                          });
                          _syncLinkDetection();
                        }
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (block.type == 'paragraph') ...[
              _buildInlineFormatBar(index),
              const SizedBox(height: 8),
              AniInputScrollGuard(
                child: TextField(
                  controller: _ctrlForBlock(block),
                  scrollPhysics: aniInputScrollPhysics,
                  minLines: 3,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    hintText: 'Write paragraph text... Select text & tap Bold/Italic/Code/Spoiler/Link',
                  ),
                  onChanged: (v) {
                    if ((_blocks[index].text ?? '') != v) {
                      setState(() => _blocks[index] = _blocks[index].copyWith(text: v));
                    }
                    _syncLinkDetection();
                  },
                ),
              ),
            ] else if (block.type == 'heading') ...[
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 1, label: Text('H1')),
                      ButtonSegment(value: 2, label: Text('H2')),
                      ButtonSegment(value: 3, label: Text('H3')),
                    ],
                    selected: {block.level},
                    onSelectionChanged: (s) => replace(block.copyWith(level: s.first)),
                  ),
                  SizedBox(
                    width: 240,
                    child: AniInputScrollGuard(
                      child: TextFormField(
                        initialValue: block.text ?? '',
                        scrollPhysics: aniInputScrollPhysics,
                        decoration: const InputDecoration(labelText: 'Section Heading', isDense: true),
                        onChanged: (v) => replace(block.copyWith(text: v)),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (block.type == 'image') ...[
              Row(
                children: [
                  Expanded(
                    child: AniInputScrollGuard(
                      child: TextField(
                        controller: _ctrlForImageUrl(block),
                        scrollPhysics: aniInputScrollPhysics,
                        decoration: const InputDecoration(labelText: 'Image URL or Uploaded Path', isDense: true),
                        onChanged: (v) => replace(block.copyWith(url: v)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AniButton.tonal(
                    size: AniButtonSize.small,
                    onPressed: () async {
                      final url = await _pickAndUploadImage();
                      if (url != null && mounted) {
                        _ctrlForImageUrl(block).text = url;
                        replace(block.copyWith(url: url));
                      }
                    },
                    icon: Symbols.upload,
                    label: 'Upload',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AniInputScrollGuard(
                      child: TextFormField(
                        initialValue: block.caption ?? '',
                        scrollPhysics: aniInputScrollPhysics,
                        decoration: const InputDecoration(labelText: 'Image Caption (Optional)', isDense: true),
                        onChanged: (v) => replace(block.copyWith(caption: v)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 130,
                    child: AniDropdownFormField<String>(
                      value: block.aspectRatio,
                      label: 'Aspect',
                      isDense: true,
                      height: 38,
                      items: const [
                        AniDropdownItem(value: '16:9', label: '16:9'),
                        AniDropdownItem(value: '4:3', label: '4:3'),
                        AniDropdownItem(value: '1:1', label: '1:1'),
                        AniDropdownItem(value: 'auto', label: 'Original'),
                      ],
                      onChanged: (v) => replace(block.copyWith(aspectRatio: v)),
                    ),
                  ),
                ],
              ),
            ] else if (block.type == 'youtube') ...[
              AniInputScrollGuard(
                child: TextFormField(
                  initialValue: block.url ?? '',
                  scrollPhysics: aniInputScrollPhysics,
                  decoration: InputDecoration(
                    labelText: 'YouTube Video URL / Shorts / Video ID',
                    hintText: 'https://www.youtube.com/watch?v=...',
                    helperText: extractYouTubeId(block.url) != null
                        ? 'Detected YouTube ID: ${extractYouTubeId(block.url)}'
                        : 'Paste any YouTube watch, youtu.be, or shorts URL',
                  ),
                  onChanged: (v) => replace(block.copyWith(url: v, videoId: extractYouTubeId(v))),
                ),
              ),
              const SizedBox(height: 8),
              AniInputScrollGuard(
                child: TextFormField(
                  initialValue: block.caption ?? '',
                  scrollPhysics: aniInputScrollPhysics,
                  decoration: const InputDecoration(labelText: 'Video Caption (Optional)', isDense: true),
                  onChanged: (v) => replace(block.copyWith(caption: v)),
                ),
              ),
            ] else if (block.type == 'quote') ...[
              _buildInlineFormatBar(index),
              const SizedBox(height: 8),
              AniInputScrollGuard(
                child: TextField(
                  controller: _ctrlForBlock(block),
                  scrollPhysics: aniInputScrollPhysics,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Quote or Highlight Callout Text',
                  ),
                  onChanged: (v) {
                    if ((_blocks[index].text ?? '') != v) {
                      setState(() => _blocks[index] = _blocks[index].copyWith(text: v));
                    }
                    _syncLinkDetection();
                  },
                ),
              ),
            ] else if (block.type == 'spoiler') ...[
              AniInputScrollGuard(
                child: TextFormField(
                  initialValue: block.title ?? '',
                  scrollPhysics: aniInputScrollPhysics,
                  decoration: const InputDecoration(labelText: 'Spoiler Warning Label', isDense: true),
                  onChanged: (v) => replace(block.copyWith(title: v)),
                ),
              ),
              const SizedBox(height: 8),
              _buildInlineFormatBar(index),
              const SizedBox(height: 8),
              AniInputScrollGuard(
                child: TextField(
                  controller: _ctrlForBlock(block),
                  scrollPhysics: aniInputScrollPhysics,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Hidden Spoiler Text'),
                  onChanged: (v) {
                    if ((_blocks[index].text ?? '') != v) {
                      setState(() => _blocks[index] = _blocks[index].copyWith(text: v));
                    }
                    _syncLinkDetection();
                  },
                ),
              ),
            ] else if (block.type == 'anime_card') ...[
              Text('Attached Anime: ${block.animeTitle ?? "Anime #${block.animeId}"}'),
            ] else if (block.type == 'embed') ...[
              if (OgLinkPreviewModel.fromBlock(block) != null)
                OgLinkPreviewCard(
                  preview: OgLinkPreviewModel.fromBlock(block)!,
                  compact: true,
                ),
            ] else if (block.type == 'rating_card') ...[
              AniInputScrollGuard(
                child: TextFormField(
                  initialValue: block.title ?? 'Scorecard',
                  scrollPhysics: aniInputScrollPhysics,
                  decoration: const InputDecoration(labelText: 'Scorecard Title', isDense: true),
                  onChanged: (v) => replace(block.copyWith(title: v)),
                ),
              ),
              const SizedBox(height: 8),
              for (final entry in (block.scores ?? {}).entries)
                Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 72, maxWidth: 112),
                      child: Text(entry.key, overflow: TextOverflow.ellipsis),
                    ),
                    Expanded(
                      child: Slider(
                        min: 1,
                        max: 10,
                        divisions: 18,
                        value: entry.value.clamp(1.0, 10.0),
                        label: entry.value.toStringAsFixed(1),
                        onChanged: (val) {
                          final next = Map<String, double>.from(block.scores ?? {});
                          next[entry.key] = (val * 10).round() / 10.0;
                          replace(block.copyWith(scores: next));
                        },
                      ),
                    ),
                    Text('${entry.value.toStringAsFixed(1)}/10'),
                  ],
                ),
            ] else if (block.type == 'divider') ...[
              const Divider(),
            ],
          ],
        ),
    );
  }

  Widget _buildInlineFormatBar(int index) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        AniFilterChip(
          icon: Symbols.format_bold,
          label: 'Bold',
          onTap: () => _wrapSelection(index, '**', '**', 'bold text'),
        ),
        AniFilterChip(
          icon: Symbols.format_italic,
          label: 'Italic',
          onTap: () => _wrapSelection(index, '*', '*', 'italic text'),
        ),
        AniFilterChip(
          icon: Symbols.code,
          label: 'Code',
          onTap: () => _wrapSelection(index, '`', '`', 'code'),
        ),
        AniFilterChip(
          icon: Symbols.visibility_off,
          label: 'Spoiler',
          onTap: () => _wrapSelection(index, '||', '||', 'hidden spoiler'),
        ),
        AniFilterChip(
          icon: Symbols.link,
          label: 'Link',
          onTap: () => _wrapSelection(index, '[', '](https://example.com)', 'link label'),
        ),
      ],
    );
  }

  Widget _buildPreviewPane(ThemeData theme, ColorScheme cs) {
    final accent = resolvePostAccentColor(_style.accent, cs);
    final resolvedCover = resolveCommunityMediaUrl(_coverCtrl.text);

    return Container(
      decoration: AppSurfaces.panelDecoration(context, radius: 0),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Symbols.visibility, size: 17, color: accent),
                const SizedBox(width: 6),
                Text(
                  'LIVE POST PREVIEW',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (resolvedCover != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ClipRRect(
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: AniNetworkImage(
                      imageUrl: resolvedCover,
                      memCacheWidth: 960,
                      fit: BoxFit.cover,
                      showRetryOnError: false,
                      errorWidget: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            if (_titleCtrl.text.trim().isNotEmpty) ...[
              Text(
                _titleCtrl.text.trim(),
                style: applyPostFontStyle(
                  theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  _style.fontStyle,
                ),
              ),
              const SizedBox(height: 14),
            ],
            RichBlockRenderer(
              blocks: _blocks,
              style: _style,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddBlockChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _AddBlockChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AniFilterChip(
      icon: icon,
      label: label,
      onTap: onTap,
    );
  }
}
