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
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int? anilistEntryId;
  final String syncStatus;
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
    this.startedAt,
    this.completedAt,
    this.anilistEntryId,
    this.syncStatus = 'LOCAL_ONLY',
    required this.anime,
  });

  WatchlistEntryModel copyWith({
    String? status,
    int? progress,
    double? score,
    bool clearScore = false,
    String? notes,
    bool? isPrivate,
    int? totalRewatches,
    DateTime? startedAt,
    bool clearStartedAt = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    int? anilistEntryId,
    String? syncStatus,
  }) {
    return WatchlistEntryModel(
      id: id,
      userId: userId,
      animeId: animeId,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      totalRewatches: totalRewatches ?? this.totalRewatches,
      score: clearScore ? null : (score ?? this.score),
      notes: notes ?? this.notes,
      isPrivate: isPrivate ?? this.isPrivate,
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      anilistEntryId: anilistEntryId ?? this.anilistEntryId,
      syncStatus: syncStatus ?? this.syncStatus,
      anime: anime,
    );
  }

  factory WatchlistEntryModel.fromJson(Map<String, dynamic> json) {
    final rawStarted = json['started_at'] as String?;
    final rawCompleted = json['completed_at'] as String?;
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
      startedAt: rawStarted != null ? DateTime.tryParse(rawStarted)?.toUtc() : null,
      completedAt: rawCompleted != null ? DateTime.tryParse(rawCompleted)?.toUtc() : null,
      anilistEntryId: (json['anilist_entry_id'] as num?)?.toInt(),
      syncStatus: json['sync_status'] as String? ?? 'LOCAL_ONLY',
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
      if (startedAt != null) 'started_at': startedAt!.toIso8601String(),
      if (completedAt != null) 'completed_at': completedAt!.toIso8601String(),
      if (anilistEntryId != null) 'anilist_entry_id': anilistEntryId,
      'sync_status': syncStatus,
      'anime': anime.toJson(),
    };
  }
}

class AniListSyncConflictModel {
  final int animeId;
  final int? anilistId;
  final String title;
  final String localStatus;
  final int localProgress;
  final double? localScore;
  final String remoteStatus;
  final int remoteProgress;
  final double? remoteScore;

  const AniListSyncConflictModel({
    required this.animeId,
    this.anilistId,
    required this.title,
    required this.localStatus,
    required this.localProgress,
    this.localScore,
    required this.remoteStatus,
    required this.remoteProgress,
    this.remoteScore,
  });

  factory AniListSyncConflictModel.fromJson(Map<String, dynamic> json) {
    return AniListSyncConflictModel(
      animeId: (json['anime_id'] as num).toInt(),
      anilistId: (json['anilist_id'] as num?)?.toInt(),
      title: json['title'] as String? ?? 'Anime',
      localStatus: json['local_status'] as String? ?? 'PLAN_TO_WATCH',
      localProgress: (json['local_progress'] as num?)?.toInt() ?? 0,
      localScore: (json['local_score'] as num?)?.toDouble(),
      remoteStatus: json['remote_status'] as String? ?? 'PLAN_TO_WATCH',
      remoteProgress: (json['remote_progress'] as num?)?.toInt() ?? 0,
      remoteScore: (json['remote_score'] as num?)?.toDouble(),
    );
  }
}

class AniListSyncResultModel {
  final int pulledCount;
  final int pushedCount;
  final int createdLocal;
  final int updatedLocal;
  final int updatedRemote;
  final List<AniListSyncConflictModel> conflicts;
  final List<String> errors;

  const AniListSyncResultModel({
    this.pulledCount = 0,
    this.pushedCount = 0,
    this.createdLocal = 0,
    this.updatedLocal = 0,
    this.updatedRemote = 0,
    this.conflicts = const [],
    this.errors = const [],
  });

  factory AniListSyncResultModel.fromJson(Map<String, dynamic> json) {
    final rawConflicts = (json['conflicts'] as List<dynamic>?) ?? const [];
    final rawErrors = (json['errors'] as List<dynamic>?) ?? const [];
    return AniListSyncResultModel(
      pulledCount: (json['pulled_count'] as num?)?.toInt() ?? 0,
      pushedCount: (json['pushed_count'] as num?)?.toInt() ?? 0,
      createdLocal: (json['created_local'] as num?)?.toInt() ?? 0,
      updatedLocal: (json['updated_local'] as num?)?.toInt() ?? 0,
      updatedRemote: (json['updated_remote'] as num?)?.toInt() ?? 0,
      conflicts: rawConflicts
          .whereType<Map>()
          .map((e) => AniListSyncConflictModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      errors: rawErrors.map((e) => e.toString()).toList(),
    );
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

  Map<String, dynamic> toJson() {
    return {
      'items': items.map((e) => e.toJson()).toList(),
      'total': total,
      'by_status': byStatus,
      'mean_score': meanScore,
      'episodes_watched': episodesWatched,
    };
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
