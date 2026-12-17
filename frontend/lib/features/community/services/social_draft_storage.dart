import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/features/community/models/community_models.dart';

class SocialComposerDraft {
  final String title;
  final String body;
  final String categoryTag;
  final LinkedAnimeSnippetModel? linkedAnime;
  final List<PostMediaSlide> slides;
  final String youtubeUrl;
  final List<OgLinkPreviewModel> ogEmbeds;
  final bool spoilerEnabled;
  final String spoilerTitle;
  final String spoilerText;
  final bool spoilerShield;
  final String spoilerLabel;
  final bool pollEnabled;
  final String pollQuestion;
  final List<String> pollOptions;
  final bool pollAllowMultiple;
  final bool pollBlindUntilVoted;
  final String updatedAtIso;

  const SocialComposerDraft({
    this.title = '',
    this.body = '',
    this.categoryTag = 'Discussion',
    this.linkedAnime,
    this.slides = const [],
    this.youtubeUrl = '',
    this.ogEmbeds = const [],
    this.spoilerEnabled = false,
    this.spoilerTitle = '',
    this.spoilerText = '',
    this.spoilerShield = false,
    this.spoilerLabel = '',
    this.pollEnabled = false,
    this.pollQuestion = '',
    this.pollOptions = const ['', ''],
    this.pollAllowMultiple = false,
    this.pollBlindUntilVoted = false,
    this.updatedAtIso = '',
  });

  bool get hasMeaningfulContent =>
      title.trim().isNotEmpty ||
      body.trim().isNotEmpty ||
      slides.isNotEmpty ||
      youtubeUrl.trim().isNotEmpty ||
      ogEmbeds.isNotEmpty ||
      linkedAnime != null ||
      (spoilerEnabled && spoilerText.trim().isNotEmpty) ||
      (pollEnabled && pollQuestion.trim().isNotEmpty);

  Map<String, dynamic> toJson() => {
        'title': title,
        'body': body,
        'category_tag': categoryTag,
        if (linkedAnime != null)
          'linked_anime': {
            'id': linkedAnime!.id,
            'title_romaji': linkedAnime!.titleRomaji,
            'title_english': linkedAnime!.titleEnglish,
            'cover_image_large': linkedAnime!.coverImageLarge,
            'format': linkedAnime!.format,
            'season': linkedAnime!.season,
            'season_year': linkedAnime!.seasonYear,
            'episodes': linkedAnime!.episodes,
            'status': linkedAnime!.status,
            'genres': linkedAnime!.genres,
            'short_description': linkedAnime!.shortDescription,
            'avg_score': linkedAnime!.avgScore,
          },
        'slides': slides.map((s) => s.toJson()).toList(),
        'youtube_url': youtubeUrl,
        'og_embeds': ogEmbeds
            .map((e) => {
                  'url': e.url,
                  'domain': e.domain,
                  'site_name': e.siteName,
                  'title': e.title,
                  'description': e.description,
                  'image_url': e.imageUrl,
                  'favicon_url': e.faviconUrl,
                })
            .toList(),
        'spoiler_enabled': spoilerEnabled,
        'spoiler_title': spoilerTitle,
        'spoiler_text': spoilerText,
        'spoiler_shield': spoilerShield,
        'spoiler_label': spoilerLabel,
        'poll_enabled': pollEnabled,
        'poll_question': pollQuestion,
        'poll_options': pollOptions,
        'poll_allow_multiple': pollAllowMultiple,
        'poll_blind_until_voted': pollBlindUntilVoted,
        'updated_at': updatedAtIso,
      };

  factory SocialComposerDraft.fromJson(Map<String, dynamic> json) {
    final rawSlides = json['slides'] as List<dynamic>? ?? const [];
    final slides = <PostMediaSlide>[];
    for (int i = 0; i < rawSlides.length; i++) {
      final raw = rawSlides[i];
      if (raw is Map) {
        final m = Map<String, dynamic>.from(raw);
        final url = (m['url'] ?? '').toString();
        if (url.isNotEmpty) {
          slides.add(PostMediaSlide(
            id: (m['id'] ?? 'draft_s_$i').toString(),
            kind: PostMediaSlide.inferMediaKind(url, explicitKind: m['kind']?.toString()),
            url: url,
            posterUrl: m['poster']?.toString(),
            videoId: m['video_id']?.toString(),
            caption: m['caption']?.toString(),
            altText: m['alt_text']?.toString(),
          ));
        }
      }
    }

    final rawEmbeds = json['og_embeds'] as List<dynamic>? ?? const [];
    final embeds = rawEmbeds
        .whereType<Map>()
        .map((e) => OgLinkPreviewModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final opts = (json['poll_options'] as List<dynamic>? ?? const ['', ''])
        .map((e) => e.toString())
        .toList();

    return SocialComposerDraft(
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      categoryTag: (json['category_tag'] as String?) ?? 'Discussion',
      linkedAnime: json['linked_anime'] is Map
          ? LinkedAnimeSnippetModel.fromJson(
              Map<String, dynamic>.from(json['linked_anime'] as Map),
            )
          : null,
      slides: slides,
      youtubeUrl: (json['youtube_url'] as String?) ?? '',
      ogEmbeds: embeds,
      spoilerEnabled: json['spoiler_enabled'] as bool? ?? false,
      spoilerTitle: (json['spoiler_title'] as String?) ?? '',
      spoilerText: (json['spoiler_text'] as String?) ?? '',
      spoilerShield: json['spoiler_shield'] as bool? ?? false,
      spoilerLabel: (json['spoiler_label'] as String?) ?? '',
      pollEnabled: json['poll_enabled'] as bool? ?? false,
      pollQuestion: (json['poll_question'] as String?) ?? '',
      pollOptions: opts.length >= 2 ? opts : const ['', ''],
      pollAllowMultiple: json['poll_allow_multiple'] as bool? ?? false,
      pollBlindUntilVoted: json['poll_blind_until_voted'] as bool? ?? false,
      updatedAtIso: (json['updated_at'] as String?) ?? '',
    );
  }
}

/// Safe Hive/in-memory persistence helper for Social Composer drafts.
class SocialDraftStorage {
  SocialDraftStorage._();

  static const String _draftKey = 'social_composer_draft_v1';
  static String? _memoryFallback;

  static Future<Box?> _tryGetBox() async {
    try {
      if (Hive.isBoxOpen(AppConstants.communityBoxName)) {
        return Hive.box(AppConstants.communityBoxName);
      }
    } catch (_) {}
    return null;
  }

  static Future<SocialComposerDraft?> loadDraft() async {
    try {
      final box = await _tryGetBox();
      final raw = (box?.get(_draftKey) as String?) ?? _memoryFallback;
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final draft = SocialComposerDraft.fromJson(Map<String, dynamic>.from(decoded));
      return draft.hasMeaningfulContent ? draft : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveDraft(SocialComposerDraft draft) async {
    if (!draft.hasMeaningfulContent) {
      await clearDraft();
      return;
    }
    try {
      final encoded = jsonEncode(draft.toJson());
      _memoryFallback = encoded;
      final box = await _tryGetBox();
      await box?.put(_draftKey, encoded);
    } catch (_) {
      // Non-fatal persistence failure in memory-only/test contexts.
    }
  }

  static Future<void> clearDraft() async {
    _memoryFallback = null;
    try {
      final box = await _tryGetBox();
      await box?.delete(_draftKey);
    } catch (_) {}
  }
}
