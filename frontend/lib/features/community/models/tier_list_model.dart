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

class CommunityTierListModel {
  final String id;
  final String title;
  final String? description;
  final String userHandle;
  final DateTime createdAt;

  const CommunityTierListModel({
    required this.id,
    required this.title,
    this.description,
    required this.userHandle,
    required this.createdAt,
  });

  factory CommunityTierListModel.fromJson(Map<String, dynamic> json) {
    return CommunityTierListModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Anime Tier List',
      description: json['description'] as String?,
      userHandle: json['user_handle'] as String? ?? 'Otaku',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
