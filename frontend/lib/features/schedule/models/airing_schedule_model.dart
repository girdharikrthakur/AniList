import 'package:anitrack/shared/models/anime_model.dart';

class AiringScheduleItem {
  final int id;
  final int episode;
  final int? episodes;
  final int airingAt;
  final int timeUntilAiring;
  final int animeId;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImage;
  final String? bannerImage;
  final String? format;
  final String? season;
  final int? seasonYear;
  final List<String> genres;
  final List<String> availableLanguages;
  final List<String> watchPlatforms;
  final bool isDubbed;
  final double? averageScore;

  AiringScheduleItem({
    required this.id,
    required this.episode,
    this.episodes,
    required this.airingAt,
    required this.timeUntilAiring,
    required this.animeId,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImage,
    this.bannerImage,
    this.format,
    this.season,
    this.seasonYear,
    required this.genres,
    this.availableLanguages = const [],
    this.watchPlatforms = const [],
    this.isDubbed = false,
    this.averageScore,
  });

  /// Returns a concise anime season/cour display label (e.g. `S2 · Spring 2026`
  /// or `Spring 2026`), falling back to the airing quarter when metadata omits season.
  String get seasonDisplayLabel {
    final seqMatch = RegExp(
      r'\b(?:Season\s+(\d+)|Part\s+(\d+)|(\d+)(?:st|nd|rd|th)\s+Season)\b',
      caseSensitive: false,
    ).firstMatch(displayTitle);
    String? courTag;
    if (seqMatch != null) {
      if (seqMatch.group(1) != null) {
        courTag = 'S${seqMatch.group(1)}';
      } else if (seqMatch.group(2) != null) {
        courTag = 'Pt ${seqMatch.group(2)}';
      } else if (seqMatch.group(3) != null) {
        courTag = 'S${seqMatch.group(3)}';
      }
    }

    final normalizedSeason = season?.trim().toUpperCase();
    final seasonName = switch (normalizedSeason) {
      'WINTER' => 'Winter',
      'SPRING' => 'Spring',
      'SUMMER' => 'Summer',
      'FALL' || 'AUTUMN' => 'Fall',
      _ => () {
        final month = airingDateTime.month;
        if (month <= 3) return 'Winter';
        if (month <= 6) return 'Spring';
        if (month <= 9) return 'Summer';
        return 'Fall';
      }(),
    };
    final year = seasonYear ?? airingDateTime.year;
    final broadcastSeason = '$seasonName $year';
    return courTag != null ? '$courTag · $broadcastSeason' : broadcastSeason;
  }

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
      episodes: (json['episodes'] as num?)?.toInt(),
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
      season: json['season'] as String?,
      seasonYear: (json['season_year'] as num?)?.toInt(),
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
