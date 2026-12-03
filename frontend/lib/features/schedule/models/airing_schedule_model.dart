import 'package:anitrack/shared/models/anime_model.dart';

class AiringScheduleItem {
  final int id;
  final int episode;
  final int airingAt;
  final int timeUntilAiring;
  final int animeId;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImage;
  final String? bannerImage;
  final String? format;
  final List<String> genres;
  final List<String> availableLanguages;
  final List<String> watchPlatforms;
  final bool isDubbed;
  final double? averageScore;

  AiringScheduleItem({
    required this.id,
    required this.episode,
    required this.airingAt,
    required this.timeUntilAiring,
    required this.animeId,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImage,
    this.bannerImage,
    this.format,
    required this.genres,
    this.availableLanguages = const [],
    this.watchPlatforms = const [],
    this.isDubbed = false,
    this.averageScore,
  });

  List<String> get regionalDubCodes {
    final codes = <String>[];
    for (final lang in availableLanguages) {
      final code = switch (lang.trim().toLowerCase()) {
        'hindi' => 'HI',
        'tamil' => 'TA',
        'telugu' => 'TE',
        'english' => 'EN',
        _ => null,
      };
      if (code != null && !codes.contains(code)) codes.add(code);
    }
    return codes;
  }

  String get displayTitle =>
      (titleEnglish != null && titleEnglish!.trim().isNotEmpty)
          ? titleEnglish!
          : titleRomaji;

  DateTime get airingDateTime =>
      DateTime.fromMillisecondsSinceEpoch(airingAt * 1000, isUtc: true).toLocal();

  factory AiringScheduleItem.fromJson(Map<String, dynamic> json) {
    return AiringScheduleItem(
      id: json['id'] as int? ?? 0,
      episode: json['episode'] as int? ?? 1,
      airingAt: json['airing_at'] as int? ?? 0,
      timeUntilAiring: json['time_until_airing'] as int? ?? 0,
      animeId: json['anime_id'] as int? ?? 0,
      titleRomaji: json['title_romaji'] as String? ?? 'Unknown Title',
      titleEnglish: json['title_english'] as String?,
      coverImage: resolveMediaUrl(
        json['cover_image_large'] ??
            json['cover_image_medium'] ??
            json['cover_image'],
      ),
      bannerImage: resolveMediaUrl(json['banner_image']),
      format: json['format'] as String?,
      genres: (json['genres'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      availableLanguages: (json['available_languages'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      watchPlatforms: (json['watch_platforms'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isDubbed: (json['is_dubbed'] as bool?) ?? false,
      averageScore: ((json['avg_score'] ?? json['average_score']) as num?)?.toDouble(),
    );
  }
}
