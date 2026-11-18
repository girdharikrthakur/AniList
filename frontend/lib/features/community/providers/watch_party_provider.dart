import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';

final watchPartyRoomsProvider = FutureProvider<List<WatchPartyRoomModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/watch-party/rooms');
  final list = res.data as List<dynamic>;
  return list.map((e) => WatchPartyRoomModel.fromJson(e as Map<String, dynamic>)).toList();
});

final watchPartyRoomDetailProvider = StateNotifierProvider.family<
    WatchPartyRoomNotifier, AsyncValue<WatchPartyRoomModel>, String>((ref, roomId) {
  final dio = ref.watch(dioProvider);
  return WatchPartyRoomNotifier(dio, roomId);
});

class WatchPartyRoomNotifier extends StateNotifier<AsyncValue<WatchPartyRoomModel>> {
  final Dio _dio;
  final String _roomId;

  WatchPartyRoomNotifier(this._dio, this._roomId) : super(const AsyncValue.loading()) {
    fetchRoom();
  }

  Future<void> fetchRoom() async {
    try {
      final res = await _dio.get('/community/watch-party/rooms/$_roomId');
      final model = WatchPartyRoomModel.fromJson(res.data as Map<String, dynamic>);
      state = AsyncValue.data(model);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> sendChatMessage(String message, int timestampSeconds) async {
    final current = state.valueOrNull;
    if (current == null) return;
    try {
      final res = await _dio.post(
        '/community/watch-party/rooms/$_roomId/chat',
        data: {
          'timestamp_seconds': timestampSeconds,
          'message': message,
        },
      );
      final newMsg = WatchPartyChatMessageModel.fromJson(res.data as Map<String, dynamic>);
      state = AsyncValue.data(current.copyWith(messages: [...current.messages, newMsg]));
    } catch (e) {
      // Keep optimistic message or silent failure
    }
  }

  Future<void> syncPlayback(bool isPlaying, int timestampSeconds) async {
    final current = state.valueOrNull;
    if (current == null) return;
    try {
      state = AsyncValue.data(current.copyWith(
        isPlaying: isPlaying,
        currentTimestampSeconds: timestampSeconds,
      ));
      await _dio.post(
        '/community/watch-party/rooms/$_roomId/sync',
        data: {
          'is_playing': isPlaying,
          'current_timestamp_seconds': timestampSeconds,
        },
      );
    } catch (_) {}
  }
}
