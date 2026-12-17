import 'package:flutter/material.dart';
import 'youtube_embed_surface_stub.dart'
    if (dart.library.js_interop) 'youtube_embed_surface_web.dart'
    if (dart.library.io) 'youtube_embed_surface_io.dart' as impl;

/// Builds the platform-native inline YouTube playback surface:
/// - Web: sandboxed `<iframe>` via `HtmlElementView` (`youtube-nocookie.com`)
/// - Windows: `webview_windows` (WebView2) with HTTPS virtual host referrer
/// - Android / iOS: `webview_flutter` loading the sanitized HTTPS embed wrapper
Widget buildPlatformYouTubeEmbedSurface({
  Key? key,
  required String videoId,
  int startSeconds = 0,
  required ValueChanged<String> onError,
}) {
  return impl.buildPlatformYouTubeEmbedSurfaceImpl(
    key: key,
    videoId: videoId,
    startSeconds: startSeconds,
    onError: onError,
  );
}

bool isInlineYouTubeSupportedOnPlatform() =>
    impl.isInlineYouTubeSupportedOnPlatformImpl();
