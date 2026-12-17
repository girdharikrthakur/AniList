import 'package:flutter/material.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class TierRowModel {
  final String tier;
  final Color color;
  final List<AnimeModel> animes;

  const TierRowModel({
    required this.tier,
    required this.color,
    this.animes = const [],
  });

  TierRowModel copyWith({
    String? tier,
    Color? color,
    List<AnimeModel>? animes,
  }) {
    return TierRowModel(
      tier: tier ?? this.tier,
      color: color ?? this.color,
      animes: animes ?? this.animes,
    );
  }
}

class CommunityTierRowData {
  final String tier;
  final List<int> animeIds;
  final List<AnimeModel> animes;

  const CommunityTierRowData({
    required this.tier,
    this.animeIds = const [],
    this.animes = const [],
  });

  factory CommunityTierRowData.fromJson(Map<String, dynamic> json) {
    final rawIds = (json['anime_ids'] as List<dynamic>?) ?? const [];
    final rawAnimes = (json['animes'] as List<dynamic>?) ?? const [];
    return CommunityTierRowData(
      tier: json['tier'] as String? ?? '?',
      animeIds: rawIds.whereType<num>().map((e) => e.toInt()).toList(),
      animes: rawAnimes
          .whereType<Map<String, dynamic>>()
          .map((e) => AnimeModel.fromJson(e))
          .toList(),
    );
  }
}

class CommunityTierListModel {
  final String id;
  final String title;
  final String? description;
  final String userHandle;
  final String visibility;
  final List<CommunityTierRowData> rows;
  final int likesCount;
  final int bookmarksCount;
  final int commentsCount;
  final int remixesCount;
  final String? remixedFromId;
  final bool viewerLiked;
  final bool viewerBookmarked;
  final bool isFeatured;
  final bool isHidden;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const CommunityTierListModel({
    required this.id,
    required this.title,
    this.description,
    required this.userHandle,
    this.visibility = 'public',
    this.rows = const [],
    this.likesCount = 0,
    this.bookmarksCount = 0,
    this.commentsCount = 0,
    this.remixesCount = 0,
    this.remixedFromId,
    this.viewerLiked = false,
    this.viewerBookmarked = false,
    this.isFeatured = false,
    this.isHidden = false,
    required this.createdAt,
    this.updatedAt,
  });

  CommunityTierListModel copyWith({
    int? likesCount,
    int? bookmarksCount,
    int? commentsCount,
    int? remixesCount,
    bool? viewerLiked,
    bool? viewerBookmarked,
  }) {
    return CommunityTierListModel(
      id: id,
      title: title,
      description: description,
      userHandle: userHandle,
      visibility: visibility,
      rows: rows,
      likesCount: likesCount ?? this.likesCount,
      bookmarksCount: bookmarksCount ?? this.bookmarksCount,
      commentsCount: commentsCount ?? this.commentsCount,
      remixesCount: remixesCount ?? this.remixesCount,
      remixedFromId: remixedFromId,
      viewerLiked: viewerLiked ?? this.viewerLiked,
      viewerBookmarked: viewerBookmarked ?? this.viewerBookmarked,
      isFeatured: isFeatured,
      isHidden: isHidden,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory CommunityTierListModel.fromJson(Map<String, dynamic> json) {
    final rawRows = (json['rows'] as List<dynamic>?) ?? const [];
    return CommunityTierListModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Anime Tier List',
      description: json['description'] as String?,
      userHandle: json['user_handle'] as String? ?? 'Otaku',
      visibility: json['visibility'] as String? ?? 'public',
      rows: rawRows
          .whereType<Map<String, dynamic>>()
          .map(CommunityTierRowData.fromJson)
          .toList(),
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      bookmarksCount: (json['bookmarks_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      remixesCount: (json['remixes_count'] as num?)?.toInt() ?? 0,
      remixedFromId: json['remixed_from_id'] as String?,
      viewerLiked: json['viewer_liked'] as bool? ?? false,
      viewerBookmarked: json['viewer_bookmarked'] as bool? ?? false,
      isFeatured: json['is_featured'] as bool? ?? false,
      isHidden: json['is_hidden'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}

class TierListCommentModel {
  final int id;
  final String tierListId;
  final String body;
  final PostAuthorModel author;
  final DateTime createdAt;

  const TierListCommentModel({
    required this.id,
    required this.tierListId,
    required this.body,
    required this.author,
    required this.createdAt,
  });

  factory TierListCommentModel.fromJson(Map<String, dynamic> json) {
    return TierListCommentModel(
      id: (json['id'] as num).toInt(),
      tierListId: json['tier_list_id']?.toString() ?? '',
      body: json['body'] as String? ?? '',
      author: PostAuthorModel.fromJson(json['author'] as Map<String, dynamic>),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
