import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/youtube_embed_surface.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

class YouTubeEmbedPlayer extends StatefulWidget {
  final String videoId;
  final String? url;
  final String? caption;
  final int startSeconds;
  final bool compactCardPreview;
  final bool autoPlay;

  const YouTubeEmbedPlayer({
    super.key,
    required this.videoId,
    this.url,
    this.caption,
    this.startSeconds = 0,
    this.compactCardPreview = false,
    this.autoPlay = false,
  });

  @override
  State<YouTubeEmbedPlayer> createState() => _YouTubeEmbedPlayerState();
}

class _YouTubeEmbedPlayerState extends State<YouTubeEmbedPlayer> {
  late bool _playingInline;
  String? _errorMessage;
  int _attempt = 0;

  static const Set<String> _allowedYouTubeHosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'youtu.be',
  };

  @override
  void initState() {
    super.initState();
    _playingInline =
        widget.autoPlay && !widget.compactCardPreview && _safeVideoId.isNotEmpty;
  }

  String get _safeVideoId => extractYouTubeId(widget.videoId) ?? '';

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

  void _activatePlayer() {
    if (widget.compactCardPreview || _safeVideoId.isEmpty) return;
    setState(() {
      _errorMessage = null;
      _attempt++;
      _playingInline = true;
    });
  }

  void _handleEmbedError(String message) {
    if (!mounted) return;
    setState(() {
      _playingInline = false;
      _errorMessage = message;
    });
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
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: Colors.black,
              child: _playingInline && _safeVideoId.isNotEmpty
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        buildPlatformYouTubeEmbedSurface(
                          key: ValueKey('yt_surface_${_safeVideoId}_$_attempt'),
                          videoId: _safeVideoId,
                          startSeconds: widget.startSeconds,
                          onError: _handleEmbedError,
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                              context,
                              compact: true,
                            ),
                            child: InkWell(
                              borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                                context,
                                compact: true,
                              ),
                              onTap: _openExternal,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Symbols.open_in_new,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'YouTube',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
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
                  : _errorMessage != null
                      ? _buildInlineError(context, cs)
                      : _buildThumbnailPreview(context, cs, cleanId),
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

  Widget _buildInlineError(BuildContext context, ColorScheme cs) {
    return Container(
      color: const Color(0xFF0E121B),
      padding: const EdgeInsets.all(16),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Symbols.smart_display, size: 34, color: Colors.white70),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? 'Unable to play video inline.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                onPressed: _activatePlayer,
                icon: const Icon(Symbols.refresh, size: 16),
                label: const Text('Retry'),
              ),
              FilledButton.icon(
                onPressed: _openExternal,
                icon: const Icon(Symbols.open_in_new, size: 16),
                label: const Text('Open in YouTube'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnailPreview(
    BuildContext context,
    ColorScheme cs,
    String cleanId,
  ) {
    return InkWell(
      key: const Key('youtube_embed_play_btn'),
      onTap: widget.compactCardPreview ? null : _activatePlayer,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AniNetworkImage(
            imageUrl: 'https://img.youtube.com/vi/$cleanId/hqdefault.jpg',
            memCacheWidth: 640,
            fit: BoxFit.cover,
            showRetryOnError: false,
            errorWidget: Container(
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
            child: Container(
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius:
                          AniSurfaceStyle.badgeBorderRadiusOf(context),
                    ),
                    child: Text(
                      widget.compactCardPreview
                          ? 'YouTube Video Attached'
                          : 'Tap to Play In App',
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
    );
  }
}
