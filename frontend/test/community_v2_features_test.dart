import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';
import 'package:anitrack/features/community/screens/post_detail_screen.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';
import 'package:anitrack/features/community/screens/watch_party_screen.dart';
import 'package:anitrack/features/community/widgets/community_activity_strip.dart';
import 'package:anitrack/features/community/widgets/og_link_preview_card.dart';
import 'package:anitrack/features/community/widgets/poll_block_widget.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class _StubCommunityHttpAdapter implements HttpClientAdapter {
  final Map<String, dynamic> Function(RequestOptions options) responder;
  final int Function(RequestOptions options)? statusCodeResponder;
  final List<RequestOptions> requests = [];

  _StubCommunityHttpAdapter(this.responder, {this.statusCodeResponder});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final statusCode = statusCodeResponder?.call(options) ?? 200;
    final payload = responder(options);
    final bytes = utf8.encode(jsonEncode(payload));
    return ResponseBody.fromBytes(
      bytes,
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeWatchPartyNotifier extends WatchPartyRoomNotifier {
  _FakeWatchPartyNotifier(WatchPartyRoomModel room) : super(Dio(), room.id) {
    state = AsyncValue.data(room);
  }

  @override
  Future<void> fetchRoom() async {}
}

class _StubCommunityAuthNotifier extends AuthStateNotifier {
  _StubCommunityAuthNotifier(AuthState initial, Ref ref)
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
  late Directory tempHiveDir;

  setUpAll(() async {
    tempHiveDir = await Directory.systemTemp.createTemp('anitrack_cv2_test_');
    Hive.init(tempHiveDir.path);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
    await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (tempHiveDir.existsSync()) {
        tempHiveDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  test('FeatureFlagsState exposes all 12 granular Community v2 controls', () {
    const flags = FeatureFlagsState(
      flags: {
        'community_hub_subnav_enabled': false,
        'community_polls_enabled': false,
        'community_comment_likes_enabled': false,
        'community_comment_editing_enabled': false,
        'community_comment_edit_window_minutes': 0,
        'community_comment_pinning_enabled': false,
        'community_user_blocking_enabled': false,
        'community_reporting_enabled': false,
        'community_tier_list_social_enabled': false,
        'community_tier_list_creation_enabled': false,
        'community_watch_party_ws_enabled': false,
        'community_watch_party_embeds_enabled': false,
      },
    );

    expect(flags.isCommunityHubSubnavEnabled, isFalse);
    expect(flags.isCommunityPollsEnabled, isFalse);
    expect(flags.isCommunityCommentLikesEnabled, isFalse);
    expect(flags.isCommunityCommentEditingEnabled, isFalse);
    expect(flags.communityCommentEditWindowMinutes, 0);
    expect(flags.isCommunityCommentPinningEnabled, isFalse);
    expect(flags.isCommunityUserBlockingEnabled, isFalse);
    expect(flags.isCommunityReportingEnabled, isFalse);
    expect(flags.isCommunityTierListSocialEnabled, isFalse);
    expect(flags.isCommunityTierListCreationEnabled, isFalse);
    expect(flags.isWatchPartyWsEnabled, isFalse);
    expect(flags.isWatchPartyEmbedsEnabled, isFalse);

    const defaults = FeatureFlagsState();
    expect(defaults.communityCommentEditWindowMinutes, 15);
    expect(defaults.isCommunityPollsEnabled, isTrue);
  });

  testWidgets('CommunityActivityStrip renders sub-nav pills across desktop and 320px mobile and hides when flagged off',
      (tester) async {
    Future<void> pumpStrip({required Size size, required bool enabled}) async {
      final flagDio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
        ..httpClientAdapter = _StubCommunityHttpAdapter(
          (_) => {'flags': <String, dynamic>{}, 'updated_at': '2026-12-15T00:00:00Z'},
        );
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey('strip_scope_${size.width}_$enabled'),
          overrides: [
            dioProvider.overrideWithValue(flagDio),
            featureFlagsProvider.overrideWith(
              (ref) => FeatureFlagsNotifier(flagDio, cache: DataCacheService())
                ..hydrateFromBundle({'community_hub_subnav_enabled': enabled}),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(12),
                child: CommunityActivityStrip(activeId: 'social'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    addTearDown(() => tester.binding.setSurfaceSize(null));

    await pumpStrip(size: const Size(1280, 900), enabled: true);
    expect(find.text('Feed & News'), findsOneWidget);
    expect(find.text('Social Lounge'), findsOneWidget);
    expect(find.text('Tournaments'), findsOneWidget);
    expect(find.text('Tier Lists'), findsOneWidget);
    expect(find.text('Watch Party'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await pumpStrip(size: const Size(320, 700), enabled: true);
    expect(tester.takeException(), isNull);
    expect(find.text('Social Lounge'), findsOneWidget);

    await pumpStrip(size: const Size(1280, 900), enabled: false);
    expect(find.text('Social Lounge'), findsNothing);
  });

  testWidgets('PollBlockWidget hides blind results until vote is submitted then reveals percentage bars',
      (tester) async {
    final adapter = _StubCommunityHttpAdapter((opts) {
      if (opts.path.contains('/community/polls/poll_blind/vote')) {
        return {
          'id': 'poll_blind',
          'post_id': 77,
          'question': 'Anime of the Season?',
          'allow_multiple': false,
          'blind_until_voted': true,
          'is_closed': false,
          'total_votes': 4,
          'viewer_voted_option_ids': [1],
          'results_visible': true,
          'options': [
            {'id': 1, 'label': 'Frieren', 'sort_order': 0, 'votes_count': 3, 'percentage': 75.0},
            {'id': 2, 'label': 'Dandadan', 'sort_order': 1, 'votes_count': 1, 'percentage': 25.0},
          ],
        };
      }
      return {'version': '1', 'domains': {}};
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    const initialPoll = PollModel(
      id: 'poll_blind',
      postId: 77,
      question: 'Anime of the Season?',
      allowMultiple: false,
      blindUntilVoted: true,
      resultsVisible: false,
      options: [
        PollOptionModel(id: 1, label: 'Frieren', sortOrder: 0),
        PollOptionModel(id: 2, label: 'Dandadan', sortOrder: 1),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
          featureFlagsProvider.overrideWith(
            (ref) => FeatureFlagsNotifier(dio, cache: DataCacheService())
              ..hydrateFromBundle({'community_polls_enabled': true}),
          ),
          currentUserProvider.overrideWith(
            (ref) => const UserModel(id: 10, email: 'alice@test.com', username: 'alice'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: PollBlockWidget(
                poll: initialPoll,
                accentColor: const Color(0xFF6366F1),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vote to reveal live results'), findsOneWidget);
    expect(find.text('75% (3)'), findsNothing);

    await tester.tap(find.text('Frieren'));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any((r) => r.path.contains('/community/polls/poll_blind/vote')),
      isTrue,
    );
    expect(find.text('75% (3)'), findsOneWidget);
    expect(find.text('25% (1)'), findsOneWidget);
    expect(find.text('4 total votes'), findsOneWidget);
  });

  testWidgets('PostDetailScreen renders pinned comment badge, comment likes, reply collapse, and Load more pagination',
      (tester) async {
    final adapter = _StubCommunityHttpAdapter((opts) {
      if (opts.path.contains('/community/posts/77/comments')) {
        return {
          'post_id': 77,
          'total_root_comments': 3,
          'has_more': false,
          'next_offset': null,
          'items': [
            {
              'id': 202,
              'post_id': 77,
              'parent_id': null,
              'body': 'Loaded page 2 comment!',
              'likes_count': 2,
              'viewer_liked': false,
              'is_pinned': false,
              'is_deleted': false,
              'created_at': '2026-12-14T12:00:00Z',
              'author': {'id': 11, 'username': 'bob', 'role': 'user'},
              'replies': [],
            },
          ],
        };
      }
      return {'version': '1', 'domains': {}};
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    final detail = PostDetailModel(
      id: 77,
      postType: 'social',
      status: 'published',
      title: 'Season Finale Breakdown',
      excerpt: 'Deep analysis thread',
      categoryTag: 'Review',
      createdAt: '2026-12-14T10:00:00Z',
      author: const PostAuthorModel(id: 10, username: 'alice', role: 'user'),
      body: 'Main post body paragraph.',
      commentsCount: 3,
      totalRootComments: 3,
      hasMoreComments: true,
      nextCommentOffset: 1,
      comments: const [
        PostCommentModel(
          id: 101,
          postId: 77,
          body: 'Top pinned take here!',
          likesCount: 9,
          viewerLiked: true,
          isPinned: true,
          editedAt: '2026-12-14T10:05:00Z',
          createdAt: '2026-12-14T10:02:00Z',
          author: PostAuthorModel(id: 10, username: 'alice', role: 'user'),
          replies: [
            PostCommentModel(
              id: 102,
              postId: 77,
              parentId: 101,
              body: 'Nested reply content',
              likesCount: 1,
              createdAt: '2026-12-14T10:06:00Z',
              author: PostAuthorModel(id: 11, username: 'bob', role: 'user'),
            ),
          ],
        ),
      ],
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
          currentUserProvider.overrideWith(
            (ref) => const UserModel(id: 10, email: 'alice@test.com', username: 'alice'),
          ),
          postDetailProvider(77).overrideWith((ref) async => detail),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PostDetailScreen(postId: 77),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PINNED'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('Nested reply content'), findsOneWidget);

    // Collapse reply subtree
    await tester.tap(find.text('Hide replies'));
    await tester.pumpAndSettle();
    expect(find.text('Nested reply content'), findsNothing);
    expect(find.text('Show replies (1)'), findsOneWidget);

    // Load more comments beyond initial page
    final loadMoreFinder = find.textContaining('Load more comments');
    expect(loadMoreFinder, findsOneWidget);
    await tester.ensureVisible(loadMoreFinder);
    await tester.tap(loadMoreFinder);
    await tester.pumpAndSettle();

    expect(find.text('Loaded page 2 comment!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WatchPartyScreen renders configurable 60:00 duration instead of hardcoded 24:00 across desktop and 320px',
      (tester) async {
    final room = WatchPartyRoomModel(
      id: 'wp60',
      animeId: 101,
      animeTitle: 'Frieren Movie Special',
      episodeNumber: 1,
      roomTitle: 'Hour Special Watchalong',
      hostHandle: 'alice',
      coHostHandles: const ['bob'],
      memberCount: 7,
      isPlaying: false,
      currentTimestampSeconds: 185,
      durationSeconds: 3600,
      createdAt: DateTime(2026, 12, 14, 20, 0),
      messages: [
        WatchPartyChatMessageModel(
          id: 'm1',
          userHandle: 'bob',
          timestampSeconds: 95,
          message: 'Epic orchestration here!',
          createdAt: DateTime(2026, 12, 14, 20, 2),
        ),
      ],
    );

    Widget buildScreen() {
      return ProviderScope(
        overrides: [
          currentUserProvider.overrideWith(
            (ref) => const UserModel(id: 10, email: 'alice@test.com', username: 'alice'),
          ),
          watchPartyRoomsProvider.overrideWith((ref) async => [room]),
          watchPartyRoomDetailProvider('wp60').overrideWith(
            (ref) => _FakeWatchPartyNotifier(room),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const WatchPartyScreen(initialRoomId: 'wp60'),
        ),
      );
    }

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildScreen());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('60:00'), findsOneWidget);
    expect(find.text('24:00'), findsNothing);
    expect(find.text('01:35'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('CommunityTierListModel parses v2 social counters, remix pointer, and admin moderation flags', () {
    final model = CommunityTierListModel.fromJson({
      'id': 'tl_v2',
      'title': 'Top Winter Shows',
      'user_handle': 'curator',
      'visibility': 'public',
      'rows': const [],
      'likes_count': 42,
      'bookmarks_count': 19,
      'comments_count': 8,
      'remixes_count': 5,
      'remixed_from_id': 'tl_orig',
      'viewer_liked': true,
      'viewer_bookmarked': true,
      'is_featured': true,
      'is_hidden': false,
      'created_at': '2026-12-14T18:00:00Z',
    });

    expect(model.likesCount, 42);
    expect(model.bookmarksCount, 19);
    expect(model.commentsCount, 8);
    expect(model.remixesCount, 5);
    expect(model.remixedFromId, 'tl_orig');
    expect(model.viewerLiked, isTrue);
    expect(model.viewerBookmarked, isTrue);
    expect(model.isFeatured, isTrue);
    expect(model.isHidden, isFalse);
  });

  test('sortCommunityRootComments keeps pinned first, viewer comments next newest-first, then others by mode', () {
    const viewer = PostAuthorModel(id: 10, username: 'viewer');
    const otherA = PostAuthorModel(id: 21, username: 'other_a');
    const otherB = PostAuthorModel(id: 22, username: 'other_b');

    final comments = [
      const PostCommentModel(
        id: 1,
        postId: 9,
        body: 'Other popular comment',
        likesCount: 25,
        replies: [
          PostCommentModel(
            id: 99,
            postId: 9,
            parentId: 1,
            body: 'Reply',
            createdAt: '2026-12-16T11:00:00Z',
            author: otherB,
          ),
        ],
        createdAt: '2026-12-16T10:00:00Z',
        author: otherA,
      ),
      const PostCommentModel(
        id: 2,
        postId: 9,
        body: 'Viewer older media comment',
        mediaUrl: 'https://cdn.example.com/pic.jpg',
        mediaType: 'image',
        createdAt: '2026-12-16T10:06:07.345153Z',
        author: viewer,
      ),
      const PostCommentModel(
        id: 3,
        postId: 9,
        body: 'Viewer newer text comment',
        createdAt: '2026-12-16T18:45:44Z',
        author: viewer,
      ),
      const PostCommentModel(
        id: 4,
        postId: 9,
        body: 'Pinned older comment',
        isPinned: true,
        createdAt: '2026-12-15T08:00:00Z',
        author: otherB,
      ),
    ];

    final relSorted = sortCommunityRootComments(
      comments,
      sortMode: 'relevant',
      currentUserId: 10,
    );
    expect(relSorted.map((c) => c.id).toList(), [4, 3, 2, 1]);

    // For another viewer with no comments, pinned is #1, then high-engagement comment, then media comment (#2) over plain text (#3) under Relevant, and strictly UTC desc under Latest
    final anonRelSorted = sortCommunityRootComments(
      comments,
      sortMode: 'relevant',
      currentUserId: 999,
    );
    expect(anonRelSorted.map((c) => c.id).toList(), [4, 1, 2, 3]);

    final anonLatestSorted = sortCommunityRootComments(
      comments,
      sortMode: 'latest',
      currentUserId: 999,
    );
    expect(anonLatestSorted.map((c) => c.id).toList(), [4, 3, 2, 1]);
  });

  testWidgets('AnimeCardCompact aligns score badges and action columns vertically across Completed and Plan to Watch rows',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const entries = [
      (
        anime: AnimeModel(
          id: 1,
          titleRomaji: 'ONE PIECE',
          format: 'TV',
          seasonYear: 1999,
          episodes: 1180,
          avgScore: 8.7,
          genres: ['Action'],
        ),
        progress: 1180,
        status: 'Completed',
        color: Colors.blue,
      ),
      (
        anime: AnimeModel(
          id: 2,
          titleRomaji: 'The Legend of Hei',
          format: 'MOVIE',
          seasonYear: 2019,
          episodes: 1,
          avgScore: 8.2,
          genres: ['Action'],
        ),
        progress: 0,
        status: 'Plan to Watch',
        color: Colors.amber,
      ),
      (
        anime: AnimeModel(
          id: 3,
          titleRomaji: 'Full Clearing Another World under a Goddess with Zero Believers',
          format: 'TV',
          seasonYear: 2026,
          episodes: 12,
          avgScore: 6.5,
          genres: ['Fantasy'],
        ),
        progress: 3,
        status: 'Watching',
        color: Colors.green,
      ),
    ];

    final adapter = _StubCommunityHttpAdapter((opts) => {'items': const [], 'days': const []});
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(listCardSize: 'large'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final e in entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AnimeCardCompact(
                      anime: e.anime,
                      progress: e.progress,
                      statusLabel: e.status,
                      statusColor: e.color,
                      onEditEntry: () {},
                      onIncrementProgress: () {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final scoreRects = tester
        .widgetList<ScoreBadge>(find.byType(ScoreBadge))
        .toList();
    expect(scoreRects.length, 3);
    final scoreBoxes = find
        .byType(ScoreBadge)
        .evaluate()
        .map((el) => (el.renderObject as RenderBox).localToGlobal(Offset.zero).dx)
        .toList();
    expect((scoreBoxes[0] - scoreBoxes[1]).abs(), lessThan(0.5));
    expect((scoreBoxes[1] - scoreBoxes[2]).abs(), lessThan(0.5));

    final actionWidths = find
        .byType(WatchlistCardActionButtons)
        .evaluate()
        .map((el) {
          final box = el.renderObject as RenderBox;
          return (left: box.localToGlobal(Offset.zero).dx, width: box.size.width);
        })
        .toList();
    expect(actionWidths.length, 3);
    expect((actionWidths[0].width - actionWidths[1].width).abs(), lessThan(0.5));
    expect((actionWidths[0].left - actionWidths[1].left).abs(), lessThan(0.5));
    expect((actionWidths[1].left - actionWidths[2].left).abs(), lessThan(0.5));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PostEditorScreen auto-unfurls pasted YouTube URLs into OG preview cards and respects dismissal',
      (tester) async {
    final adapter = _StubCommunityHttpAdapter((opts) {
      if (opts.path.contains('/community/unfurl-link')) {
        return {
          'url': 'https://www.youtube.com/watch?v=gDui2Yjezmo',
          'domain': 'youtube.com',
          'site_name': 'YouTube',
          'title': 'Nvidia Chip Export Deep Dive',
          'description': 'Full breakdown video',
          'image_url': null,
          'favicon_url': null,
        };
      }
      return {'version': '1', 'domains': {}};
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PostEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bodyField = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.decoration?.hintText?.contains("What's happening in anime") ?? false),
    );
    expect(bodyField, findsOneWidget);

    await tester.enterText(
      bodyField,
      'Check out https://www.youtube.com/watch?v=gDui2Yjezmo',
    );
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any((r) => r.path.contains('/community/unfurl-link')),
      isTrue,
    );
    expect(find.byType(OgLinkPreviewCard), findsWidgets);
    expect(find.text('Nvidia Chip Export Deep Dive'), findsWidgets);

    // Dismissing the card removes it and blocks auto-reattach
    final removeIcon = find.descendant(
      of: find.byType(OgLinkPreviewCard).first,
      matching: find.byIcon(Symbols.close),
    );
    await tester.tap(removeIcon.first);
    await tester.pumpAndSettle();

    expect(find.text('Nvidia Chip Export Deep Dive'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('extractPreviewableUrls normalizes schemeless links and strips trailing punctuation', () {
    final urls = extractPreviewableUrls(
      'Check www.youtube.com/watch?v=gDui2Yjezmo, (https://anilist.co/anime/21), '
      'and youtu.be/gDui2Yjezmo! Partial https:// ignored.',
    );
    expect(urls, [
      'https://www.youtube.com/watch?v=gDui2Yjezmo',
      'https://anilist.co/anime/21',
      'https://youtu.be/gDui2Yjezmo',
    ]);
  });

  testWidgets('PostEditorScreen auto-unfurls controller-only schemeless paste without onChanged',
      (tester) async {
    final adapter = _StubCommunityHttpAdapter((opts) {
      if (opts.path.contains('/community/unfurl-link')) {
        return {
          'url': 'https://www.youtube.com/watch?v=gDui2Yjezmo',
          'domain': 'youtube.com',
          'site_name': 'YouTube',
          'title': 'Controller Paste Preview',
          'description': 'Detected from controller listener',
          'image_url': null,
          'favicon_url': null,
        };
      }
      return {'version': '1', 'domains': {}};
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PostEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bodyField = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            (w.decoration?.hintText?.contains("What's happening in anime") ?? false),
      ),
    );
    bodyField.controller!.text = 'Look www.youtube.com/watch?v=gDui2Yjezmo';
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    final unfurlCalls =
        adapter.requests.where((r) => r.path.contains('/community/unfurl-link')).toList();
    expect(unfurlCalls, hasLength(1));
    expect((unfurlCalls.first.data as Map)['url'], 'https://www.youtube.com/watch?v=gDui2Yjezmo');
    expect(find.text('Controller Paste Preview'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PostEditorScreen auto-unfurls URLs already present when editing an existing post',
      (tester) async {
    final adapter = _StubCommunityHttpAdapter((opts) {
      if (opts.path.contains('/community/unfurl-link')) {
        return {
          'url': 'https://www.youtube.com/watch?v=gDui2Yjezmo',
          'domain': 'youtube.com',
          'site_name': 'YouTube',
          'title': 'Existing Post Auto Preview',
          'description': 'Detected on load for edit',
          'image_url': null,
          'favicon_url': null,
        };
      }
      return {'version': '1', 'domains': {}};
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    final existingPost = PostDetailModel(
      id: 7,
      postType: 'social',
      status: 'published',
      title: 'Yt Test',
      excerpt: 'jus test for OG',
      categoryTag: 'Discussion',
      createdAt: '2026-12-17T03:38:00Z',
      author: const PostAuthorModel(id: 1, username: 'gk101', role: 'admin'),
      body: 'jus test for OG\n\nhttps://www.youtube.com/watch?v=gDui2Yjezmo',
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
          postDetailProvider(7).overrideWith((ref) async => existingPost),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PostEditorScreen(editPostId: 7),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any((r) => r.path.contains('/community/unfurl-link')),
      isTrue,
    );
    expect(find.text('Existing Post Auto Preview'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PostEditorScreen recovers after transient 500 without blacklisting URL',
      (tester) async {
    int attempt = 0;
    final adapter = _StubCommunityHttpAdapter(
      (opts) {
        if (opts.path.contains('/community/unfurl-link')) {
          if (attempt == 1) {
            return {'detail': 'Temporary upstream failure'};
          }
          return {
            'url': 'https://www.youtube.com/watch?v=gDui2Yjezmo',
            'domain': 'youtube.com',
            'site_name': 'YouTube',
            'title': 'Recovered Video Preview',
            'description': 'Fetched after transient recovery',
            'image_url': null,
            'favicon_url': null,
          };
        }
        return {'version': '1', 'domains': {}};
      },
      statusCodeResponder: (opts) {
        if (opts.path.contains('/community/unfurl-link')) {
          attempt += 1;
          if (attempt == 1) return 500;
        }
        return 200;
      },
    );
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PostEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final socialField = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.decoration?.hintText?.contains("What's happening in anime") ?? false),
    );
    await tester.enterText(
      socialField,
      'Try https://www.youtube.com/watch?v=gDui2Yjezmo',
    );
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(find.text('Attach Preview Card'), findsOneWidget);
    await tester.tap(find.text('Attach Preview Card'));
    await tester.pumpAndSettle();
    expect(find.text('Recovered Video Preview'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PostEditorScreen auto-unfurls pasted links in Editorial news paragraph blocks',
      (tester) async {
    final adapter = _StubCommunityHttpAdapter((opts) {
      if (opts.path.contains('/community/unfurl-link')) {
        return {
          'url': 'https://www.youtube.com/watch?v=gDui2Yjezmo',
          'domain': 'youtube.com',
          'site_name': 'YouTube',
          'title': 'Editorial News Embed Preview',
          'description': 'Official announcement trailer',
          'image_url': null,
          'favicon_url': null,
        };
      }
      return {'version': '1', 'domains': {}};
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))..httpClientAdapter = adapter;

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
          authStateProvider.overrideWith(
            (ref) => _StubCommunityAuthNotifier(
              const Authenticated(
                user: UserModel(id: 1, email: 'admin@test.com', username: 'gk101', role: 'admin'),
                accessToken: 'test-token',
              ),
              ref,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PostEditorScreen(initialPostType: 'news'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final newsPara = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.decoration?.hintText?.contains('Write paragraph text') ?? false),
    );
    expect(newsPara, findsOneWidget);
    await tester.enterText(
      newsPara,
      'Announcement trailer: https://www.youtube.com/watch?v=gDui2Yjezmo',
    );
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(find.text('Editorial News Embed Preview'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
