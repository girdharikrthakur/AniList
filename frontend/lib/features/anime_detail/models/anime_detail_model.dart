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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_full': nameFull,
        'image_url': imageUrl,
        'language': language,
      };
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_full': nameFull,
        'name_native': nameNative,
        'image_url': imageUrl,
        'role': role,
        'favorites': favorites,
        'voice_actors': voiceActors.map((v) => v.toJson()).toList(),
      };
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'site': site,
        'url': url,
        'icon_url': iconUrl,
        'color': color,
        'type': type,
        'region_codes': regionCodes,
        'is_free_with_ads': isFreeWithAds,
        'audio_languages': audioLanguages,
      };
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'language': language,
        'dub_status': dubStatus,
        'platform': platform,
        'verified_source': verifiedSource,
      };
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'number': number,
        'title': title,
        'air_date': airDate,
        'is_filler': isFiller,
        'is_recap': isRecap,
        'canon_type': canonType,
        'synopsis': synopsis,
        'thumbnail_url': thumbnailUrl,
      };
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

  Map<String, dynamic> toJson() => {
        'total_episodes': totalEpisodes,
        'canon_count': canonEpisodes,
        'mixed_canon_count': mixedCanonEpisodes,
        'anime_canon_count': animeCanonEpisodes,
        'filler_count': fillerEpisodes,
        'recap_count': recapEpisodes,
        'filler_percentage': fillerPercentage,
      };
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

  Map<String, dynamic> toJson() => {
        'studio': {
          'id': id,
          'name': name,
          'is_animation_studio': isAnimationStudio,
        },
        'is_main': isMain,
      };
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

  static const Set<String> _printMediaTypes = {
    'MANGA',
    'NOVEL',
    'LIGHT NOVEL',
    'LIGHT_NOVEL',
    'ONE_SHOT',
    'ONE-SHOT',
    'MANHWA',
    'MANHUA',
    'DOUJINSHI',
  };

  bool get isMangaOrNovel {
    final normalizedMedia = mediaType?.toUpperCase().trim();
    final normalizedType = type?.toUpperCase().trim();
    return (normalizedMedia != null && _printMediaTypes.contains(normalizedMedia)) ||
        (normalizedType != null && _printMediaTypes.contains(normalizedType));
  }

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

  Map<String, dynamic> toJson() => {
        'anime_id': animeId,
        'relation': relation,
        'title': title,
        'anilist_id': anilistId,
        'mal_id': malId,
        'type': type,
        'media_type': mediaType,
        'status': status,
        'season_year': seasonYear,
        'episodes': episodes,
        'avg_score': avgScore,
        'cover_image': coverImage,
        'url': url,
        'story_order_weight': storyOrderWeight,
        'is_canon': isCanon,
      };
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

  Map<String, dynamic> toJson() => {
        'episode': episode,
        'airing_at': airingAt,
        'time_until_airing': timeUntilAiring,
      };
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

  Map<String, dynamic> toJson() => {
        'openings': openings,
        'endings': endings,
      };
}

class AnimeStaffMemberModel {
  final int? anilistId;
  final String name;
  final String? nativeName;
  final String? role;
  final String? imageUrl;

  const AnimeStaffMemberModel({
    this.anilistId,
    required this.name,
    this.nativeName,
    this.role,
    this.imageUrl,
  });

  factory AnimeStaffMemberModel.fromJson(Map<String, dynamic> json) {
    return AnimeStaffMemberModel(
      anilistId: (json['anilist_id'] as num?)?.toInt() ?? (json['id'] as num?)?.toInt(),
      name: (json['name'] as String?) ?? 'Unknown',
      nativeName: json['native_name'] as String?,
      role: json['role'] as String?,
      imageUrl: resolveMediaUrl(json['image'] ?? json['image_url']),
    );
  }

  Map<String, dynamic> toJson() => {
        'anilist_id': anilistId,
        'name': name,
        'native_name': nativeName,
        'role': role,
        'image': imageUrl,
      };
}

