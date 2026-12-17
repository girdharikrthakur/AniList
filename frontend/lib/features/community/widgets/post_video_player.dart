import 'package:flutter/material.dart';

import 'post_video_player_stub.dart'
    if (dart.library.js_interop) 'post_video_player_web.dart'
    if (dart.library.io) 'post_video_player_io.dart' as impl;

/// Cross-platform video player widget for `.mp4`/`.webm` attachments in Community posts.
class PostVideoPlayer extends StatelessWidget {
  final String videoUrl;
  final String? posterUrl;
  final String? caption;
  final bool compactCardPreview;

  const PostVideoPlayer({
    super.key,
    required this.videoUrl,
    this.posterUrl,
    this.caption,
    this.compactCardPreview = false,
  });

  @override
  Widget build(BuildContext context) {
    return impl.buildPlatformPostVideoPlayer(
      context: context,
      videoUrl: videoUrl,
      posterUrl: posterUrl,
      caption: caption,
      compactCardPreview: compactCardPreview,
    );
  }
}
