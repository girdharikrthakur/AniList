import 'dart:async';

import 'watch_party_ws_stub.dart'
    if (dart.library.io) 'watch_party_ws_io.dart'
    if (dart.library.js_interop) 'watch_party_ws_web.dart' as impl;

abstract class WatchPartyWsClient {
  Stream<Map<String, dynamic>> get events;
  Stream<bool> get connectedStream;
  bool get isConnected;

  Future<void> connect(String url, {required String authToken});
  void sendJson(Map<String, dynamic> payload);
  Future<void> close();

  factory WatchPartyWsClient() => impl.createWatchPartyWsClient();
}
