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
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/providers/user_profile_provider.dart';
import 'package:anitrack/features/community/screens/user_profile_screen.dart';
import 'package:anitrack/shared/widgets/in_app_trailer_dialog.dart';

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

class _StubUserProfileNotifier extends UserProfileNotifier {
  final FullUserProfileModel _fixture;
  bool pinCalled = false;
  int? lastPinnedPostId;
  bool followCalled = false;
  Map<String, dynamic>? lastUpdatedPayload;

  _StubUserProfileNotifier(
    Ref ref,
    String identifier,
    this._fixture,
  ) : super(Dio(), ref, identifier) {
    state = AsyncValue.data(_fixture);
  }

  @override
  Future<void> load({bool silent = false}) async {
    state = AsyncValue.data(_fixture);
  }

  @override
  Future<bool?> toggleFollow() async {
    followCalled = true;
    final curr = state.valueOrNull!;
    final next = !curr.viewerFollowing;
    state = AsyncValue.data(
      curr.copyWith(
        viewerFollowing: next,
        followersCount: curr.followersCount + (next ? 1 : -1),
      ),
    );
    return next;
  }

  @override
  Future<bool?> togglePinPost(int postId) async {
    pinCalled = true;
    lastPinnedPostId = postId;
    return true;
  }

  @override
  Future<FullUserProfileModel?> updateProfile(
    Map<String, dynamic> payload,
  ) async {
    lastUpdatedPayload = payload;
    final curr = state.valueOrNull!;
    final next = curr.copyWith(
      displayName: payload['display_name']?.toString(),
      bio: payload['bio']?.toString(),
      location: payload['location']?.toString(),
      websiteUrl: payload['website_url']?.toString(),
      profileAccent: payload['profile_accent']?.toString(),
      showLikesPublicly: payload['show_likes_publicly'] as bool?,
      showWatchlistPublicly: payload['show_watchlist_publicly'] as bool?,
    );
    state = AsyncValue.data(next);
    return next;
  }
}

FeedPostCardModel _samplePost({
  required int id,
  required int authorId,
  required String username,
  String? title,
  String excerpt = 'Checking out this week anime episodes!',
}) {
  return FeedPostCardModel(
    id: id,
    postType: 'social',
    status: 'published',
    title: title,
    excerpt: excerpt,
    categoryTag: 'Discussion',
    createdAt: '2026-12-15T10:00:00Z',
    author: PostAuthorModel(
      id: authorId,
      username: username,
      role: 'user',
    ),
    likesCount: 5,
    commentsCount: 2,
  );
}

