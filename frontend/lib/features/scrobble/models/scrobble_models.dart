import 'package:anitrack/shared/models/anime_model.dart';

class ScrobbleTokenItem {
  final int id;
  final String name;
  final String tokenPrefix;
  final String scopes;
  final bool isRevoked;
  final DateTime? expiresAt;
  final DateTime? lastUsedAt;
  final DateTime createdAt;

  const ScrobbleTokenItem({
    required this.id,
    required this.name,
    required this.tokenPrefix,
    required this.scopes,
    required this.isRevoked,
    this.expiresAt,
    this.lastUsedAt,
    required this.createdAt,
  });

  factory ScrobbleTokenItem.fromJson(Map<String, dynamic> json) {
    return ScrobbleTokenItem(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? 'Token',
      tokenPrefix: (json['token_prefix'] as String?) ?? '',
      scopes: (json['scopes'] as String?) ?? 'scrobble:write',
      isRevoked: json['is_revoked'] as bool? ?? false,
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'] as String)
          : null,
      lastUsedAt: json['last_used_at'] != null
          ? DateTime.tryParse(json['last_used_at'] as String)
          : null,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class ScrobbleTokenCreated extends ScrobbleTokenItem {
  final String rawToken;

  const ScrobbleTokenCreated({
    required super.id,
    required super.name,
    required super.tokenPrefix,
    required super.scopes,
    required super.isRevoked,
    super.expiresAt,
    super.lastUsedAt,
    required super.createdAt,
    required this.rawToken,
  });

  factory ScrobbleTokenCreated.fromJson(Map<String, dynamic> json) {
    final base = ScrobbleTokenItem.fromJson(json);
    return ScrobbleTokenCreated(
      id: base.id,
      name: base.name,
      tokenPrefix: base.tokenPrefix,
      scopes: base.scopes,
      isRevoked: base.isRevoked,
      expiresAt: base.expiresAt,
      lastUsedAt: base.lastUsedAt,
      createdAt: base.createdAt,
      rawToken: (json['raw_token'] as String?) ?? '',
    );
  }
}

class ScrobbleWebhookItem {
  final int id;
  final String provider;
  final String label;
  final String webhookId;
  final String webhookPath;
  final bool isActive;
  final DateTime? lastEventAt;
  final DateTime createdAt;

  const ScrobbleWebhookItem({
    required this.id,
    required this.provider,
    required this.label,
    required this.webhookId,
    required this.webhookPath,
    required this.isActive,
    this.lastEventAt,
    required this.createdAt,
  });

  factory ScrobbleWebhookItem.fromJson(Map<String, dynamic> json) {
    return ScrobbleWebhookItem(
      id: (json['id'] as num).toInt(),
      provider: (json['provider'] as String?) ?? 'plex',
      label: (json['label'] as String?) ?? '',
      webhookId: (json['webhook_id'] as String?) ?? '',
      webhookPath: (json['webhook_path'] as String?) ?? '',
      isActive: json['is_active'] as bool? ?? true,
      lastEventAt: json['last_event_at'] != null
          ? DateTime.tryParse(json['last_event_at'] as String)
          : null,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class ScrobbleWebhookCreated extends ScrobbleWebhookItem {
  final String secret;

  const ScrobbleWebhookCreated({
    required super.id,
    required super.provider,
    required super.label,
    required super.webhookId,
    required super.webhookPath,
    required super.isActive,
    super.lastEventAt,
    required super.createdAt,
    required this.secret,
  });

  factory ScrobbleWebhookCreated.fromJson(Map<String, dynamic> json) {
    final base = ScrobbleWebhookItem.fromJson(json);
    return ScrobbleWebhookCreated(
      id: base.id,
      provider: base.provider,
      label: base.label,
      webhookId: base.webhookId,
      webhookPath: base.webhookPath,
      isActive: base.isActive,
      lastEventAt: base.lastEventAt,
      createdAt: base.createdAt,
      secret: (json['secret'] as String?) ?? '',
    );
  }
}

class ScrobbleCandidateItem {
  final int animeId;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImage;
  final String? format;
  final int? episodes;
  final int? seasonYear;
  final double score;

  const ScrobbleCandidateItem({
    required this.animeId,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImage,
    this.format,
    this.episodes,
    this.seasonYear,
    required this.score,
  });

  factory ScrobbleCandidateItem.fromJson(Map<String, dynamic> json) {
    return ScrobbleCandidateItem(
      animeId: (json['anime_id'] as num).toInt(),
      titleRomaji: (json['title_romaji'] as String?) ?? 'Unknown',
      titleEnglish: json['title_english'] as String?,
      coverImage: resolveMediaUrl(json['cover_image']),
      format: json['format'] as String?,
      episodes: (json['episodes'] as num?)?.toInt(),
      seasonYear: (json['season_year'] as num?)?.toInt(),
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ScrobbleEventItem {
  final int id;
  final int userId;
  final int? animeId;
  final String? animeTitle;
  final String? animeCoverImage;
  final String provider;
  final String? providerSeriesId;
  final String rawTitle;
  final int? seasonNumber;
  final int parsedEpisode;
  final int? appliedEpisode;
  final double progressPercent;
  final int watchedSeconds;
  final int? durationSeconds;
  final String status;
  final double? confidence;
  final String? previousWatchlistStatus;
  final int? previousProgress;
  final String? reason;
  final List<ScrobbleCandidateItem> candidates;
  final DateTime createdAt;

  const ScrobbleEventItem({
    required this.id,
    required this.userId,
    this.animeId,
    this.animeTitle,
    this.animeCoverImage,
    required this.provider,
    this.providerSeriesId,
    required this.rawTitle,
    this.seasonNumber,
    required this.parsedEpisode,
    this.appliedEpisode,
    required this.progressPercent,
    required this.watchedSeconds,
    this.durationSeconds,
    required this.status,
    this.confidence,
    this.previousWatchlistStatus,
    this.previousProgress,
    this.reason,
    this.candidates = const [],
    required this.createdAt,
  });

  factory ScrobbleEventItem.fromJson(Map<String, dynamic> json) {
    final rawCandidates = json['candidates'];
    final parsedCandidates = rawCandidates is List
        ? rawCandidates
            .whereType<Map>()
            .map((e) => ScrobbleCandidateItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <ScrobbleCandidateItem>[];
    return ScrobbleEventItem(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num).toInt(),
      animeId: (json['anime_id'] as num?)?.toInt(),
      animeTitle: json['anime_title'] as String?,
      animeCoverImage: resolveMediaUrl(json['anime_cover_image']),
      provider: (json['provider'] as String?) ?? 'unknown',
      providerSeriesId: json['provider_series_id'] as String?,
      rawTitle: (json['raw_title'] as String?) ?? '',
      seasonNumber: (json['season_number'] as num?)?.toInt(),
      parsedEpisode: (json['parsed_episode'] as num?)?.toInt() ?? 1,
      appliedEpisode: (json['applied_episode'] as num?)?.toInt(),
      progressPercent: (json['progress_percent'] as num?)?.toDouble() ?? 0.0,
      watchedSeconds: (json['watched_seconds'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['duration_seconds'] as num?)?.toInt(),
      status: (json['status'] as String?) ?? 'UNKNOWN',
      confidence: (json['confidence'] as num?)?.toDouble(),
      previousWatchlistStatus: json['previous_watchlist_status'] as String?,
      previousProgress: (json['previous_progress'] as num?)?.toInt(),
      reason: json['reason'] as String?,
      candidates: parsedCandidates,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class ScrobbleMappingItem {
  final int id;
  final String provider;
  final String providerSeriesId;
  final int animeId;
  final String animeTitle;
  final int? seasonNumber;
  final int episodeOffset;
  final double confidence;
  final bool verifiedByUser;
  final DateTime createdAt;

  const ScrobbleMappingItem({
    required this.id,
    required this.provider,
    required this.providerSeriesId,
    required this.animeId,
    required this.animeTitle,
    this.seasonNumber,
    required this.episodeOffset,
    required this.confidence,
    required this.verifiedByUser,
    required this.createdAt,
  });

  factory ScrobbleMappingItem.fromJson(Map<String, dynamic> json) {
    return ScrobbleMappingItem(
      id: (json['id'] as num).toInt(),
      provider: (json['provider'] as String?) ?? '',
      providerSeriesId: (json['provider_series_id'] as String?) ?? '',
      animeId: (json['anime_id'] as num).toInt(),
      animeTitle: (json['anime_title'] as String?) ?? '',
      seasonNumber: (json['season_number'] as num?)?.toInt(),
      episodeOffset: (json['episode_offset'] as num?)?.toInt() ?? 0,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
      verifiedByUser: json['verified_by_user'] as bool? ?? true,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
