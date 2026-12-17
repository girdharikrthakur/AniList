import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';

class ProfileFollowUserModel {
  final int id;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final String role;
  final bool isVerified;
  final String? bioSnippet;
  final bool viewerFollowing;
  final bool followsViewer;

  const ProfileFollowUserModel({
    required this.id,
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.role = 'user',
    this.isVerified = false,
    this.bioSnippet,
    this.viewerFollowing = false,
    this.followsViewer = false,
  });

  String get effectiveDisplayName =>
      (displayName != null && displayName!.trim().isNotEmpty)
          ? displayName!.trim()
          : username;

  ProfileFollowUserModel copyWith({bool? viewerFollowing}) {
    return ProfileFollowUserModel(
      id: id,
      username: username,
      displayName: displayName,
      avatarUrl: avatarUrl,
      role: role,
      isVerified: isVerified,
      bioSnippet: bioSnippet,
      viewerFollowing: viewerFollowing ?? this.viewerFollowing,
      followsViewer: followsViewer,
    );
  }

  factory ProfileFollowUserModel.fromJson(Map<String, dynamic> json) {
    return ProfileFollowUserModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username']?.toString() ?? 'unknown',
      displayName: json['display_name']?.toString(),
      avatarUrl: resolveCommunityMediaUrl(json['avatar_url']?.toString()),
      role: json['role']?.toString() ?? 'user',
      isVerified: json['is_verified'] as bool? ?? false,
      bioSnippet: json['bio_snippet']?.toString(),
      viewerFollowing: json['viewer_following'] as bool? ?? false,
      followsViewer: json['follows_viewer'] as bool? ?? false,
    );
  }
}

class SuggestedCreatorModel {
  final int id;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final String role;
  final bool isVerified;
  final String? bioSnippet;
  final int followersCount;
  final int postsCount;
  final bool viewerFollowing;
  final bool followsViewer;

  const SuggestedCreatorModel({
    required this.id,
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.role = 'user',
    this.isVerified = false,
    this.bioSnippet,
    this.followersCount = 0,
    this.postsCount = 0,
    this.viewerFollowing = false,
    this.followsViewer = false,
  });

  String get effectiveDisplayName =>
      (displayName != null && displayName!.trim().isNotEmpty)
          ? displayName!.trim()
          : username;

  SuggestedCreatorModel copyWith({
    bool? viewerFollowing,
    int? followersCount,
  }) {
    return SuggestedCreatorModel(
      id: id,
      username: username,
      displayName: displayName,
      avatarUrl: avatarUrl,
      role: role,
      isVerified: isVerified,
      bioSnippet: bioSnippet,
      followersCount: followersCount ?? this.followersCount,
      postsCount: postsCount,
      viewerFollowing: viewerFollowing ?? this.viewerFollowing,
      followsViewer: followsViewer,
    );
  }

  factory SuggestedCreatorModel.fromJson(Map<String, dynamic> json) {
    return SuggestedCreatorModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username']?.toString() ?? 'unknown',
      displayName: json['display_name']?.toString(),
      avatarUrl: resolveCommunityMediaUrl(json['avatar_url']?.toString()),
      role: json['role']?.toString() ?? 'user',
      isVerified: json['is_verified'] as bool? ?? false,
      bioSnippet: json['bio_snippet']?.toString(),
      followersCount: (json['followers_count'] as num?)?.toInt() ?? 0,
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
      viewerFollowing: json['viewer_following'] as bool? ?? false,
      followsViewer: json['follows_viewer'] as bool? ?? false,
    );
  }
}

class ProfileReplyItemModel {
  final int id;
  final int postId;
  final String? postTitle;
  final String? postExcerpt;
  final String? postAuthorUsername;
  final String body;
  final String? mediaUrl;
  final String? mediaType;
  final LinkedAnimeSnippetModel? linkedAnime;
  final int likesCount;
  final DateTime createdAt;
  final DateTime? editedAt;

  const ProfileReplyItemModel({
    required this.id,
    required this.postId,
    this.postTitle,
    this.postExcerpt,
    this.postAuthorUsername,
    required this.body,
    this.mediaUrl,
    this.mediaType,
    this.linkedAnime,
    this.likesCount = 0,
    required this.createdAt,
    this.editedAt,
  });

