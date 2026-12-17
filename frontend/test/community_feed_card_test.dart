import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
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
    expect(find.text('9'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.byIcon(Symbols.share), findsOneWidget);

    // Feed card must NOT show inline comments section
    expect(find.textContaining('Comments'), findsNothing);
    expect(find.text('Full breakdown inside.'), findsNothing);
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

    expect(find.byType(FeedPostCard), findsOneWidget);
    expect(find.byIcon(Symbols.share), findsOneWidget);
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
      'CommunityFilterBar renders labeled Sort & Topic dropdowns inside viewport on Desktop and Mobile',
      (tester) async {
    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);

    String selectedSort = 'latest';
    String selectedTag = 'All';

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
              body: StatefulBuilder(
                builder: (context, setState) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        CommunityFilterBar(
                          searchController: searchCtrl,
                          searchHint: 'Search community posts...',
                          onSearchChanged: (_) {},
                          onSearchSubmitted: (_) {},
                          sortOptions: sortOptions,
                          selectedSort: selectedSort,
                          onSortSelected: (v) => setState(() => selectedSort = v),
                          tags: tags,
                          selectedTag: selectedTag,
                          onTagSelected: (v) => setState(() => selectedTag = v),
                        ),
                        const SizedBox(height: 16),
                        const CommunityStateCard(
                          icon: Icons.forum_outlined,
                          title: 'Start the Conversation',
                          message: 'Share rich reviews and discussions.',
                        ),
                      ],
                    ),
                  );
                },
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
    for (final text in ['Sort', 'Topic', 'Latest', 'All']) {
      final rect = tester.getRect(find.text(text));
      expect(rect.left >= 0 && rect.right <= 1280, isTrue);
    }

    // 2. Mobile (375x812) - both labeled dropdowns sit cleanly side-by-side inside viewport
    await pumpAtSize(const Size(375, 812));
    expect(find.byType(ErrorWidget), findsNothing);
    for (final text in ['Sort', 'Topic', 'Latest', 'All']) {
      final rect = tester.getRect(find.text(text));
      expect(rect.left >= 0 && rect.right <= 375, isTrue);
    }
    expect(
      tester.getTopLeft(find.text('Sort')).dy,
      moreOrLessEquals(tester.getTopLeft(find.text('Topic')).dy, epsilon: 4.0),
    );

    // Interactive dropdown selection
    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trending').last);
    await tester.pumpAndSettle();
    expect(selectedSort, equals('trending'));

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review').last);
    await tester.pumpAndSettle();
    expect(selectedTag, equals('Review'));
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
    expect(tester.getTopLeft(cards.at(0)).dy, equals(tester.getTopLeft(cards.at(1)).dy));

    final shareIcons = find.byIcon(Symbols.share);
    expect(shareIcons, findsNWidgets(2));
  });

  testWidgets(
      'CommunityStateCard centers content without GlassContainer card wrapper and FeedPostCard shows status badge on drafts',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: CommunityStateCard(
                    icon: Icons.newspaper,
                    title: 'No feed posts found',
                    message: 'Check back later.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleCenter = tester.getCenter(find.text('No feed posts found'));
    expect(titleCenter.dy, greaterThan(300));
    expect(titleCenter.dy, lessThan(470));

    const draftPost = FeedPostCardModel(
      id: 77,
      postType: 'social',
      status: 'pending_review',
      title: 'Pending Post',
      excerpt: 'Waiting for approval',
      categoryTag: 'Discussion',
      createdAt: '2026-12-01T10:00:00Z',
      author: PostAuthorModel(id: 5, username: 'member', role: 'user'),
    );
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FeedPostCard(post: draftPost),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PENDING REVIEW'), findsOneWidget);
    expect(find.text('Awaiting moderator review'), findsOneWidget);
  });

  testWidgets('WatchPartyScreen renders desktop split pane and grouped chat bubbles', (tester) async {
    final room = WatchPartyRoomModel(
      id: 'wp1',
      animeId: 1,
      animeTitle: 'Frieren',
      episodeNumber: 12,
      roomTitle: 'Frieren Ep 12 Watchalong',
      hostHandle: 'alice',
      memberCount: 4,
      isPlaying: true,
      currentTimestampSeconds: 125,
      createdAt: DateTime(2026, 12, 13, 18, 0),
      messages: [
        WatchPartyChatMessageModel(
          id: 'm1',
          userHandle: 'alice',
          timestampSeconds: 120,
          message: 'First message',
          createdAt: DateTime(2026, 12, 13, 18, 1),
        ),
        WatchPartyChatMessageModel(
          id: 'm2',
          userHandle: 'alice',
          timestampSeconds: 124,
          message: 'Second grouped message',
          createdAt: DateTime(2026, 12, 13, 18, 2),
        ),
        WatchPartyChatMessageModel(
          id: 'm3',
          userHandle: 'bob',
          timestampSeconds: 125,
          message: 'Hey everyone!',
          createdAt: DateTime(2026, 12, 13, 18, 3),
        ),
      ],
    );

    Widget buildApp() {
      return ProviderScope(
        overrides: [
          currentUserProvider.overrideWith(
            (ref) => const UserModel(id: 10, email: 'alice@example.com', username: 'alice'),
          ),
          watchPartyRoomsProvider.overrideWith((ref) async => [room]),
          watchPartyRoomDetailProvider('wp1').overrideWith(
            (ref) => _FakeWatchPartyRoomNotifier(room),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const WatchPartyScreen(initialRoomId: 'wp1'),
        ),
      );
    }

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('SYNCED LIVE COMPANION'), findsOneWidget);
    expect(find.text('Live Chat (3)'), findsOneWidget);
    // Consecutive alice messages collapse the sender header to a single 'You'.
    expect(find.text('You'), findsOneWidget);
    expect(find.text('@bob'), findsOneWidget);
    expect(find.text('First message'), findsOneWidget);
    expect(find.text('Second grouped message'), findsOneWidget);
    expect(find.text('Hey everyone!'), findsOneWidget);

    // Desktop split puts chat side-by-side to the right of the player.
    expect(
      tester.getTopLeft(find.text('Live Chat (3)')).dx,
      greaterThan(tester.getTopLeft(find.text('SYNCED LIVE COMPANION')).dx),
    );

    // Verify narrow mobile layout stacks cleanly without overflow.
    await tester.binding.setSurfaceSize(const Size(375, 812));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.text('Live Chat (3)'), findsOneWidget);

    // Dispose WatchPartyScreen before teardown so periodic timers cancel cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _FakeWatchPartyRoomNotifier extends WatchPartyRoomNotifier {
  _FakeWatchPartyRoomNotifier(WatchPartyRoomModel room) : super(Dio(), room.id) {
    state = AsyncValue.data(room);
  }

  @override
  Future<void> fetchRoom() async {}
}
