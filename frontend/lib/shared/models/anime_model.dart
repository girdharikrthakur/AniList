import 'package:flutter/foundation.dart';
import 'package:anitrack/core/constants/app_constants.dart';

String? resolveMediaUrl(dynamic val) {
  if (val == null) return null;
  final s = val.toString().trim();
  if (s.isEmpty) return null;
  if (s.startsWith('http://localhost:') || s.startsWith('http://127.0.0.1:')) {
    final parsed = Uri.tryParse(s);
    if (parsed != null &&
        (parsed.path.startsWith('/media/') || parsed.path.startsWith('/uploads/'))) {
      final baseUri = Uri.parse(AppConstants.effectiveApiBaseUrl);
      final scheme = baseUri.scheme.isNotEmpty ? baseUri.scheme : 'http';
      final hostPort = baseUri.hasPort ? '${baseUri.host}:${baseUri.port}' : baseUri.host;
      return '$scheme://$hostPort${parsed.path}';
    }
    return s;
  }
  if (s.startsWith('http://') || s.startsWith('https://')) {
    return s;
  }
  if (s.startsWith('/media/') ||
      s.startsWith('media/') ||
      s.startsWith('/uploads/') ||
      s.startsWith('uploads/')) {
    final clean = s.startsWith('/') ? s : '/$s';
    final baseUri = Uri.parse(AppConstants.effectiveApiBaseUrl);
    final scheme = baseUri.scheme.isNotEmpty ? baseUri.scheme : 'http';
    final hostPort = baseUri.hasPort ? '${baseUri.host}:${baseUri.port}' : baseUri.host;
    return '$scheme://$hostPort$clean';
  }
  return s;
}

/// Resolves an ad image URL and routes external HTTP(S) URLs through the
/// backend CORS-safe image proxy on Flutter Web so CanvasKit never fails on
/// third-party hosts without `Access-Control-Allow-Origin`.
String resolveAdImageUrl(String? rawUrl, {required String fallbackUrl}) {
  final resolved = resolveMediaUrl(rawUrl) ?? fallbackUrl;
  if (!kIsWeb) return resolved;
  final uri = Uri.tryParse(resolved);
  final apiBase = Uri.tryParse(AppConstants.effectiveApiBaseUrl);
  if (uri == null || apiBase == null) return resolved;
  if (uri.scheme != 'http' && uri.scheme != 'https') return resolved;
  if (uri.host == apiBase.host && uri.port == apiBase.port) return resolved;
  return '${AppConstants.effectiveApiBaseUrl}/system/ad-image?url=${Uri.encodeComponent(resolved)}';
}

class AnimeModel {
  final int id;
  final int? anilistId;
  final int? malId;
  final String titleRomaji;
  final String? titleEnglish;
  final String? titleNative;
  final String? description;
  final String? shortDescription;
  final String? coverImageLarge;
  final String? coverImageMedium;
  final String? bannerImage;
  final String? status;
  final String? format;
  final int? episodes;
  final int? availableEpisodes;
  final int? duration;
  final String? season;
  final int? seasonYear;
  final double? avgScore;
  final int? popularity;
  final List<String> genres;
  final List<String> availableLanguages;
  final List<String> watchPlatforms;
  final String? releaseTag;
  final String? releaseStatus;
  final String? startDate;
  final String? endDate;
  final String? airedString;
  final int? latestEpisode;
  final int? latestEpisodeAiredAt;
  final bool isNewEpisode;
  final bool isAdult;

  const AnimeModel({
    required this.id,
    this.anilistId,
    this.malId,
    required this.titleRomaji,
    this.titleEnglish,
    this.titleNative,
    this.description,
    this.shortDescription,
    this.coverImageLarge,
    this.coverImageMedium,
    this.bannerImage,
    this.status,
    this.format,
    this.episodes,
    this.availableEpisodes,
    this.duration,
    this.season,
    this.seasonYear,
    this.avgScore,
    this.popularity,
    this.genres = const [],
    this.availableLanguages = const [],
    this.watchPlatforms = const [],
    this.releaseTag,
    this.releaseStatus,
    this.startDate,
    this.endDate,
    this.airedString,
    this.latestEpisode,
    this.latestEpisodeAiredAt,
    this.isNewEpisode = false,
    this.isAdult = false,
  });