class AnimeGalleryImageModel {
  final int? id;
  final String imageUrl;
  final String imageType;
  final String source;
  final String? caption;
  final bool isCustom;

  const AnimeGalleryImageModel({
    this.id,
    required this.imageUrl,
    this.imageType = 'screenshot',
    this.source = 'external',
    this.caption,
    this.isCustom = false,
  });

  factory AnimeGalleryImageModel.fromJson(Map<String, dynamic> json) {
    return AnimeGalleryImageModel(
      id: (json['id'] as num?)?.toInt(),
      imageUrl: resolveMediaUrl(json['image_url']) ?? '',
      imageType: (json['image_type'] as String?) ?? 'screenshot',
      source: (json['source'] as String?) ?? 'external',
      caption: json['caption'] as String?,
      isCustom: (json['is_custom'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'image_url': imageUrl,
        'image_type': imageType,
        'source': source,
        'caption': caption,
        'is_custom': isCustom,
      };
}

class AnimeDetailModel extends AnimeModel {
  final List<CharacterModel> characters;
  final List<StreamingLinkModel> streamingLinks;
  final List<EpisodeItemModel> episodesList;
  final List<String> screenshots;
  final List<AnimeGalleryImageModel> galleryImages;
  final List<AudioTrackModel> audioTracks;
  final List<StudioModel> studios;
  final List<AnimeRelationModel> relations;
  final String? trailerUrl;
  final String? trailerSite;
  final String? trailerThumbnail;
  final String? imdbId;
  final double? imdbRating;
  final String? imdbVotes;
  final String? ageRating;
  final String? ageRatingGuide;
  final String? countryOfOrigin;
  final String? originalSource;
  final int? trending;
  final List<String> synonyms;
  final List<AnimeStaffMemberModel> staff;
  final String? broadcastDay;
  final String? broadcastTime;
  final String? source;
  final String? dataSource;
  final bool isCacheHit;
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

  static const Set<String> _printSourceOrigins = {
    'MANGA',
    'LIGHT_NOVEL',
    'NOVEL',
    'WEB_NOVEL',
    'ONE_SHOT',
  };

  bool get hasMangaBridge =>
      (mangaStartChapter != null && mangaStartChapter!.isNotEmpty) ||
      (mangaStartVolume != null && mangaStartVolume!.isNotEmpty) ||
      (mangaAdaptedRange != null && mangaAdaptedRange!.isNotEmpty) ||
      (mangaAdaptationNotes != null && mangaAdaptationNotes!.isNotEmpty) ||
      (mangaSkippedNotes != null && mangaSkippedNotes!.isNotEmpty) ||
      (mangaReadUrl != null && mangaReadUrl!.isNotEmpty) ||
      (mangaSourceType != null && mangaSourceType!.isNotEmpty) ||
      (originalSource != null &&
          _printSourceOrigins.contains(originalSource!.toUpperCase()));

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
    super.availableEpisodes,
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
    this.galleryImages = const [],
    super.availableLanguages = const [],
    super.watchPlatforms = const [],
    this.audioTracks = const [],
    this.studios = const [],
    this.relations = const [],
    this.trailerUrl,
    this.trailerSite,
    this.trailerThumbnail,
    this.imdbId,
    this.imdbRating,
    this.imdbVotes,
    this.ageRating,
    this.ageRatingGuide,
    this.countryOfOrigin,
    this.originalSource,
    this.trending,
    this.synonyms = const [],
    this.staff = const [],
    this.broadcastDay,
    this.broadcastTime,
    this.source,
    this.dataSource,
    this.isCacheHit = true,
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
    final missingSource = originalSource == null || originalSource!.trim().isEmpty;
    return hasDeadCover || missingDesc || missingCover || genres.isEmpty || missingSource;
  }

  /// Watchable anime-only relations for Franchise Watch Order (excludes manga/novel print sources).
  List<AnimeRelationModel> get animeWatchOrderRelations =>
      relations.where((r) => !r.isMangaOrNovel).toList(growable: false);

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
    final rawGallery = (json['gallery_images'] as List<dynamic>?) ?? [];
    final rawAudioTracks = (json['audio_tracks'] as List<dynamic>?) ?? [];
    final rawStudios = (json['studios'] as List<dynamic>?) ?? [];
    final rawRelations = (json['relations'] as List<dynamic>?) ?? [];
    final rawTags = (json['tags'] as List<dynamic>?) ?? [];
    final rawSynonyms = (json['synonyms'] as List<dynamic>?) ?? [];
    final rawStaff = (json['staff'] as List<dynamic>?) ?? [];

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
      availableEpisodes: base.availableEpisodes,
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
      galleryImages: rawGallery
          .whereType<Map>()
          .map((e) => AnimeGalleryImageModel.fromJson(Map<String, dynamic>.from(e)))
          .where((g) => g.imageUrl.isNotEmpty)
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
      trailerSite: json['trailer_site'] as String?,
      trailerThumbnail: resolveMediaUrl(json['trailer_thumbnail']),
      imdbId: json['imdb_id'] as String?,
      imdbRating: (json['imdb_rating'] as num?)?.toDouble(),
      imdbVotes: json['imdb_votes'] as String?,
      ageRating: json['age_rating'] as String?,
      ageRatingGuide: json['age_rating_guide'] as String?,
      countryOfOrigin: json['country_of_origin'] as String?,
      originalSource: json['original_source'] as String?,
      trending: (json['trending'] as num?)?.toInt(),
      synonyms: rawSynonyms
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      staff: rawStaff
          .whereType<Map>()
          .map((e) => AnimeStaffMemberModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      broadcastDay: json['broadcast_day'] as String?,
      broadcastTime: json['broadcast_time'] as String?,
      source: json['source'] as String?,
      dataSource: json['data_source'] as String?,
      isCacheHit: (json['is_cache_hit'] as bool?) ?? true,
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

  @override
  Map<String, dynamic> toJson() => {
        ...super.toJson(),
        'characters': characters.map((c) => c.toJson()).toList(),
        'streaming_links': streamingLinks.map((s) => s.toJson()).toList(),
        'episodes_list': episodesList.map((e) => e.toJson()).toList(),
        'screenshots': screenshots,
        'gallery_images': galleryImages.map((g) => g.toJson()).toList(),
        'audio_tracks': audioTracks.map((t) => t.toJson()).toList(),
        'studios': studios.map((s) => s.toJson()).toList(),
        'relations': relations.map((r) => r.toJson()).toList(),
        'trailer_url': trailerUrl,
        'trailer_site': trailerSite,
        'trailer_thumbnail': trailerThumbnail,
        'imdb_id': imdbId,
        'imdb_rating': imdbRating,
        'imdb_votes': imdbVotes,
        'age_rating': ageRating,
        'age_rating_guide': ageRatingGuide,
        'country_of_origin': countryOfOrigin,
        'original_source': originalSource,
        'trending': trending,
        'synonyms': synonyms,
        'staff': staff.map((s) => s.toJson()).toList(),
        'broadcast_day': broadcastDay,
        'broadcast_time': broadcastTime,
        'source': source,
        'data_source': dataSource,
        'is_cache_hit': isCacheHit,
        'is_custom': isCustom,
        'fetched_at': fetchedAt?.toIso8601String(),
        'tags': tags,
        'next_airing_episode': nextAiringEpisode?.toJson(),
        'themes': themes?.toJson(),
        'manga_source_type': mangaSourceType,
        'manga_start_chapter': mangaStartChapter,
        'manga_start_volume': mangaStartVolume,
        'manga_adapted_range': mangaAdaptedRange,
        'manga_skipped_notes': mangaSkippedNotes,
        'manga_adaptation_notes': mangaAdaptationNotes,
        'manga_read_url': mangaReadUrl,
        'manga_source_anilist_id': mangaSourceAnilistId,
        'manga_verification_source': mangaVerificationSource,
        'continuation_status': continuationStatus,
        'canon_breakdown': canonBreakdown?.toJson(),
      };
}
