import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/community/models/community_models.dart';

class YouTubeEmbedPlayer extends StatefulWidget {
  final String videoId;
  final String? url;
  final String? caption;
  final int startSeconds;
  final bool compactCardPreview;

  const YouTubeEmbedPlayer({
    super.key,
    required this.videoId,
    this.url,
    this.caption,
    this.startSeconds = 0,
    this.compactCardPreview = false,
  });

  @override
  State<YouTubeEmbedPlayer> createState() => _YouTubeEmbedPlayerState();
}

class _YouTubeEmbedPlayerState extends State<YouTubeEmbedPlayer> {
  bool _playingInline = false;
  bool _loadingPlayer = false;
  WebviewController? _controller;

  static const Set<String> _allowedYouTubeHosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'youtu.be',
  };

  String get _safeVideoId => extractYouTubeId(widget.videoId) ?? '';

  String get _embedUrl =>
      'https://www.youtube-nocookie.com/embed/$_safeVideoId?autoplay=1&rel=0${widget.startSeconds > 0 ? '&start=${widget.startSeconds}' : ''}';

  String get _watchUrl {
    final candidate = widget.url?.trim();
    if (candidate != null && candidate.isNotEmpty) {
      final parsed = Uri.tryParse(candidate);
      if (parsed != null &&
          parsed.scheme.toLowerCase() == 'https' &&
          _allowedYouTubeHosts.contains(parsed.host.toLowerCase()) &&
          extractYouTubeId(candidate) != null) {
        return candidate;
      }
    }
    return 'https://www.youtube.com/watch?v=$_safeVideoId';
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _activatePlayer() async {
    if (_loadingPlayer || _playingInline) return;
    if (_safeVideoId.isEmpty) return;
    if (widget.compactCardPreview ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.windows) {
      await _openExternal();
      return;
    }

    setState(() {
      _loadingPlayer = true;
    });

    WebviewController? ctrl;
    try {
      ctrl = WebviewController();
      await ctrl.initialize();
      await ctrl.setBackgroundColor(Colors.black);
      await ctrl.loadUrl(_embedUrl);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _playingInline = true;
        _loadingPlayer = false;
      });
    } catch (_) {
      try {
        await ctrl?.dispose();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _loadingPlayer = false;
          _playingInline = false;
        });
      }
      await _openExternal();
    }
  }

  Future<void> _openExternal() async {
    if (_safeVideoId.isEmpty) return;
    await safeLaunchExternalUrl(
      _watchUrl,
      context: mounted ? context : null,
      failureMessage: 'Could not open YouTube link.',
      uriValidator: (uri) => _allowedYouTubeHosts.contains(uri.host.toLowerCase()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final cleanId = _safeVideoId.isNotEmpty ? _safeVideoId : widget.videoId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: Colors.black,
              child: _playingInline && _controller != null
                  ? Stack(
                      children: [
                        Webview(_controller!),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: _openExternal,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Symbols.open_in_new, size: 14, color: Colors.white),
                                    SizedBox(width: 4),
                                    Text(
                                      'YouTube',
                                      style: TextStyle(color: Colors.white, fontSize: 11),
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
                      onTap: widget.compactCardPreview ? null : _activatePlayer,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: 'https://img.youtube.com/vi/$cleanId/hqdefault.jpg',
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Container(
                              color: cs.surfaceContainerHighest,
                              child: const Icon(Symbols.smart_display, size: 42),
                            ),
                          ),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.15),
                                  Colors.black.withValues(alpha: 0.65),
                                ],
                              ),
                            ),
                          ),
                          Center(
                            child: _loadingPlayer
                                ? const CircularProgressIndicator(color: Colors.white)
                                : Container(
                                    width: 60,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF0000),
                                      borderRadius: BorderRadius.circular(12),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.45),
                                          blurRadius: 14,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Symbols.play_arrow,
                                      color: Colors.white,
                                      size: 28,
                                      fill: 1,
                                    ),
                                  ),
                          ),
                          Positioned(
                            left: 12,
                            bottom: 10,
                            right: 12,
                            child: Row(
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      widget.compactCardPreview
                                          ? 'YouTube Video Attached'
                                          : 'Tap to Play Embedded Video',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (!widget.compactCardPreview)
                                  IconButton(
                                    tooltip: 'Open in YouTube',
                                    onPressed: _openExternal,
                                    icon: const Icon(
                                      Symbols.open_in_new,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        if (widget.caption != null && widget.caption!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              widget.caption!,
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
