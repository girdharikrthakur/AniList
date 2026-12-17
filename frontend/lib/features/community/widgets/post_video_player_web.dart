import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:web/web.dart' as web;
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

Widget buildPlatformPostVideoPlayer({
  required BuildContext context,
  required String videoUrl,
  String? posterUrl,
  String? caption,
  bool compactCardPreview = false,
}) {
  final resolved = resolveCommunityMediaUrl(videoUrl);
  if (resolved == null) return const SizedBox.shrink();
  return _WebVideoPlayer(
    videoUrl: resolved,
    posterUrl: resolveCommunityMediaUrl(posterUrl),
    caption: caption,
    compactCardPreview: compactCardPreview,
  );
}

class _WebVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final String? posterUrl;
  final String? caption;
  final bool compactCardPreview;

  const _WebVideoPlayer({
    required this.videoUrl,
    this.posterUrl,
    this.caption,
    this.compactCardPreview = false,
  });

  @override
  State<_WebVideoPlayer> createState() => _WebVideoPlayerState();
}

class _WebVideoPlayerState extends State<_WebVideoPlayer> {
  static int _viewCounter = 0;
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewCounter++;
    _viewType = 'anitrack-post-video-$_viewCounter-${widget.videoUrl.hashCode}';
    final url = widget.videoUrl;
    final poster = widget.posterUrl;
    final muted = widget.compactCardPreview;

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final el = web.document.createElement('video') as web.HTMLVideoElement;
      el.src = url;
      if (poster != null && poster.isNotEmpty) {
        el.poster = poster;
      }
      el.controls = true;
      el.playsInline = true;
      el.muted = muted;
      el.preload = 'metadata';
      el.style
        ..width = '100%'
        ..height = '100%'
        ..objectFit = 'contain'
        ..backgroundColor = '#090D16'
        ..display = 'block';
      return el;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF090D16)),
                HtmlElementView(viewType: _viewType),
                Positioned(
                  left: 10,
                  top: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.videocam, size: 12, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'VIDEO',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.caption != null && widget.caption!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            widget.caption!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}
