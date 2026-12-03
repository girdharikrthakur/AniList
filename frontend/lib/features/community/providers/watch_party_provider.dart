import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';

final watchPartyRoomsProvider = FutureProvider<List<WatchPartyRoomModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/watch-party/rooms');
  final list = res.data as List<dynamic>;
  return list.map((e) => WatchPartyRoomModel.fromJson(e as Map<String, dynamic>)).toList();
});

final watchPartyRoomDetailProvider = StateNotifierProvider.autoDispose.family<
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
      if (!mounted) return;
      state = AsyncValue.data(model);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<String?> sendChatMessage(String message, int timestampSeconds) async {
    final current = state.valueOrNull;
    if (current == null) return 'Room is not loaded yet.';
    try {
      final res = await _dio.post(
        '/community/watch-party/rooms/$_roomId/chat',
        data: {
          'timestamp_seconds': timestampSeconds,
          'message': message,
        },
      );
      final newMsg = WatchPartyChatMessageModel.fromJson(res.data as Map<String, dynamic>);
      if (mounted) {
        state = AsyncValue.data(current.copyWith(messages: [...current.messages, newMsg]));
      }
      return null;
    } on DioException catch (e) {
      return AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to send message.';
    } catch (_) {
      return 'Failed to send message.';
    }
  }

  Future<String?> syncPlayback(bool isPlaying, int timestampSeconds) async {
    final current = state.valueOrNull;
    if (current == null) return 'Room is not loaded yet.';
    final prev = current;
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
      return null;
    } on DioException catch (e) {
      if (mounted) state = AsyncValue.data(prev);
      return AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Unable to sync playback.';
    } catch (_) {
      if (mounted) state = AsyncValue.data(prev);
      return 'Unable to sync playback.';
    }
  }
}

class WatchPartyActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  WatchPartyActionsNotifier(this._ref) : super(const AsyncValue.data(null));

  Future<String?> closeRoom(String roomId) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete('/community/watch-party/rooms/$roomId');
      state = const AsyncValue.data(null);
      _ref.invalidate(watchPartyRoomsProvider);
      return null;
    } on DioException catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
      return AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Failed to close watch party room.';
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return 'Failed to close watch party room.';
    }
  }
}

final watchPartyActionsProvider =
    StateNotifierProvider<WatchPartyActionsNotifier, AsyncValue<void>>((ref) {
  return WatchPartyActionsNotifier(ref);
});
