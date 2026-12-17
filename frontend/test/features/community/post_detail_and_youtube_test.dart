import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/screens/community_hub_screen.dart';
import 'package:anitrack/features/community/screens/post_detail_screen.dart';
import 'package:anitrack/features/community/widgets/youtube_embed_host.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

class _OfflineHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return Future<ResponseBody>.error(
      DioException.connectionError(
        requestOptions: options,
        reason: 'Offline test',
      ),
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NoopDataSyncNotifier extends DataSyncNotifier {
  _NoopDataSyncNotifier(super.ref);

  @override
  Future<bool> checkAndSync({
    String reason = 'manual',
    Duration? minInterval,
    bool force = false,
  }) async =>
      false;
}

void main() {
  group('YouTube virtual embed host', () {
    test('buildYouTubeEmbedHtml sets referrer policy and strict ID validation', () {
      final html = buildYouTubeEmbedHtml(videoId: 'dQw4w9WgXcQ', startSeconds: 42);
      expect(html, isNotNull);
      expect(html, contains('<meta name="referrer" content="strict-origin-when-cross-origin" />'));
      expect(html, contains('referrerpolicy="strict-origin-when-cross-origin"'));
      expect(html, contains('https://www.youtube.com/embed/dQw4w9WgXcQ'));
      expect(html, contains('origin=https%3A%2F%2Fanitrack.localhost'));
      expect(html, contains('&start=42'));

      expect(buildYouTubeEmbedHtml(videoId: ''), isNull);
      expect(buildYouTubeEmbedHtml(videoId: 'invalid<script>'), isNull);
      expect(buildYouTubeEmbedHtml(videoId: 'short'), isNull);
    });

    test('prepareYouTubeEmbedHost writes embed.html and dispose deletes directory', () async {
      final host = await prepareYouTubeEmbedHost(videoId: 'dQw4w9WgXcQ');
      expect(host, isNotNull);
      expect(host!.embedPageUrl, equals('https://anitrack.localhost/embed.html'));
      final embedFile = File(
        '${host.folderPath}${Platform.pathSeparator}${YouTubeVirtualEmbedHost.embedFileName}',
      );
      expect(await embedFile.exists(), isTrue);

      await host.dispose();
      expect(await Directory(host.folderPath).exists(), isFalse);
    });
  });

  group('PostDetailScreen centered icon action bar', () {
    testWidgets('shows centered icon-only actions without text reaction labels', (
      tester,
    ) async {
      final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
      const samplePost = PostDetailModel(
        id: 77,
        postType: 'social',
        status: 'published',
        title: 'Hello There',
        excerpt: 'Sample body',
        categoryTag: 'Review',
        createdAt: '2026-12-06T18:26:00Z',
        author: PostAuthorModel(id: 1, username: 'admin', role: 'admin'),
        likesCount: 3,
        bookmarksCount: 2,
        repostsCount: 1,
        commentsCount: 0,
        body: 'Post body text',
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(testDio),
            currentUserProvider.overrideWith((ref) => null),
            dataSyncProvider.overrideWith((ref) => _NoopDataSyncNotifier(ref)),
            postDetailProvider(77).overrideWith((ref) async => samplePost),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PostDetailScreen(postId: 77),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure old verbose text pills are removed
      expect(find.text('Fire'), findsNothing);
      expect(find.text('Mindblown'), findsNothing);
      expect(find.text('Bravo'), findsNothing);
      expect(find.text('Like (3)'), findsNothing);
      expect(find.text('Boost (1)'), findsNothing);
      expect(find.text('Save (2)'), findsNothing);

      // Verify crisp vector icons + numeric counters render centered
      expect(find.byIcon(Symbols.favorite), findsOneWidget);
      expect(find.byIcon(Symbols.local_fire_department), findsOneWidget);
      expect(find.byIcon(Symbols.psychology), findsOneWidget);
      expect(find.byIcon(Symbols.thumb_up), findsOneWidget);
      expect(find.byIcon(Symbols.repeat), findsOneWidget);
      expect(find.byIcon(Symbols.bookmark), findsOneWidget);
      expect(find.byIcon(Symbols.share), findsOneWidget);

      final barWrap = tester.widget<Wrap>(
        find.byWidgetPredicate(
          (w) => w is Wrap && w.alignment == WrapAlignment.center && w.spacing == 6,
        ),
      );
      expect(barWrap.alignment, WrapAlignment.center);
      expect(
        find.ancestor(of: find.byWidget(barWrap), matching: find.byType(Center)),
        findsWidgets,
      );
    });

    testWidgets('PostDetailScreen renders threaded comments and @mention reply composer', (tester) async {
      final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
      const viewer = UserModel(id: 10, email: 'v@example.com', username: 'viewer');
      const samplePostWithComments = PostDetailModel(
        id: 77,
        postType: 'social',
        status: 'published',
        title: 'Thread Alignment Post',
        excerpt: 'Sample excerpt',
        categoryTag: 'Review',
        createdAt: '2026-12-06T18:26:00Z',
        author: PostAuthorModel(id: 1, username: 'admin', role: 'admin'),
        likesCount: 3,
        bookmarksCount: 2,
        repostsCount: 1,
        commentsCount: 2,
        body: 'Post body text',
        comments: [
          PostCommentModel(
            id: 1,
            postId: 77,
            body: 'Top comment body',
            likesCount: 4,
            createdAt: '2026-12-13T18:00:00Z',
            author: PostAuthorModel(id: 2, username: 'ralphy'),
            replies: [
              PostCommentModel(
                id: 2,
                postId: 77,
                parentId: 1,
                body: 'Nested reply body',
                createdAt: '2026-12-13T18:10:00Z',
                author: PostAuthorModel(id: 10, username: 'viewer'),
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
            dioProvider.overrideWithValue(testDio),
            authStateProvider.overrideWith((ref) => _TestAuthNotifier(viewer)),
            currentUserProvider.overrideWith((ref) => viewer),
            dataSyncProvider.overrideWith((ref) => _NoopDataSyncNotifier(ref)),
            postDetailProvider(77).overrideWith((ref) async => samplePostWithComments),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PostDetailScreen(postId: 77),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Comments (2)'), findsOneWidget);
      expect(find.text('@ralphy'), findsOneWidget);
      expect(find.text('You (@viewer)'), findsOneWidget);
      expect(find.text('Top comment body'), findsOneWidget);
      expect(find.text('Nested reply body'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);

      final replyButtons = find.text('Reply');
      // Both top-level comment and nested reply now allow replying (reply-to-a-reply).
      expect(replyButtons, findsNWidgets(2));
      await tester.ensureVisible(replyButtons.first);
      await tester.tap(replyButtons.first);
      await tester.pumpAndSettle();

      expect(find.text('Replying in thread'), findsOneWidget);
      // @ralphy appears in the comment header and inside the reply composer badge.
      expect(find.text('@ralphy'), findsNWidgets(2));
    });

    testWidgets('PostDetailScreen renders 3-column trending & suggested sidebars on desktop and hides on mobile',
        (tester) async {
      final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
      const samplePost = PostDetailModel(
        id: 77,
        postType: 'social',
        status: 'published',
        title: 'Desktop Sidebar Context Post',
        excerpt: 'Sample body',
        categoryTag: 'Discussion',
        createdAt: '2026-12-15T09:01:00Z',
        author: PostAuthorModel(id: 1, username: 'admin', role: 'admin'),
        likesCount: 5,
        bookmarksCount: 2,
        repostsCount: 1,
        commentsCount: 0,
        body: 'Post body text',
      );
      const sidebarData = CommunitySidebarModel(
        trendingAnime: [
          SidebarAnimeItemModel(
            id: 501,
            titleRomaji: 'Sousou no Frieren',
            titleEnglish: 'Frieren: Beyond Journey\'s End',
            format: 'TV',
            avgScore: 9.3,
            genres: ['Adventure', 'Fantasy'],
            reason: 'Featured in this post',
          ),
        ],
        suggestedPosts: [
          FeedPostCardModel(
            id: 88,
            postType: 'social',
            status: 'published',
            title: 'Suggested Related Thread',
            excerpt: 'Another perspective on the episode.',
            categoryTag: 'Discussion',
            createdAt: '2026-12-15T08:00:00Z',
            author: PostAuthorModel(id: 2, username: 'ralphy'),
            likesCount: 9,
            commentsCount: 4,
          ),
        ],
      );

      Future<void> pumpAtSize(Size size) async {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(testDio),
              currentUserProvider.overrideWith((ref) => null),
              dataSyncProvider.overrideWith((ref) => _NoopDataSyncNotifier(ref)),
              postDetailProvider(77).overrideWith((ref) async => samplePost),
              communityDiscoverSidebarProvider(77).overrideWith((ref) async => sidebarData),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: PostDetailScreen(postId: 77),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      addTearDown(() => tester.binding.setSurfaceSize(null));

      await pumpAtSize(const Size(1280, 900));
      expect(find.byKey(const Key('community_left_trending_anime_sidebar')), findsOneWidget);
      expect(find.byKey(const Key('community_right_suggested_posts_sidebar')), findsOneWidget);
      expect(find.text('Frieren: Beyond Journey\'s End'), findsOneWidget);
      expect(find.text('Suggested Related Thread'), findsOneWidget);

      await pumpAtSize(const Size(390, 844));
      expect(find.byKey(const Key('community_left_trending_anime_sidebar')), findsNothing);
      expect(find.byKey(const Key('community_right_suggested_posts_sidebar')), findsNothing);
    });

    testWidgets('CommunityHubScreen removes top activity strip and shows bottom-right create post FAB',
        (tester) async {
      final testDio = Dio()..httpClientAdapter = _OfflineHttpAdapter();
      const viewer = UserModel(id: 10, email: 'v@example.com', username: 'viewer');
      const emptyPage = FeedPostPaginationModel(
        items: [],
        total: 0,
        page: 1,
        totalPages: 1,
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(testDio),
            authStateProvider.overrideWith((ref) => _TestAuthNotifier(viewer)),
            currentUserProvider.overrideWith((ref) => viewer),
            feedPostsProvider.overrideWith((ref, params) async => emptyPage),
            communityDiscoverSidebarProvider(null).overrideWith(
              (ref) async => const CommunitySidebarModel(),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: CommunityHubScreen(initialTabIndex: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Feed & News'), findsNothing);
      expect(find.text('Social Lounge'), findsNothing);
      expect(find.text('Tournaments'), findsNothing);
      expect(find.byKey(const Key('community_create_post_fab')), findsOneWidget);
    });
  });
}

class _TestAuthNotifier extends StateNotifier<AuthState> implements AuthStateNotifier {
  _TestAuthNotifier(UserModel user) : super(Authenticated(user: user, accessToken: 'test-token'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
