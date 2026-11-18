import 'package:anitrack/shared/models/anime_model.dart';

class HeroSlideModel {
  final int id;
  final String title;
  final String? titleSecondary;
  final String? shortDescription;
  final String? bannerImage;
  final String? coverImage;
  final double? avgScore;
  final String category;
  final String badgeLabel;
  final String? format;
  final int? episodes;
  final List<String> genres;

  const HeroSlideModel({
    required this.id,
    required this.title,
    this.titleSecondary,
    this.shortDescription,
    this.bannerImage,
    this.coverImage,
    this.avgScore,
    required this.category,
    required this.badgeLabel,
    this.format,
    this.episodes,
    this.genres = const [],
  });

  factory HeroSlideModel.fromJson(Map<String, dynamic> json) {
    return HeroSlideModel(
      id: json['id'] as int,
      title: (json['title'] as String?) ?? 'Unknown',
      titleSecondary: json['title_secondary'] as String?,
      shortDescription: json['short_description'] as String?,
      bannerImage: resolveMediaUrl(json['banner_image']),
      coverImage: resolveMediaUrl(json['cover_image']),
      avgScore: (json['avg_score'] as num?)?.toDouble(),
      category: (json['category'] as String?) ?? 'TRENDING',
      badgeLabel: (json['badge_label'] as String?) ?? 'FEATURED',
      format: json['format'] as String?,
      episodes: json['episodes'] as int?,
      genres: (json['genres'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}