  /// Returns compact uppercase dub badges (HI, TA, TE, EN) prioritizing regional Indian audio.
  List<String> get regionalDubCodes {
    const map = <String, String>{
      'hindi': 'HI',
      'tamil': 'TA',
      'telugu': 'TE',
      'english': 'EN',
    };
    final out = <String>[];
    for (final lang in availableLanguages) {
      final code = map[lang.trim().toLowerCase()];
      if (code != null && !out.contains(code)) {
        out.add(code);
      }
    }
    return out;
  }

  /// Resolves the dub language badge(s) for cover posters based on the user's setting.
  /// Returns empty when disabled (`'off'`) or when the selected language is unavailable.
  List<String> coverDubCodes(String coverDubPreference) {
    final pref = coverDubPreference.trim();
    if (pref == 'off') return const [];
    if (pref == 'all' || pref.isEmpty) {
      return regionalDubCodes.take(3).toList(growable: false);
    }

    const codeByName = <String, String>{
      'hindi': 'HI',
      'tamil': 'TA',
      'telugu': 'TE',
      'english': 'EN',
      'japanese': 'JA',
      'hi': 'HI',
      'ta': 'TA',
      'te': 'TE',
      'en': 'EN',
      'ja': 'JA',
    };
    final targetCode = codeByName[pref.toLowerCase()] ?? pref.toUpperCase();
    for (final lang in availableLanguages) {
      final mapped = codeByName[lang.trim().toLowerCase()];
      if (mapped == targetCode) {
        return [targetCode];
      }
    }
    return const [];
  }

  static bool _isMeaningfulTitle(String? value) {
    if (value == null) return false;
    final norm = value.trim().toLowerCase();
    return norm.isNotEmpty && norm != 'unknown' && norm != 'n/a' && norm != 'none';
  }

  String get displayTitle {
    if (_isMeaningfulTitle(titleEnglish)) return titleEnglish!.trim();
    if (_isMeaningfulTitle(titleRomaji)) return titleRomaji.trim();
    if (_isMeaningfulTitle(titleNative)) return titleNative!.trim();
    return 'TBA Release';
  }

  bool get is18Plus =>
      isAdult ||
      genres.any((g) => const {'hentai', 'erotica'}.contains(g.trim().toLowerCase()));

