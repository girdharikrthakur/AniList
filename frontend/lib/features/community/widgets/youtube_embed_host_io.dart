import 'dart:io';

import 'youtube_embed_host.dart';

Future<YouTubeVirtualEmbedHost?> prepareYouTubeEmbedHostImpl({
  required String videoId,
  int startSeconds = 0,
}) async {
  final html = buildYouTubeEmbedHtml(
    videoId: videoId,
    startSeconds: startSeconds,
  );
  if (html == null) return null;

  final dir = await Directory.systemTemp.createTemp('anitrack_yt_embed_');
  final file = File(
    '${dir.path}${Platform.pathSeparator}${YouTubeVirtualEmbedHost.embedFileName}',
  );
  await file.writeAsString(html, flush: true);

  return YouTubeVirtualEmbedHost(
    hostName: YouTubeVirtualEmbedHost.defaultHostName,
    folderPath: dir.path,
    onDispose: () async {
      try {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } catch (_) {}
    },
  );
}
