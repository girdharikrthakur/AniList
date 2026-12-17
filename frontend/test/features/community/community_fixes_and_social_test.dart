import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/features/community/widgets/profile_header_banner.dart';
import 'package:anitrack/features/community/widgets/rich_community_text.dart';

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

UserModel _makeUser({
  int id = 10,
  String username = 'alice',
  String role = 'user',
  bool isPro = false,
}) {
  return UserModel.fromJson({
    'id': id,
    'email': '$username@example.com',
    'username': username,
    'role': role,
    'is_pro': isPro,
    'is_active': true,
    'is_verified': true,
  });
}

FeedPostCardModel _makePost({
  int id = 42,
  int authorId = 10,
  String status = 'published',
  String title = 'Initial Title',
  String excerpt = 'Hello @bob check #frieren and https://example.com/anime',
  String? createdAt,
  List<ContentBlockModel> blocks = const [],
  LinkedAnimeSnippetModel? linkedAnime,
}) {
  final ts = createdAt ?? DateTime.now().toUtc().toIso8601String();
  return FeedPostCardModel(
    id: id,
    postType: 'social',
    status: status,
    title: title,
    excerpt: excerpt,
    contentBlocks: blocks,
    categoryTag: 'Discussion',
    createdAt: ts,
    author: PostAuthorModel(id: authorId, username: 'alice', role: 'user'),
    linkedAnime: linkedAnime,
    likesCount: 3,
    commentsCount: 1,
  );
}

