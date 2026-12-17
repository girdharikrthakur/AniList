import 'package:anitrack/shared/models/anime_model.dart';

class GoblinListEntryModel {
  final int id;
  final int? sectionId;
  final int animeId;
  final String animeTitle;
  final String? animeTitleEnglish;
  final String? animeCover;
  final String? animeBanner;
  final String? animeFormat;
  final int? animeEpisodes;
  final double? animeScore;
  final List<String> animeGenres;
  final String weekLabel;
  final String category;
  final bool isHero;
  final int priority;
  final String goblinVerdict;
  final int chaosScore;
  final int? bingeMinutesEstimate;
  final String? customBadge;
  final bool isActive;
  final DateTime? updatedAt;

  const GoblinListEntryModel({
    required this.id,
    this.sectionId,
    required this.animeId,
    required this.animeTitle,
    this.animeTitleEnglish,
    this.animeCover,
    this.animeBanner,
    this.animeFormat,
    this.animeEpisodes,
    this.animeScore,
    this.animeGenres = const [],
    required this.weekLabel,
    required this.category,
    this.isHero = false,
    this.priority = 10,
    required this.goblinVerdict,
    this.chaosScore = 85,
    this.bingeMinutesEstimate,
    this.customBadge,
    this.isActive = true,
    this.updatedAt,
  });

  String get displayTitle {
    final eng = animeTitleEnglish?.trim();
    return (eng != null && eng.isNotEmpty) ? eng : animeTitle;
  }

  String get categoryLabel => switch (category) {
        'weekly_pick' => 'Weekly Pick',
        'hidden_gem' => 'Hidden Gem',
        'binge_trap' => 'Binge Trap',
        'chaos_pick' => 'Midnight Chaos',
        'zero_filler' => 'Zero Filler',
        _ => category.replaceAll('_', ' '),
      };

  /// Adapts this curated entry for shared [AnimeCard] and [AnimeCardCompact] renderers.
  AnimeModel toAnimeModel() => AnimeModel(
        id: animeId,
        titleRomaji: animeTitle,
        titleEnglish: animeTitleEnglish,
        coverImageLarge: animeCover,
        coverImageMedium: animeCover,
        bannerImage: animeBanner,
        format: animeFormat,
        episodes: animeEpisodes,
        avgScore: animeScore,
        genres: animeGenres,
        releaseTag: (customBadge != null && customBadge!.trim().isNotEmpty)
            ? customBadge!.trim()
            : categoryLabel,
        shortDescription: goblinVerdict,
      );

