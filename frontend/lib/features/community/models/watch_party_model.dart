import 'package:anitrack/shared/models/anime_model.dart';

class WatchPartyChatMessageModel {
  final String id;
  final String userHandle;
  final String? userAvatar;
  final int timestampSeconds;
  final String message;
  final DateTime createdAt;

  const WatchPartyChatMessageModel({
    required this.id,
    required this.userHandle,
    this.userAvatar,
    required this.timestampSeconds,
    required this.message,
    required this.createdAt,
  });

  factory WatchPartyChatMessageModel.fromJson(Map<String, dynamic> json) {
    return WatchPartyChatMessageModel(
      id: json['id'] as String,
      userHandle: json['user_handle'] as String,
      userAvatar: json['user_avatar'] as String?,
      timestampSeconds: json['timestamp_seconds'] as int? ?? 0,
      message: json['message'] as String,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class WatchPartyRoomModel {
  final String id;
  final int animeId;
  final String animeTitle;
  final String? animeCover;
  final int episodeNumber;
  final String roomTitle;
  final String hostHandle;
  final int memberCount;
  final bool isPlaying;
  final int currentTimestampSeconds;
  final DateTime createdAt;
  final List<WatchPartyChatMessageModel> messages;

  const WatchPartyRoomModel({
    required this.id,
    required this.animeId,
    required this.animeTitle,
    this.animeCover,
    required this.episodeNumber,
    required this.roomTitle,
    required this.hostHandle,
    required this.memberCount,
    required this.isPlaying,
    required this.currentTimestampSeconds,
    required this.createdAt,
    this.messages = const [],
  });

  WatchPartyRoomModel copyWith({
    bool? isPlaying,
    int? currentTimestampSeconds,
    List<WatchPartyChatMessageModel>? messages,
    int? memberCount,
  }) {
    return WatchPartyRoomModel(
      id: id,
      animeId: animeId,
      animeTitle: animeTitle,
      animeCover: animeCover,
      episodeNumber: episodeNumber,
      roomTitle: roomTitle,
      hostHandle: hostHandle,
      memberCount: memberCount ?? this.memberCount,
      isPlaying: isPlaying ?? this.isPlaying,
      currentTimestampSeconds: currentTimestampSeconds ?? this.currentTimestampSeconds,
      createdAt: createdAt,
      messages: messages ?? this.messages,
    );
  }

  factory WatchPartyRoomModel.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] as List<dynamic>?) ?? [];
    return WatchPartyRoomModel(
      id: json['id'] as String,
      animeId: json['anime_id'] as int,
      animeTitle: json['anime_title'] as String,
      animeCover: resolveMediaUrl(json['anime_cover']),
      episodeNumber: json['episode_number'] as int? ?? 1,
      roomTitle: json['room_title'] as String,
      hostHandle: json['host_handle'] as String,
      memberCount: json['member_count'] as int? ?? 1,
      isPlaying: json['is_playing'] as bool? ?? false,
      currentTimestampSeconds: json['current_timestamp_seconds'] as int? ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      messages: rawMsgs.map((e) => WatchPartyChatMessageModel.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}
