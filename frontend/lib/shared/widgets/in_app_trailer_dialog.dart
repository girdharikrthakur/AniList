import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/post_video_player.dart';
import 'package:anitrack/features/community/widgets/youtube_embed_player.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

/// Opens anime trailers right inside the app across Windows (WebView2),
/// Android/iOS (WebView), and Web (sandboxed YouTube iframe / HTML5 video),
/// offering an optional manual "Open Externally" button in the header.
Future<void> showInAppTrailerDialog(
  BuildContext context, {
  required String title,
  required String trailerUrl,
}) async {
  final cleanUrl = trailerUrl.trim();
  if (cleanUrl.isEmpty) {
    InAppNotification.warning(context, 'Trailer URL is unavailable.');
    return;
  }

  final ytId = extractYouTubeId(cleanUrl);
  final lowerPath =
      (Uri.tryParse(cleanUrl)?.path ?? cleanUrl).split('?').first.toLowerCase();
  final isDirectVideo = lowerPath.endsWith('.mp4') ||
      lowerPath.endsWith('.webm') ||
      lowerPath.endsWith('.mov');

  if (ytId == null && !isDirectVideo) {
    await safeLaunchExternalUrl(
      cleanUrl,
      context: context,
      failureMessage: 'Could not open trailer link.',
    );
    return;
  }

  await showAniDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.86),
    builder: (ctx) => _InAppTrailerDialog(
      title: title,
      trailerUrl: cleanUrl,
      youtubeVideoId: ytId,
      isDirectVideo: isDirectVideo,
    ),
  );
}

class _InAppTrailerDialog extends StatelessWidget {
  final String title;
  final String trailerUrl;
  final String? youtubeVideoId;
  final bool isDirectVideo;

  const _InAppTrailerDialog({
    required this.title,
    required this.trailerUrl,
    this.youtubeVideoId,
    this.isDirectVideo = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Dialog(
      key: const Key('in_app_trailer_dialog'),
      backgroundColor: const Color(0xFF0A0D14),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.08),
                border: Border(
                  bottom: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                ),
              ),
              child: Row(
                children: [
                  Icon(Symbols.smart_display, size: 20, color: cs.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '$title — Trailer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Open externally',
                    icon: const Icon(
                      Symbols.open_in_new,
                      size: 18,
                      color: Colors.white70,
                    ),
                    onPressed: () => safeLaunchExternalUrl(
                      trailerUrl,
                      context: context,
                      failureMessage: 'Could not open trailer link.',
                    ),
                  ),
                  IconButton(
                    key: const Key('in_app_trailer_close_btn'),
                    tooltip: 'Close trailer',
                    icon: const Icon(Symbols.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: youtubeVideoId != null
                  ? YouTubeEmbedPlayer(
                      videoId: youtubeVideoId!,
                      url: trailerUrl,
                      autoPlay: true,
                    )
                  : PostVideoPlayer(videoUrl: trailerUrl),
            ),
          ],
        ),
      ),
    );
  }
}
