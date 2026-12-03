import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/features/splash/screens/splash_screen.dart';
import 'package:anitrack/features/anime_detail/screens/anime_compare_screen.dart';
import 'package:anitrack/features/anime_detail/screens/anime_detail_screen.dart';
import 'package:anitrack/features/anime_detail/screens/voice_actor_detail_screen.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/screens/anilist_oauth_callback_screen.dart';
import 'package:anitrack/features/auth/screens/login_screen.dart';
import 'package:anitrack/features/auth/screens/register_screen.dart';
import 'package:anitrack/features/auth/screens/verify_email_screen.dart';
import 'package:anitrack/features/auth/screens/forgot_password_screen.dart';
import 'package:anitrack/features/discover/screens/category_screen.dart';
import 'package:anitrack/features/discover/screens/discover_screen.dart';
import 'package:anitrack/features/community/screens/feed_screen.dart';
import 'package:anitrack/features/community/screens/seasonal_tournaments_screen.dart';
import 'package:anitrack/features/community/screens/social_screen.dart';
import 'package:anitrack/features/community/screens/tier_list_studio_screen.dart';
import 'package:anitrack/features/community/screens/watch_party_screen.dart';
import 'package:anitrack/features/community/screens/post_detail_screen.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';
import 'package:anitrack/features/search/screens/search_screen.dart';
import 'package:anitrack/features/watchlist/screens/watchlist_screen.dart';
import 'package:anitrack/features/profile/screens/profile_screen.dart';
import 'package:anitrack/features/admin/screens/admin_dashboard_screen.dart';
import 'package:anitrack/features/schedule/screens/airing_schedule_screen.dart';
import 'package:anitrack/features/upcoming/screens/upcoming_anime_screen.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/screens/category_settings_screen.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final _rootNavigatorKey = rootNavigatorKey;
final _appShellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'appShell');
final _shellNavigatorDiscoverKey = GlobalKey<NavigatorState>(debugLabel: 'discoverShell');
final _shellNavigatorFeedKey = GlobalKey<NavigatorState>(debugLabel: 'feedShell');
final _shellNavigatorSocialKey = GlobalKey<NavigatorState>(debugLabel: 'socialShell');
final _shellNavigatorSearchKey = GlobalKey<NavigatorState>(debugLabel: 'searchShell');
final _shellNavigatorWatchlistKey = GlobalKey<NavigatorState>(debugLabel: 'watchlistShell');
final _shellNavigatorProfileKey = GlobalKey<NavigatorState>(debugLabel: 'profileShell');