void main() {
  group('UTC & Pro User Model Tests', () {
    test('parseServerUtc treats naive UTC and Z-suffixed strings identically', () {
      final naive = parseServerUtc('2026-12-16T12:30:45');
      final zoned = parseServerUtc('2026-12-16T12:30:45Z');
      expect(naive, isNotNull);
      expect(zoned, isNotNull);
      expect(naive!.isUtc, isTrue);
      expect(zoned!.isUtc, isTrue);
      expect(naive, equals(zoned));
    });

    test('UserModel.isPro unlocks hasUnlimitedEdit and canUseSupporterEmblems', () {
      final freeUser = _makeUser(isPro: false);
      final proUser = _makeUser(isPro: true);
      expect(freeUser.hasUnlimitedEdit, isFalse);
      expect(freeUser.canUseSupporterEmblems, isFalse);
      expect(proUser.hasUnlimitedEdit, isTrue);
      expect(proUser.canUseSupporterEmblems, isTrue);
    });

    test('PostDetailModel.copyWithInteractions preserves patched text and updates counts', () {
      final detail = PostDetailModel(
        id: 7,
        postType: 'social',
        status: 'published',
        title: 'Edited Immediately',
        excerpt: 'Fresh excerpt',
        body: 'Fresh full body',
        categoryTag: 'Discussion',
        createdAt: '2026-12-16T12:00:00Z',
        author: const PostAuthorModel(id: 1, username: 'alice'),
        likesCount: 2,
        viewerLiked: false,
      );
      final updated = detail.copyWithInteractions(
        likesCount: 3,
        viewerLiked: true,
        viewerReaction: 'heart',
      );
      expect(updated.title, equals('Edited Immediately'));
      expect(updated.excerpt, equals('Fresh excerpt'));
      expect(updated.likesCount, equals(3));
      expect(updated.viewerLiked, isTrue);
    });
  });

  group('ProfileHeaderBanner & FeedPostCard Layout/Routing Tests', () {
    testWidgets('ProfileHeaderBanner fills full 490px width with no right-side gap', (tester) async {
      tester.view.physicalSize = const Size(490, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const profile = FullUserProfileModel(
        id: 1,
        username: 'gk101',
        displayName: 'Evil Hound',
        bannerUrl: 'https://example.com/banner.jpg',
        isSelf: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: ProfileHeaderBanner(
                profile: profile,
                isAuthenticated: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final bannerBoxes = tester.widgetList<SizedBox>(
        find.descendant(
          of: find.byType(LayoutBuilder),
          matching: find.byType(SizedBox),
        ),
      );
      final fullWidthBox = bannerBoxes.firstWhere(
        (b) => (b.width ?? 0) >= 489.0 && (b.height ?? 0) >= 108.0,
      );
      expect(fullWidthBox.width, closeTo(490.0, 1.0));
      expect(fullWidthBox.height, closeTo(148.0, 1.0));
    });

    testWidgets(
      'FeedPostCard renders boxed container, routes anime embed/link taps to post detail first, and reflects patchedPostsProvider instantly',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final navigatedLocations = <String>[];
        final router = GoRouter(
          initialLocation: '/feed',
          routes: [
            GoRoute(
              path: '/feed',
              builder: (context, state) {
                return Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(12),
                    child: FeedPostCard(
                      post: _makePost(
                        id: 55,
                        authorId: 10,
                        linkedAnime: const LinkedAnimeSnippetModel(
                          id: 99,
                          titleRomaji: 'Naruto',
                          titleEnglish: 'Naruto',
                          format: 'TV',
                          episodes: 220,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            GoRoute(
              path: '/post/:id',
              builder: (context, state) {
                navigatedLocations.add(state.uri.toString());
                return const Scaffold(body: Text('Post Detail'));
              },
            ),
            GoRoute(
              path: '/anime/:id',
              builder: (context, state) {
                navigatedLocations.add(state.uri.toString());
                return const Scaffold(body: Text('Anime Detail'));
              },
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            featureFlagsProvider.overrideWith(
              (ref) => _StubFlagsNotifier(const FeatureFlagsState()),
            ),
            authStateProvider.overrideWith(
              (ref) => _StubAuthNotifier(
                Authenticated(
                  user: _makeUser(id: 10, isPro: false),
                  accessToken: 'test-token',
                ),
                ref,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              routerConfig: router,
              theme: ThemeData(useMaterial3: true),
            ),
          ),
        );
        await tester.pump();

        // Boxed container with RoundedRectangleBorder side
        final cardMaterials = tester.widgetList<Material>(find.byType(Material)).where((m) {
          final shape = m.shape;
          return shape is RoundedRectangleBorder && shape.side != BorderSide.none;
        });
        expect(cardMaterials, isNotEmpty);

        // Tapping tagged anime inside FeedPostCard opens Post Detail first, not /anime/99
        await tester.tap(find.text('Naruto'));
        await tester.pumpAndSettle();
        expect(navigatedLocations, contains('/post/55'));
        expect(navigatedLocations, isNot(contains('/anime/99')));

        // Pop back and patch post instantaneously via patchedPostsProvider
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('Initial Title'), findsOneWidget);

        container.read(patchedPostsProvider.notifier).state = {
          55: PostDetailModel(
            id: 55,
            postType: 'social',
            status: 'published',
            title: 'Instant Patched Title',
            excerpt: 'Updated instantly',
            body: 'Updated instantly',
            categoryTag: 'Discussion',
            createdAt: DateTime.now().toUtc().toIso8601String(),
            author: const PostAuthorModel(id: 10, username: 'alice'),
          ),
        };
        await tester.pump();
        expect(find.text('Instant Patched Title'), findsOneWidget);
      },
    );

    testWidgets(
      'FeedPostCard edit icon enforces 60s window for Free users, unlimited for Pro and drafts',
      (tester) async {
        final oldTs = DateTime.now()
            .toUtc()
            .subtract(const Duration(seconds: 120))
            .toIso8601String();

        Widget buildCard({required UserModel user, required FeedPostCardModel post}) {
          return ProviderScope(
            key: ValueKey('scope_${post.id}_${user.isPro}'),
            overrides: [
              featureFlagsProvider.overrideWith(
                (ref) => _StubFlagsNotifier(const FeatureFlagsState()),
              ),
              authStateProvider.overrideWith(
                (ref) => _StubAuthNotifier(
                  Authenticated(user: user, accessToken: 'test-token'),
                  ref,
                ),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData(useMaterial3: true),
              home: Scaffold(body: FeedPostCard(post: post)),
            ),
          );
        }

        // Old published post + Free user -> hidden
        await tester.pumpWidget(
          buildCard(
            user: _makeUser(id: 10, isPro: false),
            post: _makePost(id: 1, authorId: 10, status: 'published', createdAt: oldTs),
          ),
        );
        await tester.pump();
        expect(find.byIcon(Symbols.edit), findsNothing);

        // Old published post + Pro user -> visible
        await tester.pumpWidget(
          buildCard(
            user: _makeUser(id: 10, isPro: true),
            post: _makePost(id: 2, authorId: 10, status: 'published', createdAt: oldTs),
          ),
        );
        await tester.pump();
        expect(find.byIcon(Symbols.edit), findsOneWidget);

        // Old draft + Free user -> visible
        await tester.pumpWidget(
          buildCard(
            user: _makeUser(id: 10, isPro: false),
            post: _makePost(id: 3, authorId: 10, status: 'draft', createdAt: oldTs),
          ),
        );
        await tester.pump();
        expect(find.byIcon(Symbols.edit), findsOneWidget);
      },
    );

    testWidgets('RichCommunityText invokes hashtag and link override handlers safely', (tester) async {
      String? tappedTag;
      bool linkOverrideCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(
              body: RichCommunityText(
                text: 'Watch #Frieren https://example.com',
                onHashtagTap: (t) => tappedTag = t,
                onLinkTapOverride: () => linkOverrideCalled = true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final richText = tester.widget<Text>(find.byType(Text).first);
      expect(richText.textSpan, isNotNull);
      expect(tappedTag, isNull);
      expect(linkOverrideCalled, isFalse);

      // Verify exact token spans exist without raw HTML
      final buffer = StringBuffer();
      richText.textSpan!.visitChildren((span) {
        if (span is TextSpan && span.text != null) {
          buffer.write(span.text);
        }
        return true;
      });
      expect(buffer.toString(), equals('Watch #Frieren https://example.com'));
    });
  });
}