  factory ProfileReplyItemModel.fromJson(Map<String, dynamic> json) {
    return ProfileReplyItemModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      postId: (json['post_id'] as num?)?.toInt() ?? 0,
      postTitle: json['post_title']?.toString(),
      postExcerpt: json['post_excerpt']?.toString(),
      postAuthorUsername: json['post_author_username']?.toString(),
      body: json['body']?.toString() ?? '',
      mediaUrl: resolveCommunityMediaUrl(json['media_url']?.toString()),
      mediaType: json['media_type']?.toString(),
      linkedAnime: json['linked_anime'] is Map<String, dynamic>
          ? LinkedAnimeSnippetModel.fromJson(
              json['linked_anime'] as Map<String, dynamic>,
            )
          : null,
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      createdAt:
          parseServerUtc(json['created_at']?.toString())?.toLocal() ??
          DateTime.now(),
      editedAt: parseServerUtc(json['edited_at']?.toString())?.toLocal(),
    );
  }
}

class ProfileMediaItemModel {
  final int postId;
  final String blockId;
  final String mediaKind; // 'image' | 'gif' | 'video' | 'youtube'
  final String url;
  final String? thumbnailUrl;
  final String? caption;
  final int galleryCount;
  final DateTime createdAt;

  const ProfileMediaItemModel({
    required this.postId,
    required this.blockId,
    required this.mediaKind,
    required this.url,
    this.thumbnailUrl,
    this.caption,
    this.galleryCount = 1,
    required this.createdAt,
  });

  factory ProfileMediaItemModel.fromJson(Map<String, dynamic> json) {
    final rawUrl = resolveCommunityMediaUrl(json['url']?.toString()) ?? '';
    return ProfileMediaItemModel(
      postId: (json['post_id'] as num?)?.toInt() ?? 0,
      blockId: json['block_id']?.toString() ?? '',
      mediaKind: json['media_kind']?.toString() ?? 'image',
      url: rawUrl,
      thumbnailUrl: resolveCommunityMediaUrl(json['thumbnail_url']?.toString()),
      caption: json['caption']?.toString(),
      galleryCount: (json['gallery_count'] as num?)?.toInt() ?? 1,
      createdAt:
          parseServerUtc(json['created_at']?.toString())?.toLocal() ??
          DateTime.now(),
    );
  }
}

class ProfileAnimeEntryModel {
  final int animeId;
  final String titleRomaji;
  final String? titleEnglish;
  final String? coverImageLarge;
  final String? coverImageMedium;
  final String? format;
  final int? episodes;
  final int progress;
  final String status;
  final double? score;
  final double? avgScore;

  const ProfileAnimeEntryModel({
    required this.animeId,
    required this.titleRomaji,
    this.titleEnglish,
    this.coverImageLarge,
    this.coverImageMedium,
    this.format,
    this.episodes,
    this.progress = 0,
    required this.status,
    this.score,
    this.avgScore,
  });

  String get displayTitle =>
      (titleEnglish != null && titleEnglish!.trim().isNotEmpty)
          ? titleEnglish!.trim()
          : titleRomaji;

  String? get coverUrl => coverImageLarge ?? coverImageMedium;