class _AuthRouterListenable extends ChangeNotifier {
  _AuthRouterListenable(Ref ref) {
    ref.listen<AuthState>(authStateProvider, (previous, next) {
      // Only refresh GoRouter when leaving an authenticated session (e.g. logout/expiry)
      // so protected routes redirect immediately without disturbing post-login pop/go flows.
      if (previous is Authenticated && next is Unauthenticated) {
        notifyListeners();
      }
    });
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final analytics = ref.read(analyticsServiceProvider);
  final authListenable = _AuthRouterListenable(ref);
  ref.onDispose(authListenable.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: authListenable,
    observers: [AnalyticsRouteObserver(analytics)],
    errorBuilder: (context, state) => Scaffold(
      body: SafeArea(
        child: ErrorStateWidget(
          title: 'Route Not Found',
          message: 'The requested path (${state.uri.path}) does not exist or has moved.',
          retryLabel: 'Go to Discover',
          onRetry: () => context.go(AppRoutes.discover),
        ),
      ),
    ),
    routes: [
      ShellRoute(
        navigatorKey: _appShellNavigatorKey,
        builder: (context, state, child) {
          return MainShell(
            shellChild: child,
            currentPath: state.uri.path,
            shellNavigatorKey: _appShellNavigatorKey,
          );
        },
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return MainShellBranchScope(navigationShell: navigationShell);
            },
            branches: [
          // Branch 0: Discover
          StatefulShellBranch(
            navigatorKey: _shellNavigatorDiscoverKey,
            routes: [
              GoRoute(
                path: AppRoutes.discover,
                pageBuilder: (context, state) => CustomTransitionPage<void>(
                  key: state.pageKey,
                  child: const DiscoverScreen(),
                  transitionDuration: AppMotion.tabDuration,
                  transitionsBuilder: (context, anim, _, childWidget) =>
                      buildAniTabTransition(
                    context: context,
                    animation: anim,
                    child: childWidget,
                  ),
                ),
              ),
            ],
          ),

          // Branch 1: Feed / Anime News
          StatefulShellBranch(
            navigatorKey: _shellNavigatorFeedKey,
            routes: [
              GoRoute(
                path: AppRoutes.feed,
                redirect: (context, state) {
                  if (!ref.read(featureFlagsProvider).isFeedEnabled) {
                    return AppRoutes.discover;
                  }
                  return null;
                },
                pageBuilder: (context, state) => CustomTransitionPage<void>(
                  key: state.pageKey,
                  child: const FeedScreen(),
                  transitionDuration: AppMotion.tabDuration,
                  transitionsBuilder: (context, anim, _, childWidget) =>
                      buildAniTabTransition(
                    context: context,
                    animation: anim,
                    child: childWidget,
                  ),
                ),
              ),
            ],
          ),

          // Branch 2: Social Community
          StatefulShellBranch(
            navigatorKey: _shellNavigatorSocialKey,
            routes: [
              GoRoute(
                path: AppRoutes.social,
                redirect: (context, state) {
                  if (!ref.read(featureFlagsProvider).isSocialEnabled) {
                    return AppRoutes.discover;
                  }
                  return null;
                },
                pageBuilder: (context, state) => CustomTransitionPage<void>(
                  key: state.pageKey,
                  child: const SocialScreen(),
                  transitionDuration: AppMotion.tabDuration,
                  transitionsBuilder: (context, anim, _, childWidget) =>
                      buildAniTabTransition(
                    context: context,
                    animation: anim,
                    child: childWidget,
                  ),
                ),
              ),
            ],
          ),

          // Branch 3: Search
          StatefulShellBranch(
            navigatorKey: _shellNavigatorSearchKey,
            routes: [
              GoRoute(
                path: AppRoutes.search,
                pageBuilder: (context, state) => CustomTransitionPage<void>(
                  key: state.pageKey,
                  child: const SearchScreen(),
                  transitionDuration: AppMotion.tabDuration,
                  transitionsBuilder: (context, anim, _, childWidget) =>
                      buildAniTabTransition(
                    context: context,
                    animation: anim,
                    child: childWidget,
                  ),
                ),
              ),
            ],
          ),

          // Branch 4: Watchlist
          StatefulShellBranch(
            navigatorKey: _shellNavigatorWatchlistKey,
            routes: [
              GoRoute(
                path: AppRoutes.watchlist,
                pageBuilder: (context, state) => CustomTransitionPage<void>(
                  key: state.pageKey,
                  child: const WatchlistScreen(),
                  transitionDuration: AppMotion.tabDuration,
                  transitionsBuilder: (context, anim, _, childWidget) =>
                      buildAniTabTransition(
                    context: context,
                    animation: anim,
                    child: childWidget,
                  ),
                ),
              ),
            ],
          ),

          // Branch 5: Profile
          StatefulShellBranch(
            navigatorKey: _shellNavigatorProfileKey,
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                pageBuilder: (context, state) => CustomTransitionPage<void>(
                  key: state.pageKey,
                  child: const ProfileScreen(),
                  transitionDuration: AppMotion.tabDuration,
                  transitionsBuilder: (context, anim, _, childWidget) =>
                      buildAniTabTransition(
                    context: context,
                    animation: anim,
                    child: childWidget,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),

      // Rich Post Studio (Must appear before /post/:id)
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.postEditor,
        redirect: (context, state) {
          final auth = ref.read(authStateProvider);
          if (auth is! Authenticated) {
            return AppRoutes.login;
          }
          final flags = ref.read(featureFlagsProvider);
          final reqType = state.uri.queryParameters['type'];
          if (reqType == 'news' && !auth.user.canPublishPosts) {
            return AppRoutes.feed;
          }
          final allowed = reqType == 'news'
              ? flags.isNewsPublishingEnabled
              : (flags.isCommunityPostsEnabled || (auth.user.canPublishPosts && flags.isNewsPublishingEnabled));
          if (!allowed) {
            return AppRoutes.discover;
          }
          return null;
        },
        pageBuilder: (context, state) {
          final auth = ref.read(authStateProvider);
          final canPublish = auth is Authenticated && auth.user.canPublishPosts;
          final rawType = state.uri.queryParameters['type'] ?? 'social';
          final extra = state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : null;
          final requestedType = (extra?['postType'] as String?) ?? rawType;
          final effectiveType = (requestedType == 'news' && canPublish) ? 'news' : 'social';
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideUpFade,
            child: PostEditorScreen(
              initialPostType: effectiveType,
              initialTitle: extra?['title'] as String?,
              initialBody: extra?['body'] as String?,
              initialCategoryTag: extra?['categoryTag'] as String?,
              initialLinkedAnimeId: extra?['linkedAnimeId'] as int?,
              initialLinkedAnimeTitle: extra?['linkedAnimeTitle'] as String?,
            ),
          );
        },
      ),

      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.postEdit,
        redirect: (context, state) {
          final auth = ref.read(authStateProvider);
          if (auth is! Authenticated) {
            return AppRoutes.login;
          }
          return null;
        },
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideUpFade,
            child: PostEditorScreen(editPostId: id),
          );
        },
      ),

      // Full-Page Post / News Detail with Comments
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.postDetail,
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.scaleFade,
            child: PostDetailScreen(postId: id),
          );
        },
      ),

      // Anime Detail (Pushed inside persistent shell so sidebar stays visible on desktop/tablet)
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: '/anime/:id',
        pageBuilder: (context, state) {
          final idStr = state.pathParameters['id'] ?? '0';
          final id = int.tryParse(idStr) ?? 0;
          AnimeModel? initialAnime;
          String? heroTag;
          if (state.extra is AnimeModel) {
            initialAnime = state.extra as AnimeModel;
          } else if (state.extra is Map<String, dynamic>) {
            final map = state.extra as Map<String, dynamic>;
            initialAnime = map['anime'] as AnimeModel?;
            heroTag = map['heroTag'] as String?;
          }
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            useAmbientGlass: false,
            child: AnimeDetailScreen(animeId: id, initialAnime: initialAnime, heroTag: heroTag),
          );
        },
      ),

      // Voice Actor Profile Detail Screen
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.voiceActorDetail,
        pageBuilder: (context, state) {
          final idStr = state.pathParameters['id'] ?? '0';
          String? initialName;
          String? initialImage;
          if (state.extra is Map<String, dynamic>) {
            final map = state.extra as Map<String, dynamic>;
            initialName = map['name'] as String?;
            initialImage = map['image'] as String?;
          }
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            child: VoiceActorDetailScreen(
              identifier: idStr,
              initialName: initialName,
              initialImage: initialImage,
            ),
          );
        },
      ),

      // Category / Collection Page
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.category,
        pageBuilder: (context, state) {
          final args = state.extra is CategoryArgs
              ? state.extra as CategoryArgs
              : const CategoryArgs(
                  title: 'Trending Anime',
                  icon: Symbols.trending_up,
                  categoryType: 'trending',
                );
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            child: CategoryScreen(args: args),
          );
        },
      ),

      // Airing Schedule
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.schedule,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isPageEnabled('schedule')
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideUpFade,
          child: const AiringScheduleScreen(),
        ),
      ),

      // Upcoming Anime Discovery
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.upcoming,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideUpFade,
          child: const UpcomingAnimeScreen(),
        ),
      ),

      // Tier List Studio
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.tierList,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isPageEnabled('tier_list')
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideRightFade,
          child: const TierListStudioScreen(),
        ),
      ),

      // Seasonal Bracket Tournaments
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.tournaments,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isPageEnabled('tournaments')
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideRightFade,
          child: const SeasonalTournamentsScreen(),
        ),
      ),

      // Anime Versus Comparison Matrix
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.compare,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isPageEnabled('compare')
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) {
          final q1 = int.tryParse(state.uri.queryParameters['id1'] ?? '');
          final q2 = int.tryParse(state.uri.queryParameters['id2'] ?? '');
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.scaleFade,
            child: AnimeCompareScreen(initialId1: q1, initialId2: q2),
          );
        },
      ),

      // Synced Watch Party Companion Room
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.watchParty,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isPageEnabled('watch_party')
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) {
          final roomId = state.uri.queryParameters['roomId'];
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            child: WatchPartyScreen(initialRoomId: roomId),
          );
        },
      ),

      // Admin Dashboard (Pushed inside persistent shell)
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.adminDashboard,
        redirect: (context, state) {
          final user = ref.read(currentUserProvider);
          if (user == null || !user.isAdmin) {
            return AppRoutes.discover;
          }
          return null;
        },
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideRightFade,
          child: const AdminDashboardScreen(),
        ),
      ),

      // Categorized Settings (Level 2 Screen)
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.settings,
        pageBuilder: (context, state) {
          final categoryId = state.pathParameters['category'];
          final category = SettingCategory.fromId(categoryId);
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            child: CategorySettingsScreen(category: category),
          );
        },
      ),
        ],
      ),

      // Fullscreen Splash & Authentication Routes (outside sidebar shell)
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.splash,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.fade,
          useAmbientGlass: false,
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.login,
        redirect: (context, state) {
          if (ref.read(authStateProvider) is Authenticated) {
            return AppRoutes.profile;
          }
          return null;
        },
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.fade,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.register,
        redirect: (context, state) {
          if (ref.read(authStateProvider) is Authenticated) {
            return AppRoutes.profile;
          }
          return null;
        },
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.fade,
          child: const RegisterScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.verifyEmail,
        redirect: (context, state) {
          if (ref.read(authStateProvider) is Unauthenticated) {
            return AppRoutes.login;
          }
          return null;
        },
        pageBuilder: (context, state) {
          final autoSend = state.uri.queryParameters['send'] == '1';
          final initialSent = state.uri.queryParameters['sent'] == '1';
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.fade,
            child: VerifyEmailScreen(
              autoSendOnOpen: autoSend,
              initialSent: initialSent,
            ),
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) {
          final email = state.uri.queryParameters['email'];
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.fade,
            child: ForgotPasswordScreen(initialEmail: email),
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.anilistOAuthCallback,
        pageBuilder: (context, state) {
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.fade,
            child: AniListOAuthCallbackScreen(
              code: state.uri.queryParameters['code'],
              stateParam: state.uri.queryParameters['state'],
              errorParam: state.uri.queryParameters['error'],
              errorDescription: state.uri.queryParameters['error_description'],
            ),
          );
        },
      ),
    ],
  );
});
