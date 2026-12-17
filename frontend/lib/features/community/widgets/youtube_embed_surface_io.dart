import 'dart:io';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as win_wv;
import 'package:anitrack/features/community/models/community_models.dart';
import 'youtube_embed_host.dart';

const Set<String> _allowedEmbedNavigationHosts = {
  'anitrack.localhost',
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'youtu.be',
  'youtube-nocookie.com',
  'www.youtube-nocookie.com',
};

bool isInlineYouTubeSupportedOnPlatformImpl() =>
    Platform.isWindows || Platform.isAndroid || Platform.isIOS;

Widget buildPlatformYouTubeEmbedSurfaceImpl({
  Key? key,
  required String videoId,
  int startSeconds = 0,
  required ValueChanged<String> onError,
}) {
  if (Platform.isWindows) {
    return _WindowsYouTubeEmbedSurface(
      key: key,
      videoId: videoId,
      startSeconds: startSeconds,
      onError: onError,
    );
  }
  if (Platform.isAndroid || Platform.isIOS) {
    return _MobileYouTubeEmbedSurface(
      key: key,
      videoId: videoId,
      startSeconds: startSeconds,
      onError: onError,
    );
  }
  return _FallbackErrorSurface(key: key, onError: onError);
}

class _FallbackErrorSurface extends StatefulWidget {
  final ValueChanged<String> onError;

  const _FallbackErrorSurface({super.key, required this.onError});

  @override
  State<_FallbackErrorSurface> createState() => _FallbackErrorSurfaceState();
}

class _FallbackErrorSurfaceState extends State<_FallbackErrorSurface> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onError('Inline YouTube playback is not supported on this OS.');
      }
    });
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
}

class _WindowsYouTubeEmbedSurface extends StatefulWidget {
  final String videoId;
  final int startSeconds;
  final ValueChanged<String> onError;

  const _WindowsYouTubeEmbedSurface({
    super.key,
    required this.videoId,
    this.startSeconds = 0,
    required this.onError,
  });

  @override
  State<_WindowsYouTubeEmbedSurface> createState() =>
      _WindowsYouTubeEmbedSurfaceState();
}

class _WindowsYouTubeEmbedSurfaceState
    extends State<_WindowsYouTubeEmbedSurface> {
  win_wv.WebviewController? _controller;
  YouTubeVirtualEmbedHost? _virtualHost;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _initWindowsWebView();
  }

  Future<void> _initWindowsWebView() async {
    final safeId = extractYouTubeId(widget.videoId);
    if (safeId == null || safeId.isEmpty) {
      widget.onError('Invalid YouTube video ID.');
      return;
    }

    win_wv.WebviewController? ctrl;
    YouTubeVirtualEmbedHost? host;
    try {
      host = await prepareYouTubeEmbedHost(
        videoId: safeId,
        startSeconds: widget.startSeconds,
      );
      ctrl = win_wv.WebviewController();
      await ctrl.initialize();
      await ctrl.setBackgroundColor(Colors.black);
      if (host != null) {
        await ctrl.addVirtualHostNameMapping(
          host.hostName,
          host.folderPath,
          win_wv.WebviewHostResourceAccessKind.allow,
        );
        await ctrl.loadUrl(host.embedPageUrl);
      } else {
        final safeStart = widget.startSeconds > 0 ? '&start=${widget.startSeconds}' : '';
        await ctrl.loadUrl(
          'https://www.youtube-nocookie.com/embed/$safeId?autoplay=1&rel=0&playsinline=1$safeStart',
        );
      }
      if (!mounted) {
        if (host != null) {
          await ctrl
              .removeVirtualHostNameMapping(host.hostName)
              .catchError((_) {});
        }
        await ctrl.dispose();
        await host?.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _virtualHost = host;
        _ready = true;
      });
    } catch (_) {
      try {
        await ctrl?.dispose();
      } catch (_) {}
      try {
        await host?.dispose();
      } catch (_) {}
      if (mounted) {
        widget.onError(
          'Could not start the embedded WebView2 player on Windows.',
        );
      }
    }
  }

  @override
  void dispose() {
    final host = _virtualHost;
    final ctrl = _controller;
    _virtualHost = null;
    _controller = null;
    if (ctrl != null) {
      if (host != null) {
        ctrl
            .removeVirtualHostNameMapping(host.hostName)
            .catchError((_) {})
            .whenComplete(() async {
          await ctrl.dispose();
          await host.dispose();
        });
      } else {
        ctrl.dispose();
      }
    } else {
      host?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || _controller == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    return win_wv.Webview(_controller!);
  }
}

class _MobileYouTubeEmbedSurface extends StatefulWidget {
  final String videoId;
  final int startSeconds;
  final ValueChanged<String> onError;

  const _MobileYouTubeEmbedSurface({
    super.key,
    required this.videoId,
    this.startSeconds = 0,
    required this.onError,
  });

  @override
  State<_MobileYouTubeEmbedSurface> createState() =>
      _MobileYouTubeEmbedSurfaceState();
}

class _MobileYouTubeEmbedSurfaceState
    extends State<_MobileYouTubeEmbedSurface> {
  WebViewController? _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initMobileWebView();
  }

  void _initMobileWebView() {
    final safeId = extractYouTubeId(widget.videoId);
    final html = safeId == null
        ? null
        : buildYouTubeEmbedHtml(
            videoId: safeId,
            startSeconds: widget.startSeconds,
          );
    if (safeId == null || html == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onError('Invalid YouTube video ID.');
      });
      return;
    }

    try {
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) {
                setState(() => _loading = false);
              }
            },
            onWebResourceError: (err) {
              if (err.isForMainFrame == true && mounted) {
                widget.onError('Failed to load embedded YouTube player.');
              }
            },
            onNavigationRequest: (req) {
              final uri = Uri.tryParse(req.url);
              if (uri == null) return NavigationDecision.prevent;
              if (uri.scheme == 'about' && uri.path == 'blank') {
                return NavigationDecision.navigate;
              }
              final host = uri.host.toLowerCase();
              if (uri.scheme == 'https' &&
                  (_allowedEmbedNavigationHosts.contains(host) ||
                      host.endsWith('.googlevideo.com'))) {
                return NavigationDecision.navigate;
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadHtmlString(
          html,
          baseUrl: 'https://${YouTubeVirtualEmbedHost.defaultHostName}',
        );

      _controller = ctrl;
    } catch (_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onError('Could not initialize mobile embedded player.');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null) {
      return const ColoredBox(color: Colors.black);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: ctrl),
        if (_loading)
          const ColoredBox(
            color: Colors.black54,
            child: Center(child: CircularProgressIndicator(color: Colors.white)),
          ),
      ],
    );
  }
}
