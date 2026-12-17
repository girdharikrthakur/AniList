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
import 'package:anitrack/features/auth/screens/profile_onboarding_screen.dart';
import 'package:anitrack/features/auth/screens/register_screen.dart';
import 'package:anitrack/features/auth/screens/verify_email_screen.dart';
import 'package:anitrack/features/auth/screens/forgot_password_screen.dart';
import 'package:anitrack/features/discover/screens/category_screen.dart';
import 'package:anitrack/features/discover/screens/discover_screen.dart';
import 'package:anitrack/features/discover/screens/new_episodes_screen.dart';
import 'package:anitrack/features/community/screens/community_hub_screen.dart';
import 'package:anitrack/features/community/screens/seasonal_tournaments_screen.dart';
import 'package:anitrack/features/community/screens/tier_list_studio_screen.dart';
import 'package:anitrack/features/community/screens/watch_party_screen.dart';
import 'package:anitrack/features/community/screens/post_detail_screen.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';
import 'package:anitrack/features/community/screens/user_profile_screen.dart';
import 'package:anitrack/features/search/screens/search_screen.dart';
import 'package:anitrack/features/watchlist/screens/watchlist_screen.dart';
import 'package:anitrack/features/goblin_list/screens/goblin_list_screen.dart';
import 'package:anitrack/features/goblin_conspiracy/screens/goblin_conspiracy_screen.dart';
import 'package:anitrack/features/profile/screens/profile_screen.dart';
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
final _shellNavigatorCommunityKey = GlobalKey<NavigatorState>(debugLabel: 'communityShell');
final _shellNavigatorSearchKey = GlobalKey<NavigatorState>(debugLabel: 'searchShell');
final _shellNavigatorWatchlistKey = GlobalKey<NavigatorState>(debugLabel: 'watchlistShell');
final _shellNavigatorGoblinListKey = GlobalKey<NavigatorState>(debugLabel: 'goblinListShell');
final _shellNavigatorGoblinConspiracyKey = GlobalKey<NavigatorState>(debugLabel: 'goblinConspiracyShell');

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

/// Safely extracts a string field from a decoded `GoRouterState.extra` map.
String? parseExtraString(Map<String, dynamic>? map, String key) {
  final value = map?[key];
  return value is String ? value : null;
}

