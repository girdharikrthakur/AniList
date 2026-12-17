import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/post_video_player.dart';
import 'package:anitrack/features/community/widgets/spoiler_media_shield.dart';
import 'package:anitrack/features/community/widgets/youtube_embed_player.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Opens a full-screen swipeable media lightbox for images and animated GIFs.
Future<void> showPostMediaLightbox(
  BuildContext context, {
  required List<PostMediaSlide> slides,
  int initialIndex = 0,
}) async {
  final imageSlides = slides.where((s) => s.kind == 'image' || s.kind == 'gif').toList();
  if (imageSlides.isEmpty) return;
  final startSlide = slides[initialIndex.clamp(0, slides.length - 1)];
  final resolvedInitial = imageSlides.indexOf(startSlide).clamp(0, imageSlides.length - 1);

  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    builder: (ctx) => _PostMediaLightboxDialog(
      slides: imageSlides,
      initialIndex: resolvedInitial,
    ),
  );
}

class _PostMediaLightboxDialog extends StatefulWidget {
  final List<PostMediaSlide> slides;
  final int initialIndex;

  const _PostMediaLightboxDialog({
    required this.slides,
    required this.initialIndex,
  });

  @override
  State<_PostMediaLightboxDialog> createState() => _PostMediaLightboxDialogState();
}

