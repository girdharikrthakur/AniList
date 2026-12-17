import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

Widget buildPlatformPostVideoPlayer({
  required BuildContext context,
  required String videoUrl,
  String? posterUrl,
  String? caption,
  bool compactCardPreview = false,
}) {
  final resolved = resolveCommunityMediaUrl(videoUrl);
  if (resolved == null) return const SizedBox.shrink();
  return _IoPostVideoPlayer(
    videoUrl: resolved,
    posterUrl: resolveCommunityMediaUrl(posterUrl),
    caption: caption,
    compactCardPreview: compactCardPreview,
  );
}

class _IoPostVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final String? posterUrl;
  final String? caption;
  final bool compactCardPreview;

  const _IoPostVideoPlayer({
    required this.videoUrl,
    this.posterUrl,
    this.caption,
    this.compactCardPreview = false,
  });

  @override
  State<_IoPostVideoPlayer> createState() => _IoPostVideoPlayerState();
}

class _IoPostVideoPlayerState extends State<_IoPostVideoPlayer> {
  static const HtmlEscape _htmlEsc = HtmlEscape(HtmlEscapeMode.attribute);
  late final String _hostName =
      'post-video-${identityHashCode(this)}-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}.localhost';

  static String? _sanitizeHttpMediaUrl(String? raw) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    return uri.toString();
  }

  bool _playingInline = false;
  bool _loading = false;
  WebviewController? _ctrl;
  Directory? _tempDir;

  @override
  void dispose() {
    final ctrl = _ctrl;
    final dir = _tempDir;
    _ctrl = null;
    _tempDir = null;
    if (ctrl != null) {
      ctrl
          .removeVirtualHostNameMapping(_hostName)
          .catchError((_) {})
          .whenComplete(() async {
        await ctrl.dispose();
        await _cleanupDir(dir);
      });
    } else {
      _cleanupDir(dir);
    }
    super.dispose();
  }

  Future<void> _cleanupDir(Directory? dir) async {
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  String _buildVideoHtml(String safeUrl, String? safePoster) {
    final escapedUrl = _htmlEsc.convert(safeUrl);
    final posterAttr =
        safePoster != null && safePoster.isNotEmpty ? ' poster="${_htmlEsc.convert(safePoster)}"' : '';
    return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #090D16; overflow: hidden; }
    video { width: 100%; height: 100%; object-fit: contain; display: block; }
  </style>
</head>
<body>
  <video src="$escapedUrl"$posterAttr controls autoplay playsinline preload="metadata"></video>
</body>
</html>
''';
  }

  Future<void> _activate() async {
    if (_loading || _playingInline) return;
    if (widget.compactCardPreview || defaultTargetPlatform != TargetPlatform.windows) {
      await _openExternal();
      return;
    }

    setState(() => _loading = true);
    final safeVideoUrl = _sanitizeHttpMediaUrl(widget.videoUrl);
    if (safeVideoUrl == null) {
      setState(() => _loading = false);
      return;
    }
    final safePosterUrl = _sanitizeHttpMediaUrl(widget.posterUrl);
    WebviewController? ctrl;
    Directory? dir;
    try {
      dir = await Directory.systemTemp.createTemp('anitrack_post_video_');
      final file = File('${dir.path}${Platform.pathSeparator}video.html');
      await file.writeAsString(_buildVideoHtml(safeVideoUrl, safePosterUrl), flush: true);

      ctrl = WebviewController();
      await ctrl.initialize();
      await ctrl.setBackgroundColor(const Color(0xFF090D16));
      await ctrl.addVirtualHostNameMapping(
        _hostName,
        dir.path,
        WebviewHostResourceAccessKind.denyCors,
      );
      await ctrl.loadUrl('https://$_hostName/video.html');
      if (!mounted) {
        await ctrl.removeVirtualHostNameMapping(_hostName).catchError((_) {});
        await ctrl.dispose();
        await _cleanupDir(dir);
        return;
      }
      setState(() {
        _ctrl = ctrl;
        _tempDir = dir;
        _playingInline = true;
        _loading = false;
      });
    } catch (_) {
      await ctrl?.dispose().catchError((_) {});
      await _cleanupDir(dir);
      if (mounted) {
        setState(() {
          _loading = false;
          _playingInline = false;
        });
      }
      await _openExternal();
    }
  }

  Future<void> _openExternal() async {
    await safeLaunchExternalUrl(
      widget.videoUrl,
      context: mounted ? context : null,
      failureMessage: 'Could not open video clip.',
      uriValidator: (u) => (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty,
    );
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
            child: Container(
              color: const Color(0xFF090D16),
              child: _playingInline && _ctrl != null
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Webview(_ctrl!),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                            child: InkWell(
                              borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                              onTap: _openExternal,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Symbols.open_in_new, size: 13, color: Colors.white),
                                    SizedBox(width: 4),
                                    Text(
                                      'Open',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : InkWell(
                      onTap: _activate,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (widget.posterUrl != null)
                            AniNetworkImage(
                              imageUrl: widget.posterUrl!,
                              fit: BoxFit.cover,
                              showRetryOnError: false,
                              errorWidget: const ColoredBox(color: Color(0xFF090D16)),
                            )
                          else
                            const ColoredBox(color: Color(0xFF090D16)),
                          Container(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                colors: [
                                  Colors.black.withValues(alpha: 0.15),
                                  Colors.black.withValues(alpha: 0.62),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            top: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Symbols.videocam, size: 12, color: Colors.white),
                                  SizedBox(width: 4),
                                  Text(
                                    'VIDEO CLIP',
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
                          Center(
                            child: _loading
                                ? const CircularProgressIndicator(color: Colors.white)
                                : Container(
                                    width: 60,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      color: cs.primary.withValues(alpha: 0.92),
                                      shape: BoxShape.circle,
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black38,
                                          blurRadius: 10,
                                          offset: Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Symbols.play_arrow,
                                      size: 36,
                                      color: Colors.white,
                                      fill: 1,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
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
