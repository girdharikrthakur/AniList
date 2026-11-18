import 'package:anitrack/shared/models/anime_model.dart';

class VoiceActorSocialLinkModel {
  final String site;
  final String url;
  final String? icon;

  const VoiceActorSocialLinkModel({
    required this.site,
    required this.url,
    this.icon,
  });

  factory VoiceActorSocialLinkModel.fromJson(Map<String, dynamic> json) {
    return VoiceActorSocialLinkModel(
      site: json['site'] as String? ?? 'Link',
      url: json['url'] as String? ?? '',
      icon: json['icon'] as String?,
    );
  }
}

class VoiceActorRoleItemModel {
  final int? animeId;
  final int? anilistId;
  final String animeTitle;
  final String? animeCover;
  final String characterName;
  final String? characterImage;
  final String roleType;
  final String? format;
  final int? year;
  final double? score;

  const VoiceActorRoleItemModel({
    this.animeId,
    this.anilistId,
    required this.animeTitle,
    this.animeCover,
    required this.characterName,
    this.characterImage,
    this.roleType = 'MAIN',
    this.format,
    this.year,
    this.score,
  });

  factory VoiceActorRoleItemModel.fromJson(Map<String, dynamic> json) {
    return VoiceActorRoleItemModel(
      animeId: json['anime_id'] as int?,
      anilistId: json['anilist_id'] as int?,
      animeTitle: json['anime_title'] as String? ?? 'Anime',
      animeCover: resolveMediaUrl(json['anime_cover']),
      characterName: json['character_name'] as String? ?? 'Character',
      characterImage: resolveMediaUrl(json['character_image']),
      roleType: json['role_type'] as String? ?? 'MAIN',
      format: json['format'] as String?,
      year: json['year'] as int?,
      score: (json['score'] as num?)?.toDouble(),
    );
  }
}

class VoiceActorDetailModel {
  final int id;
  final String nameFull;
  final String? nameNative;
  final String? imageUrl;
  final String language;
  final String? bio;
  final int? age;
  final String? dateOfBirth;
  final String? hometown;
  final String? gender;
  final String? yearsActive;
  final int? favorites;
  final List<VoiceActorSocialLinkModel> socialLinks;
  final List<VoiceActorRoleItemModel> roles;

  const VoiceActorDetailModel({
    required this.id,
    required this.nameFull,
    this.nameNative,
    this.imageUrl,
    this.language = 'Japanese',
    this.bio,
    this.age,
    this.dateOfBirth,
    this.hometown,
    this.gender,
    this.yearsActive,
    this.favorites,
    this.socialLinks = const [],
    this.roles = const [],
  });

  factory VoiceActorDetailModel.fromJson(Map<String, dynamic> json) {
    return VoiceActorDetailModel(
      id: json['id'] as int? ?? 0,
      nameFull: json['name_full'] as String? ?? '',
      nameNative: json['name_native'] as String?,
      imageUrl: resolveMediaUrl(json['image_url']),
      language: json['language'] as String? ?? 'Japanese',
      bio: json['bio'] as String?,
      age: json['age'] as int?,
      dateOfBirth: json['date_of_birth'] as String?,
      hometown: json['hometown'] as String?,
      gender: json['gender'] as String?,
      yearsActive: json['years_active'] as String?,
      favorites: json['favorites'] as int?,
      socialLinks: (json['social_links'] as List<dynamic>?)
              ?.map((e) => VoiceActorSocialLinkModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      roles: (json['roles'] as List<dynamic>?)
              ?.map((e) => VoiceActorRoleItemModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}
