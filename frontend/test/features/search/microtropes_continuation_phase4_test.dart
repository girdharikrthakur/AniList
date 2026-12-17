import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/widgets/source_material_bridge_card.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';

void main() {
  group('Phase 4 Continuation, Canon Breakdown & Micro-Trope Discovery', () {
    test('AnimeDetailModel parses canon_breakdown, media_type relation, and continuation fields', () {
      final detail = AnimeDetailModel.fromJson({
        'id': 401,
        'title_romaji': 'Frieren',
        'episodes': 28,
        'manga_source_type': 'Manga',
        'manga_start_chapter': '61',
        'manga_start_volume': '7',
        'manga_adapted_range': 'Ch. 1 - 60',
        'manga_skipped_notes': 'None',
        'manga_verification_source': 'verified',
        'continuation_status': 'VERIFIED',
        'canon_breakdown': {
          'total_episodes': 28,
          'canon_count': 26,
          'mixed_canon_count': 2,
          'anime_canon_count': 0,
          'filler_count': 0,
          'recap_count': 0,
          'filler_percentage': 0.0,
        },
        'episodes_list': [
          {
            'id': 1,
            'number': 1,
            'title': 'The Journey Begins',
            'is_filler': false,
            'is_recap': false,
            'canon_type': 'MIXED_CANON',
          },
        ],
        'relations': [
          {
            'anime_id': null,
            'relation': 'SOURCE',
            'title': 'Sousou no Frieren',
            'anilist_id': 118586,
            'type': 'MANGA',
            'media_type': 'MANGA',
            'url': 'https://anilist.co/manga/118586',
          },
        ],
      });

      expect(detail.isContinuationVerified, isTrue);
      expect(detail.continuationStatus, 'VERIFIED');
      expect(detail.mangaAdaptedRange, 'Ch. 1 - 60');
      expect(detail.mangaSkippedNotes, 'None');
      expect(detail.canonBreakdown?.canonEpisodes, 26);
      expect(detail.canonBreakdown?.mixedCanonEpisodes, 2);
      expect(detail.episodesList.first.canonType, 'MIXED_CANON');
      expect(detail.relations.first.isMangaOrNovel, isTrue);
      expect(detail.relations.first.url, 'https://anilist.co/manga/118586');
    });

    testWidgets('SourceMaterialBridgeCard renders honest unverified state without fabricated chapters', (tester) async {
      const unverified = AnimeDetailModel(
        id: 402,
        titleRomaji: 'Unverified Series',
        mangaSourceType: 'Manga',
        mangaReadUrl: 'https://anilist.co/manga/12345',
        continuationStatus: 'SOURCE_LINKED',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: SourceMaterialBridgeCard(anime: unverified),
            ),
          ),
        ),
      );

      expect(
        find.text('Exact continuation chapter not yet verified. Open the linked source below.'),
        findsOneWidget,
      );
      expect(find.textContaining('START READING FROM'), findsNothing);
    });

    testWidgets('SourceMaterialBridgeCard displays verified chapter range and skipped notes', (tester) async {
      const verified = AnimeDetailModel(
        id: 403,
        titleRomaji: 'Verified Series',
        mangaSourceType: 'Manga',
        mangaStartChapter: '61',
        mangaStartVolume: '7',
        mangaAdaptedRange: 'Ch. 1 - 60',
        mangaSkippedNotes: 'Bonus 4-koma omitted',
        mangaVerificationSource: 'verified',
        continuationStatus: 'VERIFIED',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: SourceMaterialBridgeCard(anime: verified),
            ),
          ),
        ),
      );

      expect(find.text('MANGA · VERIFIED'), findsOneWidget);
      expect(find.text('Chapter 61 · Volume 7'), findsOneWidget);
      expect(find.text('Adapted Range: Ch. 1 - 60'), findsOneWidget);
      expect(find.text('Skipped in anime: Bonus 4-koma omitted'), findsOneWidget);
    });

    test('SearchNotifier passes include_tags, exclude_tags, audio_languages & platforms to /search', () async {
      final capturedParams = <Map<String, dynamic>>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedParams.add(Map<String, dynamic>.from(options.queryParameters));
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'items': <dynamic>[], 'total': 0, 'page': 1, 'per_page': 25},
              ),
            );
          },
        ),
      );

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        ],
      );
      addTearDown(container.dispose);

      container.read(searchProvider.notifier).updateFilter(
        const SearchFilter(
          includeTags: ['Politics', 'Economics'],
          excludeTags: ['Harem', 'Love Triangle'],
          tagMode: 'and',
          audioLanguages: ['Hindi'],
          platforms: ['Crunchyroll'],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(capturedParams, isNotEmpty);
      final params = capturedParams.last;
      expect(params['include_tags'], 'Politics,Economics');
      expect(params['exclude_tags'], 'Harem,Love Triangle');
      expect(params['tag_mode'], 'and');
      expect(params['audio_languages'], 'Hindi');
      expect(params['platforms'], 'Crunchyroll');
    });

    test('AnimeDetailModel.hasMangaBridge and needsMetadataHeal handle print originals', () {
      const printShow = AnimeDetailModel(
        id: 501,
        titleRomaji: 'Print Adaptation',
        description: 'Adapted from manga.',
        coverImageLarge: 'https://cdn.example/cover.jpg',
        genres: ['Adventure'],
        originalSource: 'MANGA',
      );
      expect(printShow.hasMangaBridge, isTrue);
      expect(printShow.needsMetadataHeal, isFalse);

      const missingSourceShow = AnimeDetailModel(
        id: 502,
        titleRomaji: 'Missing Source',
        description: 'Description present.',
        coverImageLarge: 'https://cdn.example/cover.jpg',
        genres: ['Drama'],
        originalSource: null,
      );
      expect(missingSourceShow.needsMetadataHeal, isTrue);

      const originalShow = AnimeDetailModel(
        id: 503,
        titleRomaji: 'Original Show',
        description: 'Anime original.',
        coverImageLarge: 'https://cdn.example/cover.jpg',
        genres: ['Sci-Fi'],
        originalSource: 'ORIGINAL',
      );
      expect(originalShow.hasMangaBridge, isFalse);
      expect(originalShow.needsMetadataHeal, isFalse);
    });

    testWidgets('SourceMaterialBridgeCard shows MangaUpdates attribution and accurate database link labels', (tester) async {
      const anilistLinked = AnimeDetailModel(
        id: 504,
        titleRomaji: 'Frieren',
        mangaSourceType: 'Manga',
        mangaStartChapter: '61',
        mangaStartVolume: '7',
        mangaAdaptedRange: 'Vol. 1, Ch. 1 - Vol. 7, Ch. 60',
        mangaReadUrl: 'https://anilist.co/manga/118586',
        mangaVerificationSource: 'mangaupdates',
        continuationStatus: 'VERIFIED',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: SourceMaterialBridgeCard(anime: anilistLinked),
            ),
          ),
        ),
      );

      expect(find.text('MangaUpdates synced continuation'), findsOneWidget);
      expect(find.text('View on AniList'), findsOneWidget);
      expect(find.text('Official Reader'), findsNothing);

      const muLinked = AnimeDetailModel(
        id: 505,
        titleRomaji: 'Frieren',
        mangaSourceType: 'Manga',
        mangaStartChapter: '61',
        mangaReadUrl: 'https://www.mangaupdates.com/series/frieren',
        mangaVerificationSource: 'mangaupdates',
        continuationStatus: 'VERIFIED',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: SourceMaterialBridgeCard(anime: muLinked),
            ),
          ),
        ),
      );

      expect(find.text('View on MangaUpdates'), findsOneWidget);
      expect(find.text('Official Reader'), findsNothing);
    });
  });
}
