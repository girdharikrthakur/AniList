import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';

class ChatAttachmentPickResult {
  final String? mediaUrl;
  final String? mediaType; // 'gif' | 'image'
  final LinkedAnimeSnippetModel? anime;

  const ChatAttachmentPickResult({
    this.mediaUrl,
    this.mediaType,
    this.anime,
  });
}

/// Shared modal dialog used in Watch Party Live Chat and Post Comments for
/// picking or uploading animated GIFs / images or embedding a rich Anime Card.
class ChatMediaAttachmentSheet {
  ChatMediaAttachmentSheet._();

  static Future<ChatAttachmentPickResult?> pickGifOrImage(
    BuildContext context,
    WidgetRef ref,
  ) async {
    return AniDialog.show<ChatAttachmentPickResult>(
      context: context,
      icon: Symbols.gif_box,
      title: 'Attach Animated GIF or Image',
      maxWidth: 520,
      child: _GifAndMediaPickerModal(parentRef: ref),
    );
  }

  static Future<LinkedAnimeSnippetModel?> pickAnimeSnippet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final picked = await AnimeCatalogPickerDialog.show(
      context,
      ref,
      title: 'Share Anime Card',
    );
    if (picked == null) return null;
    return LinkedAnimeSnippetModel.fromAnime(picked);
  }
}

class _GifAndMediaPickerModal extends StatefulWidget {
  final WidgetRef parentRef;

  const _GifAndMediaPickerModal({required this.parentRef});

  @override
  State<_GifAndMediaPickerModal> createState() => _GifAndMediaPickerModalState();
}

