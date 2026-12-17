import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class InAppStreamPlayerDialog extends ConsumerStatefulWidget {
  final int animeId;
  final String animeTitle;
  final String providerName;
  final String streamUrl;
  final int initialEpisode;

  const InAppStreamPlayerDialog({
    super.key,
    required this.animeId,
    required this.animeTitle,
    required this.providerName,
    required this.streamUrl,
    this.initialEpisode = 1,
  });

  static bool get isSupportedOnCurrentPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool isSafeHttpStreamUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.host.isEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'https' || scheme == 'http';
  }

  static String buildScopedObserverScript(String allowedHost) {
    final encodedHost = jsonEncode(allowedHost.trim().toLowerCase());
    return '''
(function() {
  const allowedHost = $encodedHost;
  const host = (location.hostname || '').toLowerCase();
  if (location.protocol !== 'https:' && location.protocol !== 'http:') return;
  if (!allowedHost || !host || (host !== allowedHost && !host.endsWith('.' + allowedHost))) return;
  if (window.__anitrackObserverInstalled) return;
  window.__anitrackObserverInstalled = true;
  let watchedSeconds = 0;
  let lastTick = Date.now();
  let lastPost = 0;

  function findEpisodeFromUrlOrTitle() {
    const src = (location.pathname + ' ' + document.title);
    const m = src.match(/(?:episode|ep|e)[\\s\\-_.:]*([0-9]{1,4})\\b/i);
    return m ? parseInt(m[1], 10) : null;
  }

  function tick() {
    const now = Date.now();
    const dt = (now - lastTick) / 1000.0;
    lastTick = now;
    const video = document.querySelector('video');
    if (!video || !isFinite(video.duration) || video.duration <= 0) return;
    if (!video.paused && !video.ended && dt > 0 && dt <= 2.5) {
      watchedSeconds += dt;
    }
    const pct = Math.min(100, Math.max(0, (video.currentTime / video.duration) * 100));
    if (now - lastPost >= 4000 || video.ended) {
      lastPost = now;
      try {
        window.chrome?.webview?.postMessage(JSON.stringify({
          type: 'anitrack_video_progress',
          url: location.href,
          title: document.title || '',
          episode: findEpisodeFromUrlOrTitle(),
          progressPercent: Number(pct.toFixed(2)),
          watchedSeconds: Math.floor(watchedSeconds),
          durationSeconds: Math.floor(video.duration)
        }));
      } catch (_) {}
    }
  }
  setInterval(tick, 1000);
})();
''';
  }

  static Future<void> open(
    BuildContext context, {
    required int animeId,
    required String animeTitle,
    required String providerName,
    required String streamUrl,
    int initialEpisode = 1,
  }) async {
    final uri = Uri.tryParse(streamUrl);
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      InAppNotification.warning(context, 'Invalid streaming URL');
      return;
    }

    if (!isSupportedOnCurrentPlatform) {
      await safeLaunchExternalUri(
        uri,
        context: context,
        failureMessage: 'Could not open streaming link.',
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: InAppStreamPlayerDialog(
          animeId: animeId,
          animeTitle: animeTitle,
          providerName: providerName,
          streamUrl: streamUrl,
          initialEpisode: initialEpisode,
        ),
      ),
    );
  }

  @override
  ConsumerState<InAppStreamPlayerDialog> createState() =>
      _InAppStreamPlayerDialogState();
}

