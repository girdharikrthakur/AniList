import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

String? extractYouTubeId(String? input) {
  if (input == null || input.trim().isEmpty) return null;
  final raw = input.trim();
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(raw)) return raw;
  final match = RegExp(
    r'^https?://(?:www\.|m\.)?(?:youtube\.com/(?:watch\?.*v=|embed/|shorts/|live/)|youtu\.be/)([A-Za-z0-9_-]{11})',
    caseSensitive: false,
  ).firstMatch(raw);
  return match?.group(1);
}

/// Normalizes a pasted or entered webpage URL (prepending `https://` for schemeless host/path inputs).
String? normalizeHttpUrl(String? rawInput) {
  if (rawInput == null) return null;
  var clean = rawInput.trim().replaceFirst(RegExp(r'[.,!?;:]+$'), '');
  if (clean.isEmpty) return null;
  final lower = clean.toLowerCase();
  if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
    clean = 'https://$clean';
  }
  final uri = Uri.tryParse(clean);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty || !uri.host.contains('.')) {
    return null;
  }
  return clean;
}

/// Extracts unique previewable HTTP(S) URLs from post text, supporting both full schemes and pasted schemeless links.
List<String> extractPreviewableUrls(String text) {
  if (text.trim().isEmpty) return const [];
  final matches = RegExp(
    r'(?:https?://[^\s<>"\x27\)\]]+|(?:^|[\s(\[<"\x27])(?:www\.|(?:youtu\.be|youtube\.com|m\.youtube\.com|myanimelist\.net|anilist\.co|animenewsnetwork\.com|crunchyroll\.com|github\.com)/)[^\s<>"\x27\)\]]+)',
    caseSensitive: false,
  ).allMatches(text);
  final seen = <String>{};
  final results = <String>[];
  for (final m in matches) {
    final token = (m.group(0) ?? '').replaceFirst(RegExp(r'^[\s(\[<"\x27]+'), '');
    final normalized = normalizeHttpUrl(token);
    if (normalized != null && seen.add(normalized)) {
      results.add(normalized);
    }
  }
  return results;
}

/// Parses a server ISO-8601 timestamp safely as UTC even when SQLite omits a trailing 'Z'.
DateTime? parseServerUtc(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  var clean = iso.trim();
  final hasZone = clean.endsWith('Z') ||
      clean.endsWith('z') ||
      RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(clean);
  if (!hasZone) {
    clean = '${clean}Z';
  }
  return DateTime.tryParse(clean)?.toUtc();
}

String? resolveCommunityMediaUrl(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  final clean = url.trim();
  final parsed = Uri.tryParse(clean);
  if (parsed == null) return null;
  if (parsed.hasScheme) {
    final scheme = parsed.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    if (!parsed.hasAuthority || parsed.host.isEmpty) return null;
    return clean;
  }
  if (clean.contains('..') || clean.contains('\\')) return null;
  final apiUri = Uri.parse(AppConstants.effectiveApiBaseUrl);
  final origin = '${apiUri.scheme}://${apiUri.host}${apiUri.hasPort ? ':${apiUri.port}' : ''}';
  return clean.startsWith('/') ? '$origin$clean' : '$origin/$clean';
}

class ContentBlockModel {
  final String id;
  final String type;
  final String? text;
  final int level;
  final String align;
  final String? url;
  final String? caption;
  final String aspectRatio;
  final String? videoId;
  final int startSeconds;
  final String? title;
  final String? accent;
  final int? animeId;
  final String? animeTitle;
  final String? animeCover;
  final double? animeScore;
  final Map<String, double>? scores;
  final String? pollId;
  final Map<String, dynamic>? attributes;

  const ContentBlockModel({
    required this.id,
    required this.type,
    this.text,
    this.level = 2,
    this.align = 'left',
    this.url,
    this.caption,
    this.aspectRatio = '16:9',
    this.videoId,
    this.startSeconds = 0,
    this.title,
    this.accent,
    this.animeId,
    this.animeTitle,
    this.animeCover,
    this.animeScore,
    this.scores,
    this.pollId,
    this.attributes,
  });

  ContentBlockModel copyWith({
    String? id,
    String? type,
    String? text,
    int? level,
    String? align,
    String? url,
    String? caption,
    String? aspectRatio,
    String? videoId,
    int? startSeconds,
    String? title,
    String? accent,
    int? animeId,
    String? animeTitle,
    String? animeCover,
    double? animeScore,
    Map<String, double>? scores,
    String? pollId,
    Map<String, dynamic>? attributes,
  }) {
    return ContentBlockModel(
      id: id ?? this.id,
      type: type ?? this.type,
      text: text ?? this.text,
      level: level ?? this.level,
      align: align ?? this.align,
      url: url ?? this.url,
      caption: caption ?? this.caption,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      videoId: videoId ?? this.videoId,
      startSeconds: startSeconds ?? this.startSeconds,
      title: title ?? this.title,
      accent: accent ?? this.accent,
      animeId: animeId ?? this.animeId,
      animeTitle: animeTitle ?? this.animeTitle,
      animeCover: animeCover ?? this.animeCover,
      animeScore: animeScore ?? this.animeScore,
      scores: scores ?? this.scores,
      pollId: pollId ?? this.pollId,
      attributes: attributes ?? this.attributes,
    );
  }