class _GifAndMediaPickerModalState extends State<_GifAndMediaPickerModal> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _urlCtrl = TextEditingController();
  Timer? _debounce;

  int _tabIndex = 0; // 0 = Search GIFs, 1 = Upload / URL
  bool _loadingLib = true;
  bool _uploading = false;
  List<Map<String, dynamic>> _libItems = const [];

  bool _gifConfigured = true;
  bool _loadingGifs = true;
  bool _loadingMoreGifs = false;
  bool _gifHasNext = false;
  int _gifPage = 1;
  int _gifRequestEpoch = 0;
  String _gifProvider = 'klipy';
  String? _gifMessage;
  final List<GifSearchItemModel> _gifItems = [];

  CommunityActionsNotifier get _actions =>
      widget.parentRef.read(communityActionsProvider.notifier);

  @override
  void initState() {
    super.initState();
    _loadLibrary();
    _fetchGifs(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLibrary() async {
    final items = await _actions.fetchMediaLibrary(kind: 'images');
    if (!mounted) return;
    setState(() {
      _libItems = items;
      _loadingLib = false;
    });
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) _fetchGifs(reset: true);
    });
  }

  Future<void> _fetchGifs({required bool reset}) async {
    final epoch = reset ? ++_gifRequestEpoch : _gifRequestEpoch;
    final nextPage = reset ? 1 : _gifPage + 1;
    setState(() {
      if (reset) {
        _loadingGifs = true;
        _loadingMoreGifs = false;
        _gifMessage = null;
        _gifPage = 1;
      } else {
        _loadingMoreGifs = true;
      }
    });

    final res = await _actions.searchGifs(
      query: _searchCtrl.text.trim(),
      page: nextPage,
      limit: 24,
    );
    if (!mounted || epoch != _gifRequestEpoch) return;

    setState(() {
      _gifConfigured = res.configured;
      _gifProvider = res.provider;
      _gifPage = res.page;
      _gifHasNext = res.hasNext;
      _gifMessage = res.message;
      if (reset) {
        _gifItems
          ..clear()
          ..addAll(res.items);
      } else {
        final seen = _gifItems.map((g) => g.id).toSet();
        for (final g in res.items) {
          if (seen.add(g.id)) _gifItems.add(g);
        }
      }
      _loadingGifs = false;
      _loadingMoreGifs = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 2-Tab Switcher
        Container(
          padding: const EdgeInsets.all(4),
          decoration: AppSurfaces.panelDecoration(context, radius: 12),
          child: Row(
            children: [
              Expanded(
                child: _buildTabButton(
                  key: const Key('gif_picker_tab_search'),
                  label: 'Search GIFs',
                  icon: Symbols.search,
                  selected: _tabIndex == 0,
                  onTap: () => setState(() => _tabIndex = 0),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildTabButton(
                  key: const Key('gif_picker_tab_upload'),
                  label: 'Upload / URL',
                  icon: Symbols.upload,
                  selected: _tabIndex == 1,
                  onTap: () => setState(() => _tabIndex = 1),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_tabIndex == 0) _buildSearchTab(theme, cs) else _buildUploadTab(theme, cs),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AniButton.ghost(
              label: 'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
            if (_tabIndex == 1) ...[
              const SizedBox(width: 8),
              AniButton.primary(
                label: 'Attach URL',
                onPressed: () {
                  final valid = resolveCommunityMediaUrl(_urlCtrl.text.trim());
                  if (valid == null) {
                    InAppNotification.error(
                      context,
                      'Enter a valid https:// GIF or image URL.',
                    );
                    return;
                  }
                  final isGif = (Uri.tryParse(valid)?.path ?? valid)
                      .toLowerCase()
                      .split('?')
                      .first
                      .endsWith('.gif');
                  Navigator.of(context).pop(
                    ChatAttachmentPickResult(
                      mediaUrl: valid,
                      mediaType: isGif ? 'gif' : 'image',
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildTabButton({
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.primary.withValues(alpha: 0.16) : Colors.transparent,
      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
      child: InkWell(
        key: key,
        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? cs.primary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchTab(ThemeData theme, ColorScheme cs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AniTextField(
          key: const Key('gif_picker_search_input'),
          controller: _searchCtrl,
          hintText: 'Search trending anime GIFs...',
          prefixIcon: Symbols.search,
          onChanged: _onSearchChanged,
        ),
        const SizedBox(height: 10),
        if (_loadingGifs)
          const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (!_gifConfigured)
          Container(
            key: const Key('gif_picker_unconfigured_banner'),
            padding: const EdgeInsets.all(14),
            decoration: AppSurfaces.panelDecoration(context, radius: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.key, size: 28, color: cs.primary),
                const SizedBox(height: 8),
                Text(
                  'GIF Search Not Configured',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  _gifMessage ??
                      'Add a KLIPY or GIPHY API key in Admin Web Settings to enable live GIF search. You can still upload or paste a GIF URL right now.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                AniButton.tonal(
                  size: AniButtonSize.small,
                  icon: Symbols.upload,
                  label: 'Switch to Upload / URL',
                  onPressed: () => setState(() => _tabIndex = 1),
                ),
              ],
            ),
          )
        else if (_gifItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(
              children: [
                Text(
                  _gifMessage ?? 'No GIFs matched your search.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                AniButton.tonal(
                  size: AniButtonSize.small,
                  icon: Symbols.refresh,
                  label: 'Retry',
                  onPressed: () => _fetchGifs(reset: true),
                ),
              ],
            ),
          )
        else ...[
          SizedBox(
            height: 250,
            child: GridView.builder(
              key: const Key('gif_picker_results_grid'),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.15,
              ),
              itemCount: _gifItems.length,
              itemBuilder: (gridCtx, i) {
                final item = _gifItems[i];
                return InkWell(
                  key: ValueKey<String>('gif_item_${item.id}'),
                  borderRadius:
                      AniSurfaceStyle.mediaBorderRadiusOf(gridCtx, compact: true),
                  onTap: () => Navigator.of(context).pop(
                    ChatAttachmentPickResult(
                      mediaUrl: item.url,
                      mediaType: 'gif',
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius:
                        AniSurfaceStyle.mediaBorderRadiusOf(gridCtx, compact: true),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AniNetworkImage(
                          imageUrl: item.previewUrl,
                          fit: BoxFit.cover,
                          showRetryOnError: false,
                        ),
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'GIF',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Powered by ${_gifProvider.toUpperCase()}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontSize: 10.5,
                ),
              ),
              if (_gifHasNext)
                AniButton.tonal(
                  size: AniButtonSize.small,
                  isLoading: _loadingMoreGifs,
                  label: 'Load More',
                  onPressed: _loadingMoreGifs ? null : () => _fetchGifs(reset: false),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildUploadTab(ThemeData theme, ColorScheme cs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AniButton.tonal(
          isFullWidth: true,
          isLoading: _uploading,
          icon: Symbols.upload,
          label: 'Upload GIF / Image from Device',
          onPressed: _uploading
              ? null
              : () async {
                  try {
                    final picked = await FilePicker.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['gif', 'png', 'jpg', 'jpeg', 'webp'],
                      withData: true,
                    );
                    final file = picked?.files.first;
                    final bytes = file?.bytes;
                    if (file == null || bytes == null) return;
                    setState(() => _uploading = true);
                    final uploaded = await _actions.uploadImage(bytes, file.name);
                    if (!mounted) return;
                    setState(() => _uploading = false);
                    if (uploaded != null) {
                      final isGif = file.name.toLowerCase().endsWith('.gif') ||
                          uploaded.toLowerCase().split('?').first.endsWith('.gif');
                      Navigator.of(context).pop(
                        ChatAttachmentPickResult(
                          mediaUrl: uploaded,
                          mediaType: isGif ? 'gif' : 'image',
                        ),
                      );
                    } else {
                      InAppNotification.error(
                        context,
                        _actions.lastErrorMessage ?? 'Upload failed (max 10 MB).',
                      );
                    }
                  } catch (_) {
                    if (mounted) {
                      setState(() => _uploading = false);
                      InAppNotification.error(context, 'Unable to read selected GIF/image.');
                    }
                  }
                },
        ),
        const SizedBox(height: 10),
        AniTextField(
          controller: _urlCtrl,
          hintText: 'Or paste direct .gif / .webp / .png URL...',
          prefixIcon: Symbols.link,
        ),
        const SizedBox(height: 12),
        Text(
          'Recent Uploads & GIFs',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        if (_loadingLib)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_libItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No previous uploads yet. Upload a GIF above to save it here.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          )
        else
          SizedBox(
            height: 164,
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.2,
              ),
              itemCount: _libItems.length.clamp(0, 12),
              itemBuilder: (gridCtx, i) {
                final item = _libItems[i];
                final rawUrl = (item['url'] ?? '').toString();
                final resolved = resolveCommunityMediaUrl(rawUrl) ?? rawUrl;
                final isGif =
                    resolved.toLowerCase().split('?').first.endsWith('.gif');
                return InkWell(
                  borderRadius:
                      AniSurfaceStyle.mediaBorderRadiusOf(gridCtx, compact: true),
                  onTap: () => Navigator.of(context).pop(
                    ChatAttachmentPickResult(
                      mediaUrl: rawUrl,
                      mediaType: isGif ? 'gif' : 'image',
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius:
                        AniSurfaceStyle.mediaBorderRadiusOf(gridCtx, compact: true),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AniNetworkImage(
                          imageUrl: resolved,
                          fit: BoxFit.cover,
                          showRetryOnError: false,
                        ),
                        if (isGif)
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'GIF',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Compact staged attachment bar displayed above Chat / Comment input before sending.
class ChatPendingAttachmentPreview extends StatelessWidget {
  final String? mediaUrl;
  final String? mediaType;
  final LinkedAnimeSnippetModel? anime;
  final VoidCallback? onClearMedia;
  final VoidCallback? onClearAnime;

  const ChatPendingAttachmentPreview({
    super.key,
    this.mediaUrl,
    this.mediaType,
    this.anime,
    this.onClearMedia,
    this.onClearAnime,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final resolvedMedia = resolveCommunityMediaUrl(mediaUrl);
    if (resolvedMedia == null && anime == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.25)),
      ),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (resolvedMedia != null)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                  child: SizedBox(
                    width: 68,
                    height: 52,
                    child: AniNetworkImage(
                      imageUrl: resolvedMedia,
                      fit: BoxFit.cover,
                      showRetryOnError: false,
                    ),
                  ),
                ),
                if (mediaType == 'gif')
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: const Text(
                        'GIF',
                        style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                if (onClearMedia != null)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: InkWell(
                      onTap: onClearMedia,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                        child: const Icon(Symbols.close, size: 12, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          if (anime != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: AppSurfaces.panelDecoration(
                context,
                borderColor: cs.primary.withValues(alpha: 0.3),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Symbols.movie, size: 14, color: cs.primary),
                  const SizedBox(width: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      anime!.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  if (onClearAnime != null) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: onClearAnime,
                      child: Icon(Symbols.close, size: 14, color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