class _InAppStreamPlayerDialogState
    extends ConsumerState<InAppStreamPlayerDialog> {
  WebviewController? _controller;
  StreamSubscription? _msgSub;
  StreamSubscription? _urlSub;
  bool _ready = false;
  bool _failed = false;
  bool _scrobbledThisEpisode = false;
  late int _currentEpisode;
  String _currentUrl = '';
  double _progressPct = 0.0;
  int _watchedSeconds = 0;

  @override
  void initState() {
    super.initState();
    _currentEpisode = widget.initialEpisode;
    _currentUrl = widget.streamUrl;
    _initWebView();
  }

  Future<void> _initWebView() async {
    if (!InAppStreamPlayerDialog.isSafeHttpStreamUrl(widget.streamUrl)) {
      if (mounted) {
        setState(() => _failed = true);
      }
      return;
    }
    final allowedHost = Uri.tryParse(widget.streamUrl)?.host.toLowerCase() ?? '';
    final ctrl = WebviewController();
    try {
      await ctrl.initialize();
      await ctrl.addScriptToExecuteOnDocumentCreated(
        InAppStreamPlayerDialog.buildScopedObserverScript(allowedHost),
      );
      _msgSub = ctrl.webMessage.listen(_handleWebMessage);
      _urlSub = ctrl.url.listen((newUrl) {
        if (!mounted) return;
        if (newUrl != _currentUrl) {
          setState(() {
            _currentUrl = newUrl;
            _scrobbledThisEpisode = false;
            _progressPct = 0.0;
            _watchedSeconds = 0;
          });
        }
      });
      await ctrl.loadUrl(widget.streamUrl);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _ready = true;
      });
    } catch (_) {
      try {
        await ctrl.dispose();
      } catch (_) {}
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  void _handleWebMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      data = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }

    if (data['type'] != 'anitrack_video_progress') return;
    final msgUrl = data['url'] as String?;
    final initialHost = Uri.tryParse(widget.streamUrl)?.host.toLowerCase();
    final msgUri = msgUrl != null ? Uri.tryParse(msgUrl) : null;
    final msgHost = msgUri?.host.toLowerCase();
    final msgScheme = msgUri?.scheme.toLowerCase();
    if (initialHost == null ||
        msgHost == null ||
        (msgScheme != 'https' && msgScheme != 'http') ||
        (msgHost != initialHost && !msgHost.endsWith('.$initialHost'))) {
      return;
    }

    final pct = (data['progressPercent'] as num?)?.toDouble();
    final watched = (data['watchedSeconds'] as num?)?.toInt();
    final duration = (data['durationSeconds'] as num?)?.toInt();
    final parsedEp = (data['episode'] as num?)?.toInt();

    if (pct == null || pct.isNaN || pct < 0 || pct > 100 || watched == null || watched < 0) {
      return;
    }

    if (!mounted) return;
    setState(() {
      _progressPct = pct;
      _watchedSeconds = watched.clamp(0, 86400);
      if (parsedEp != null && parsedEp > 0 && parsedEp <= 5000 && parsedEp != _currentEpisode) {
        _currentEpisode = parsedEp;
        _scrobbledThisEpisode = false;
      }
    });

    final prefs = ref.read(userPreferencesProvider);
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth || !prefs.scrobbleEnabled || _scrobbledThisEpisode) return;

    final clampedDuration =
        (duration != null && duration >= 1) ? duration.clamp(1, 86400) : null;
    final clampedWatched = watched.clamp(0, 86400);
    final minRequired = (clampedDuration != null && clampedDuration >= 120)
        ? (clampedDuration * 0.45).floor().clamp(0, 600)
        : 0;

    if (pct >= prefs.scrobbleThresholdPercent && clampedWatched >= minRequired) {
      _scrobbledThisEpisode = true;
      unawaited(_submitScrobble(
        pct: pct,
        watchedSeconds: clampedWatched,
        durationSeconds: clampedDuration,
        pageUrl: msgUrl,
      ));
    }
  }

  Future<void> _submitScrobble({
    required double pct,
    required int watchedSeconds,
    int? durationSeconds,
    String? pageUrl,
  }) async {
    final normalizedProvider = widget.providerName.trim().toLowerCase().replaceAll(' ', '_');
    const supported = {'crunchyroll', 'netflix', 'hidive', 'hulu', 'youtube'};
    final providerKey = supported.contains(normalizedProvider) ? normalizedProvider : 'webview';
    final cleanTitle = widget.animeTitle.trim();
    if (cleanTitle.isEmpty) return;
    final epNum = _currentEpisode.clamp(1, 5000);
    final dayBucket = DateTime.now().millisecondsSinceEpoch ~/ 3600000;
    final idemKey = 'wv_${widget.animeId}_ep${epNum}_$dayBucket';

    final ev = await ref.read(scrobbleProvider.notifier).ingestPlaybackEvent(
          provider: providerKey,
          rawTitle: cleanTitle.length > 300 ? cleanTitle.substring(0, 300) : cleanTitle,
          episodeNumber: epNum,
          progressPercent: pct.clamp(0.0, 100.0),
          watchedSeconds: watchedSeconds.clamp(0, 86400),
          durationSeconds: durationSeconds?.clamp(1, 86400),
          providerUrl: pageUrl ?? _currentUrl,
          animeIdHint: widget.animeId,
          idempotencyKey: idemKey,
        );

    if (!mounted) return;
    if (ev == null || ev.status == 'IGNORED_BELOW_THRESHOLD') {
      _scrobbledThisEpisode = false;
      return;
    }
    if (ev.status == 'APPLIED') {
      InAppNotification.success(
        context,
        'Auto-updated ${widget.animeTitle} to Ep $_currentEpisode',
      );
    } else if (ev.status == 'IGNORED_BELOW_THRESHOLD') {
      // Allow another attempt once accumulated active watch time catches up
      _scrobbledThisEpisode = false;
    }
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _urlSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Symbols.close),
          tooltip: 'Close player',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.animeTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              '${widget.providerName} • Ep $_currentEpisode • ${_progressPct.toStringAsFixed(0)}% watched (${_watchedSeconds}s)',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Open in external browser',
            icon: const Icon(Symbols.open_in_new),
            onPressed: () => safeLaunchExternalUrl(
              _currentUrl,
              context: context,
              failureMessage: 'Could not open streaming link.',
            ),
          ),
        ],
      ),
      body: _failed
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Symbols.error_outline, size: 36),
                  const SizedBox(height: 8),
                  const Text('Could not initialize embedded player'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Symbols.open_in_new),
                    label: const Text('Open in Browser'),
                    onPressed: () => safeLaunchExternalUrl(
                      widget.streamUrl,
                      context: context,
                      failureMessage: 'Could not open streaming link.',
                    ),
                  ),
                ],
              ),
            )
          : !_ready || _controller == null
              ? const Center(child: CircularProgressIndicator())
              : Webview(_controller!),
    );
  }
}
