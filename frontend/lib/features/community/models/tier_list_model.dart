import 'package:flutter/material.dart';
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
  final DateTime createdAt;
  final DateTime? updatedAt;

  const CommunityTierListModel({
    required this.id,
    required this.title,
    this.description,
    required this.userHandle,
    this.visibility = 'public',
    this.rows = const [],
    required this.createdAt,
    this.updatedAt,
  });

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
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}
