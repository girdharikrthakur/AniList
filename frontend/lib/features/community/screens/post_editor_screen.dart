import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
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
  late String _postType;
  String _categoryTag = 'Discussion';
  PostStyleModel _style = const PostStyleModel();
  int? _linkedAnimeId;
  String? _linkedAnimeTitle;
  bool _isPinned = false;

  final List<ContentBlockModel> _blocks = [];
  bool _loadingExisting = false;
  Object? _loadExistingError;
  bool _saving = false;
  bool _mobilePreview = false;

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

  @override
  void initState() {
    super.initState();
    _postType = widget.initialPostType == 'news' ? 'news' : 'social';
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _titleCtrl.text = widget.initialTitle!;
    }
    if (widget.initialCategoryTag != null && _tags.contains(widget.initialCategoryTag)) {
      _categoryTag = widget.initialCategoryTag!;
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
      _blocks.add(ContentBlockModel(
        id: _newId(),
        type: 'paragraph',
        text: widget.initialBody ?? '',
      ));
    }
  }

  String _newId() => 'b_${DateTime.now().microsecondsSinceEpoch}_${_blocks.length}';

  final Map<String, TextEditingController> _blockTextCtrls = {};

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

  ({int words, int minutes}) _computeReadingStats() {
    final buf = StringBuffer(_titleCtrl.text);
    for (final b in _blocks) {
      if ((b.text ?? '').isNotEmpty) buf.write(' ${b.text}');
      if ((b.caption ?? '').isNotEmpty) buf.write(' ${b.caption}');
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
    for (final c in _blockTextCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickAndUploadImage() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null) return null;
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
  }

  Future<Map<String, dynamic>?> _pickAnimeFromCatalog() async {
    final dio = ref.read(dioProvider);
    final queryCtrl = TextEditingController();
    List<dynamic> results = [];
    String? searchError;
    bool searching = false;

    Future<void> runSearch(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      final q = queryCtrl.text.trim();
      if (q.isEmpty) return;
      setModalState(() {
        searching = true;
        searchError = null;
      });
      try {
        final res = await dio.get('/search/anime', queryParameters: {'q': q});
        if (!ctx.mounted) return;
        setModalState(() {
          results =
              (res.data as Map<String, dynamic>)['items'] as List<dynamic>? ??
                  [];
          searching = false;
        });
      } catch (e) {
        if (!ctx.mounted) return;
        setModalState(() {
          searchError = 'Failed to search catalog. Please try again.';
          searching = false;
        });
      }
    }

    return AniDialog.show<Map<String, dynamic>>(
      context: context,
      icon: Symbols.movie,
      title: 'Attach Anime from AniTrack',
      maxWidth: 460,
      child: StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: queryCtrl,
              decoration: InputDecoration(
                hintText: 'Search anime title...',
                suffixIcon: IconButton(
                  icon: searching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Symbols.search),
                  onPressed: searching ? null : () => runSearch(ctx, setModalState),
                ),
              ),
              onSubmitted: (_) => runSearch(ctx, setModalState),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 240,
              child: searchError != null
                  ? Center(
                      child: Text(
                        searchError!,
                        style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                      ),
                    )
                  : results.isEmpty
                      ? const Center(
                          child: Text('Type a title and press Enter to search.'),
                        )
                      : ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (_, idx) {
                            final item = results[idx] as Map<String, dynamic>;
                            final title = (item['title_english'] as String?)
                                        ?.isNotEmpty ==
                                    true
                                ? item['title_english'] as String
                                : item['title_romaji'] as String? ?? 'Untitled';
                            return ListTile(
                              title: Text(title,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                  '${item['format'] ?? ''} · Score ${item['avg_score'] ?? '—'}'),
                              onTap: () => Navigator.pop(ctx, {
                                'id': item['id'],
                                'title': title,
                                'cover': item['cover_image_large'],
                                'score': item['avg_score'],
                              }),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        AniButton.ghost(
          onPressed: () => Navigator.pop(context),
          label: 'Cancel',
        ),
      ],
    ).whenComplete(queryCtrl.dispose);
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
    if (picked == null) return;
    setState(() {
      _blocks.add(ContentBlockModel(
        id: _newId(),
        type: 'anime_card',
        animeId: picked['id'] as int?,
        animeTitle: picked['title'] as String?,
        animeCover: picked['cover'] as String?,
        animeScore: (picked['score'] as num?)?.toDouble(),
      ));
    });
  }

  Future<void> _submit({required String status}) async {
    final payload = <String, dynamic>{
      'post_type': _postType,
      'status': status,
      'title': _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
      'content_blocks': _blocks.map((b) => b.toJson()).toList(),
      'style': _style.toJson(),
      'cover_image_url': _coverCtrl.text.trim().isEmpty ? null : _coverCtrl.text.trim(),
      'category_tag': _categoryTag,
      'source_name': _sourceCtrl.text.trim().isEmpty ? null : _sourceCtrl.text.trim(),
      'linked_anime_id': _linkedAnimeId,
      'is_pinned': _isPinned,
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
        'Could not save post. Add a title or at least one text/media block.',
      );
      return;
    }

    if (status == 'published') {
      try {
        ref.read(analyticsServiceProvider).track(
          'post_publish',
          category: 'community',
          screen: '/post-editor',
          postId: saved.id,
          animeId: _linkedAnimeId,
          properties: {'post_type': _postType},
        );
      } catch (_) {}
    }

    AniToast.success(
      context,
      status == 'draft'
          ? 'Draft saved!'
          : (widget.editPostId != null ? 'Post updated!' : 'Post published!'),
    );
    context.pushReplacement(AppRoutes.postDetailRoute(saved.id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final isStaff = authState is Authenticated && authState.user.isAdmin;
    final width = MediaQuery.sizeOf(context).width;
    final isSplitDesktop = width >= 1080;

    if (_loadingExisting) {
      return ShimmerPostDetailPage(
        title: widget.editPostId != null ? 'Edit Rich Post' : 'Rich Post Studio',
      );
    }

    if (_loadExistingError != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Edit Rich Post'),
          leading: IconButton(
            icon: const Icon(Symbols.arrow_back),
            onPressed: () {
              if (Navigator.of(context).canPop()) {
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
            if (Navigator.of(context).canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.feed);
            }
          },
        ),
      );
    }

    final stats = _computeReadingStats();
    final hasUnsavedContent = !_saving &&
        (_titleCtrl.text.trim().isNotEmpty ||
            _blocks.any((b) => (b.text ?? '').trim().isNotEmpty || (b.url ?? '').trim().isNotEmpty));

    return PopScope(
      canPop: !hasUnsavedContent,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Discard unsaved draft?'),
            content: const Text('You have unsaved changes in this post. Leave without publishing?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep Editing'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );
        if (discard == true && context.mounted) {
          try {
            ref.read(analyticsServiceProvider).track(
              'post_discard',
              category: 'community',
              screen: '/post-editor',
              animeId: _linkedAnimeId,
              properties: {'post_type': _postType},
            );
          } catch (_) {}
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.editPostId != null ? 'Edit Rich Post' : 'Rich Post Studio',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${stats.words} words · ~${stats.minutes} min read',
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
            onPressed: _saving ? null : () => _submit(status: 'draft'),
            label: width < 520 ? 'Draft' : 'Save Draft',
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: AniButton.primary(
              size: AniButtonSize.small,
              isLoading: _saving,
              onPressed: _saving ? null : () => _submit(status: 'published'),
              icon: Symbols.publish,
              label: _saving
                  ? 'Saving'
                  : (widget.editPostId != null
                      ? (width < 520 ? 'Save' : 'Update Post')
                      : 'Publish'),
            ),
          ),
        ],
      ),
      body: isSplitDesktop
          ? Row(
              children: [
                Expanded(flex: 6, child: _buildComposerPane(theme, cs, isStaff)),
                const VerticalDivider(width: 1),
                Expanded(flex: 5, child: _buildPreviewPane(theme, cs)),
              ],
            )
          : (_mobilePreview ? _buildPreviewPane(theme, cs) : _buildComposerPane(theme, cs, isStaff)),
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
          Card(
            child: Padding(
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
                      if (isStaff)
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
                                color: _style.accent == a.$1 ? Colors.white : Colors.transparent,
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
                          if (picked != null) {
                            setState(() {
                              _linkedAnimeId = picked['id'] as int?;
                              _linkedAnimeTitle = picked['title'] as String?;
                            });
                          }
                        },
                        icon: Symbols.movie,
                        label: _linkedAnimeTitle ?? 'Tag Anime',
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
                        width: 220,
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
                          if (url != null) {
                            setState(() => _coverCtrl.text = url);
                          }
                        },
                        icon: Symbols.upload,
                        label: 'Upload Cover',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Add Block Toolbar
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accentColor.withValues(alpha: 0.25)),
            ),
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

    return Card(
      key: ValueKey(block.id),
      child: Padding(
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
                    child: TextFormField(
                      key: ValueKey('img_${block.id}_${block.url}'),
                      initialValue: block.url ?? '',
                      decoration: const InputDecoration(labelText: 'Image URL or Uploaded Path', isDense: true),
                      onChanged: (v) => replace(block.copyWith(url: v)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AniButton.tonal(
                    size: AniButtonSize.small,
                    onPressed: () async {
                      final url = await _pickAndUploadImage();
                      if (url != null) replace(block.copyWith(url: url));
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
                    width: 120,
                    child: DropdownButtonFormField<String>(
                      initialValue: block.aspectRatio,
                      decoration: const InputDecoration(labelText: 'Aspect', isDense: true),
                      items: const [
                        DropdownMenuItem(value: '16:9', child: Text('16:9')),
                        DropdownMenuItem(value: '4:3', child: Text('4:3')),
                        DropdownMenuItem(value: '1:1', child: Text('1:1')),
                        DropdownMenuItem(value: 'auto', child: Text('Original')),
                      ],
                      onChanged: (v) {
                        if (v != null) replace(block.copyWith(aspectRatio: v));
                      },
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
      color: cs.surfaceContainerLowest,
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
