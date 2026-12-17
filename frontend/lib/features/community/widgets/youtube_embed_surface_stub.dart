import 'package:flutter/material.dart';

bool isInlineYouTubeSupportedOnPlatformImpl() => false;

Widget buildPlatformYouTubeEmbedSurfaceImpl({
  Key? key,
  required String videoId,
  int startSeconds = 0,
  required ValueChanged<String> onError,
}) {
  return _UnsupportedYouTubeSurface(key: key, onError: onError);
}

class _UnsupportedYouTubeSurface extends StatefulWidget {
  final ValueChanged<String> onError;

  const _UnsupportedYouTubeSurface({super.key, required this.onError});

  @override
  State<_UnsupportedYouTubeSurface> createState() =>
      _UnsupportedYouTubeSurfaceState();
}

class _UnsupportedYouTubeSurfaceState
    extends State<_UnsupportedYouTubeSurface> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onError('Inline YouTube playback is not available on this platform.');
      }
    });
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
}
