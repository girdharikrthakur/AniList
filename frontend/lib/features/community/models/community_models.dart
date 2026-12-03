import 'package:anitrack/core/constants/app_constants.dart';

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
  final apiUri = Uri.parse(AppConstants.apiBaseUrl);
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
    );
  }

  factory ContentBlockModel.fromJson(Map<String, dynamic> json) {
    final rawScores = (json['scores'] ?? (json['attributes'] is Map ? (json['attributes'] as Map)['scores'] : null)) as Map<String, dynamic>?;
    final rawAttributes = json['attributes'] as Map<String, dynamic>?;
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
      animeCover: json['anime_cover'] as String?,
      animeScore: (json['anime_score'] as num?)?.toDouble(),
      scores: rawScores?.map((k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0)),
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
    };
  }
}

class PostStyleModel {
  final String accent;
  final String fontStyle;
  final String layout;

  const PostStyleModel({
    this.accent = 'indigo',
    this.fontStyle = 'sans',
    this.layout = 'editorial',
  });

  PostStyleModel copyWith({String? accent, String? fontStyle, String? layout}) {
    return PostStyleModel(
      accent: accent ?? this.accent,
      fontStyle: fontStyle ?? this.fontStyle,
      layout: layout ?? this.layout,
    );
  }

  factory PostStyleModel.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PostStyleModel();
    return PostStyleModel(
      accent: json['accent'] as String? ?? 'indigo',
      fontStyle: json['font_style'] as String? ?? 'sans',
      layout: json['layout'] as String? ?? 'editorial',
    );
  }

  Map<String, dynamic> toJson() => {
        'accent': accent,
        'font_style': fontStyle,
        'layout': layout,
      };
}

class PostAuthorModel {
  final int id;
  final String username;
  final String? avatarUrl;
  final String role;

  const PostAuthorModel({
    required this.id,
    required this.username,
    this.avatarUrl,
    this.role = 'user',
  });

  bool get isStaff => role != 'user';

  factory PostAuthorModel.fromJson(Map<String, dynamic> json) {
    return PostAuthorModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username'] as String? ?? 'member',
      avatarUrl: json['avatar_url'] as String?,
      role: json['role'] as String? ?? 'user',
    );
  }
}

class LinkedAnimeSnippetModel {
  final int id;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImageLarge;
  final String? format;
  final double? avgScore;

  const LinkedAnimeSnippetModel({
    required this.id,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImageLarge,
    this.format,
    this.avgScore,
  });

  String get displayTitle =>
      (titleEnglish != null && titleEnglish!.isNotEmpty) ? titleEnglish! : titleRomaji;

  factory LinkedAnimeSnippetModel.fromJson(Map<String, dynamic> json) {
    return LinkedAnimeSnippetModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      titleRomaji: json['title_romaji'] as String? ?? '',
      titleEnglish: json['title_english'] as String?,
      coverImageLarge: json['cover_image_large'] as String?,
      format: json['format'] as String?,
      avgScore: (json['avg_score'] as num?)?.toDouble(),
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
  });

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
      coverImageUrl: json['cover_image_url'] as String?,
      categoryTag: json['category_tag'] as String? ?? 'Discussion',
      sourceName: json['source_name'] as String?,
      sourceUrl: json['source_url'] as String?,
      isPinned: json['is_pinned'] as bool? ?? false,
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

class PostCommentModel {
  final int id;
  final int postId;
  final int? parentId;
  final String body;
  final int likesCount;
  final String createdAt;
  final PostAuthorModel author;
  final List<PostCommentModel> replies;

  const PostCommentModel({
    required this.id,
    required this.postId,
    this.parentId,
    required this.body,
    this.likesCount = 0,
    required this.createdAt,
    required this.author,
    this.replies = const [],
  });

  factory PostCommentModel.fromJson(Map<String, dynamic> json) {
    return PostCommentModel(
      id: json['id'] as int,
      postId: json['post_id'] as int,
      parentId: json['parent_id'] as int?,
      body: json['body'] as String? ?? '',
      likesCount: json['likes_count'] as int? ?? 0,
      createdAt: json['created_at'] as String? ?? '',
      author: PostAuthorModel.fromJson(json['author'] as Map<String, dynamic>),
      replies: (json['replies'] as List<dynamic>? ?? [])
          .map((e) => PostCommentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class PostDetailModel extends FeedPostCardModel {
  final String body;
  final List<PostCommentModel> comments;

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
    required this.body,
    this.comments = const [],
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
      body: json['body'] as String? ?? base.excerpt,
      comments: (json['comments'] as List<dynamic>? ?? [])
          .map((e) => PostCommentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