  factory GoblinListEntryModel.fromJson(Map<String, dynamic> json) {
    final rawGenres = json['anime_genres'];
    return GoblinListEntryModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      sectionId: (json['section_id'] as num?)?.toInt(),
      animeId: (json['anime_id'] as num?)?.toInt() ?? 0,
      animeTitle: (json['anime_title'] as String?) ?? 'Untitled',
      animeTitleEnglish: json['anime_title_english'] as String?,
      animeCover: json['anime_cover'] as String?,
      animeBanner: json['anime_banner'] as String?,
      animeFormat: json['anime_format'] as String?,
      animeEpisodes: (json['anime_episodes'] as num?)?.toInt(),
      animeScore: (json['anime_score'] as num?)?.toDouble(),
      animeGenres: rawGenres is List
          ? rawGenres.map((e) => e.toString()).toList(growable: false)
          : const [],
      weekLabel: (json['week_label'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'weekly_pick',
      isHero: json['is_hero'] == true,
      priority: (json['priority'] as num?)?.toInt() ?? 10,
      goblinVerdict: (json['goblin_verdict'] as String?) ?? '',
      chaosScore: (json['chaos_score'] as num?)?.toInt() ?? 85,
      bingeMinutesEstimate: (json['binge_minutes_estimate'] as num?)?.toInt(),
      customBadge: json['custom_badge'] as String?,
      isActive: json['is_active'] != false,
      updatedAt: json['updated_at'] is String
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}

class GoblinListSectionModel {
  final int id;
  final int tabId;
  final String title;
  final String? subtitle;
  final String layoutStyle;
  final int sortOrder;
  final bool isActive;
  final List<GoblinListEntryModel> items;

  const GoblinListSectionModel({
    required this.id,
    this.tabId = 0,
    required this.title,
    this.subtitle,
    this.layoutStyle = 'grid',
    this.sortOrder = 1,
    this.isActive = true,
    this.items = const [],
  });

  factory GoblinListSectionModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return GoblinListSectionModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      tabId: (json['tab_id'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? 'List',
      subtitle: json['subtitle'] as String?,
      layoutStyle: (json['layout_style'] as String?) ?? 'grid',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 1,
      isActive: json['is_active'] != false,
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((m) => GoblinListEntryModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
    );
  }
}

class GoblinListTabModel {
  final int id;
  final String slug;
  final String title;
  final String iconKey;
  final int sortOrder;
  final bool isActive;
  final bool heroEnabled;
  final String? heroBadge;
  final String? heroTitle;
  final String? heroSubtitle;
  final int? heroAnimeId;
  final String? heroAnimeTitle;
  final String? heroAnimeCover;
  final String? heroAnimeBanner;
  final double? heroAnimeScore;
  final int? heroAnimeEpisodes;
  final String? heroBannerUrl;
  final String? heroCtaLabel;
  final List<GoblinListSectionModel> sections;

  const GoblinListTabModel({
    required this.id,
    required this.slug,
    required this.title,
    this.iconKey = 'crest',
    this.sortOrder = 1,
    this.isActive = true,
    this.heroEnabled = true,
    this.heroBadge,
    this.heroTitle,
    this.heroSubtitle,
    this.heroAnimeId,
    this.heroAnimeTitle,
    this.heroAnimeCover,
    this.heroAnimeBanner,
    this.heroAnimeScore,
    this.heroAnimeEpisodes,
    this.heroBannerUrl,
    this.heroCtaLabel,
    this.sections = const [],
  });

  String? get resolvedHeroImage {
    if (heroBannerUrl != null && heroBannerUrl!.trim().isNotEmpty) {
      return heroBannerUrl;
    }
    if (heroAnimeBanner != null && heroAnimeBanner!.trim().isNotEmpty) {
      return heroAnimeBanner;
    }
    if (heroAnimeCover != null && heroAnimeCover!.trim().isNotEmpty) {
      return heroAnimeCover;
    }
    return null;
  }

  bool get hasCustomHero =>
      heroEnabled &&
      ((heroTitle != null && heroTitle!.trim().isNotEmpty) ||
          heroAnimeId != null ||
          (heroBannerUrl != null && heroBannerUrl!.trim().isNotEmpty));

  factory GoblinListTabModel.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections'];
    return GoblinListTabModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      slug: (json['slug'] as String?) ?? 'featured',
      title: (json['title'] as String?) ?? 'Featured',
      iconKey: (json['icon_key'] as String?) ?? 'crest',
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 1,
      isActive: json['is_active'] != false,
      heroEnabled: json['hero_enabled'] != false,
      heroBadge: json['hero_badge'] as String?,
      heroTitle: json['hero_title'] as String?,
      heroSubtitle: json['hero_subtitle'] as String?,
      heroAnimeId: (json['hero_anime_id'] as num?)?.toInt(),
      heroAnimeTitle: json['hero_anime_title'] as String?,
      heroAnimeCover: json['hero_anime_cover'] as String?,
      heroAnimeBanner: json['hero_anime_banner'] as String?,
      heroAnimeScore: (json['hero_anime_score'] as num?)?.toDouble(),
      heroAnimeEpisodes: (json['hero_anime_episodes'] as num?)?.toInt(),
      heroBannerUrl: json['hero_banner_url'] as String?,
      heroCtaLabel: json['hero_cta_label'] as String?,
      sections: rawSections is List
          ? rawSections
              .whereType<Map>()
              .map((m) => GoblinListSectionModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
    );
  }
}

class GoblinListPublicData {
  final Map<String, bool> sectionsEnabled;
  final String? selectedWeek;
  final List<String> weeks;
  final String? activeTabSlug;
  final List<GoblinListTabModel> tabs;
  final GoblinListEntryModel? heroPick;
  final List<GoblinListEntryModel> items;

  const GoblinListPublicData({
    this.sectionsEnabled = const {},
    this.selectedWeek,
    this.weeks = const [],
    this.activeTabSlug,
    this.tabs = const [],
    this.heroPick,
    this.items = const [],
  });

  bool sectionEnabled(String key) => sectionsEnabled[key] ?? true;

  factory GoblinListPublicData.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections_enabled'];
    final sections = <String, bool>{};
    if (rawSections is Map) {
      for (final entry in rawSections.entries) {
        if (entry.value is bool) {
          sections[entry.key.toString()] = entry.value as bool;
        }
      }
    }
    final rawWeeks = json['weeks'];
    final rawTabs = json['tabs'];
    final rawItems = json['items'];
    return GoblinListPublicData(
      sectionsEnabled: sections,
      selectedWeek: json['selected_week'] as String?,
      weeks: rawWeeks is List
          ? rawWeeks.map((e) => e.toString()).toList(growable: false)
          : const [],
      activeTabSlug: json['active_tab_slug'] as String?,
      tabs: rawTabs is List
          ? rawTabs
              .whereType<Map>()
              .map((m) => GoblinListTabModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
      heroPick: json['hero_pick'] is Map
          ? GoblinListEntryModel.fromJson(
              Map<String, dynamic>.from(json['hero_pick'] as Map),
            )
          : null,
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((m) => GoblinListEntryModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
    );
  }
}
