import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'watch_party_ws.dart';

class _WebWatchPartyWsClient implements WatchPartyWsClient {
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _conn = StreamController<bool>.broadcast();
  JSObject? _socket;
  bool _connected = false;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Stream<bool> get connectedStream => _conn.stream;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(String url, {required String authToken}) async {
    await close();
    try {
      final ctor = globalContext.getProperty<JSFunction?>('WebSocket'.toJS);
      if (ctor == null) return;
      final ws = ctor.callAsConstructor<JSObject>(url.toJS);
      _socket = ws;

      ws.setProperty(
        'onopen'.toJS,
        ((JSAny? _) {
          // Authenticate via first WS frame (token never placed in query URL).
          sendJson({'type': 'auth', 'token': authToken});
          _setConnected(true);
        }).toJS,
      );

      ws.setProperty(
        'onmessage'.toJS,
        ((JSObject evt) {
          final data = evt.getProperty<JSString?>('data'.toJS)?.toDart;
          if (data == null || data.isEmpty) return;
          try {
            final parsed = jsonDecode(data);
            if (parsed is Map<String, dynamic> && !_events.isClosed) {
              _events.add(parsed);
            }
          } catch (_) {}
        }).toJS,
      );

      ws.setProperty(
        'onerror'.toJS,
        ((JSAny? _) => _setConnected(false)).toJS,
      );

      ws.setProperty(
        'onclose'.toJS,
        ((JSAny? _) => _setConnected(false)).toJS,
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
    if (ws == null) return;
    final ready = ws.getProperty<JSNumber?>('readyState'.toJS)?.toDartInt ?? 0;
    if (ready != 1) return;
    try {
      ws.callMethod<JSAny?>('send'.toJS, jsonEncode(payload).toJS);
    } catch (_) {
      _setConnected(false);
    }
  }

  @override
  Future<void> close() async {
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        ws.callMethod<JSAny?>('close'.toJS);
      } catch (_) {}
    }
    _setConnected(false);
  }
}

WatchPartyWsClient createWatchPartyWsClient() => _WebWatchPartyWsClient();
