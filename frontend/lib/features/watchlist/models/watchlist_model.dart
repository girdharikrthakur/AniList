import 'package:anitrack/shared/models/anime_model.dart';

class WatchlistEntryModel {
  final int id;
  final int userId;
  final int animeId;
  final String status;
  final int progress;
  final int totalRewatches;
  final double? score;
  final String? notes;
  final bool isPrivate;
  final AnimeModel anime;

  const WatchlistEntryModel({
    required this.id,
    required this.userId,
    required this.animeId,
    required this.status,
    required this.progress,
    this.totalRewatches = 0,
    this.score,
    this.notes,
    this.isPrivate = false,
    required this.anime,
  });

  WatchlistEntryModel copyWith({
    String? status,
    int? progress,
    double? score,
    String? notes,
    bool? isPrivate,
    int? totalRewatches,
  }) {
    return WatchlistEntryModel(
      id: id,
      userId: userId,
      animeId: animeId,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      totalRewatches: totalRewatches ?? this.totalRewatches,
      score: score ?? this.score,
      notes: notes ?? this.notes,
      isPrivate: isPrivate ?? this.isPrivate,
      anime: anime,
    );
  }

  factory WatchlistEntryModel.fromJson(Map<String, dynamic> json) {
    return WatchlistEntryModel(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      animeId: json['anime_id'] as int,
      status: json['status'] as String,
      progress: json['progress'] as int? ?? 0,
      totalRewatches: json['total_rewatches'] as int? ?? 0,
      score: (json['score'] as num?)?.toDouble(),
      notes: json['notes'] as String?,
      isPrivate: json['is_private'] as bool? ?? false,
      anime: AnimeModel.fromJson(json['anime'] as Map<String, dynamic>),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'anime_id': animeId,
      'status': status,
      'progress': progress,
      'total_rewatches': totalRewatches,
      'score': score,
      'notes': notes,
      'is_private': isPrivate,
      'anime': anime.toJson(),
    };
  }
}

class WatchlistSummaryModel {
  final List<WatchlistEntryModel> items;
  final int total;
  final Map<String, int> byStatus;
  final double? meanScore;
  final int episodesWatched;

  const WatchlistSummaryModel({
    required this.items,
    required this.total,
    required this.byStatus,
    this.meanScore,
    required this.episodesWatched,
  });

  factory WatchlistSummaryModel.empty() {
    return const WatchlistSummaryModel(
      items: [],
      total: 0,
      byStatus: {},
      meanScore: null,
      episodesWatched: 0,
    );
  }

  factory WatchlistSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? [];
    final items = rawItems
        .map((e) => WatchlistEntryModel.fromJson(e as Map<String, dynamic>))
        .toList();

    final rawByStatus = (json['by_status'] as Map<String, dynamic>?) ?? {};
    final byStatus = rawByStatus.map((k, v) => MapEntry(k, v as int));

    return WatchlistSummaryModel(
      items: items,
      total: json['total'] as int? ?? items.length,
      byStatus: byStatus,
      meanScore: (json['mean_score'] as num?)?.toDouble(),
      episodesWatched: json['episodes_watched'] as int? ?? 0,
    );
  }
}

class WatchlistStatsModel {
  final int totalAnime;
  final int totalEpisodes;
  final double daysWatched;
  final double hoursWatched;
  final double? meanScore;
  final Map<String, int> byStatus;
  final Map<String, int> byGenre;
  final Map<String, int> byFormat;

  const WatchlistStatsModel({
    required this.totalAnime,
    required this.totalEpisodes,
    required this.daysWatched,
    required this.hoursWatched,
    this.meanScore,
    required this.byStatus,
    required this.byGenre,
    required this.byFormat,
  });

  factory WatchlistStatsModel.empty() {
    return const WatchlistStatsModel(
      totalAnime: 0,
      totalEpisodes: 0,
      daysWatched: 0.0,
      hoursWatched: 0.0,
      meanScore: null,
      byStatus: {},
      byGenre: {},
      byFormat: {},
    );
  }

  factory WatchlistStatsModel.fromJson(Map<String, dynamic> json) {
    final rawByStatus = (json['by_status'] as Map<String, dynamic>?) ?? {};
    final rawByGenre = (json['by_genre'] as Map<String, dynamic>?) ?? {};
    final rawByFormat = (json['by_format'] as Map<String, dynamic>?) ?? {};

    return WatchlistStatsModel(
      totalAnime: json['total_anime'] as int? ?? 0,
      totalEpisodes: json['total_episodes'] as int? ?? 0,
      daysWatched: (json['days_watched'] as num?)?.toDouble() ?? 0.0,
      hoursWatched: (json['hours_watched'] as num?)?.toDouble() ?? 0.0,
      meanScore: (json['mean_score'] as num?)?.toDouble(),
      byStatus: rawByStatus.map((k, v) => MapEntry(k, (v as num).toInt())),
      byGenre: rawByGenre.map((k, v) => MapEntry(k, (v as num).toInt())),
      byFormat: rawByFormat.map((k, v) => MapEntry(k, (v as num).toInt())),
    );
  }
}