void main() {
  void assertNoStarOrEmoji(WidgetTester tester) {
    final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
    for (final icon in icons) {
      expect(icon.icon, isNot(Icons.star));
      expect(icon.icon, isNot(Symbols.star));
      expect(icon.icon, isNot(Symbols.kid_star));
      expect(icon.icon, isNot(Symbols.auto_awesome));
    }
  }

  group('X-Style UserProfileScreen & Customizer Tests', () {
    testWidgets(
      'Self profile renders Edit profile CTA, pinned post badge, tabs switching, and zero star/emoji',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final pinned = _samplePost(
          id: 101,
          authorId: 7,
          username: 'gk101',
          title: 'Pinned Top Thread',
          excerpt: 'My best anime recs of the season.',
        );
        final secondPost = _samplePost(
          id: 102,
          authorId: 7,
          username: 'gk101',
          title: 'Episode 11 Review',
          excerpt: 'Unbelievable animation sequence.',
        );

        final selfProfile = FullUserProfileModel(
          id: 7,
          username: 'gk101',
          displayName: 'GK Reviewer',
          bio: 'Sci-Fi & Mecha curator @admin #Frieren',
          location: 'Tokyo',
          websiteUrl: 'https://example.com',
          profileAccent: 'cyan',
          joinedAt: DateTime(2026, 12, 1),
          followersCount: 1420,
          followingCount: 84,
          postsCount: 2,
          pinnedPostId: 101,
          pinnedPost: pinned,
          isSelf: true,
          recentPosts: [pinned, secondPost],
        );

        late _StubUserProfileNotifier stubNotifier;
        const user7 = UserModel(
          id: 7,
          email: 'gk101@example.com',
          username: 'gk101',
          role: 'admin',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith(
                (_) => _StubFlagsNotifier(const FeatureFlagsState()),
              ),
              authStateProvider.overrideWith(
                (ref) => _StubAuthNotifier(
                  const Authenticated(user: user7, accessToken: 'test_token'),
                  ref,
                ),
              ),
              userProfileControllerProvider('gk101').overrideWith((ref) {
                stubNotifier = _StubUserProfileNotifier(ref, 'gk101', selfProfile);
                return stubNotifier;
              }),
              suggestedCreatorsProvider.overrideWith(
                (ref) async => const [
                  SuggestedCreatorModel(
                    id: 99,
                    username: 'sakura_reviews',
                    displayName: 'Sakura',
                    isVerified: true,
                    followersCount: 520,
                  ),
                ],
              ),
              userProfileTabProvider((
                identifier: 'gk101',
                tab: 'posts',
                query: '',
                page: 1,
              )).overrideWith(
                (ref) async => ProfileTabPageModel(
                  tab: 'posts',
                  total: 2,
                  posts: [pinned, secondPost],
                ),
              ),
              userProfileTabProvider((
                identifier: 'gk101',
                tab: 'replies',
                query: '',
                page: 1,
              )).overrideWith(
                (ref) async => ProfileTabPageModel(
                  tab: 'replies',
                  total: 1,
                  replies: [
                    ProfileReplyItemModel(
                      id: 50,
                      postId: 200,
                      postTitle: 'Best OP of Fall',
                      postAuthorUsername: 'admin',
                      body: 'Definitely agree with that ranking!',
                      likesCount: 3,
                      createdAt: DateTime(2026, 12, 14),
                    ),
                  ],
                ),
              ),
            ],
            child: const MaterialApp(
              home: UserProfileScreen(identifier: 'gk101'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('profile_display_name')), findsOneWidget);
        expect(find.text('GK Reviewer'), findsWidgets);
        expect(find.byKey(const Key('profile_edit_button')), findsOneWidget);
        expect(find.byKey(const Key('profile_avatar_edit_btn')), findsOneWidget);
        expect(find.byKey(const Key('profile_account_settings_btn')), findsOneWidget);
        expect(find.byKey(const Key('pinned_post_section')), findsOneWidget);
        expect(find.text('Pinned'), findsOneWidget);
        expect(find.text('Who to Follow'), findsOneWidget);
        expect(find.text('Sakura'), findsOneWidget);

        assertNoStarOrEmoji(tester);

        // Switch to Replies tab
        await tester.tap(find.byKey(const Key('profile_tab_replies')));
        await tester.pumpAndSettle();
        expect(find.text('Definitely agree with that ranking!'), findsOneWidget);

        // Open Edit Profile dialog and save validated edits
        await tester.tap(find.byKey(const Key('profile_edit_button')));
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsNWidgets(2));
        expect(find.text('Profile Accent Theme'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('edit_profile_display_name')),
          'GK Updated',
        );
        await tester.tap(find.byKey(const Key('edit_profile_save_btn')));
        await tester.pumpAndSettle();
        expect(stubNotifier.lastUpdatedPayload?['display_name'], 'GK Updated');
        expect(find.text('GK Updated'), findsWidgets);
      },
    );

    testWidgets(
      'Visitor sees Follow back + Follows you badge, optimistic Follow, Private Likes notice, and Connections dialog',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final targetProfile = FullUserProfileModel(
          id: 22,
          username: 'creator_two',
          displayName: 'Creator Two',
          bio: 'Anime essayist',
          isVerified: true,
          followsViewer: true,
          viewerFollowing: false,
          showLikesPublicly: false,
          followersCount: 99,
          followingCount: 15,
          postsCount: 1,
          joinedAt: DateTime(2026, 11, 1),
          mutualFollowersCount: 1,
          mutualFollowers: const [
            ProfileFollowUserModel(id: 30, username: 'mutual_pal'),
          ],
        );

        const viewer = UserModel(
          id: 7,
          email: 'viewer@example.com',
          username: 'viewer7',
          role: 'user',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith(
                (_) => _StubFlagsNotifier(const FeatureFlagsState()),
              ),
              authStateProvider.overrideWith(
                (ref) => _StubAuthNotifier(
                  const Authenticated(user: viewer, accessToken: 'test_token'),
                  ref,
                ),
              ),
              userProfileControllerProvider('creator_two').overrideWith(
                (ref) => _StubUserProfileNotifier(
                  ref,
                  'creator_two',
                  targetProfile,
                ),
              ),
              userProfileTabProvider((
                identifier: 'creator_two',
                tab: 'posts',
                query: '',
                page: 1,
              )).overrideWith(
                (ref) async => const ProfileTabPageModel(tab: 'posts', total: 0),
              ),
              userProfileTabProvider((
                identifier: 'creator_two',
                tab: 'likes',
                query: '',
                page: 1,
              )).overrideWith(
                (ref) async => const ProfileTabPageModel(
                  tab: 'likes',
                  isPrivate: true,
                  privacyMessage: 'This user\'s liked posts are private.',
                ),
              ),
              userProfileConnectionsProvider((
                identifier: 'creator_two',
                tab: 'followers',
                page: 1,
              )).overrideWith(
                (ref) async => const ProfileConnectionsPageModel(
                  tab: 'followers',
                  total: 1,
                  items: [
                    ProfileFollowUserModel(
                      id: 30,
                      username: 'mutual_pal',
                      displayName: 'Mutual Pal',
                      followsViewer: true,
                    ),
                  ],
                ),
              ),
            ],
            child: const MaterialApp(
              home: UserProfileScreen(identifier: 'creator_two'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('profile_follows_you_badge')), findsOneWidget);
        expect(find.text('Follow back'), findsOneWidget);
        expect(find.text('Followed by mutual_pal'), findsOneWidget);

        // Optimistic Follow
        await tester.tap(find.byKey(const Key('profile_follow_button')));
        await tester.pumpAndSettle();
        expect(find.text('Following'), findsWidgets);

        // Switch to private Likes tab
        await tester.tap(find.byKey(const Key('profile_tab_likes')));
        await tester.pumpAndSettle();
        expect(find.text('Likes are private'), findsOneWidget);

        // Tap Followers counter to open connections modal
        await tester.tap(find.byKey(const Key('profile_followers_stat')));
        await tester.pumpAndSettle();
        expect(find.text('Mutual Pal'), findsOneWidget);

        assertNoStarOrEmoji(tester);
      },
    );

    testWidgets(
      'Kill switch community_public_profiles_enabled=false shows disabled state',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith(
                (_) => _StubFlagsNotifier(
                  const FeatureFlagsState(
                    flags: {'community_public_profiles_enabled': false},
                  ),
                ),
              ),
            ],
            child: const MaterialApp(
              home: UserProfileScreen(identifier: 'gk101'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Public Profiles Disabled'), findsOneWidget);
      },
    );

    testWidgets(
      'showInAppTrailerDialog opens inline YouTube modal instead of external browser',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  key: const Key('open_trailer_test_btn'),
                  onPressed: () => showInAppTrailerDialog(
                    ctx,
                    title: 'Frieren',
                    trailerUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
                  ),
                  child: const Text('Watch Trailer'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_trailer_test_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('in_app_trailer_dialog')), findsOneWidget);
        expect(find.text('Frieren — Trailer'), findsOneWidget);
        expect(find.byKey(const Key('in_app_trailer_close_btn')), findsOneWidget);

        await tester.tap(find.byKey(const Key('in_app_trailer_close_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('in_app_trailer_dialog')), findsNothing);
      },
    );
  });
}
