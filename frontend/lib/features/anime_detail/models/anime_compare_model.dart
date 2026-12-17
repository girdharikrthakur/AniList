import 'package:anitrack/shared/models/anime_model.dart';

class AnimeComparisonItemModel {
  final int id;
  final String title;
  final String? titleEnglish;
  final String? coverImage;
  final String? bannerImage;
  final double? score;
  final int? popularity;
  final int? episodes;
  final int? duration;
  final double totalHours;
  final String? status;
  final String? format;
  final int? seasonYear;
  final List<String> studios;
  final List<String> genres;

  const AnimeComparisonItemModel({
    required this.id,
    required this.title,
    this.titleEnglish,
    this.coverImage,
    this.bannerImage,
    this.score,
    this.popularity,
    this.episodes,
    this.duration,
    required this.totalHours,
    this.status,
    this.format,
    this.seasonYear,
    this.studios = const [],
    this.genres = const [],
  });

  factory AnimeComparisonItemModel.fromJson(Map<String, dynamic> json) {
    final rawStudios = (json['studios'] as List<dynamic>?) ?? [];
    final rawGenres = (json['genres'] as List<dynamic>?) ?? [];
    return AnimeComparisonItemModel(
      id: json['id'] as int,
      title: json['title'] as String? ?? 'Anime',
      titleEnglish: json['title_english'] as String?,
      coverImage: resolveMediaUrl(json['cover_image']),
      bannerImage: resolveMediaUrl(json['banner_image']),
      score: (json['score'] as num?)?.toDouble(),
      popularity: json['popularity'] as int?,
      episodes: json['episodes'] as int?,
      duration: json['duration'] as int?,
      totalHours: (json['total_hours'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] as String?,
      format: json['format'] as String?,
      seasonYear: json['season_year'] as int?,
      studios: rawStudios.map((e) => e.toString()).toList(),
      genres: rawGenres.map((e) => e.toString()).toList(),
    );
  }
}

class AnimeComparisonResponseModel {
  final AnimeComparisonItemModel anime1;
  final AnimeComparisonItemModel anime2;
  final int? scoreWinnerId;
  final int? popularityWinnerId;
  final int? episodesWinnerId;
  final String verdict;

  const AnimeComparisonResponseModel({
    required this.anime1,
    required this.anime2,
    this.scoreWinnerId,
    this.popularityWinnerId,
    this.episodesWinnerId,
    required this.verdict,
  });

  factory AnimeComparisonResponseModel.fromJson(Map<String, dynamic> json) {
    return AnimeComparisonResponseModel(
      anime1: AnimeComparisonItemModel.fromJson(json['anime1'] as Map<String, dynamic>),
      anime2: AnimeComparisonItemModel.fromJson(json['anime2'] as Map<String, dynamic>),
      scoreWinnerId: json['score_winner_id'] as int?,
      popularityWinnerId: json['popularity_winner_id'] as int?,
      episodesWinnerId: json['episodes_winner_id'] as int?,
      verdict: json['verdict'] as String? ?? 'Side-by-side comparison matrix',
    );
  }
}