  factory ContentBlockModel.fromJson(Map<String, dynamic> json) {
    final rawScores = (json['scores'] ?? (json['attributes'] is Map ? (json['attributes'] as Map)['scores'] : null)) as Map<String, dynamic>?;
    final rawAttributes = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : null;
    final effectiveUrl = (json['url'] ?? rawAttributes?['url']) as String?;

    return ContentBlockModel(
      id: json['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString(),
      type: json['type']?.toString() ?? 'paragraph',
      text: (json['text'] ?? json['content']) as String?,
      level: (json['level'] as num?)?.toInt() ?? (rawAttributes?['level'] as num?)?.toInt() ?? 2,
      align: (json['align'] ?? rawAttributes?['align']) as String? ?? 'left',
      url: effectiveUrl,
      caption: (json['caption'] ?? rawAttributes?['caption']) as String?,
      aspectRatio: (json['aspect_ratio'] ?? rawAttributes?['aspect_ratio']) as String? ?? '16:9',
      videoId: (json['video_id'] ?? rawAttributes?['video_id']) as String? ?? extractYouTubeId(effectiveUrl),
      startSeconds: (json['start_seconds'] as num?)?.toInt() ?? (rawAttributes?['start_seconds'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? rawAttributes?['title']) as String?,
      accent: (json['accent'] ?? rawAttributes?['accent']) as String?,
      animeId: (json['anime_id'] as num?)?.toInt(),
      animeTitle: json['anime_title'] as String?,
      animeCover: resolveMediaUrl(json['anime_cover']),
      animeScore: (json['anime_score'] as num?)?.toDouble(),
      scores: rawScores?.map((k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0)),
      pollId: (json['poll_id'] ?? rawAttributes?['poll_id'])?.toString(),
      attributes: rawAttributes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      if (text != null) 'text': text,
      'level': level,
      'align': align,
      if (url != null) 'url': url,
      if (caption != null) 'caption': caption,
      'aspect_ratio': aspectRatio,
      if (videoId != null) 'video_id': videoId,
      'start_seconds': startSeconds,
      if (title != null) 'title': title,
      if (accent != null) 'accent': accent,
      if (animeId != null) 'anime_id': animeId,
      if (animeTitle != null) 'anime_title': animeTitle,
      if (animeCover != null) 'anime_cover': animeCover,
      if (animeScore != null) 'anime_score': animeScore,
      if (scores != null) 'scores': scores,
      if (pollId != null) 'poll_id': pollId,
      if (attributes != null && attributes!.isNotEmpty) 'attributes': attributes,
    };
  }
}

class PostMediaSlide {
  final String id;
  final String kind; // 'image' | 'gif' | 'video' | 'youtube'
  final String url;
  final String? posterUrl;
  final String? videoId;
  final String? caption;
  final String? altText;

  const PostMediaSlide({
    required this.id,
    required this.kind,
    required this.url,
    this.posterUrl,
    this.videoId,
    this.caption,
    this.altText,
  });

  PostMediaSlide copyWith({
    String? id,
    String? kind,
    String? url,
    String? posterUrl,
    String? videoId,
    String? caption,
    String? altText,
  }) {
    return PostMediaSlide(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      url: url ?? this.url,
      posterUrl: posterUrl ?? this.posterUrl,
      videoId: videoId ?? this.videoId,
      caption: caption ?? this.caption,
      altText: altText ?? this.altText,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'url': url,
        if (posterUrl != null && posterUrl!.isNotEmpty) 'poster': posterUrl,
        if (videoId != null && videoId!.isNotEmpty) 'video_id': videoId,
        if (caption != null && caption!.trim().isNotEmpty) 'caption': caption!.trim(),
        if (altText != null && altText!.trim().isNotEmpty) 'alt_text': altText!.trim(),
      };

  static String inferMediaKind(String url, {String? explicitKind}) {
    final cleaned = (explicitKind ?? '').trim().toLowerCase();
    if (cleaned == 'video' || cleaned == 'youtube' || cleaned == 'gif' || cleaned == 'image') {
      return cleaned;
    }
    final lowPath = (Uri.tryParse(url)?.path ?? url).split('?').first.toLowerCase();
    if (lowPath.endsWith('.mp4') || lowPath.endsWith('.webm') || lowPath.endsWith('.mov')) {
      return 'video';
    }
    if (lowPath.endsWith('.gif')) {
      return 'gif';
    }
    if (extractYouTubeId(url) != null) {
      return 'youtube';
    }
    return 'image';
  }
}

class GifSearchItemModel {
  final String id;
  final String title;
  final String previewUrl;
  final String url;
  final int width;
  final int height;

  const GifSearchItemModel({
    required this.id,
    this.title = '',
    required this.previewUrl,
    required this.url,
    this.width = 0,
    this.height = 0,
  });

  factory GifSearchItemModel.fromJson(Map<String, dynamic> json) {
    final full = (json['url'] ?? '').toString();
    final preview = (json['preview_url'] ?? full).toString();
    return GifSearchItemModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      previewUrl: preview,
      url: full,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
    );
  }
}

class GifSearchResultModel {
  final bool configured;
  final String provider;
  final List<GifSearchItemModel> items;
  final int page;
  final bool hasNext;
  final String? message;

  const GifSearchResultModel({
    required this.configured,
    required this.provider,
    this.items = const [],
    this.page = 1,
    this.hasNext = false,
    this.message,
  });

  factory GifSearchResultModel.fromJson(Map<String, dynamic> json) {
    return GifSearchResultModel(
      configured: json['configured'] as bool? ?? false,
      provider: (json['provider'] ?? 'klipy').toString(),
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((e) => GifSearchItemModel.fromJson(Map<String, dynamic>.from(e)))
          .where((g) => g.url.isNotEmpty)
          .toList(growable: false),
      page: (json['page'] as num?)?.toInt() ?? 1,
      hasNext: json['has_next'] as bool? ?? false,
      message: json['message']?.toString(),
    );
  }
}

class OgLinkPreviewModel {
  final String url;
  final String domain;
  final String? siteName;
  final String title;
  final String? description;
  final String? imageUrl;
  final String? faviconUrl;

  const OgLinkPreviewModel({
    required this.url,
    required this.domain,
    this.siteName,
    required this.title,
    this.description,
    this.imageUrl,
    this.faviconUrl,
  });

  factory OgLinkPreviewModel.fromJson(Map<String, dynamic> json) {
    final rawUrl = (json['url'] ?? '').toString();
    final parsed = Uri.tryParse(rawUrl);
    final rawDomain = (json['domain'] as String?)?.trim() ??
        (parsed?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
    return OgLinkPreviewModel(
      url: rawUrl,
      domain: rawDomain,
      siteName: json['site_name'] as String?,
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? (json['title'] as String).trim()
          : (rawDomain.isNotEmpty ? rawDomain : rawUrl),
      description: json['description'] as String?,
      imageUrl: resolveCommunityMediaUrl(json['image_url'] as String?),
      faviconUrl: resolveCommunityMediaUrl(json['favicon_url'] as String?),
    );
  }

  Map<String, dynamic> toBlockAttributes() => {
        'domain': domain,
        if (siteName != null && siteName!.trim().isNotEmpty) 'site_name': siteName!.trim(),
        'title': title,
        if (description != null && description!.trim().isNotEmpty)
          'description': description!.trim(),
        if (imageUrl != null && imageUrl!.trim().isNotEmpty) 'image_url': imageUrl!.trim(),
        if (faviconUrl != null && faviconUrl!.trim().isNotEmpty) 'favicon_url': faviconUrl!.trim(),
      };

  static OgLinkPreviewModel? fromBlock(ContentBlockModel block) {
    if (block.type != 'embed') return null;
    final rawUrl = resolveCommunityMediaUrl(block.url);
    if (rawUrl == null) return null;
    final attrs = block.attributes ?? const {};
    return OgLinkPreviewModel.fromJson({
      'url': rawUrl,
      'domain': attrs['domain'] ?? Uri.tryParse(rawUrl)?.host.replaceFirst(RegExp(r'^www\.'), '') ?? '',
      'site_name': attrs['site_name'],
      'title': block.title ?? attrs['title'] ?? rawUrl,
      'description': attrs['description'] ?? block.text ?? block.caption,
      'image_url': attrs['image_url'],
      'favicon_url': attrs['favicon_url'],
    });
  }
}

List<PostMediaSlide> extractMediaSlidesFromBlocks(List<ContentBlockModel> blocks) {
  final slides = <PostMediaSlide>[];
  for (final blk in blocks) {
    if (blk.type == 'gallery') {
      final attrs = blk.attributes ?? const {};
      final rawItems = (attrs['items'] ?? attrs['slides'] ?? attrs['images']) as List<dynamic>? ?? const [];
      for (int i = 0; i < rawItems.length; i++) {
        final raw = rawItems[i];
        if (raw is String) {
          final resolved = resolveCommunityMediaUrl(raw);
          if (resolved != null) {
            slides.add(PostMediaSlide(
              id: '${blk.id}_$i',
              kind: PostMediaSlide.inferMediaKind(resolved),
              url: resolved,
            ));
          }
        } else if (raw is Map) {
          final m = Map<String, dynamic>.from(raw);
          final resolved = resolveCommunityMediaUrl(m['url']?.toString());
          if (resolved != null) {
            slides.add(PostMediaSlide(
              id: m['id']?.toString() ?? '${blk.id}_$i',
              kind: PostMediaSlide.inferMediaKind(resolved, explicitKind: m['kind']?.toString()),
              url: resolved,
              posterUrl: resolveCommunityMediaUrl(m['poster']?.toString()),
              videoId: m['video_id']?.toString() ?? extractYouTubeId(resolved),
              caption: m['caption']?.toString(),
              altText: m['alt_text']?.toString(),
            ));
          }
        }
      }
    } else if (blk.type == 'image' && blk.url != null) {
      final resolved = resolveCommunityMediaUrl(blk.url);
      if (resolved != null) {
        slides.add(PostMediaSlide(
          id: blk.id,
          kind: PostMediaSlide.inferMediaKind(resolved),
          url: resolved,
          caption: blk.caption,
          altText: blk.attributes?['alt_text']?.toString(),
        ));
      }
    } else if (blk.type == 'video' && blk.url != null) {
      final resolved = resolveCommunityMediaUrl(blk.url);
      if (resolved != null) {
        slides.add(PostMediaSlide(
          id: blk.id,
          kind: 'video',
          url: resolved,
          posterUrl: resolveCommunityMediaUrl(blk.attributes?['poster']?.toString()),
          caption: blk.caption,
          altText: blk.attributes?['alt_text']?.toString(),
        ));
      }
    } else if (blk.type == 'youtube') {
      final vid = blk.videoId ?? extractYouTubeId(blk.url);
      if (vid != null) {
        slides.add(PostMediaSlide(
          id: blk.id,
          kind: 'youtube',
          url: resolveCommunityMediaUrl(blk.url) ?? 'https://www.youtube.com/watch?v=$vid',
          videoId: vid,
          caption: blk.caption,
        ));
      }
    }
  }
  return slides;
}

List<OgLinkPreviewModel> extractOgEmbedsFromBlocks(List<ContentBlockModel> blocks) {
  final out = <OgLinkPreviewModel>[];
  for (final blk in blocks) {
    final preview = OgLinkPreviewModel.fromBlock(blk);
    if (preview != null) out.add(preview);
  }
  return out;
}

class PostStyleModel {
  final String accent;
  final String fontStyle;
  final String layout;
  final bool spoilerShield;
  final String? spoilerLabel;

  const PostStyleModel({
    this.accent = 'indigo',
    this.fontStyle = 'sans',
    this.layout = 'editorial',
    this.spoilerShield = false,
    this.spoilerLabel,
  });

  PostStyleModel copyWith({
    String? accent,
    String? fontStyle,
    String? layout,
    bool? spoilerShield,
    String? spoilerLabel,
  }) {
    return PostStyleModel(
      accent: accent ?? this.accent,
      fontStyle: fontStyle ?? this.fontStyle,
      layout: layout ?? this.layout,
      spoilerShield: spoilerShield ?? this.spoilerShield,
      spoilerLabel: spoilerLabel ?? this.spoilerLabel,
    );
  }

  factory PostStyleModel.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PostStyleModel();
    return PostStyleModel(
      accent: json['accent'] as String? ?? 'indigo',
      fontStyle: json['font_style'] as String? ?? 'sans',
      layout: json['layout'] as String? ?? 'editorial',
      spoilerShield: json['spoiler_shield'] as bool? ?? false,
      spoilerLabel: json['spoiler_label'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'accent': accent,
        'font_style': fontStyle,
        'layout': layout,
        'spoiler_shield': spoilerShield,
        if (spoilerLabel != null && spoilerLabel!.trim().isNotEmpty)
          'spoiler_label': spoilerLabel!.trim(),
      };
}

class PostAuthorModel {
  final int id;
  final String username;
  final String? avatarUrl;
  final String role;
  final bool isPro;

  const PostAuthorModel({
    required this.id,
    required this.username,
    this.avatarUrl,
    this.role = 'user',
    this.isPro = false,
  });

  bool get isStaff => role != 'user';

  factory PostAuthorModel.fromJson(Map<String, dynamic> json) {
    return PostAuthorModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username'] as String? ?? 'member',
      avatarUrl: resolveMediaUrl(json['avatar_url']),
      role: json['role'] as String? ?? 'user',
      isPro: json['is_pro'] == true,
    );
  }
}

class MentionSuggestionModel {
  final int id;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final String role;
  final bool isPro;

  const MentionSuggestionModel({
    required this.id,
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.role = 'user',
    this.isPro = false,
  });

  bool get isStaff => role != 'user';

  factory MentionSuggestionModel.fromJson(Map<String, dynamic> json) {
    return MentionSuggestionModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username'] as String? ?? '',
      displayName: json['display_name'] as String?,
      avatarUrl: resolveMediaUrl(json['avatar_url']),
      role: json['role'] as String? ?? 'user',
      isPro: json['is_pro'] == true,
    );
  }
}

class HashtagSuggestionModel {
  final String tag;
  final int postsCount;

  const HashtagSuggestionModel({
    required this.tag,
    this.postsCount = 0,
  });

  factory HashtagSuggestionModel.fromJson(Map<String, dynamic> json) {
    return HashtagSuggestionModel(
      tag: json['tag'] as String? ?? '',
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class LinkedAnimeSnippetModel {
  final int id;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImageLarge;
  final String? format;
  final String? season;
  final int? seasonYear;
  final int? episodes;
  final String? status;
  final List<String> genres;
  final String? shortDescription;
  final double? avgScore;

  const LinkedAnimeSnippetModel({
    required this.id,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImageLarge,
    this.format,
    this.season,
    this.seasonYear,
    this.episodes,
    this.status,
    this.genres = const [],
    this.shortDescription,
    this.avgScore,
  });

  String get displayTitle =>
      (titleEnglish != null && titleEnglish!.isNotEmpty) ? titleEnglish! : titleRomaji;

  factory LinkedAnimeSnippetModel.fromJson(Map<String, dynamic> json) {
    return LinkedAnimeSnippetModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      titleRomaji: json['title_romaji'] as String? ?? '',
      titleEnglish: json['title_english'] as String?,
      coverImageLarge: resolveMediaUrl(json['cover_image_large']),
      format: json['format'] as String?,
      season: json['season'] as String?,
      seasonYear: (json['season_year'] as num?)?.toInt(),
      episodes: (json['episodes'] as num?)?.toInt(),
      status: json['status'] as String?,
      genres: (json['genres'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(),
      shortDescription: json['short_description'] as String?,
      avgScore: (json['avg_score'] as num?)?.toDouble(),
    );
  }

  factory LinkedAnimeSnippetModel.fromAnime(AnimeModel anime) {
    final desc = (anime.description ?? '')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return LinkedAnimeSnippetModel(
      id: anime.id,
      titleRomaji: anime.titleRomaji,
      titleEnglish: anime.titleEnglish,
      coverImageLarge: anime.coverImageLarge ?? anime.coverImageMedium,
      format: anime.format,
      season: anime.season,
      seasonYear: anime.seasonYear,
      episodes: anime.episodes,
      status: anime.status,
      genres: anime.genres.take(4).toList(),
      shortDescription: desc.length > 160 ? '${desc.substring(0, 157).trimRight()}...' : desc,
      avgScore: anime.avgScore,
    );
  }
}

class FeedPostCardModel {
  final int id;
  final String postType;
  final String status;
  final String? title;
  final String excerpt;
  final List<ContentBlockModel> contentBlocks;
  final PostStyleModel style;
  final String? coverImageUrl;
  final String categoryTag;
  final String? sourceName;
  final String? sourceUrl;
  final bool isPinned;
  final String? reviewNotes;
  final String? editedAt;
  final String createdAt;
  final PostAuthorModel author;
  final LinkedAnimeSnippetModel? linkedAnime;
  final int likesCount;
  final int bookmarksCount;
  final int repostsCount;
  final int commentsCount;
  final bool viewerLiked;
  final String? viewerReaction;
  final bool viewerBookmarked;
  final bool viewerReposted;
  final bool viewerFollowingAuthor;
  final List<PollModel> polls;

  const FeedPostCardModel({
    required this.id,
    required this.postType,
    required this.status,
    this.title,
    required this.excerpt,
    this.contentBlocks = const [],
    this.style = const PostStyleModel(),
    this.coverImageUrl,
    required this.categoryTag,
    this.sourceName,
    this.sourceUrl,
    this.isPinned = false,
    this.reviewNotes,
    this.editedAt,
    required this.createdAt,
    required this.author,
    this.linkedAnime,
    this.likesCount = 0,
    this.bookmarksCount = 0,
    this.repostsCount = 0,
    this.commentsCount = 0,
    this.viewerLiked = false,
    this.viewerReaction,
    this.viewerBookmarked = false,
    this.viewerReposted = false,
    this.viewerFollowingAuthor = false,
    this.polls = const [],
  });

  String? get statusBadgeLabel => switch (status) {
        'draft' => 'DRAFT',
        'pending_review' => 'PENDING REVIEW',
        'rejected' => 'REJECTED',
        _ => null,
      };

  factory FeedPostCardModel.fromJson(Map<String, dynamic> json) {
    return FeedPostCardModel(
      id: json['id'] as int,
      postType: json['post_type'] as String? ?? 'social',
      status: json['status'] as String? ?? 'published',
      title: json['title'] as String?,
      excerpt: json['excerpt'] as String? ?? '',
      contentBlocks: (json['content_blocks'] as List<dynamic>? ?? [])
          .map((e) => ContentBlockModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      style: PostStyleModel.fromJson(json['style'] as Map<String, dynamic>?),
      coverImageUrl: resolveMediaUrl(json['cover_image_url']),
      categoryTag: json['category_tag'] as String? ?? 'Discussion',
      sourceName: json['source_name'] as String?,
      sourceUrl: json['source_url'] as String?,
      isPinned: json['is_pinned'] as bool? ?? false,
      reviewNotes: json['review_notes'] as String?,
      editedAt: json['edited_at'] as String?,
      createdAt: json['created_at'] as String? ?? '',
      author: PostAuthorModel.fromJson(json['author'] as Map<String, dynamic>),
      linkedAnime: json['linked_anime'] != null
          ? LinkedAnimeSnippetModel.fromJson(json['linked_anime'] as Map<String, dynamic>)
          : null,
      likesCount: json['likes_count'] as int? ?? 0,
      bookmarksCount: json['bookmarks_count'] as int? ?? 0,
      repostsCount: json['reposts_count'] as int? ?? 0,
      commentsCount: json['comments_count'] as int? ?? 0,
      viewerLiked: json['viewer_liked'] as bool? ?? false,
      viewerReaction: json['viewer_reaction'] as String?,
      viewerBookmarked: json['viewer_bookmarked'] as bool? ?? false,
      viewerReposted: json['viewer_reposted'] as bool? ?? false,
      viewerFollowingAuthor: json['viewer_following_author'] as bool? ?? false,
      polls: (json['polls'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PollModel.fromJson)
          .toList(),
    );
  }
}

class FeedPostPaginationModel {
  final List<FeedPostCardModel> items;
  final int total;
  final int page;
  final int totalPages;

  const FeedPostPaginationModel({
    required this.items,
    required this.total,
    required this.page,
    required this.totalPages,
  });

  factory FeedPostPaginationModel.fromJson(Map<String, dynamic> json) {
    return FeedPostPaginationModel(
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => FeedPostCardModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: json['total'] as int? ?? 0,
      page: json['page'] as int? ?? 1,
      totalPages: json['total_pages'] as int? ?? 1,
    );
  }
}

class PollOptionModel {
  final int id;
  final String label;
  final int sortOrder;
  final int? votesCount;
  final double? percentage;

  const PollOptionModel({
    required this.id,
    required this.label,
    this.sortOrder = 0,
    this.votesCount,
    this.percentage,
  });

  factory PollOptionModel.fromJson(Map<String, dynamic> json) {
    return PollOptionModel(
      id: (json['id'] as num).toInt(),
      label: json['label'] as String? ?? '',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      votesCount: (json['votes_count'] as num?)?.toInt(),
      percentage: (json['percentage'] as num?)?.toDouble(),
    );
  }
}

class PollModel {
  final String id;
  final int? postId;
  final String question;
  final bool allowMultiple;
  final bool blindUntilVoted;
  final String? closesAt;
  final bool isClosed;
  final int? totalVotes;
  final List<int> viewerVotedOptionIds;
  final bool resultsVisible;
  final List<PollOptionModel> options;
  final String? createdAt;

  const PollModel({
    required this.id,
    this.postId,
    required this.question,
    this.allowMultiple = false,
    this.blindUntilVoted = false,
    this.closesAt,
    this.isClosed = false,
    this.totalVotes,
    this.viewerVotedOptionIds = const [],
    this.resultsVisible = true,
    this.options = const [],
    this.createdAt,
  });

  factory PollModel.fromJson(Map<String, dynamic> json) {
    return PollModel(
      id: json['id']?.toString() ?? '',
      postId: (json['post_id'] as num?)?.toInt(),
      question: json['question'] as String? ?? '',
      allowMultiple: json['allow_multiple'] as bool? ?? false,
      blindUntilVoted: json['blind_until_voted'] as bool? ?? false,
      closesAt: json['closes_at']?.toString(),
      isClosed: json['is_closed'] as bool? ?? false,
      totalVotes: (json['total_votes'] as num?)?.toInt(),
      viewerVotedOptionIds: (json['viewer_voted_option_ids'] as List<dynamic>? ?? [])
          .whereType<num>()
          .map((e) => e.toInt())
          .toList(),
      resultsVisible: json['results_visible'] as bool? ?? true,
      options: (json['options'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PollOptionModel.fromJson)
          .toList(),
      createdAt: json['created_at']?.toString(),
    );
  }
}

class PostCommentModel {
  final int id;
  final int postId;
  final int? parentId;
  final String body;
  final String? mediaUrl;
  final String? mediaType;
  final LinkedAnimeSnippetModel? linkedAnime;
  final int likesCount;
  final bool viewerLiked;
  final bool isPinned;
  final String? editedAt;
  final bool isDeleted;
  final String createdAt;
  final PostAuthorModel author;
  final List<PostCommentModel> replies;

  const PostCommentModel({
    required this.id,
    required this.postId,
    this.parentId,
    required this.body,
    this.mediaUrl,
    this.mediaType,
    this.linkedAnime,
    this.likesCount = 0,
    this.viewerLiked = false,
    this.isPinned = false,
    this.editedAt,
    this.isDeleted = false,
    required this.createdAt,
    required this.author,
    this.replies = const [],
  });

  PostCommentModel copyWith({
    String? body,
    String? mediaUrl,
    String? mediaType,
    LinkedAnimeSnippetModel? linkedAnime,
    int? likesCount,
    bool? viewerLiked,
    bool? isPinned,
    String? editedAt,
    bool? isDeleted,
    List<PostCommentModel>? replies,
  }) {
    return PostCommentModel(
      id: id,
      postId: postId,
      parentId: parentId,
      body: body ?? this.body,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      mediaType: mediaType ?? this.mediaType,
      linkedAnime: linkedAnime ?? this.linkedAnime,
      likesCount: likesCount ?? this.likesCount,
      viewerLiked: viewerLiked ?? this.viewerLiked,
      isPinned: isPinned ?? this.isPinned,
      editedAt: editedAt ?? this.editedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt,
      author: author,
      replies: replies ?? this.replies,
    );
  }

  factory PostCommentModel.fromJson(Map<String, dynamic> json) {
    return PostCommentModel(
      id: json['id'] as int,
      postId: json['post_id'] as int,
      parentId: json['parent_id'] as int?,
      body: json['body'] as String? ?? '',
      mediaUrl: resolveCommunityMediaUrl(json['media_url'] as String?),
      mediaType: json['media_type'] as String?,
      linkedAnime: json['linked_anime'] is Map<String, dynamic>
          ? LinkedAnimeSnippetModel.fromJson(json['linked_anime'] as Map<String, dynamic>)
          : null,
      likesCount: json['likes_count'] as int? ?? 0,
      viewerLiked: json['viewer_liked'] as bool? ?? false,
      isPinned: json['is_pinned'] as bool? ?? false,
      editedAt: json['edited_at']?.toString(),
      isDeleted: json['is_deleted'] as bool? ?? false,
      createdAt: json['created_at'] as String? ?? '',
      author: PostAuthorModel.fromJson(json['author'] as Map<String, dynamic>),
      replies: (json['replies'] as List<dynamic>? ?? [])
          .map((e) => PostCommentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class PaginatedCommentsModel {
  final int postId;
  final List<PostCommentModel> items;
  final int totalRootComments;
  final bool hasMore;
  final int? nextOffset;

  const PaginatedCommentsModel({
    required this.postId,
    this.items = const [],
    this.totalRootComments = 0,
    this.hasMore = false,
    this.nextOffset,
  });

  factory PaginatedCommentsModel.fromJson(Map<String, dynamic> json) {
    return PaginatedCommentsModel(
      postId: (json['post_id'] as num?)?.toInt() ?? 0,
      items: (json['items'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PostCommentModel.fromJson)
          .toList(),
      totalRootComments: (json['total_root_comments'] as num?)?.toInt() ?? 0,
      hasMore: json['has_more'] as bool? ?? false,
      nextOffset: (json['next_offset'] as num?)?.toInt(),
    );
  }
}

class BlockedUserModel {
  final int id;
  final String username;
  final String? avatarUrl;
  final String? reason;
  final String? createdAt;

  const BlockedUserModel({
    required this.id,
    required this.username,
    this.avatarUrl,
    this.reason,
    this.createdAt,
  });

  factory BlockedUserModel.fromJson(Map<String, dynamic> json) {
    return BlockedUserModel(
      id: (json['id'] as num).toInt(),
      username: json['username'] as String? ?? '',
      avatarUrl: resolveMediaUrl(json['avatar_url']),
      reason: json['reason'] as String?,
      createdAt: json['created_at']?.toString(),
    );
  }
}

class PublicCreatorProfileModel {
  final int id;
  final String username;
  final String? avatarUrl;
  final String? bio;
  final String role;
  final int followersCount;
  final int followingCount;
  final int postsCount;
  final int tierListsCount;
  final bool viewerFollowing;
  final bool viewerBlocked;
  final String? joinedAt;
  final List<FeedPostCardModel> recentPosts;
  final List<CommunityTierListModel> recentTierLists;

  const PublicCreatorProfileModel({
    required this.id,
    required this.username,
    this.avatarUrl,
    this.bio,
    this.role = 'user',
    this.followersCount = 0,
    this.followingCount = 0,
    this.postsCount = 0,
    this.tierListsCount = 0,
    this.viewerFollowing = false,
    this.viewerBlocked = false,
    this.joinedAt,
    this.recentPosts = const [],
    this.recentTierLists = const [],
  });

  factory PublicCreatorProfileModel.fromJson(Map<String, dynamic> json) {
    return PublicCreatorProfileModel(
      id: (json['id'] as num).toInt(),
      username: json['username'] as String? ?? 'User',
      avatarUrl: resolveMediaUrl(json['avatar_url']),
      bio: json['bio'] as String?,
      role: json['role'] as String? ?? 'user',
      followersCount: (json['followers_count'] as num?)?.toInt() ?? 0,
      followingCount: (json['following_count'] as num?)?.toInt() ?? 0,
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
      tierListsCount: (json['tier_lists_count'] as num?)?.toInt() ?? 0,
      viewerFollowing: json['viewer_following'] as bool? ?? false,
      viewerBlocked: json['viewer_blocked'] as bool? ?? false,
      joinedAt: json['joined_at']?.toString(),
      recentPosts: (json['recent_posts'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(FeedPostCardModel.fromJson)
          .toList(),
      recentTierLists: (json['recent_tier_lists'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CommunityTierListModel.fromJson)
          .toList(),
    );
  }
}

class PostDetailModel extends FeedPostCardModel {
  final String body;
  final List<PostCommentModel> comments;
  final int totalRootComments;
  final bool hasMoreComments;
  final int? nextCommentOffset;

  const PostDetailModel({
    required super.id,
    required super.postType,
    required super.status,
    super.title,
    required super.excerpt,
    super.contentBlocks,
    super.style,
    super.coverImageUrl,
    required super.categoryTag,
    super.sourceName,
    super.sourceUrl,
    super.isPinned,
    super.reviewNotes,
    super.editedAt,
    required super.createdAt,
    required super.author,
    super.linkedAnime,
    super.likesCount,
    super.bookmarksCount,
    super.repostsCount,
    super.commentsCount,
    super.viewerLiked,
    super.viewerReaction,
    super.viewerBookmarked,
    super.viewerReposted,
    super.viewerFollowingAuthor,
    super.polls,
    required this.body,
    this.comments = const [],
    this.totalRootComments = 0,
    this.hasMoreComments = false,
    this.nextCommentOffset,
  });

  factory PostDetailModel.fromJson(Map<String, dynamic> json) {
    final base = FeedPostCardModel.fromJson(json);
    return PostDetailModel(
      id: base.id,
      postType: base.postType,
      status: base.status,
      title: base.title,
      excerpt: base.excerpt,
      contentBlocks: base.contentBlocks,
      style: base.style,
      coverImageUrl: base.coverImageUrl,
      categoryTag: base.categoryTag,
      sourceName: base.sourceName,
      sourceUrl: base.sourceUrl,
      isPinned: base.isPinned,
      reviewNotes: base.reviewNotes,
      editedAt: base.editedAt,
      createdAt: base.createdAt,
      author: base.author,
      linkedAnime: base.linkedAnime,
      likesCount: base.likesCount,
      bookmarksCount: base.bookmarksCount,
      repostsCount: base.repostsCount,
      commentsCount: base.commentsCount,
      viewerLiked: base.viewerLiked,
      viewerReaction: base.viewerReaction,
      viewerBookmarked: base.viewerBookmarked,
      viewerReposted: base.viewerReposted,
      viewerFollowingAuthor: base.viewerFollowingAuthor,
      polls: base.polls,
      body: json['body'] as String? ?? base.excerpt,
      comments: (json['comments'] as List<dynamic>? ?? [])
          .map((e) => PostCommentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalRootComments: (json['total_root_comments'] as num?)?.toInt() ?? 0,
      hasMoreComments: json['has_more_comments'] as bool? ?? false,
      nextCommentOffset: (json['next_comment_offset'] as num?)?.toInt(),
    );
  }

  PostDetailModel copyWithInteractions({
    int? likesCount,
    int? bookmarksCount,
    int? repostsCount,
    bool? viewerLiked,
    String? viewerReaction,
    bool? viewerBookmarked,
    bool? viewerReposted,
  }) {
    return PostDetailModel(
      id: id,
      postType: postType,
      status: status,
      title: title,
      excerpt: excerpt,
      contentBlocks: contentBlocks,
      style: style,
      coverImageUrl: coverImageUrl,
      categoryTag: categoryTag,
      sourceName: sourceName,
      sourceUrl: sourceUrl,
      isPinned: isPinned,
      reviewNotes: reviewNotes,
      editedAt: editedAt,
      createdAt: createdAt,
      author: author,
      linkedAnime: linkedAnime,
      likesCount: likesCount ?? this.likesCount,
      bookmarksCount: bookmarksCount ?? this.bookmarksCount,
      repostsCount: repostsCount ?? this.repostsCount,
      commentsCount: commentsCount,
      viewerLiked: viewerLiked ?? this.viewerLiked,
      viewerReaction: viewerReaction ?? this.viewerReaction,
      viewerBookmarked: viewerBookmarked ?? this.viewerBookmarked,
      viewerReposted: viewerReposted ?? this.viewerReposted,
      viewerFollowingAuthor: viewerFollowingAuthor,
      polls: polls,
      body: body,
      comments: comments,
      totalRootComments: totalRootComments,
      hasMoreComments: hasMoreComments,
      nextCommentOffset: nextCommentOffset,
    );
  }
}

class SidebarAnimeItemModel {
  final int id;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImageLarge;
  final String? coverImageMedium;
  final String? format;
  final int? episodes;
  final double? avgScore;
  final int trending;
  final List<String> genres;
  final String? reason;

  const SidebarAnimeItemModel({
    required this.id,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImageLarge,
    this.coverImageMedium,
    this.format,
    this.episodes,
    this.avgScore,
    this.trending = 0,
    this.genres = const [],
    this.reason,
  });

  String get displayTitle =>
      (titleEnglish != null && titleEnglish!.isNotEmpty)
          ? titleEnglish!
          : titleRomaji;

  String? get coverUrl => coverImageLarge ?? coverImageMedium;

  factory SidebarAnimeItemModel.fromJson(Map<String, dynamic> json) {
    return SidebarAnimeItemModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      titleRomaji: json['title_romaji']?.toString() ?? '',
      titleEnglish: json['title_english']?.toString(),
      coverImageLarge: resolveMediaUrl(json['cover_image_large']),
      coverImageMedium: resolveMediaUrl(json['cover_image_medium']),
      format: json['format']?.toString(),
      episodes: (json['episodes'] as num?)?.toInt(),
      avgScore: (json['avg_score'] as num?)?.toDouble(),
      trending: (json['trending'] as num?)?.toInt() ?? 0,
      genres: (json['genres'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      reason: json['reason']?.toString(),
    );
  }
}

class CommunitySidebarModel {
  final List<SidebarAnimeItemModel> trendingAnime;
  final List<FeedPostCardModel> suggestedPosts;

  const CommunitySidebarModel({
    this.trendingAnime = const [],
    this.suggestedPosts = const [],
  });

  factory CommunitySidebarModel.fromJson(Map<String, dynamic> json) {
    return CommunitySidebarModel(
      trendingAnime: (json['trending_anime'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SidebarAnimeItemModel.fromJson)
          .toList(),
      suggestedPosts: (json['suggested_posts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(FeedPostCardModel.fromJson)
          .toList(),
    );
  }
}
