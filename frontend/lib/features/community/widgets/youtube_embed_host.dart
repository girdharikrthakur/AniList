import 'youtube_embed_host_stub.dart'
    if (dart.library.io) 'youtube_embed_host_io.dart' as impl;

/// Validated YouTube video ID pattern (11 URL-safe base64 characters).
final RegExp _youtubeVideoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// Ephemeral local HTTPS virtual host directory holding `embed.html` for WebView2.
class YouTubeVirtualEmbedHost {
  static const String defaultHostName = 'anitrack.localhost';
  static const String embedFileName = 'embed.html';

  final String hostName;
  final String folderPath;
  final Future<void> Function() onDispose;

  const YouTubeVirtualEmbedHost({
    required this.hostName,
    required this.folderPath,
    required this.onDispose,
  });

  String get embedPageUrl => 'https://$hostName/$embedFileName';

  Future<void> dispose() => onDispose();
}

/// Builds a strictly sanitized HTML wrapper setting an HTTPS `Referer` / `Origin`
/// policy so YouTube's embedded player receives valid referrer context (avoiding Error 153).
String? buildYouTubeEmbedHtml({
  required String videoId,
  int startSeconds = 0,
}) {
  final cleanId = videoId.trim();
  if (!_youtubeVideoIdPattern.hasMatch(cleanId)) return null;
  final safeStart = startSeconds > 0 ? '&start=$startSeconds' : '';
  const originEncoded = 'https%3A%2F%2F${YouTubeVirtualEmbedHost.defaultHostName}';
  final src =
      'https://www.youtube.com/embed/$cleanId?autoplay=1&rel=0&playsinline=1&enablejsapi=1&origin=$originEncoded$safeStart';

  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <meta name="referrer" content="strict-origin-when-cross-origin" />
  <style>
    html, body {
      margin: 0;
      padding: 0;
      width: 100%;
      height: 100%;
      background-color: #000000;
      overflow: hidden;
    }
    iframe {
      border: 0;
      width: 100%;
      height: 100%;
      display: block;
    }
  </style>
</head>
<body>
  <iframe
    src="$src"
    title="YouTube video player"
    referrerpolicy="strict-origin-when-cross-origin"
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen"
    allowfullscreen>
  </iframe>
</body>
</html>
''';
}

Future<YouTubeVirtualEmbedHost?> prepareYouTubeEmbedHost({
  required String videoId,
  int startSeconds = 0,
}) =>
    impl.prepareYouTubeEmbedHostImpl(
      videoId: videoId,
      startSeconds: startSeconds,
    );
