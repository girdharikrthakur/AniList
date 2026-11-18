import 'package:anitrack/shared/models/anime_model.dart';

class VibeAnimeResultModel {
  final AnimeModel anime;
  final int matchScore;
  final String vibeDescriptor;
  final List<String> reasons;

  const VibeAnimeResultModel({
    required this.anime,
    required this.matchScore,
    required this.vibeDescriptor,
    this.reasons = const [],
  });

  factory VibeAnimeResultModel.fromJson(Map<String, dynamic> json) {
    return VibeAnimeResultModel(
      anime: AnimeModel.fromJson(json['anime'] as Map<String, dynamic>),
      matchScore: json['match_score'] as int? ?? 80,
      vibeDescriptor: json['vibe_descriptor'] as String? ?? 'Atmospheric Match',
      reasons: (json['reasons'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

class VibeSearchResponseModel {
  final String interpretedVibe;
  final List<String> dominantGenres;
  final List<String> matchedTags;
  final List<VibeAnimeResultModel> results;

  const VibeSearchResponseModel({
    required this.interpretedVibe,
    this.dominantGenres = const [],
    this.matchedTags = const [],
    this.results = const [],
  });

  factory VibeSearchResponseModel.fromJson(Map<String, dynamic> json) {
    final rawResults = (json['results'] as List<dynamic>?) ?? [];
    return VibeSearchResponseModel(
      interpretedVibe: json['interpreted_vibe'] as String? ?? '',
      dominantGenres: (json['dominant_genres'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      matchedTags: (json['matched_tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      results: rawResults.map((e) => VibeAnimeResultModel.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}
