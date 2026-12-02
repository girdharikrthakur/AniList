import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/features/community/widgets/social_composer_view.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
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
  late String _postType;
  String _categoryTag = 'Discussion';
  PostStyleModel _style = const PostStyleModel();
  int? _linkedAnimeId;
  String? _linkedAnimeTitle;
  bool _isPinned = false;

  final List<ContentBlockModel> _blocks = [];
  final List<String> _socialImageUrls = [];
  bool _socialShowYoutubeInput = false;
  bool _socialSpoilerEnabled = false;
  bool _loadingExisting = false;
  Object? _loadExistingError;
  bool _saving = false;
  bool _mobilePreview = false;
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
      'socialImages': _socialImageUrls,
      'socialYoutube': _socialYoutubeCtrl.text.trim(),
      'socialSpoilerEnabled': _socialSpoilerEnabled,
      'socialSpoilerTitle': _socialSpoilerTitleCtrl.text.trim(),
      'socialSpoilerText': _socialSpoilerTextCtrl.text.trim(),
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
      _loadExistingPost(widget.editPostId!);
    } else {
      final initialBody = widget.initialBody ?? '';
      _socialBodyCtrl.text = initialBody;
      _blocks.add(ContentBlockModel(
        id: _newId(),
        type: 'paragraph',
        text: initialBody,
      ));
      _initialSnapshot = _computeSnapshot();
    }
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
    _blockTextCtrls[block.id] = ctrl;
    return ctrl;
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
    _socialImageUrls.clear();
    String ytUrl = '';
    _socialSpoilerEnabled = false;
    _socialSpoilerTitleCtrl.clear();
    _socialSpoilerTextCtrl.clear();

    for (final b in sourceBlocks) {
      if ((b.type == 'paragraph' || b.type == 'quote') && (b.text ?? '').trim().isNotEmpty) {
        paragraphs.add(b.text!.trim());
      } else if (b.type == 'image' && (b.url ?? '').trim().isNotEmpty && _socialImageUrls.length < 4) {
        _socialImageUrls.add(b.url!.trim());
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
    if (_socialImageUrls.isEmpty && _coverCtrl.text.trim().isNotEmpty) {
      _socialImageUrls.add(_coverCtrl.text.trim());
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
    for (int i = 0; i < _socialImageUrls.length && i < 4; i++) {
      final url = _socialImageUrls[i].trim();
      if (url.isNotEmpty) {
        blocks.add(ContentBlockModel(
          id: 'social_img_$i',
          type: 'image',
          url: url,
          aspectRatio: '16:9',
        ));
      }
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
      _initialSnapshot = _computeSnapshot();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadExistingError = e);
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _coverCtrl.dispose();
    _sourceCtrl.dispose();
    _sourceUrlCtrl.dispose();
    _socialBodyCtrl.dispose();
    _socialYoutubeCtrl.dispose();
    _socialSpoilerTitleCtrl.dispose();
    _socialSpoilerTextCtrl.dispose();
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
          AniToast.warning(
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
        AniToast.error(
          context,
          'Image upload failed (max 8 MB PNG/JPG/WEBP/GIF).',
        );
      }
      return uploaded;
    } catch (_) {
      if (mounted) {
        AniToast.error(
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
    setState(() {
      _blocks.add(ContentBlockModel(
        id: _newId(),
        type: 'anime_card',
        animeId: picked.id,
        animeTitle: picked.displayTitle,
        animeCover: picked.coverImageLarge ?? picked.coverImageMedium,
        animeScore: picked.avgScore,
      ));
    });
  }

  Future<void> _openAddSocialImageDialog() async {
    if (_socialImageUrls.length >= 4) {
      AniToast.info(context, 'You can attach up to 4 images per post.');
      return;
    }
    final urlCtrl = TextEditingController();
    final result = await showAniDialog<String>(
      context: context,
      builder: (ctx) => AniDialog(
        title: 'Attach Photo',
        icon: Symbols.image,
        actions: [
          AniButton.ghost(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AniButton.primary(
            label: 'Add',
            onPressed: () {
              final raw = urlCtrl.text.trim();
              if (raw.isEmpty) return;
              final valid = resolveCommunityMediaUrl(raw);
              if (valid == null) {
                AniToast.error(ctx, 'Enter a valid http(s) or /media/ image URL.');
                return;
              }
              Navigator.of(ctx).pop(valid);
            },
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AniButton.tonal(
              isFullWidth: true,
              icon: Symbols.upload,
              label: 'Upload Image from Device',
              onPressed: () async {
                final uploaded = await _pickAndUploadImage();
                if (uploaded != null && ctx.mounted) {
                  Navigator.of(ctx).pop(uploaded);
                }
              },
            ),
            const SizedBox(height: 12),
            AniTextField(
              controller: urlCtrl,
              hintText: 'Or paste https:// image URL...',
              prefixIcon: Symbols.link,
            ),
          ],
        ),
      ),
    );
    urlCtrl.dispose();
    if (result != null && result.isNotEmpty && mounted) {
      setState(() {
        if (_socialImageUrls.length < 4) {
          _socialImageUrls.add(result);
        }
      });
    }
  }

  Future<void> _submit({required String status, required bool isEditorialMode}) async {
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
            'category_tag': _socialTags.contains(_categoryTag) ? _categoryTag : 'Discussion',
            'linked_anime_id': _linkedAnimeId,
          };

    setState(() => _saving = true);
    final notifier = ref.read(communityActionsProvider.notifier);
    final saved = widget.editPostId != null
        ? await notifier.updatePost(widget.editPostId!, payload)
        : await notifier.createPost(payload);
    if (!mounted) return;
    setState(() => _saving = false);

    if (saved == null) {
      AniToast.error(
        context,
        isEditorialMode
            ? 'Could not save post. Add a title or at least one text/media block.'
            : 'Could not save post. Write something or attach an image/video.',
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

    final feedbackMsg = saved.status == 'draft'
        ? 'Draft saved!'
        : saved.status == 'pending_review'
            ? 'Submitted for moderator review.'
            : (widget.editPostId != null ? 'Post updated!' : 'Post published!');
    AniToast.success(context, feedbackMsg);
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
              categoryTag: _socialTags.contains(_categoryTag) ? _categoryTag : 'Discussion',
              tags: _socialTags,
              onCategoryChanged: (v) => setState(() => _categoryTag = v),
              imageUrls: _socialImageUrls,
              onAddImagePressed: _openAddSocialImageDialog,
              onRemoveImage: (idx) => setState(() {
                if (idx >= 0 && idx < _socialImageUrls.length) {
                  _socialImageUrls.removeAt(idx);
                }
              }),
              showYoutubeInput: _socialShowYoutubeInput,
              onToggleYoutubeInput: () =>
                  setState(() => _socialShowYoutubeInput = !_socialShowYoutubeInput),
              onClearYoutube: () => setState(() {
                _socialYoutubeCtrl.clear();
                _socialShowYoutubeInput = false;
              }),
              spoilerEnabled: _socialSpoilerEnabled,
              onToggleSpoiler: () => setState(() {
                _socialSpoilerEnabled = !_socialSpoilerEnabled;
                if (!_socialSpoilerEnabled) {
                  _socialSpoilerTitleCtrl.clear();
                  _socialSpoilerTextCtrl.clear();
                }
              }),
              linkedAnimeTitle: _linkedAnimeTitle,
              onPickAnime: () async {
                final picked = await _pickAnimeFromCatalog();
                if (!mounted) return;
                if (picked != null) {
                  setState(() {
                    _linkedAnimeId = picked.id;
                    _linkedAnimeTitle = picked.displayTitle;
                  });
                }
              },
              onClearAnime: () => setState(() {
                _linkedAnimeId = null;
                _linkedAnimeTitle = null;
              }),
              onChanged: () => setState(() {}),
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
            borderRadius: BorderRadius.circular(18),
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
                          onSelectionChanged: (s) => setState(() => _postType = s.first),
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
                  TextField(
                    controller: _titleCtrl,
                    onChanged: (_) => setState(() {}),
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    decoration: const InputDecoration(
                      labelText: 'Headline / Post Title',
                      hintText: 'Write an engaging title...',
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
                        child: TextField(
                          controller: _coverCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Cover Banner Image URL (Optional)',
                            isDense: true,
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
                        child: TextField(
                          controller: _sourceCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Source Attribution (Optional)',
                            isDense: true,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 240,
                        child: TextField(
                          controller: _sourceUrlCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Source URL (Optional)',
                            isDense: true,
                          ),
                        ),
                      ),
                      if (isStaff)
                        FilterChip(
                          avatar: const Icon(Symbols.push_pin, size: 15),
                          label: const Text('Pin Post'),
                          selected: _isPinned,
                          onSelected: (v) => setState(() => _isPinned = v),
                        ),
                    ],
                  ),
                ],
              ),
          ),

          const SizedBox(height: 16),

          // Add Block Toolbar
          GlassContainer(
            borderRadius: BorderRadius.circular(14),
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
                _AddBlockChip(label: '+ Scorecard', icon: Symbols.analytics, onTap: () => _addBlock('rating_card')),
                _AddBlockChip(label: '+ Divider', icon: Symbols.horizontal_rule, onTap: () => _addBlock('divider')),
              ],
            ),
          ),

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
      borderRadius: BorderRadius.circular(16),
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
                    borderRadius: BorderRadius.circular(8),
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
                      ? () => setState(() {
                            final removed = _blocks.removeAt(index);
                            _blockTextCtrls.remove(removed.id)?.dispose();
                            _blockImageCtrls.remove(removed.id)?.dispose();
                          })
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (block.type == 'paragraph') ...[
              _buildInlineFormatBar(index),
              const SizedBox(height: 8),
              TextField(
                controller: _ctrlForBlock(block),
                minLines: 3,
                maxLines: 10,
                decoration: const InputDecoration(
                  hintText: 'Write paragraph text... Select text & tap Bold/Italic/Code/Spoiler/Link',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _blocks[index] = block.copyWith(text: v)),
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
                    child: TextFormField(
                      initialValue: block.text ?? '',
                      decoration: const InputDecoration(labelText: 'Section Heading', isDense: true),
                      onChanged: (v) => replace(block.copyWith(text: v)),
                    ),
                  ),
                ],
              ),
            ] else if (block.type == 'image') ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrlForImageUrl(block),
                      decoration: const InputDecoration(labelText: 'Image URL or Uploaded Path', isDense: true),
                      onChanged: (v) => replace(block.copyWith(url: v)),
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
                    child: TextFormField(
                      initialValue: block.caption ?? '',
                      decoration: const InputDecoration(labelText: 'Image Caption (Optional)', isDense: true),
                      onChanged: (v) => replace(block.copyWith(caption: v)),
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
              TextFormField(
                initialValue: block.url ?? '',
                decoration: InputDecoration(
                  labelText: 'YouTube Video URL / Shorts / Video ID',
                  hintText: 'https://www.youtube.com/watch?v=...',
                  helperText: extractYouTubeId(block.url) != null
                      ? 'Detected YouTube ID: ${extractYouTubeId(block.url)}'
                      : 'Paste any YouTube watch, youtu.be, or shorts URL',
                ),
                onChanged: (v) => replace(block.copyWith(url: v, videoId: extractYouTubeId(v))),
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: block.caption ?? '',
                decoration: const InputDecoration(labelText: 'Video Caption (Optional)', isDense: true),
                onChanged: (v) => replace(block.copyWith(caption: v)),
              ),
            ] else if (block.type == 'quote') ...[
              _buildInlineFormatBar(index),
              const SizedBox(height: 8),
              TextField(
                controller: _ctrlForBlock(block),
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Quote or Highlight Callout Text',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _blocks[index] = block.copyWith(text: v)),
              ),
            ] else if (block.type == 'spoiler') ...[
              TextFormField(
                initialValue: block.title ?? '',
                decoration: const InputDecoration(labelText: 'Spoiler Warning Label', isDense: true),
                onChanged: (v) => replace(block.copyWith(title: v)),
              ),
              const SizedBox(height: 8),
              _buildInlineFormatBar(index),
              const SizedBox(height: 8),
              TextField(
                controller: _ctrlForBlock(block),
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Hidden Spoiler Text', border: OutlineInputBorder()),
                onChanged: (v) => setState(() => _blocks[index] = block.copyWith(text: v)),
              ),
            ] else if (block.type == 'anime_card') ...[
              Text('Attached Anime: ${block.animeTitle ?? "Anime #${block.animeId}"}'),
            ] else if (block.type == 'rating_card') ...[
              TextFormField(
                initialValue: block.title ?? 'Scorecard',
                decoration: const InputDecoration(labelText: 'Scorecard Title', isDense: true),
                onChanged: (v) => replace(block.copyWith(title: v)),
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
        ActionChip(
          avatar: const Icon(Symbols.format_bold, size: 15),
          label: const Text('Bold'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _wrapSelection(index, '**', '**', 'bold text'),
        ),
        ActionChip(
          avatar: const Icon(Symbols.format_italic, size: 15),
          label: const Text('Italic'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _wrapSelection(index, '*', '*', 'italic text'),
        ),
        ActionChip(
          avatar: const Icon(Symbols.code, size: 15),
          label: const Text('Code'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _wrapSelection(index, '`', '`', 'code'),
        ),
        ActionChip(
          avatar: const Icon(Symbols.visibility_off, size: 15),
          label: const Text('Spoiler'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _wrapSelection(index, '||', '||', 'hidden spoiler'),
        ),
        ActionChip(
          avatar: const Icon(Symbols.link, size: 15),
          label: const Text('Link'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _wrapSelection(index, '[', '](https://example.com)', 'link label'),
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
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: CachedNetworkImage(
                      imageUrl: resolvedCover,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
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
    return ActionChip(
      avatar: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      onPressed: onTap,
    );
  }
}