  /// Human-readable relative age of the latest dropped episode (e.g. `3h ago`).
  String? get latestEpisodeAgeShort {
    final ts = latestEpisodeAiredAt;
    if (ts == null || ts <= 0) return null;
    final aired = DateTime.fromMillisecondsSinceEpoch(ts * 1000, isUtc: true);
    final diff = DateTime.now().toUtc().difference(aired);
    if (diff.isNegative || diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${(diff.inDays / 7).floor()}w ago';
  }

  /// Returns the number of episodes currently available/aired when known,
  /// falling back to `0` for unreleased titles or total [episodes].
  int? get effectiveAvailableEpisodes {
    if (availableEpisodes != null) {
      return availableEpisodes! < 0 ? 0 : availableEpisodes!;
    }
    if (status?.trim().toUpperCase() == 'NOT_YET_RELEASED') {
      return 0;
    }
    return episodes;
  }

  String? get releaseYearText {
    if (seasonYear != null) {
      if (season != null && season!.isNotEmpty) {
        final s = season![0].toUpperCase() + season!.substring(1).toLowerCase();
        return '$s $seasonYear';
      }
      return '$seasonYear';
    }
    if (startDate != null && startDate!.length >= 4) {
      return startDate!.substring(0, 4);
    }
    return null;
  }

  String? get premieredMonthText {
    if (startDate != null && startDate!.isNotEmpty) {
      return _formatDateToMonthYear(startDate!);
    }
    if (season != null && seasonYear != null) {
      final s = season![0].toUpperCase() + season!.substring(1).toLowerCase();
      return '$s $seasonYear';
    }
    return null;
  }

  String? get finishedMonthText {
    if (status?.toUpperCase() == 'FINISHED') {
      if (endDate != null && endDate!.isNotEmpty) {
        return _formatDateToMonthYear(endDate!);
      }
      return 'Completed';
    } else if (status?.toUpperCase() == 'RELEASING') {
      return 'Currently Airing';
    } else if (status?.toUpperCase() == 'NOT_YET_RELEASED') {
      return 'Upcoming';
    }
    return null;
  }

  static String _formatDateToMonthYear(String rawDate) {
    try {
      final parts = rawDate.split('-');
      if (parts.length >= 2) {
        final year = int.tryParse(parts[0]);
        final month = int.tryParse(parts[1]);
        if (year != null && month != null && month >= 1 && month <= 12) {
          const months = [
            'January', 'February', 'March', 'April', 'May', 'June',
            'July', 'August', 'September', 'October', 'November', 'December'
          ];
          if (parts.length >= 3 && int.tryParse(parts[2]) != null) {
            final day = int.parse(parts[2]);
            return '${months[month - 1]} $day, $year';
          }
          return '${months[month - 1]} $year';
        }
      }
    } catch (_) {}
    return rawDate;
  }

  String get computedReleaseTag {
    if (releaseTag != null && releaseTag!.isNotEmpty) {
      return releaseTag!;
    }
    if (seasonYear != null) {
      if (season != null && season!.isNotEmpty) {
        final s = season![0].toUpperCase() + season!.substring(1).toLowerCase();
        return '$s $seasonYear';
      }
      return '$seasonYear';
    }
    final t = (titleEnglish ?? titleRomaji).toLowerCase();
    final isSequel = t.contains('season') ||
        t.contains('2nd') ||
        t.contains('3rd') ||
        t.contains('4th') ||
        t.contains('part') ||
        t.contains('movie') ||
        t.contains('arc') ||
        format == 'MOVIE';
    return isSequel ? 'In Production' : 'Just Announced';
  }

  factory AnimeModel.fromJson(Map<String, dynamic> json) {
    return AnimeModel(
      id: json['id'] as int,
      anilistId: json['anilist_id'] as int?,
      malId: json['mal_id'] as int?,
      titleRomaji: (json['title_romaji'] as String?) ?? 'Unknown',
      titleEnglish: json['title_english'] as String?,
      titleNative: json['title_native'] as String?,
      description: json['description'] as String?,
      shortDescription: json['short_description'] as String?,
      coverImageLarge: resolveMediaUrl(json['cover_image_large']),
      coverImageMedium: resolveMediaUrl(json['cover_image_medium']),
      bannerImage: resolveMediaUrl(json['banner_image']),
      status: json['status'] as String?,
      format: json['format'] as String?,
      episodes: json['episodes'] as int?,
      availableEpisodes: json['available_episodes'] as int?,
      duration: json['duration'] as int?,
      season: json['season'] as String?,
      seasonYear: json['season_year'] as int?,
      avgScore: (json['avg_score'] as num?)?.toDouble(),
      popularity: json['popularity'] as int?,
      genres: (json['genres'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      availableLanguages: (json['available_languages'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      watchPlatforms: (json['watch_platforms'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      releaseTag: json['release_tag'] as String?,
      releaseStatus: json['release_status'] as String?,
      startDate: json['start_date'] as String?,
      endDate: json['end_date'] as String?,
      airedString: json['aired_string'] as String?,
      latestEpisode: (json['latest_episode'] as num?)?.toInt(),
      latestEpisodeAiredAt: (json['latest_episode_aired_at'] as num?)?.toInt(),
      isNewEpisode: json['is_new_episode'] as bool? ?? false,
      isAdult: json['is_adult'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'anilist_id': anilistId,
      'mal_id': malId,
      'title_romaji': titleRomaji,
      'title_english': titleEnglish,
      'title_native': titleNative,
      'description': description,
      'short_description': shortDescription,
      'cover_image_large': coverImageLarge,
      'cover_image_medium': coverImageMedium,
      'banner_image': bannerImage,
      'status': status,
      'format': format,
      'episodes': episodes,
      'available_episodes': availableEpisodes,
      'duration': duration,
      'season': season,
      'season_year': seasonYear,
      'avg_score': avgScore,
      'popularity': popularity,
      'genres': genres,
      if (availableLanguages.isNotEmpty) 'available_languages': availableLanguages,
      if (watchPlatforms.isNotEmpty) 'watch_platforms': watchPlatforms,
      'release_tag': releaseTag,
      'release_status': releaseStatus,
      'start_date': startDate,
      'end_date': endDate,
      'aired_string': airedString,
      if (latestEpisode != null) 'latest_episode': latestEpisode,
      if (latestEpisodeAiredAt != null) 'latest_episode_aired_at': latestEpisodeAiredAt,
      if (isNewEpisode) 'is_new_episode': isNewEpisode,
      if (isAdult) 'is_adult': isAdult,
    };
  }
}
