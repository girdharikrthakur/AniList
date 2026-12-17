import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'package:anitrack/features/community/models/community_models.dart';

bool isInlineYouTubeSupportedOnPlatformImpl() => true;

Widget buildPlatformYouTubeEmbedSurfaceImpl({
  Key? key,
  required String videoId,
  int startSeconds = 0,
  required ValueChanged<String> onError,
}) {
  return _WebYouTubeIframeView(
    key: key,
    videoId: videoId,
    startSeconds: startSeconds,
    onError: onError,
  );
}

class _WebYouTubeIframeView extends StatefulWidget {
  final String videoId;
  final int startSeconds;
  final ValueChanged<String> onError;

  const _WebYouTubeIframeView({
    super.key,
    required this.videoId,
    this.startSeconds = 0,
    required this.onError,
  });

  @override
  State<_WebYouTubeIframeView> createState() => _WebYouTubeIframeViewState();
}

class _WebYouTubeIframeViewState extends State<_WebYouTubeIframeView> {
  static int _counter = 0;
  late final String _viewType;
  bool _valid = false;

  @override
  void initState() {
    super.initState();
    final safeId = extractYouTubeId(widget.videoId);
    if (safeId == null || safeId.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onError('Invalid YouTube video ID.');
      });
      return;
    }

    _valid = true;
    _counter++;
    _viewType = 'anitrack-yt-iframe-$_counter-$safeId';
    final safeStart = widget.startSeconds > 0 ? '&start=${widget.startSeconds}' : '';
    final embedSrc =
        'https://www.youtube-nocookie.com/embed/$safeId?autoplay=1&rel=0&playsinline=1&modestbranding=1$safeStart';

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final iframe =
          web.document.createElement('iframe') as web.HTMLIFrameElement;
      iframe.src = embedSrc;
      iframe.title = 'YouTube video player';
      iframe.allow =
          'accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen';
      iframe.allowFullscreen = true;
      iframe.setAttribute('referrerpolicy', 'strict-origin-when-cross-origin');
      iframe.style
        ..border = '0'
        ..width = '100%'
        ..height = '100%'
        ..display = 'block'
        ..backgroundColor = '#000000';
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_valid) {
      return const ColoredBox(color: Colors.black);
    }
    return HtmlElementView(viewType: _viewType);
  }
}
