import 'package:anitrack/shared/models/anime_model.dart';

class SeiyuuCharacterRoleModel {
  final String characterName;
  final String? characterImage;
  final int animeId;
  final String animeTitle;
  final String? animeCover;
  final String roleType;

  const SeiyuuCharacterRoleModel({
    required this.characterName,
    this.characterImage,
    required this.animeId,
    required this.animeTitle,
    this.animeCover,
    this.roleType = 'MAIN',
  });

  factory SeiyuuCharacterRoleModel.fromJson(Map<String, dynamic> json) {
    return SeiyuuCharacterRoleModel(
      characterName: json['character_name'] as String? ?? 'Character',
      characterImage: resolveMediaUrl(json['character_image']),
      animeId: json['anime_id'] as int? ?? 0,
      animeTitle: json['anime_title'] as String? ?? 'Anime',
      animeCover: resolveMediaUrl(json['anime_cover']),
      roleType: json['role_type'] as String? ?? 'MAIN',
    );
  }
}

class SeiyuuConstellationNodeModel {
  final String voiceActorName;
  final String? voiceActorNative;
  final String? voiceActorImage;
  final String language;
  final String currentCharacterName;
  final List<SeiyuuCharacterRoleModel> iconicRoles;

  const SeiyuuConstellationNodeModel({
    required this.voiceActorName,
    this.voiceActorNative,
    this.voiceActorImage,
    this.language = 'Japanese',
    required this.currentCharacterName,
    this.iconicRoles = const [],
  });

  factory SeiyuuConstellationNodeModel.fromJson(Map<String, dynamic> json) {
    final rawRoles = (json['iconic_roles'] as List<dynamic>?) ?? [];
    return SeiyuuConstellationNodeModel(
      voiceActorName: json['voice_actor_name'] as String? ?? 'Voice Actor',
      voiceActorNative: json['voice_actor_native'] as String?,
      voiceActorImage: resolveMediaUrl(json['voice_actor_image']),
      language: json['language'] as String? ?? 'Japanese',
      currentCharacterName: json['current_character_name'] as String? ?? 'Lead',
      iconicRoles: rawRoles.map((e) => SeiyuuCharacterRoleModel.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}

class SeiyuuConstellationResponseModel {
  final int animeId;
  final String animeTitle;
  final List<SeiyuuConstellationNodeModel> constellation;

  const SeiyuuConstellationResponseModel({
    required this.animeId,
    required this.animeTitle,
    this.constellation = const [],
  });

  factory SeiyuuConstellationResponseModel.fromJson(Map<String, dynamic> json) {
    final rawNodes = (json['constellation'] as List<dynamic>?) ?? [];
    return SeiyuuConstellationResponseModel(
      animeId: json['anime_id'] as int? ?? 0,
      animeTitle: json['anime_title'] as String? ?? '',
      constellation: rawNodes.map((e) => SeiyuuConstellationNodeModel.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}
