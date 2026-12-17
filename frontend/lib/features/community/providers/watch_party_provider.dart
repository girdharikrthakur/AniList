import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/services/watch_party_ws.dart';

final watchPartyRoomsProvider = FutureProvider<List<WatchPartyRoomModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/watch-party/rooms');
  final list = res.data as List<dynamic>;
  return list.map((e) => WatchPartyRoomModel.fromJson(e as Map<String, dynamic>)).toList();
});

final watchPartyRoomDetailProvider = StateNotifierProvider.autoDispose.family<
    WatchPartyRoomNotifier, AsyncValue<WatchPartyRoomModel>, String>((ref, roomId) {
  final dio = ref.watch(dioProvider);
  return WatchPartyRoomNotifier(dio, roomId, ref);
});

class WatchPartyRoomNotifier extends StateNotifier<AsyncValue<WatchPartyRoomModel>> {
  final Dio _dio;
  final String _roomId;
  final Ref? _ref;
  final WatchPartyWsClient _ws = WatchPartyWsClient();
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  StreamSubscription<bool>? _connSub;
  bool _wsConnected = false;
  String? _evictionNotice;

  WatchPartyRoomNotifier(this._dio, this._roomId, [this._ref])
      : super(const AsyncValue.loading()) {
    _connSub = _ws.connectedStream.listen((connected) {
      _wsConnected = connected;
    });
    _wsSub = _ws.events.listen(_handleWsEvent);
    fetchRoom();
    if (_ref != null) {
      _initWebSocket();
    }
  }

  bool get isWsConnected => _wsConnected;
  String? get evictionNotice => _evictionNotice;

  Future<void> _initWebSocket() async {
    final ref = _ref;
    if (ref == null) return;
    final flags = ref.read(featureFlagsProvider);
    if (!flags.isWatchPartyWsEnabled) return;
    final token = await ref.read(tokenStorageProvider).getAccessToken();
    if (token == null || token.isEmpty || !mounted) return;
    final url = '${AppConstants.effectiveWsBaseUrl}/api/v1/community/watch-party/rooms/$_roomId/ws';
    await _ws.connect(url, authToken: token);
  }

  void _handleWsEvent(Map<String, dynamic> evt) {
    if (!mounted) return;
    final type = (evt['type'] ?? '').toString();
    final current = state.valueOrNull;
    if (current == null && type != 'evicted' && type != 'room_closed') return;

    switch (type) {
      case 'presence':
        final count = (evt['member_count'] as num?)?.toInt();
        if (count != null && current != null) {
          state = AsyncValue.data(current.copyWith(memberCount: count));
        }
        break;
      case 'sync':
        if (current != null) {
          state = AsyncValue.data(current.copyWith(
            isPlaying: evt['is_playing'] as bool? ?? current.isPlaying,
            currentTimestampSeconds:
                (evt['current_timestamp_seconds'] as num?)?.toInt() ?? current.currentTimestampSeconds,
          ));
        }
        break;
      case 'chat':
        final rawMsg = evt['message'];
        if (current != null && rawMsg is Map<String, dynamic>) {
          final msg = WatchPartyChatMessageModel.fromJson(rawMsg);
          final alreadyExists = current.messages.any((m) => m.id == msg.id);
          if (!alreadyExists) {
            state = AsyncValue.data(current.copyWith(messages: [...current.messages, msg]));
          }
        }
        break;
      case 'cohosts_updated':
        final handles = (evt['co_host_handles'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();
        if (current != null) {
          state = AsyncValue.data(current.copyWith(coHostHandles: handles));
        }
        break;
      case 'evicted':
      case 'room_closed':
        _evictionNotice = (evt['reason'] ?? 'Session ended.').toString();
        if (current != null) {
          state = AsyncValue.data(current.copyWith(isClosed: true, isPlaying: false));
        }
        break;
    }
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

  Future<String?> sendChatMessage(
    String message,
    int timestampSeconds, {
    String? mediaUrl,
    String? mediaType,
    int? linkedAnimeId,
  }) async {
    final current = state.valueOrNull;
    if (current == null) return 'Room is not loaded yet.';
    final cleanMediaUrl = mediaUrl?.trim();
    final effectiveMediaUrl =
        (cleanMediaUrl != null && cleanMediaUrl.isNotEmpty) ? cleanMediaUrl : null;
    final effectiveMediaType = (effectiveMediaUrl != null && mediaType != null) ? mediaType : null;
    if (_wsConnected) {
      _ws.sendJson({
        'type': 'chat',
        'timestamp_seconds': timestampSeconds,
        'message': message,
        'media_url': ?effectiveMediaUrl,
        'media_type': ?effectiveMediaType,
        'linked_anime_id': ?linkedAnimeId,
      });
      return null;
    }
    try {
      final res = await _dio.post(
        '/community/watch-party/rooms/$_roomId/chat',
        data: {
          'timestamp_seconds': timestampSeconds,
          'message': message,
          'media_url': ?effectiveMediaUrl,
          'media_type': ?effectiveMediaType,
          'linked_anime_id': ?linkedAnimeId,
        },
      );
      final newMsg = WatchPartyChatMessageModel.fromJson(res.data as Map<String, dynamic>);
      if (mounted) {
        final alreadyExists = current.messages.any((m) => m.id == newMsg.id);
        if (!alreadyExists) {
          state = AsyncValue.data(current.copyWith(messages: [...current.messages, newMsg]));
        }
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
    final clamped = timestampSeconds.clamp(0, current.durationSeconds);
    if (_wsConnected) {
      state = AsyncValue.data(current.copyWith(
        isPlaying: isPlaying,
        currentTimestampSeconds: clamped,
      ));
      _ws.sendJson({
        'type': 'sync',
        'is_playing': isPlaying,
        'current_timestamp_seconds': clamped,
      });
      return null;
    }
    final prev = current;
    try {
      state = AsyncValue.data(current.copyWith(
        isPlaying: isPlaying,
        currentTimestampSeconds: clamped,
      ));
      await _dio.post(
        '/community/watch-party/rooms/$_roomId/sync',
        data: {
          'is_playing': isPlaying,
          'current_timestamp_seconds': clamped,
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

  Future<String?> manageCoHost(String username, String action) async {
    try {
      final res = await _dio.post(
        '/community/watch-party/rooms/$_roomId/cohosts',
        data: {'username': username, 'action': action},
      );
      if (mounted) {
        state = AsyncValue.data(WatchPartyRoomModel.fromJson(res.data as Map<String, dynamic>));
      }
      return null;
    } on DioException catch (e) {
      return AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Could not update co-host.';
    } catch (_) {
      return 'Could not update co-host.';
    }
  }

  Future<String?> kickParticipant(String username, {bool ban = true}) async {
    try {
      await _dio.post(
        '/community/watch-party/rooms/$_roomId/kick',
        data: {'username': username, 'ban': ban},
      );
      return null;
    } on DioException catch (e) {
      return AppErrorFormatter.extractDetailMessage(e.response?.data) ??
          'Could not remove participant.';
    } catch (_) {
      return 'Could not remove participant.';
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _connSub?.cancel();
    _ws.close();
    super.dispose();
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
