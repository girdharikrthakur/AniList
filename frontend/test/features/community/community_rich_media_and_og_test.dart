import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/services/social_draft_storage.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/features/community/widgets/og_link_preview_card.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/shared_anime_embed_card.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

class _StubFlagsNotifier extends FeatureFlagsNotifier {
  _StubFlagsNotifier(FeatureFlagsState initial) : super(Dio()) {
    state = initial;
  }

  @override
  Future<void> loadFlags({bool force = false}) async {}
}

class _StubAuthNotifier extends AuthStateNotifier {
  _StubAuthNotifier(AuthState initial, Ref ref)
      : super(
          ref.read(dioProvider),
          ref.read(tokenStorageProvider),
          ref.read(dataCacheServiceProvider),
        ) {
    state = initial;
  }

  @override
  Future<void> checkAuthStatus() async {}
}

void main() {
  group('Rich Shared Anime Card, Instagram Carousel, OG Link Preview & Chat GIFs', () {
    testWidgets(
      'SharedAnimeEmbedCard renders >=2x cover (88x124 / 80x112), full details, and zero star icons',
      (tester) async {
        const snippet = LinkedAnimeSnippetModel(
          id: 42,
          titleRomaji: 'Sousou no Frieren',
          titleEnglish: 'Frieren: Beyond Journey\'s End',
          coverImageLarge: 'https://cdn.example.com/frieren.jpg',
          format: 'TV',
          season: 'FALL',
          seasonYear: 2023,
          episodes: 28,
          status: 'FINISHED',
          genres: ['Adventure', 'Fantasy', 'Drama'],
          shortDescription: 'After a ten-year quest, an elven mage reflects on fleeting human lives.',
          avgScore: 9.1,
        );

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      SharedAnimeEmbedCard(anime: snippet, compact: false),
                      SizedBox(height: 12),
                      SharedAnimeEmbedCard(
                        anime: snippet,
                        compact: true,
                        headerLabel: 'SHARED ANIME',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text("Frieren: Beyond Journey's End"), findsNWidgets(2));
        expect(find.textContaining('Fall 2023'), findsNWidgets(2));
        expect(find.textContaining('28 ep'), findsNWidgets(2));
        expect(find.text('Adventure'), findsNWidgets(2));
        expect(find.text('Fantasy'), findsNWidgets(2));
        expect(find.text('Drama'), findsOneWidget); // compact limits to 2 genres, full shows 3
        expect(find.text('9.1'), findsNWidgets(2));

        // Verify cover image dimensions are >= 2x sidebar (40x54)
        final images = tester.widgetList<AniNetworkImage>(find.byType(AniNetworkImage)).toList();
        expect(images.length, 2);
        expect(images[0].width, greaterThanOrEqualTo(88));
        expect(images[0].height, greaterThanOrEqualTo(124));
        expect(images[1].width, greaterThanOrEqualTo(80));
        expect(images[1].height, greaterThanOrEqualTo(112));

        // Zero star-shaped icons rule verification
        final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
        for (final icon in icons) {
          expect(icon.icon, isNot(Icons.star));
          expect(icon.icon, isNot(Symbols.star));
          expect(icon.icon, isNot(Symbols.kid_star));
        }
      },
    );

    testWidgets(
      'PostMediaCarousel paginates mixed slides (image, gif, video) & toggles Episode Spoiler Shield',
      (tester) async {
        final slides = [
          const PostMediaSlide(
            id: 's0',
            kind: 'image',
            url: 'https://cdn.example.com/frame1.jpg',
            caption: 'Slide 1 Landscape',
            altText: 'Sunset over capitol',
          ),
          const PostMediaSlide(
            id: 's1',
            kind: 'gif',
            url: 'https://cdn.example.com/sakuga.gif',
            caption: 'Slide 2 Animated GIF',
          ),
          const PostMediaSlide(
            id: 's2',
            kind: 'video',
            url: 'https://cdn.example.com/clip.mp4',
            caption: 'Slide 3 Video Clip',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    PostMediaCarousel(slides: slides),
                    const SizedBox(height: 16),
                    PostMediaCarousel(
                      slides: [slides.first],
                      spoilerShield: true,
                      spoilerLabel: 'Episode 28 Finale Spoiler',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('carousel_counter_badge')), findsOneWidget);
        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.text('Slide 1 Landscape'), findsNWidgets(2));
        expect(find.text('ALT'), findsNWidgets(2));

        // Tap next chevron to advance carousel to GIF slide
        await tester.tap(find.byKey(const Key('carousel_next_button')));
        await tester.pumpAndSettle();

        expect(find.text('2 / 3'), findsOneWidget);
        expect(find.text('Slide 2 Animated GIF'), findsOneWidget);
        expect(find.text('GIF'), findsOneWidget);

        // Verify AniNetworkImage skips memCacheWidth for animated .gif URLs
        final cachedImgs = tester
            .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .where((w) => w.imageUrl.endsWith('.gif'))
            .toList();
        expect(cachedImgs, isNotEmpty);
        expect(cachedImgs.first.memCacheWidth, isNull);

        // Advance to video clip slide
        await tester.tap(find.byKey(const Key('carousel_next_button')));
        await tester.pumpAndSettle();
        expect(find.text('3 / 3'), findsOneWidget);
        expect(find.text('Slide 3 Video Clip'), findsOneWidget);

        // Verify Spoiler Shield overlay & Reveal Media button on second carousel
        expect(find.text('Episode 28 Finale Spoiler'), findsOneWidget);
        expect(find.text('Reveal Media'), findsOneWidget);
        await tester.ensureVisible(find.text('Reveal Media'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reveal Media'));
        await tester.pumpAndSettle();
        expect(find.text('Reveal Media'), findsNothing);
      },
    );

    testWidgets(
      'FeedPostCard renders Carousel, OgLinkPreviewCard, and rich SharedAnimeEmbedCard together',
      (tester) async {
        final post = FeedPostCardModel(
          id: 99,
          postType: 'social',
          status: 'published',
          categoryTag: 'Showcase',
          title: 'Top Autumn Showcase',
          excerpt: 'Check out these 3 stills + external article!',
          createdAt: '2026-12-15T12:00:00Z',
          author: const PostAuthorModel(id: 1, username: 'gk101', role: 'user'),
          style: const PostStyleModel(accent: 'indigo'),
          linkedAnime: const LinkedAnimeSnippetModel(
            id: 77,
            titleRomaji: 'Naruto',
            format: 'TV',
            episodes: 220,
            seasonYear: 2002,
            genres: ['Action', 'Adventure'],
            avgScore: 8.0,
          ),
          contentBlocks: const [
            ContentBlockModel(id: 'p0', type: 'paragraph', text: 'Great show!'),
            ContentBlockModel(
              id: 'g0',
              type: 'gallery',
              attributes: {
                'items': [
                  {'id': 'a', 'kind': 'image', 'url': 'https://cdn.example.com/1.jpg'},
                  {'id': 'b', 'kind': 'gif', 'url': 'https://cdn.example.com/2.gif'},
                ],
              },
            ),
            ContentBlockModel(
              id: 'e0',
              type: 'embed',
              url: 'https://myanimelist.net/anime/20',
              title: 'Naruto - MyAnimeList.net',
              attributes: {
                'domain': 'myanimelist.net',
                'site_name': 'MyAnimeList',
                'description': 'Full episode guide and character info.',
                'image_url': 'https://cdn.example.com/og_naruto.jpg',
              },
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith((ref) {
                return _StubFlagsNotifier(
                  const FeatureFlagsState(
                    flags: {
                      'community_link_previews_enabled': true,
                      'community_video_posts_enabled': true,
                    },
                    isLoading: false,
                  ),
                );
              }),
              authStateProvider.overrideWith((ref) {
                return _StubAuthNotifier(
                  const Authenticated(
                    accessToken: 'tok',
                    user: UserModel(
                      id: 2,
                      email: 'viewer@test.com',
                      username: 'viewer',
                      role: 'user',
                    ),
                  ),
                  ref,
                );
              }),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: FeedPostCard(post: post),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(PostMediaCarousel), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.byType(OgLinkPreviewCard), findsOneWidget);
        expect(find.text('Naruto - MyAnimeList.net'), findsOneWidget);
        expect(find.byType(SharedAnimeEmbedCard), findsOneWidget);
        expect(find.textContaining('220 ep'), findsOneWidget);
      },
    );

    test('Models & SocialDraftStorage round-trip GIF, Video, OG Embed, and Enriched Anime fields', () async {
      final msg = WatchPartyChatMessageModel.fromJson({
        'id': 'm1',
        'user_handle': 'gk101',
        'timestamp_seconds': 84,
        'message': '',
        'media_url': '/media/uploads/hype.gif',
        'media_type': 'gif',
        'linked_anime': {
          'id': 11,
          'title_romaji': 'One Piece',
          'format': 'TV',
          'episodes': 1100,
          'genres': ['Action', 'Adventure'],
          'avg_score': 8.7,
        },
      });
      expect(msg.mediaType, 'gif');
      expect(msg.mediaUrl, contains('/media/uploads/hype.gif'));
      expect(msg.linkedAnime?.episodes, 1100);

      final comment = PostCommentModel.fromJson({
        'id': 5,
        'post_id': 10,
        'body': 'Agreed!',
        'media_url': 'https://cdn.example.com/react.gif',
        'media_type': 'gif',
        'linked_anime': {
          'id': 12,
          'title_romaji': 'Black Clover',
          'format': 'TV',
          'avg_score': 8.6,
        },
        'author': {'id': 1, 'username': 'u1', 'role': 'user'},
      });
      expect(comment.mediaType, 'gif');
      expect(comment.linkedAnime?.titleRomaji, 'Black Clover');

      const draft = SocialComposerDraft(
        title: 'Draft Title',
        body: 'Draft text body',
        spoilerShield: true,
        spoilerLabel: 'Ep 12 Ending',
        slides: [
          PostMediaSlide(id: '1', kind: 'gif', url: 'https://cdn.example.com/a.gif'),
        ],
      );
      await SocialDraftStorage.saveDraft(draft);
      final loaded = await SocialDraftStorage.loadDraft();
      expect(loaded, isNotNull);
      expect(loaded!.title, 'Draft Title');
      expect(loaded.spoilerShield, isTrue);
      expect(loaded.slides.single.kind, 'gif');
      await SocialDraftStorage.clearDraft();
      expect(await SocialDraftStorage.loadDraft(), isNull);
    });
  });
}
