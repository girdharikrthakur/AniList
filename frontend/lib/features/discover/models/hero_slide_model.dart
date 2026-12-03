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

  bool get is18Plus => genres.any(
        (g) => const {'hentai', 'erotica'}.contains(g.trim().toLowerCase()),
      );

  static String _pickSlideTitle(String? primary, String? secondary) {
    for (final candidate in [primary, secondary]) {
      if (candidate == null) continue;
      final trimmed = candidate.trim();
      final lower = trimmed.toLowerCase();
      if (trimmed.isNotEmpty && lower != 'unknown' && lower != 'n/a') {
        return trimmed;
      }
    }
    return 'Upcoming Release';
  }

  factory HeroSlideModel.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'] as String?;
    final rawSecondary = json['title_secondary'] as String?;
    return HeroSlideModel(
      id: json['id'] as int,
      title: _pickSlideTitle(rawTitle, rawSecondary),
      titleSecondary: rawSecondary,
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