/// Safely extracts an integer field from a decoded `GoRouterState.extra` map.
int? parseExtraInt(Map<String, dynamic>? map, String key) {
  final value = map?[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// Normalizes a `GoRouterState.extra` payload into a `Map<String, dynamic>` when possible.
Map<String, dynamic>? parseExtraMap(Object? extra) {
  if (extra is Map<String, dynamic>) return extra;
  if (extra is Map) return Map<String, dynamic>.from(extra);
  return null;
}

/// Safely rehydrates initial anime metadata and hero tags from `GoRouterState.extra`,
/// including JSON maps restored from browser history or lifecycle state rebuilds.
({AnimeModel? initialAnime, String? heroTag}) parseAnimeDetailExtra(
  Object? extra,
) {
  if (extra is AnimeModel) {
    return (initialAnime: extra, heroTag: null);
  }
  final map = parseExtraMap(extra);
  if (map == null) {
    return (initialAnime: null, heroTag: null);
  }

  final heroTag = parseExtraString(map, 'heroTag');
  final rawAnime = map['anime'];
  AnimeModel? initialAnime;
  if (rawAnime is AnimeModel) {
    initialAnime = rawAnime;
  } else if (rawAnime is Map) {
    try {
      initialAnime = AnimeModel.fromJson(Map<String, dynamic>.from(rawAnime));
    } catch (_) {
      initialAnime = null;
    }
  } else if (!map.containsKey('anime') && map.containsKey('id')) {
    try {
      initialAnime = AnimeModel.fromJson(map);
    } catch (_) {
      initialAnime = null;
    }
  }
  return (initialAnime: initialAnime, heroTag: heroTag);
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
          StatefulShellRoute(
            builder: (context, state, navigationShell) {
              return MainShellBranchScope(navigationShell: navigationShell);
            },
            navigatorContainerBuilder: (context, navigationShell, children) {
              return AniFrozenBranchContainer(
                currentIndex: navigationShell.currentIndex,
                children: children,
              );
            },
            branches: [
          // Branch 0: Discover
          StatefulShellBranch(
            navigatorKey: _shellNavigatorDiscoverKey,
            routes: [
              GoRoute(
                path: AppRoutes.discover,
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const DiscoverScreen(),
                ),
              ),
            ],
          ),

          // Branch 1: Unified Community Hub (Feed + Social switchable tabs)
          StatefulShellBranch(
            navigatorKey: _shellNavigatorCommunityKey,
            routes: [
              GoRoute(
                path: AppRoutes.community,
                redirect: (context, state) {
                  final flags = ref.read(featureFlagsProvider);
                  if (!flags.isFeedEnabled && !flags.isSocialEnabled) {
                    return AppRoutes.discover;
                  }
                  return null;
                },
                pageBuilder: (context, state) {
                  final rawTab = state.uri.queryParameters['tab']?.toLowerCase();
                  final rawHashtag = state.uri.queryParameters['hashtag'];
                  final initialIdx = rawTab == 'social'
                      ? 1
                      : (rawTab == 'feed' ? 0 : null);
                  return NoTransitionPage<void>(
                    key: state.pageKey,
                    child: CommunityHubScreen(
                      initialTabIndex: initialIdx,
                      initialHashtag: rawHashtag,
                    ),
                  );
                },
              ),
              GoRoute(
                path: AppRoutes.feed,
                redirect: (context, state) {
                  if (!ref.read(featureFlagsProvider).isFeedEnabled) {
                    return ref.read(featureFlagsProvider).isSocialEnabled
                        ? '${AppRoutes.community}?tab=social'
                        : AppRoutes.discover;
                  }
                  return '${AppRoutes.community}?tab=feed';
                },
              ),
              GoRoute(
                path: AppRoutes.social,
                redirect: (context, state) {
                  if (!ref.read(featureFlagsProvider).isSocialEnabled) {
                    return ref.read(featureFlagsProvider).isFeedEnabled
                        ? '${AppRoutes.community}?tab=feed'
                        : AppRoutes.discover;
                  }
                  return '${AppRoutes.community}?tab=social';
                },
              ),
            ],
          ),

          // Branch 2: Search
          StatefulShellBranch(
            navigatorKey: _shellNavigatorSearchKey,
            routes: [
              GoRoute(
                path: AppRoutes.search,
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const SearchScreen(),
                ),
              ),
            ],
          ),

          // Branch 3: Watchlist
          StatefulShellBranch(
            navigatorKey: _shellNavigatorWatchlistKey,
            routes: [
              GoRoute(
                path: AppRoutes.watchlist,
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const WatchlistScreen(),
                ),
              ),
            ],
          ),

          // Branch 4: Goblin List
          StatefulShellBranch(
            navigatorKey: _shellNavigatorGoblinListKey,
            routes: [
              GoRoute(
                path: AppRoutes.goblinList,
                redirect: (context, state) {
                  if (!ref.read(featureFlagsProvider).isGoblinListEnabled) {
                    return AppRoutes.discover;
                  }
                  return null;
                },
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const GoblinListScreen(),
                ),
              ),
            ],
          ),

          // Branch 5: Goblin Conspiracy
          StatefulShellBranch(
            navigatorKey: _shellNavigatorGoblinConspiracyKey,
            routes: [
              GoRoute(
                path: AppRoutes.goblinConspiracy,
                redirect: (context, state) {
                  if (!ref.read(featureFlagsProvider).isGoblinConspiracyEnabled) {
                    return AppRoutes.discover;
                  }
                  return null;
                },
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const GoblinConspiracyScreen(),
                ),
              ),
            ],
          ),
        ],
      ),

      // Profile / Settings Hub (pushed inside persistent shell so sidebar stays visible
      // and back gestures pop directly to the previous screen)
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.profile,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideRightFade,
          useAmbientGlass: false,
          child: const ProfileScreen(),
        ),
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
          final extra = parseExtraMap(state.extra);
          final requestedType = parseExtraString(extra, 'postType') ?? rawType;
          final effectiveType = (requestedType == 'news' && canPublish) ? 'news' : 'social';
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideUpFade,
            useAmbientGlass: false,
            child: PostEditorScreen(
              initialPostType: effectiveType,
              initialTitle: parseExtraString(extra, 'title'),
              initialBody: parseExtraString(extra, 'body'),
              initialCategoryTag: parseExtraString(extra, 'categoryTag'),
              initialLinkedAnimeId: parseExtraInt(extra, 'linkedAnimeId'),
              initialLinkedAnimeTitle: parseExtraString(extra, 'linkedAnimeTitle'),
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
            useAmbientGlass: false,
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
            useAmbientGlass: false,
            child: PostDetailScreen(postId: id),
          );
        },
      ),

      // X-Style Public Creator Profile (/u/me -> own handle or sign-in; /u/:identifier -> profile)
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.mySocialProfile,
        redirect: (context, state) {
          if (!ref.read(featureFlagsProvider).isCommunityPublicProfilesEnabled) {
            return AppRoutes.discover;
          }
          final auth = ref.read(authStateProvider);
          if (auth is Authenticated) {
            return AppRoutes.userProfileRoute(auth.user.username);
          }
          return AppRoutes.login;
        },
      ),
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.userProfile,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isCommunityPublicProfilesEnabled
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) {
          final rawId = state.pathParameters['identifier'] ?? '';
          final identifier = Uri.decodeComponent(rawId);
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            useAmbientGlass: false,
            child: UserProfileScreen(identifier: identifier),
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
          final parsedExtra = parseAnimeDetailExtra(state.extra);
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            useAmbientGlass: false,
            opaqueBackdrop: false,
            child: AnimeDetailScreen(
              animeId: id,
              initialAnime: parsedExtra.initialAnime,
              heroTag: parsedExtra.heroTag,
            ),
          );
        },
      ),

      // Voice Actor Profile Detail Screen
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.voiceActorDetail,
        pageBuilder: (context, state) {
          final idStr = state.pathParameters['id'] ?? '0';
          final map = parseExtraMap(state.extra);
          final initialName = parseExtraString(map, 'name');
          final initialImage = parseExtraString(map, 'image');
          return buildAniRoutePage(
            key: state.pageKey,
            style: AniRouteStyle.slideRightFade,
            useAmbientGlass: false,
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
            useAmbientGlass: false,
            child: CategoryScreen(args: args),
          );
        },
      ),

      // New Episodes Dropped
      GoRoute(
        parentNavigatorKey: _appShellNavigatorKey,
        path: AppRoutes.newEpisodes,
        redirect: (context, state) =>
            ref.read(featureFlagsProvider).isNewEpisodesRailEnabled
                ? null
                : AppRoutes.discover,
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.slideUpFade,
          useAmbientGlass: false,
          child: const NewEpisodesScreen(),
        ),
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
          useAmbientGlass: false,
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
          useAmbientGlass: false,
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
          useAmbientGlass: false,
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
          useAmbientGlass: false,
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
            useAmbientGlass: false,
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
            useAmbientGlass: false,
            child: WatchPartyScreen(initialRoomId: roomId),
          );
        },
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
            useAmbientGlass: false,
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
        path: AppRoutes.onboarding,
        redirect: (context, state) {
          final auth = ref.read(authStateProvider);
          if (auth is Unauthenticated) {
            return AppRoutes.login;
          }
          if (auth is Authenticated && auth.user.profileCompleted) {
            return AppRoutes.discover;
          }
          return null;
        },
        pageBuilder: (context, state) => buildAniRoutePage(
          key: state.pageKey,
          style: AniRouteStyle.fade,
          child: const ProfileOnboardingScreen(),
        ),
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
