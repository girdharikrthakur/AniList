import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class UpcomingRailModel {
  final String id;
  final String title;
  final String? subtitle;
  final String icon;
  final String? tag;
  final List<AnimeModel> items;

  const UpcomingRailModel({
    required this.id,
    required this.title,
    this.subtitle,
    required this.icon,
    this.tag,
    required this.items,
  });

  factory UpcomingRailModel.fromJson(Map<String, dynamic> json) {
    return UpcomingRailModel(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      icon: json['icon'] as String? ?? 'trending_up',
      tag: json['tag'] as String?,
      items: (json['items'] as List<dynamic>?)
              ?.map((e) => AnimeModel.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
    );
  }
}

class UpcomingBundleModel {
  final List<HeroSlideModel> heroSlides;
  final List<UpcomingRailModel> rails;
  final int totalUpcoming;

  const UpcomingBundleModel({
    required this.heroSlides,
    required this.rails,
    required this.totalUpcoming,
  });

  factory UpcomingBundleModel.fromJson(
    Map<String, dynamic> json, {
    bool filter18Plus = false,
  }) {
    final rails = (json['rails'] as List<dynamic>?)
            ?.map((e) => UpcomingRailModel.fromJson(Map<String, dynamic>.from(e)))
            .map(
              (rail) => filter18Plus
                  ? UpcomingRailModel(
                      id: rail.id,
                      title: rail.title,
                      subtitle: rail.subtitle,
                      icon: rail.icon,
                      tag: rail.tag,
                      items: rail.items.where((a) => !a.is18Plus).toList(),
                    )
                  : rail,
            )
            .where((rail) => rail.items.isNotEmpty)
            .toList() ??
        [];

    final slides = (json['hero_slides'] as List<dynamic>?)
            ?.map((e) => HeroSlideModel.fromJson(Map<String, dynamic>.from(e)))
            .where((slide) => !filter18Plus || !slide.is18Plus)
            .toList() ??
        [];

    return UpcomingBundleModel(
      heroSlides: slides,
      rails: rails,
      totalUpcoming: json['total_upcoming'] as int? ?? 0,
    );
  }
}
