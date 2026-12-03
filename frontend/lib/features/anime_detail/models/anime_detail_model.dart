import 'package:anitrack/shared/models/anime_model.dart';

class VoiceActorModel {
  final int id;
  final String nameFull;
  final String? imageUrl;
  final String language;

  const VoiceActorModel({
    required this.id,
    required this.nameFull,
    this.imageUrl,
    required this.language,
  });

  factory VoiceActorModel.fromJson(Map<String, dynamic> json) {
    return VoiceActorModel(
      id: json['id'] as int,
      nameFull: (json['name_full'] as String?) ?? 'Unknown',
      imageUrl: resolveMediaUrl(json['image_url']),
      language: (json['language'] as String?) ?? 'Japanese',
    );
  }
}

class CharacterModel {
  final int id;
  final String nameFull;
  final String? nameNative;
  final String? imageUrl;
  final String role;
  final int favorites;
  final List<VoiceActorModel> voiceActors;

  const CharacterModel({
    required this.id,
    required this.nameFull,
    this.nameNative,
    this.imageUrl,
    required this.role,
    this.favorites = 0,
    this.voiceActors = const [],
  });

  factory CharacterModel.fromJson(Map<String, dynamic> json) {
    final rawVas = (json['voice_actors'] as List<dynamic>?) ?? [];
    return CharacterModel(
      id: json['id'] as int,
      nameFull: (json['name_full'] as String?) ?? 'Unknown',
      nameNative: json['name_native'] as String?,
      imageUrl: resolveMediaUrl(json['image_url']),
      role: (json['role'] as String?) ?? 'SUPPORTING',
      favorites: (json['favorites'] as int?) ?? 0,
      voiceActors: rawVas.map((e) => VoiceActorModel.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}

class StreamingLinkModel {
  final int id;
  final String site;
  final String url;
  final String? iconUrl;
  final String? color;
  final String type;
  final String? regionCodes;
  final bool isFreeWithAds;
  final List<String> audioLanguages;

  const StreamingLinkModel({
    required this.id,
    required this.site,
    required this.url,
    this.iconUrl,
    this.color,
    this.type = 'streaming',
    this.regionCodes,
    this.isFreeWithAds = false,
    this.audioLanguages = const [],
  });

  static const Set<String> _nonStreamingSites = {
    'official site',
    'twitter',
    'x',
    'instagram',
    'facebook',
    'tiktok',
    'discord',
    'reddit',
    'wikipedia',
    'myanimelist',
    'anilist',
    'anidb',
    'anime news network',
    'ann',
    'kitsu',
    'imdb',
    'tumblr',
  };

  static const List<String> _nonStreamingDomains = [
    'twitter.com',
    'x.com',
    'instagram.com',
    'facebook.com',
    'tiktok.com',
    'discord.gg',
    'discord.com',
    'reddit.com',
    'wikipedia.org',
    'myanimelist.net',
    'anilist.co',
    'anidb.net',
    'animenewsnetwork.com',
    'imdb.com',
  ];

  bool get isWatchPlatform {
    final normType = type.trim().toUpperCase();
    if (normType == 'SOCIAL' || normType == 'INFO') return false;
    final normSite = site.trim().toLowerCase();
    if (url.trim().isEmpty || _nonStreamingSites.contains(normSite)) {
      return false;
    }
    final host = (Uri.tryParse(url)?.host ?? '')
        .toLowerCase()
        .replaceFirst(RegExp(r'^www\.'), '');
    if (host.isNotEmpty &&
        _nonStreamingDomains.any((d) => host == d || host.endsWith('.$d'))) {
      return false;
    }
    return true;
  }

  factory StreamingLinkModel.fromJson(Map<String, dynamic> json) {
    final rawAudio = (json['audio_languages'] as List<dynamic>?) ?? const [];
    return StreamingLinkModel(
      id: json['id'] as int,
      site: (json['site'] as String?) ?? 'Stream',
      url: (json['url'] as String?) ?? '',
      iconUrl: json['icon_url'] as String?,
      color: json['color'] as String?,
      type: (json['type'] as String?) ?? 'streaming',
      regionCodes: json['region_codes'] as String?,
      isFreeWithAds: json['is_free_with_ads'] as bool? ?? false,
      audioLanguages: rawAudio.map((e) => e.toString()).toList(),
    );
  }
}

class AudioTrackModel {
  final int id;
  final String language;
  final String dubStatus;
  final String platform;
  final String verifiedSource;

  const AudioTrackModel({
    required this.id,
    required this.language,
    this.dubStatus = 'CONFIRMED',
    this.platform = '',
    this.verifiedSource = 'anilist_va',
  });

  factory AudioTrackModel.fromJson(Map<String, dynamic> json) {
    return AudioTrackModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      language: (json['language'] as String?) ?? 'Japanese',
      dubStatus: (json['dub_status'] as String?) ?? 'CONFIRMED',
      platform: (json['platform'] as String?) ?? '',
      verifiedSource: (json['verified_source'] as String?) ?? 'anilist_va',
    );
  }
}

class EpisodeItemModel {
  final int id;
  final int number;
  final String? title;
  final String? airDate;
  final bool isFiller;
  final bool isRecap;
  final String canonType;
  final String? synopsis;
  final String? thumbnailUrl;

  const EpisodeItemModel({
    required this.id,
    required this.number,
    this.title,
    this.airDate,
    this.isFiller = false,
    this.isRecap = false,
    this.canonType = 'CANON',
    this.synopsis,
    this.thumbnailUrl,
  });

  factory EpisodeItemModel.fromJson(Map<String, dynamic> json) {
    final isFiller = json['is_filler'] as bool? ?? false;
    final isRecap = json['is_recap'] as bool? ?? false;
    final rawCanonType = (json['canon_type'] as String?)?.toUpperCase();
    final resolvedCanonType = rawCanonType != null && rawCanonType.isNotEmpty
        ? rawCanonType
        : (isRecap ? 'RECAP' : (isFiller ? 'FILLER' : 'CANON'));
    return EpisodeItemModel(
      id: json['id'] as int,
      number: json['number'] as int,
      title: json['title'] as String?,
      airDate: json['air_date'] as String?,
      isFiller: isFiller,
      isRecap: isRecap,
      canonType: resolvedCanonType,
      synopsis: json['synopsis'] as String?,
      thumbnailUrl: resolveMediaUrl(json['thumbnail_url']),
    );
  }
}

class CanonBreakdownModel {
  final int totalEpisodes;
  final int canonEpisodes;
  final int mixedCanonEpisodes;
  final int animeCanonEpisodes;
  final int fillerEpisodes;
  final int recapEpisodes;
  final double fillerPercentage;

  const CanonBreakdownModel({
    this.totalEpisodes = 0,
    this.canonEpisodes = 0,
    this.mixedCanonEpisodes = 0,
    this.animeCanonEpisodes = 0,
    this.fillerEpisodes = 0,
    this.recapEpisodes = 0,
    this.fillerPercentage = 0.0,
  });

  factory CanonBreakdownModel.fromJson(Map<String, dynamic> json) {
    return CanonBreakdownModel(
      totalEpisodes: (json['total_episodes'] as int?) ?? 0,
      canonEpisodes: (json['canon_count'] as int?) ?? (json['canon_episodes'] as int?) ?? 0,
      mixedCanonEpisodes:
          (json['mixed_canon_count'] as int?) ?? (json['mixed_canon_episodes'] as int?) ?? 0,
      animeCanonEpisodes: (json['anime_canon_count'] as int?) ?? 0,
      fillerEpisodes: (json['filler_count'] as int?) ?? (json['filler_episodes'] as int?) ?? 0,
      recapEpisodes: (json['recap_count'] as int?) ?? (json['recap_episodes'] as int?) ?? 0,
      fillerPercentage: (json['filler_percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class StudioModel {
  final int id;
  final String name;
  final bool isAnimationStudio;
  final bool isMain;

  const StudioModel({
    required this.id,
    required this.name,
    this.isAnimationStudio = true,
    this.isMain = false,
  });

  factory StudioModel.fromJson(Map<String, dynamic> json) {
    final studioObj = json['studio'] as Map<String, dynamic>? ?? json;
    return StudioModel(
      id: (studioObj['id'] as int?) ?? 0,
      name: (studioObj['name'] as String?) ?? 'Studio',
      isAnimationStudio: (studioObj['is_animation_studio'] as bool?) ?? true,
      isMain: (json['is_main'] as bool?) ?? false,
    );
  }
}

class AnimeRelationModel {
  final int? animeId;
  final String relation;
  final String title;
  final int? anilistId;
  final int? malId;
  final String? type;
  final String? mediaType;
  final String? status;
  final int? seasonYear;
  final int? episodes;
  final double? avgScore;
  final String? coverImage;
  final String? url;
  final int? storyOrderWeight;
  final bool? isCanon;

  const AnimeRelationModel({
    this.animeId,
    required this.relation,
    required this.title,
    this.anilistId,
    this.malId,
    this.type,
    this.mediaType,
    this.status,
    this.seasonYear,
    this.episodes,
    this.avgScore,
    this.coverImage,
    this.url,
    this.storyOrderWeight,
    this.isCanon,
  });

  bool get isMangaOrNovel =>
      mediaType?.toUpperCase() == 'MANGA' ||
      type?.toUpperCase() == 'MANGA' ||
      type?.toUpperCase() == 'NOVEL' ||
      type?.toUpperCase() == 'ONE_SHOT';

  factory AnimeRelationModel.fromJson(Map<String, dynamic> json) {
    return AnimeRelationModel(
      animeId: json['anime_id'] as int?,
      relation: (json['relation'] as String?) ?? 'Related',
      title: (json['title'] as String?) ?? 'Unknown Title',
      anilistId: json['anilist_id'] as int?,
      malId: json['mal_id'] as int?,
      type: json['type'] as String?,
      mediaType: json['media_type'] as String?,
      status: json['status'] as String?,
      seasonYear: json['season_year'] as int?,
      episodes: json['episodes'] as int?,
      avgScore: (json['avg_score'] as num?)?.toDouble(),
      coverImage: resolveMediaUrl(json['cover_image']),
      url: json['url'] as String?,
      storyOrderWeight: json['story_order_weight'] as int?,
      isCanon: json['is_canon'] as bool?,
    );
  }
}

class NextAiringEpisodeModel {
  final int episode;
  final int airingAt;
  final int timeUntilAiring;

  const NextAiringEpisodeModel({
    required this.episode,
    required this.airingAt,
    required this.timeUntilAiring,
  });

  factory NextAiringEpisodeModel.fromJson(Map<String, dynamic> json) {
    return NextAiringEpisodeModel(
      episode: json['episode'] as int? ?? 1,
      airingAt: json['airing_at'] as int? ?? 0,
      timeUntilAiring: json['time_until_airing'] as int? ?? 0,
    );
  }
}

class ThemeSongsModel {
  final List<String> openings;
  final List<String> endings;

  const ThemeSongsModel({
    this.openings = const [],
    this.endings = const [],
  });

  factory ThemeSongsModel.fromJson(Map<String, dynamic> json) {
    return ThemeSongsModel(
      openings: (json['openings'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      endings: (json['endings'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

class AnimeDetailModel extends AnimeModel {
  final List<CharacterModel> characters;
  final List<StreamingLinkModel> streamingLinks;
  final List<EpisodeItemModel> episodesList;
  final List<String> screenshots;
  final List<AudioTrackModel> audioTracks;
  final List<StudioModel> studios;
  final List<AnimeRelationModel> relations;
  final String? trailerUrl;
  final String? imdbId;
  final double? imdbRating;
  final String? imdbVotes;
  final String? ageRating;
  final String? ageRatingGuide;
  final String? source;
  final bool isCustom;
  final DateTime? fetchedAt;
  final List<String> tags;
  final NextAiringEpisodeModel? nextAiringEpisode;
  final ThemeSongsModel? themes;
  final String? mangaSourceType;
  final String? mangaStartChapter;
  final String? mangaStartVolume;
  final String? mangaAdaptedRange;
  final String? mangaSkippedNotes;
  final String? mangaAdaptationNotes;
  final String? mangaReadUrl;
  final int? mangaSourceAnilistId;
  final String? mangaVerificationSource;
  final String? continuationStatus;
  final CanonBreakdownModel? canonBreakdown;

  bool get hasMangaBridge =>
      (mangaStartChapter != null && mangaStartChapter!.isNotEmpty) ||
      (mangaAdaptedRange != null && mangaAdaptedRange!.isNotEmpty) ||
      (mangaAdaptationNotes != null && mangaAdaptationNotes!.isNotEmpty) ||
      (mangaSkippedNotes != null && mangaSkippedNotes!.isNotEmpty) ||
      (mangaReadUrl != null && mangaReadUrl!.isNotEmpty);

  bool get isContinuationVerified =>
      mangaVerificationSource == 'admin_verified' ||
      mangaVerificationSource == 'verified' ||
      continuationStatus == 'VERIFIED';

  const AnimeDetailModel({
    required super.id,
    super.anilistId,
    super.malId,
    required super.titleRomaji,
    super.titleEnglish,
    super.titleNative,
    super.description,
    super.shortDescription,
    super.coverImageLarge,
    super.coverImageMedium,
    super.bannerImage,
    super.status,
    super.format,
    super.episodes,
    super.duration,
    super.season,
    super.seasonYear,
    super.startDate,
    super.endDate,
    super.airedString,
    super.avgScore,
    super.popularity,
    super.genres = const [],
    this.characters = const [],
    this.streamingLinks = const [],
    this.episodesList = const [],
    this.screenshots = const [],
    super.availableLanguages = const [],
    super.watchPlatforms = const [],
    this.audioTracks = const [],
    this.studios = const [],
    this.relations = const [],
    this.trailerUrl,
    this.imdbId,
    this.imdbRating,
    this.imdbVotes,
    this.ageRating,
    this.ageRatingGuide,
    this.source,
    this.isCustom = false,
    this.fetchedAt,
    this.tags = const [],
    this.nextAiringEpisode,
    this.themes,
    this.mangaSourceType,
    this.mangaStartChapter,
    this.mangaStartVolume,
    this.mangaAdaptedRange,
    this.mangaSkippedNotes,
    this.mangaAdaptationNotes,
    this.mangaReadUrl,
    this.mangaSourceAnilistId,
    this.mangaVerificationSource,
    this.continuationStatus,
    this.canonBreakdown,
  });

  /// True when non-custom anime data is missing core fields or has broken placeholders.
  bool get needsMetadataHeal {
    if (isCustom) return false;
    final hasDeadCover = coverImageLarge?.contains('lawMgsuXDxIC') ?? false;
    final missingDesc = description == null || description!.trim().isEmpty;
    final missingCover = coverImageLarge == null || coverImageLarge!.trim().isEmpty;
    return hasDeadCover ||
        missingDesc ||
        missingCover ||
        genres.isEmpty ||
        studios.isEmpty ||
        characters.isEmpty;
  }

  String? get mainStudioName {
    if (studios.isEmpty) return null;
    final main = studios.where((s) => s.isMain);
    if (main.isNotEmpty) return main.first.name;
    return studios.first.name;
  }

  factory AnimeDetailModel.fromJson(Map<String, dynamic> json) {
    final base = AnimeModel.fromJson(json);

    final rawChars = (json['characters'] as List<dynamic>?) ?? [];
    final rawStreams = (json['streaming_links'] as List<dynamic>?) ?? [];
    final rawEps = (json['episodes_list'] as List<dynamic>?) ?? [];
    final rawScreenshots = (json['screenshots'] as List<dynamic>?) ?? [];
    final rawAudioTracks = (json['audio_tracks'] as List<dynamic>?) ?? [];
    final rawStudios = (json['studios'] as List<dynamic>?) ?? [];
    final rawRelations = (json['relations'] as List<dynamic>?) ?? [];
    final rawTags = (json['tags'] as List<dynamic>?) ?? [];

    return AnimeDetailModel(
      id: base.id,
      anilistId: base.anilistId,
      malId: base.malId,
      titleRomaji: base.titleRomaji,
      titleEnglish: base.titleEnglish,
      titleNative: base.titleNative,
      description: base.description,
      shortDescription: base.shortDescription,
      coverImageLarge: base.coverImageLarge,
      coverImageMedium: base.coverImageMedium,
      bannerImage: base.bannerImage,
      status: base.status,
      format: base.format,
      episodes: base.episodes,
      duration: base.duration,
      season: base.season,
      seasonYear: base.seasonYear,
      startDate: base.startDate,
      endDate: base.endDate,
      airedString: base.airedString,
      avgScore: base.avgScore,
      popularity: base.popularity,
      genres: base.genres,
      characters: rawChars.map((e) => CharacterModel.fromJson(e as Map<String, dynamic>)).toList(),
      streamingLinks: rawStreams.map((e) => StreamingLinkModel.fromJson(e as Map<String, dynamic>)).toList(),
      episodesList: rawEps.map((e) => EpisodeItemModel.fromJson(e as Map<String, dynamic>)).toList(),
      screenshots: rawScreenshots
          .map((e) => resolveMediaUrl(e) ?? e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      availableLanguages: base.availableLanguages,
      watchPlatforms: base.watchPlatforms,
      audioTracks: rawAudioTracks
          .whereType<Map>()
          .map((e) => AudioTrackModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      studios: rawStudios.map((e) => StudioModel.fromJson(e as Map<String, dynamic>)).toList(),
      relations: rawRelations.map((e) => AnimeRelationModel.fromJson(e as Map<String, dynamic>)).toList(),
      trailerUrl: json['trailer_url'] as String?,
      imdbId: json['imdb_id'] as String?,
      imdbRating: (json['imdb_rating'] as num?)?.toDouble(),
      imdbVotes: json['imdb_votes'] as String?,
      ageRating: json['age_rating'] as String?,
      ageRatingGuide: json['age_rating_guide'] as String?,
      source: json['source'] as String?,
      isCustom: (json['is_custom'] as bool?) ?? (json['source'] == 'custom'),
      fetchedAt: json['fetched_at'] is String
          ? DateTime.tryParse(json['fetched_at'] as String)
          : null,
      tags: rawTags.map((e) => e.toString()).toList(),
      nextAiringEpisode: json['next_airing_episode'] is Map<String, dynamic>
          ? NextAiringEpisodeModel.fromJson(json['next_airing_episode'] as Map<String, dynamic>)
          : null,
      themes: json['themes'] is Map<String, dynamic>
          ? ThemeSongsModel.fromJson(json['themes'] as Map<String, dynamic>)
          : null,
      mangaSourceType: json['manga_source_type'] as String?,
      mangaStartChapter: json['manga_start_chapter'] as String?,
      mangaStartVolume: json['manga_start_volume'] as String?,
      mangaAdaptedRange: json['manga_adapted_range'] as String?,
      mangaSkippedNotes: json['manga_skipped_notes'] as String?,
      mangaAdaptationNotes: json['manga_adaptation_notes'] as String?,
      mangaReadUrl: json['manga_read_url'] as String?,
      mangaSourceAnilistId: json['manga_source_anilist_id'] as int?,
      mangaVerificationSource: json['manga_verification_source'] as String?,
      continuationStatus: json['continuation_status'] as String?,
      canonBreakdown: json['canon_breakdown'] is Map
          ? CanonBreakdownModel.fromJson(
              Map<String, dynamic>.from(json['canon_breakdown'] as Map),
            )
          : null,
    );
  }
}