class _PostMediaLightboxDialogState extends State<_PostMediaLightboxDialog> {
  late final PageController _pageCtrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageCtrl = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _jumpTo(int next) {
    if (next < 0 || next >= widget.slides.length) return;
    _pageCtrl.animateToPage(
      next,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final slide = widget.slides[_index];
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: double.infinity,
            height: double.infinity,
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: widget.slides.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => InteractiveViewer(
                minScale: 0.85,
                maxScale: 4.0,
                child: Center(
                  child: ClipRRect(
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                    child: AniNetworkImage(
                      imageUrl: widget.slides[i].url,
                      fit: BoxFit.contain,
                      showRetryOnError: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.slides.length > 1) ...[
            Positioned(
              left: 16,
              top: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_index + 1} / ${widget.slides.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (_index > 0)
              Positioned(
                left: 12,
                child: IconButton.filled(
                  tooltip: 'Previous slide',
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => _jumpTo(_index - 1),
                  icon: const Icon(Symbols.chevron_left, color: Colors.white),
                ),
              ),
            if (_index < widget.slides.length - 1)
              Positioned(
                right: 12,
                child: IconButton.filled(
                  tooltip: 'Next slide',
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => _jumpTo(_index + 1),
                  icon: const Icon(Symbols.chevron_right, color: Colors.white),
                ),
              ),
          ],
          if ((slide.caption ?? '').trim().isNotEmpty)
            Positioned(
              bottom: 18,
              left: 24,
              right: 24,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.74),
                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                  ),
                  child: Text(
                    slide.caption!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 12,
            right: 12,
            child: IconButton.filled(
              tooltip: 'Close viewer',
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Symbols.close, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// Instagram-style interactive mixed-media carousel (`image`, animated `gif`, `video`, `youtube`)
/// supporting up to 10 slides, `1 / N` badge, dot strip, desktop arrows, and Episode Spoiler Shield.
class PostMediaCarousel extends StatefulWidget {
  final List<PostMediaSlide> slides;
  final Color? accentColor;
  final bool spoilerShield;
  final String? spoilerLabel;
  final bool compactCardPreview;
  final void Function(int index)? onRemove;
  final void Function(int from, int to)? onMove;
  final void Function(int index)? onEditCaption;
  final VoidCallback? onTapOverride;

  const PostMediaCarousel({
    super.key,
    required this.slides,
    this.accentColor,
    this.spoilerShield = false,
    this.spoilerLabel,
    this.compactCardPreview = false,
    this.onRemove,
    this.onMove,
    this.onEditCaption,
    this.onTapOverride,
  });

  @override
  State<PostMediaCarousel> createState() => _PostMediaCarouselState();
}

class _PostMediaCarouselState extends State<PostMediaCarousel> {
  final PageController _pageCtrl = PageController();
  int _index = 0;
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant PostMediaCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.slides.length && widget.slides.isNotEmpty) {
      _index = widget.slides.length - 1;
      if (_pageCtrl.hasClients) {
        _pageCtrl.jumpToPage(_index);
      }
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goTo(int next) {
    if (next < 0 || next >= widget.slides.length) return;
    setState(() => _index = next);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildSlideBody(BuildContext context, PostMediaSlide slide, int slideIndex) {
    final cs = Theme.of(context).colorScheme;
    if (slide.kind == 'video') {
      return Center(
        child: PostVideoPlayer(
          videoUrl: slide.url,
          posterUrl: slide.posterUrl,
          compactCardPreview: widget.compactCardPreview,
        ),
      );
    }
    if (slide.kind == 'youtube') {
      final vid = slide.videoId ?? extractYouTubeId(slide.url);
      if (vid != null) {
        return Center(
          child: YouTubeEmbedPlayer(
            videoId: vid,
            url: slide.url,
            compactCardPreview: widget.compactCardPreview,
          ),
        );
      }
    }
    return InkWell(
      onTap: widget.onTapOverride ??
          () => showPostMediaLightbox(
                context,
                slides: widget.slides,
                initialIndex: slideIndex,
              ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AniNetworkImage(
            imageUrl: slide.url,
            fit: BoxFit.cover,
            showRetryOnError: false,
            errorWidget: Container(
              color: cs.surfaceContainerHighest,
              alignment: Alignment.center,
              child: Icon(Symbols.broken_image, color: cs.onSurfaceVariant),
            ),
          ),
          if (slide.kind == 'gif')
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                ),
                child: const Text(
                  'GIF',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          if ((slide.altText ?? '').trim().isNotEmpty)
            Positioned(
              left: 10,
              bottom: 10,
              child: Tooltip(
                message: slide.altText!,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.74),
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  ),
                  child: const Text(
                    'ALT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slides.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final accent = widget.accentColor ?? cs.primary;
    final safeIdx = _index.clamp(0, widget.slides.length - 1);
    final current = widget.slides[safeIdx];

    Widget viewer = AspectRatio(
      aspectRatio: widget.slides.length == 1 && (current.kind == 'video' || current.kind == 'youtube')
          ? 16 / 9
          : 16 / 10,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.slides.length == 1)
            _buildSlideBody(context, widget.slides.first, 0)
          else
            PageView.builder(
              controller: _pageCtrl,
              itemCount: widget.slides.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (ctx, i) => _buildSlideBody(ctx, widget.slides[i], i),
            ),
          if (widget.slides.length > 1) ...[
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                key: const Key('carousel_counter_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${safeIdx + 1} / ${widget.slides.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (safeIdx > 0)
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: _hovered ? 1.0 : 0.82,
                    duration: const Duration(milliseconds: 160),
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.58),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: const Key('carousel_prev_button'),
                        customBorder: const CircleBorder(),
                        onTap: () => _goTo(safeIdx - 1),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Symbols.chevron_left, size: 22, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (safeIdx < widget.slides.length - 1)
              Positioned(
                right: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: _hovered ? 1.0 : 0.82,
                    duration: const Duration(milliseconds: 160),
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.58),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: const Key('carousel_next_button'),
                        customBorder: const CircleBorder(),
                        onTap: () => _goTo(safeIdx + 1),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Symbols.chevron_right, size: 22, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
          if (widget.onRemove != null || widget.onMove != null || widget.onEditCaption != null)
            Positioned(
              left: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onMove != null && safeIdx > 0)
                      _MiniCarouselOverlayAction(
                        icon: Symbols.arrow_back,
                        tooltip: 'Move slide left',
                        onTap: () => widget.onMove!(safeIdx, safeIdx - 1),
                      ),
                    if (widget.onMove != null && safeIdx < widget.slides.length - 1)
                      _MiniCarouselOverlayAction(
                        icon: Symbols.arrow_forward,
                        tooltip: 'Move slide right',
                        onTap: () => widget.onMove!(safeIdx, safeIdx + 1),
                      ),
                    if (widget.onEditCaption != null)
                      _MiniCarouselOverlayAction(
                        icon: Symbols.subtitles,
                        tooltip: 'Edit caption & alt text',
                        onTap: () => widget.onEditCaption!(safeIdx),
                      ),
                    if (widget.onRemove != null)
                      _MiniCarouselOverlayAction(
                        icon: Symbols.delete_outline,
                        tooltip: 'Remove slide',
                        onTap: () => widget.onRemove!(safeIdx),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.spoilerShield) {
      viewer = SpoilerMediaShield(
        enabled: widget.spoilerShield,
        label: widget.spoilerLabel,
        accentColor: accent,
        child: viewer,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460),
            child: ClipRRect(
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: viewer,
              ),
            ),
          ),
        ),
        if (widget.slides.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.slides.length, (i) {
              final active = i == safeIdx;
              return GestureDetector(
                onTap: () => _goTo(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? accent : cs.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              );
            }),
          ),
        ],
        if ((current.caption ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            current.caption!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
          ),
        ],
      ],
    );
  }
}

class _MiniCarouselOverlayAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _MiniCarouselOverlayAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 15, color: Colors.white),
        ),
      ),
    );
  }
}
