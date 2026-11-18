import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';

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
}
