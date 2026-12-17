import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'watch_party_ws.dart';

class _IoWatchPartyWsClient implements WatchPartyWsClient {
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _conn = StreamController<bool>.broadcast();
  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  bool _connected = false;
  bool _disposed = false;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Stream<bool> get connectedStream => _conn.stream;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(String url, {required String authToken}) async {
    await close();
    _disposed = false;
    try {
      final ws = await WebSocket.connect(url).timeout(const Duration(seconds: 6));
      if (_disposed) {
        await ws.close();
        return;
      }
      _socket = ws;
      ws.pingInterval = const Duration(seconds: 20);
      // OWASP: authenticate via initial JSON frame rather than URL query params
      ws.add(jsonEncode({'type': 'auth', 'token': authToken}));
      _setConnected(true);
      _sub = ws.listen(
        (raw) {
          if (raw is String && raw.isNotEmpty) {
            try {
              final parsed = jsonDecode(raw);
              if (parsed is Map<String, dynamic> && !_events.isClosed) {
                _events.add(parsed);
              }
            } catch (_) {}
          }
        },
        onError: (_) => _setConnected(false),
        onDone: () => _setConnected(false),
        cancelOnError: true,
      );
    } catch (_) {
      _setConnected(false);
    }
  }

  void _setConnected(bool val) {
    _connected = val;
    if (!_conn.isClosed) _conn.add(val);
  }

  @override
  void sendJson(Map<String, dynamic> payload) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(payload));
    } catch (_) {
      _setConnected(false);
    }
  }

  @override
  Future<void> close() async {
    _disposed = true;
    await _sub?.cancel();
    _sub = null;
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _setConnected(false);
  }
}

WatchPartyWsClient createWatchPartyWsClient() => _IoWatchPartyWsClient();