  factory ProfileAnimeEntryModel.fromJson(Map<String, dynamic> json) {
    return ProfileAnimeEntryModel(
      animeId: (json['anime_id'] as num?)?.toInt() ?? 0,
      titleRomaji: json['title_romaji']?.toString() ?? '',
      titleEnglish: json['title_english']?.toString(),
      coverImageLarge:
          resolveCommunityMediaUrl(json['cover_image_large']?.toString()),
      coverImageMedium:
          resolveCommunityMediaUrl(json['cover_image_medium']?.toString()),
      format: json['format']?.toString(),
      episodes: (json['episodes'] as num?)?.toInt(),
      progress: (json['progress'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'WATCHING',
      score: (json['score'] as num?)?.toDouble(),
      avgScore: (json['avg_score'] as num?)?.toDouble(),
    );
  }
}

class ProfileTabPageModel {
  final String tab;
  final bool isPrivate;
  final String? privacyMessage;
  final int total;
  final int page;
  final int perPage;
  final bool hasNext;
  final List<FeedPostCardModel> posts;
  final List<ProfileReplyItemModel> replies;
  final List<ProfileMediaItemModel> mediaItems;
  final List<ProfileAnimeEntryModel> animeItems;
  final List<CommunityTierListModel> tierLists;

  const ProfileTabPageModel({
    required this.tab,
    this.isPrivate = false,
    this.privacyMessage,
    this.total = 0,
    this.page = 1,
    this.perPage = 20,
    this.hasNext = false,
    this.posts = const [],
    this.replies = const [],
    this.mediaItems = const [],
    this.animeItems = const [],
    this.tierLists = const [],
  });

  factory ProfileTabPageModel.fromJson(Map<String, dynamic> json) {
    return ProfileTabPageModel(
      tab: json['tab']?.toString() ?? 'posts',
      isPrivate: json['is_private'] as bool? ?? false,
      privacyMessage: json['privacy_message']?.toString(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      perPage: (json['per_page'] as num?)?.toInt() ?? 20,
      hasNext: json['has_next'] as bool? ?? false,
      posts: (json['posts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(FeedPostCardModel.fromJson)
          .toList(),
      replies: (json['replies'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProfileReplyItemModel.fromJson)
          .toList(),
      mediaItems: (json['media_items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProfileMediaItemModel.fromJson)
          .toList(),
      animeItems: (json['anime_items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProfileAnimeEntryModel.fromJson)
          .toList(),
      tierLists: (json['tier_lists'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CommunityTierListModel.fromJson)
          .toList(),
    );
  }
}

class ProfileConnectionsPageModel {
  final String tab;
  final List<ProfileFollowUserModel> items;
  final int total;
  final int page;
  final int perPage;
  final bool hasNext;

  const ProfileConnectionsPageModel({
    required this.tab,
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.perPage = 20,
    this.hasNext = false,
  });

  factory ProfileConnectionsPageModel.fromJson(Map<String, dynamic> json) {
    return ProfileConnectionsPageModel(
      tab: json['tab']?.toString() ?? 'followers',
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProfileFollowUserModel.fromJson)
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      perPage: (json['per_page'] as num?)?.toInt() ?? 20,
      hasNext: json['has_next'] as bool? ?? false,
    );
  }
}

class FullUserProfileModel {
  final int id;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final String? bannerUrl;
  final String role;
  final bool isVerified;
  final String? bio;
  final String? location;
  final String? websiteUrl;
  final String profileAccent;
  final DateTime? joinedAt;
  final int followersCount;
  final int followingCount;
  final int postsCount;
  final int repliesCount;
  final int mediaCount;
  final int likesCount;
  final int tierListsCount;
  final int? pinnedPostId;
  final FeedPostCardModel? pinnedPost;
  final bool isSelf;
  final bool viewerFollowing;
  final bool followsViewer;
  final bool viewerBlocked;
  final bool isBlockedByTarget;
  final bool showLikesPublicly;
  final bool showWatchlistPublicly;
  final int mutualFollowersCount;
  final List<ProfileFollowUserModel> mutualFollowers;
  final List<ProfileMediaItemModel> recentMediaPreviews;
  final List<FeedPostCardModel> recentPosts;
  final List<CommunityTierListModel> publicTierLists;

  const FullUserProfileModel({
    required this.id,
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.bannerUrl,
    this.role = 'user',
    this.isVerified = false,
    this.bio,
    this.location,
    this.websiteUrl,
    this.profileAccent = 'indigo',
    this.joinedAt,
    this.followersCount = 0,
    this.followingCount = 0,
    this.postsCount = 0,
    this.repliesCount = 0,
    this.mediaCount = 0,
    this.likesCount = 0,
    this.tierListsCount = 0,
    this.pinnedPostId,
    this.pinnedPost,
    this.isSelf = false,
    this.viewerFollowing = false,
    this.followsViewer = false,
    this.viewerBlocked = false,
    this.isBlockedByTarget = false,
    this.showLikesPublicly = true,
    this.showWatchlistPublicly = true,
    this.mutualFollowersCount = 0,
    this.mutualFollowers = const [],
    this.recentMediaPreviews = const [],
    this.recentPosts = const [],
    this.publicTierLists = const [],
  });

  String get effectiveDisplayName =>
      (displayName != null && displayName!.trim().isNotEmpty)
          ? displayName!.trim()
          : username;

  bool get isStaffRole =>
      role == 'admin' || role == 'super_admin' || role == 'moderator' || role == 'catalog_editor';

  FullUserProfileModel copyWith({
    String? displayName,
    String? avatarUrl,
    String? bannerUrl,
    bool clearBanner = false,
    String? bio,
    String? location,
    String? websiteUrl,
    String? profileAccent,
    int? followersCount,
    int? followingCount,
    int? pinnedPostId,
    bool clearPinnedPost = false,
    FeedPostCardModel? pinnedPost,
    bool? viewerFollowing,
    bool? viewerBlocked,
    bool? showLikesPublicly,
    bool? showWatchlistPublicly,
  }) {
    return FullUserProfileModel(
      id: id,
      username: username,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bannerUrl: clearBanner ? null : (bannerUrl ?? this.bannerUrl),
      role: role,
      isVerified: isVerified,
      bio: bio ?? this.bio,
      location: location ?? this.location,
      websiteUrl: websiteUrl ?? this.websiteUrl,
      profileAccent: profileAccent ?? this.profileAccent,
      joinedAt: joinedAt,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      postsCount: postsCount,
      repliesCount: repliesCount,
      mediaCount: mediaCount,
      likesCount: likesCount,
      tierListsCount: tierListsCount,
      pinnedPostId: clearPinnedPost ? null : (pinnedPostId ?? this.pinnedPostId),
      pinnedPost: clearPinnedPost ? null : (pinnedPost ?? this.pinnedPost),
      isSelf: isSelf,
      viewerFollowing: viewerFollowing ?? this.viewerFollowing,
      followsViewer: followsViewer,
      viewerBlocked: viewerBlocked ?? this.viewerBlocked,
      isBlockedByTarget: isBlockedByTarget,
      showLikesPublicly: showLikesPublicly ?? this.showLikesPublicly,
      showWatchlistPublicly:
          showWatchlistPublicly ?? this.showWatchlistPublicly,
      mutualFollowersCount: mutualFollowersCount,
      mutualFollowers: mutualFollowers,
      recentMediaPreviews: recentMediaPreviews,
      recentPosts: recentPosts,
      publicTierLists: publicTierLists,
    );
  }

  factory FullUserProfileModel.fromJson(Map<String, dynamic> json) {
    return FullUserProfileModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username']?.toString() ?? 'unknown',
      displayName: json['display_name']?.toString(),
      avatarUrl: resolveCommunityMediaUrl(json['avatar_url']?.toString()),
      bannerUrl: resolveCommunityMediaUrl(json['banner_url']?.toString()),
      role: json['role']?.toString() ?? 'user',
      isVerified: json['is_verified'] as bool? ?? false,
      bio: json['bio']?.toString(),
      location: json['location']?.toString(),
      websiteUrl: json['website_url']?.toString(),
      profileAccent: json['profile_accent']?.toString() ?? 'indigo',
      joinedAt: json['joined_at'] != null
          ? DateTime.tryParse(json['joined_at'].toString())
          : null,
      followersCount: (json['followers_count'] as num?)?.toInt() ?? 0,
      followingCount: (json['following_count'] as num?)?.toInt() ?? 0,
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
      repliesCount: (json['replies_count'] as num?)?.toInt() ?? 0,
      mediaCount: (json['media_count'] as num?)?.toInt() ?? 0,
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      tierListsCount: (json['tier_lists_count'] as num?)?.toInt() ?? 0,
      pinnedPostId: (json['pinned_post_id'] as num?)?.toInt(),
      pinnedPost: json['pinned_post'] is Map<String, dynamic>
          ? FeedPostCardModel.fromJson(
              json['pinned_post'] as Map<String, dynamic>,
            )
          : null,
      isSelf: json['is_self'] as bool? ?? false,
      viewerFollowing: json['viewer_following'] as bool? ?? false,
      followsViewer: json['follows_viewer'] as bool? ?? false,
      viewerBlocked: json['viewer_blocked'] as bool? ?? false,
      isBlockedByTarget: json['is_blocked_by_target'] as bool? ?? false,
      showLikesPublicly: json['show_likes_publicly'] as bool? ?? true,
      showWatchlistPublicly: json['show_watchlist_publicly'] as bool? ?? true,
      mutualFollowersCount:
          (json['mutual_followers_count'] as num?)?.toInt() ?? 0,
      mutualFollowers: (json['mutual_followers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ProfileFollowUserModel.fromJson)
          .toList(),
      recentMediaPreviews:
          (json['recent_media_previews'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(ProfileMediaItemModel.fromJson)
              .toList(),
      recentPosts: (json['recent_posts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(FeedPostCardModel.fromJson)
          .toList(),
      publicTierLists: (json['public_tier_lists'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CommunityTierListModel.fromJson)
          .toList(),
    );
  }
}
