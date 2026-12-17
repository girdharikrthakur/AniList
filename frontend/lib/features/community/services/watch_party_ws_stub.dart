import 'dart:async';
import 'watch_party_ws.dart';

class _StubWatchPartyWsClient implements WatchPartyWsClient {
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _conn = StreamController<bool>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Stream<bool> get connectedStream => _conn.stream;

  @override
  bool get isConnected => false;

  @override
  Future<void> connect(String url, {required String authToken}) async {}

  @override
  void sendJson(Map<String, dynamic> payload) {}

  @override
  Future<void> close() async {
    await _events.close();
    await _conn.close();
  }
}

WatchPartyWsClient createWatchPartyWsClient() => _StubWatchPartyWsClient();
