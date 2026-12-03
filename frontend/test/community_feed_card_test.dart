import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';
import 'package:anitrack/features/community/screens/watch_party_screen.dart';
import 'package:anitrack/features/community/widgets/community_filter_bar.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('FeedPostCard renders interactions only without inline comments section',
      (tester) async {
    const post = FeedPostCardModel(
      id: 42,
      postType: 'news',
      status: 'published',
      title: 'Studio Sakuga Showcase',
      excerpt: 'Behind the scenes animation breakdown for episode 12.',
      categoryTag: 'News',
      createdAt: '2026-11-12T10:00:00Z',
      author: PostAuthorModel(id: 1, username: 'anitrack_desk', role: 'super_admin'),
      likesCount: 24,
      repostsCount: 5,
      bookmarksCount: 11,
      commentsCount: 9,
      contentBlocks: [
        ContentBlockModel(id: 'b1', type: 'paragraph', text: 'Full breakdown inside.'),
      ],
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FeedPostCard(post: post),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Studio Sakuga Showcase'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('Open Post'), findsOneWidget);

    // Feed card must NOT show comment counts or inline comments list
    expect(find.textContaining('Comments'), findsNothing);
    expect(find.text('9'), findsNothing);
  });

  testWidgets('RichBlockRenderer renders formatted text, scorecard, spoiler, and YouTube card',
      (tester) async {
    const blocks = [
      ContentBlockModel(id: 'h1', type: 'heading', level: 2, text: 'Episode Review'),
      ContentBlockModel(
        id: 'p1',
        type: 'paragraph',
        text: 'Amazing **cinematography** and *sound design*.',
      ),
      ContentBlockModel(
        id: 'sp1',
        type: 'spoiler',
        title: 'Ending Spoiler',
        text: 'Secret plot reveal text.',
      ),
      ContentBlockModel(
        id: 'rc1',
        type: 'rating_card',
        title: 'Episode Scorecard',
        scores: {'Animation': 9.5},
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: RichBlockRenderer(
              blocks: blocks,
              style: PostStyleModel(accent: 'cyan', fontStyle: 'sans', layout: 'editorial'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Episode Review'), findsOneWidget);
    expect(find.text('Ending Spoiler'), findsOneWidget);
    expect(find.text('Secret plot reveal text.'), findsNothing);
    expect(find.text('Episode Scorecard'), findsOneWidget);
    expect(find.text('9.5/10'), findsOneWidget);

    // Tap spoiler box to reveal hidden spoiler content
    await tester.tap(find.text('Ending Spoiler'));
    await tester.pumpAndSettle();
    expect(find.text('Secret plot reveal text.'), findsOneWidget);
  });

  test('Community URL & YouTube extractors reject unsafe schemes and traversal', () {
    expect(extractYouTubeId('dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(extractYouTubeId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(extractYouTubeId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(extractYouTubeId('javascript:alert(1)//youtube.com/watch?v=dQw4w9WgXcQ'), isNull);
    expect(extractYouTubeId('file:///C:/calc.exe?youtube.com/watch?v=dQw4w9WgXcQ'), isNull);
    expect(extractYouTubeId('https://evil.example/?youtube.com/watch?v=dQw4w9WgXcQ'), isNull);

    expect(resolveCommunityMediaUrl('javascript:alert(1)'), isNull);
    expect(resolveCommunityMediaUrl('file:///etc/passwd'), isNull);
    expect(resolveCommunityMediaUrl('/media/../secrets.txt'), isNull);
    expect(resolveCommunityMediaUrl('https://cdn.example.com/a.jpg'), 'https://cdn.example.com/a.jpg');
  });

  testWidgets('FeedPostCard renders cleanly on narrow 320px mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const post = FeedPostCardModel(
      id: 99,
      postType: 'social',
      status: 'published',
      title: 'Very Long Title About Key Animation Sakuga Framing And Compositing',
      excerpt: 'Compact viewport stress test for interaction row wrapping.',
      categoryTag: 'Ultra Long Category Tag Name',
      createdAt: '2026-11-30T10:00:00Z',
      author: PostAuthorModel(
        id: 7,
        username: 'very_long_otaku_handle_2026',
        role: 'super_admin',
      ),
      likesCount: 9999,
      repostsCount: 1200,
      bookmarksCount: 450,
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FeedPostCard(post: post),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Open Post'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WatchPartyScreen shows empty lobby instead of 404 when no rooms exist', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          watchPartyRoomsProvider.overrideWith((ref) async => const <WatchPartyRoomModel>[]),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WatchPartyScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No Active Watch Parties'), findsOneWidget);
    expect(find.text('Host Watch Party'), findsOneWidget);
  });

  testWidgets(
      'CommunityFilterBar keeps all sort tabs & topic tags inside viewport on Desktop and Mobile',
      (tester) async {
    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);

    const sortOptions = [
      CommunitySortOption(value: 'latest', label: 'Latest'),
      CommunitySortOption(value: 'trending', label: 'Trending'),
      CommunitySortOption(value: 'following', label: 'Following'),
      CommunitySortOption(value: 'bookmarked', label: 'Saved'),
      CommunitySortOption(value: 'drafts', label: 'Drafts'),
    ];
    const tags = ['All', 'Discussion', 'Review', 'Recommendation', 'Episode', 'Showcase'];

    Future<void> pumpAtSize(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    CommunityFilterBar(
                      searchController: searchCtrl,
                      searchHint: 'Search community posts...',
                      onSearchChanged: (_) {},
                      onSearchSubmitted: (_) {},
                      sortOptions: sortOptions,
                      selectedSort: 'latest',
                      onSortSelected: (_) {},
                      tags: tags,
                      selectedTag: 'All',
                      onTagSelected: (_) {},
                    ),
                    const SizedBox(height: 16),
                    const CommunityStateCard(
                      icon: Icons.forum_outlined,
                      title: 'Start the Conversation',
                      message: 'Share rich reviews and discussions.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    addTearDown(tester.view.resetPhysicalSize);

    // 1. Desktop (1280x900)
    await pumpAtSize(const Size(1280, 900));
    expect(find.byType(ErrorWidget), findsNothing);
    for (final opt in sortOptions) {
      final rect = tester.getRect(find.text(opt.label));
      expect(rect.left >= 0 && rect.right <= 1280, isTrue);
    }
    for (final tag in tags) {
      final rect = tester.getRect(find.text(tag));
      expect(rect.left >= 0 && rect.right <= 1280, isTrue);
    }

    // 2. Mobile (375x812) - zero horizontal clipping on sort tabs or topic chips
    await pumpAtSize(const Size(375, 812));
    expect(find.byType(ErrorWidget), findsNothing);
    for (final opt in sortOptions) {
      final rect = tester.getRect(find.text(opt.label));
      expect(rect.left >= 0 && rect.right <= 375, isTrue);
    }
    for (final tag in tags) {
      final rect = tester.getRect(find.text(tag));
      expect(rect.left >= 0 && rect.right <= 375, isTrue);
    }
  });

  testWidgets('CommunityPostGrid equalizes card heights across desktop row', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const shortPost = FeedPostCardModel(
      id: 1,
      postType: 'social',
      status: 'published',
      title: 'Quick Thought',
      excerpt: 'Short note.',
      categoryTag: 'Discussion',
      createdAt: '2026-11-12T10:00:00Z',
      author: PostAuthorModel(id: 1, username: 'alice', role: 'user'),
    );
    const longPost = FeedPostCardModel(
      id: 2,
      postType: 'social',
      status: 'published',
      title: 'Deep Dive Analysis on Season Finale Direction & Framing',
      excerpt:
          'Longer multi-line breakdown comparing storyboard pacing, lighting contrast, and soundtrack cues across the final episode.',
      categoryTag: 'Review',
      createdAt: '2026-11-12T10:00:00Z',
      author: PostAuthorModel(id: 2, username: 'bob', role: 'user'),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: CommunityPostGrid(
                posts: [shortPost, longPost],
                columns: 2,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ErrorWidget), findsNothing);
    final cards = find.byType(FeedPostCard);
    expect(cards, findsNWidgets(2));
    expect(tester.getSize(cards.at(0)).height, equals(tester.getSize(cards.at(1)).height));
  });
}
