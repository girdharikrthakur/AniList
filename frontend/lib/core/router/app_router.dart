import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/features/anime_detail/screens/anime_compare_screen.dart';
import 'package:anitrack/features/anime_detail/screens/anime_detail_screen.dart';
import 'package:anitrack/features/anime_detail/screens/voice_actor_detail_screen.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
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
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final _rootNavigatorKey = rootNavigatorKey;
final _shellNavigatorDiscoverKey = GlobalKey<NavigatorState>(debugLabel: 'discoverShell');
final _shellNavigatorFeedKey = GlobalKey<NavigatorState>(debugLabel: 'feedShell');
final _shellNavigatorSocialKey = GlobalKey<NavigatorState>(debugLabel: 'socialShell');
final _shellNavigatorSearchKey = GlobalKey<NavigatorState>(debugLabel: 'searchShell');
final _shellNavigatorWatchlistKey = GlobalKey<NavigatorState>(debugLabel: 'watchlistShell');
final _shellNavigatorProfileKey = GlobalKey<NavigatorState>(debugLabel: 'profileShell');

final appRouterProvider = Provider<GoRouter>((ref) {
  final analytics = ref.read(analyticsServiceProvider);
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.discover,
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
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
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

      // Authentication Routes
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.splash,
        redirect: (_, _) => AppRoutes.discover,
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.login,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.fade,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.register,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.fade,
          child: const RegisterScreen(),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.verifyEmail,
        pageBuilder: (context, state) {
          final autoSend = state.uri.queryParameters['send'] == '1';
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.fade,
            child: VerifyEmailScreen(autoSendOnOpen: autoSend),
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

      // Rich Post Studio (Must appear before /post/:id)
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.postEditor,
        pageBuilder: (context, state) {
          final type = state.uri.queryParameters['type'] ?? 'social';
          final extra = state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : null;
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideUpFade,
            child: PostEditorScreen(
              initialPostType: (extra?['postType'] as String?) ?? type,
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
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.postEdit,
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
        parentNavigatorKey: _rootNavigatorKey,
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

      // Anime Detail (Pushed over the persistent shell with smooth scale/fade transition)
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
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
            style: AniRouteStyle.scaleFade,
            child: AnimeDetailScreen(animeId: id, initialAnime: initialAnime, heroTag: heroTag),
          );
        },
      ),

      // Voice Actor Profile Detail Screen
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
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
            style: AniRouteStyle.scaleFade,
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
        parentNavigatorKey: _rootNavigatorKey,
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
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.schedule,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideUpFade,
          child: const AiringScheduleScreen(),
        ),
      ),

      // Upcoming Anime Discovery
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.upcoming,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideUpFade,
          child: const UpcomingAnimeScreen(),
        ),
      ),

      // Tier List Studio
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.tierList,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideRightFade,
          child: const TierListStudioScreen(),
        ),
      ),

      // Seasonal Bracket Tournaments
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.tournaments,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideRightFade,
          child: const SeasonalTournamentsScreen(),
        ),
      ),

      // Anime Versus Comparison Matrix
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.compare,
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
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.watchParty,
        pageBuilder: (context, state) {
          final roomId = state.uri.queryParameters['roomId'];
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            child: WatchPartyScreen(initialRoomId: roomId),
          );
        },
      ),

      // Admin Dashboard (Pushed over the persistent shell with smooth slide/fade transition)
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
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
    ],
  );
});
