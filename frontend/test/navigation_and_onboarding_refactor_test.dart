import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/core/widgets/desktop_sidebar_profile_card.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/screens/profile_onboarding_screen.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/screens/community_hub_screen.dart';
import 'package:anitrack/features/profile/screens/profile_screen.dart';
import 'package:anitrack/features/profile/widgets/avatar_picker_dialog.dart';
import 'package:anitrack/features/settings/widgets/account_settings_section.dart';
import 'package:anitrack/features/settings/widgets/desktop_settings_layout.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class _TestAuthNotifier extends AuthStateNotifier {
  _TestAuthNotifier(UserModel user)
      : super(
          Dio(),
          TokenStorage(const FlutterSecureStorage()),
          DataCacheService(),
        ) {
    state = Authenticated(user: user, accessToken: 'test-token');
  }

  String? lastUpdatedRegion;
  String? lastUpdatedUsername;
  bool? lastCompletedFlag;

  @override
  Future<void> checkAuthStatus() async {}

  @override
  Future<({bool ok, String? error})> updateProfile({
    String? username,
    String? bio,
    String? avatarUrl,
    String? bannerUrl,
    String? countryCode,
    bool? profileCompleted,
  }) async {
    lastUpdatedUsername = username;
    lastUpdatedRegion = countryCode;
    lastCompletedFlag = profileCompleted;
    final current = state;
    if (current is Authenticated) {
      state = Authenticated(
        user: UserModel(
          id: current.user.id,
          email: current.user.email,
          username: username ?? current.user.username,
          avatarUrl: avatarUrl ?? current.user.avatarUrl,
          countryCode: countryCode ?? current.user.countryCode,
          profileCompleted: profileCompleted ?? current.user.profileCompleted,
          usernameUpdatedAt: username != null && username != current.user.username
              ? DateTime.now().toUtc()
              : current.user.usernameUpdatedAt,
          usernameNextChangeAt:
              username != null && username != current.user.username
                  ? DateTime.now().toUtc().add(const Duration(days: 7))
                  : current.user.usernameNextChangeAt,
          role: current.user.role,
          isVerified: current.user.isVerified,
        ),
        accessToken: current.accessToken,
      );
    }
    return (ok: true, error: null);
  }
}

void main() {
  late Directory tempHiveDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempHiveDir = await Directory.systemTemp.createTemp('anitrack_nav_refactor_test_');
    Hive.init(tempHiveDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempHiveDir.exists()) {
      await tempHiveDir.delete(recursive: true);
    }
  });

  testWidgets(
      'AniShellTopBar shows uniform glassmorphic bar, persistent utilities, contextual actions, and user menu on compact/tablet widths',
      (tester) async {
    tester.view.physicalSize = const Size(760, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      id: 42,
      email: 'otaku@anitrack.local',
      username: 'NatsukiSub',
      countryCode: 'JP',
      role: 'user',
      isVerified: true,
    );

    final router = GoRouter(
      initialLocation: AppRoutes.watchlist,
      routes: [
        GoRoute(
          path: AppRoutes.watchlist,
          builder: (context, state) => const Scaffold(
            body: Column(
              children: [
                AniShellTopBar(currentPath: AppRoutes.watchlist),
                Expanded(child: Center(child: Text('Watchlist Body'))),
              ],
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.search,
          builder: (context, state) => const Scaffold(body: Text('Search Body')),
        ),
        GoRoute(
          path: AppRoutes.profile,
          builder: (context, state) => const Scaffold(body: Text('Settings Body')),
        ),
        GoRoute(
          path: AppRoutes.userProfile,
          builder: (context, state) => Scaffold(
            body: Text('Profile View: ${state.pathParameters['identifier']}'),
          ),
        ),
        GoRoute(
          path: '/settings/:category',
          builder: (context, state) => Scaffold(
            body: Text('Settings Category: ${state.pathParameters['category']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ani_shell_top_bar')), findsOneWidget);
    expect(find.byKey(const Key('ani_shell_top_bar_surface')), findsOneWidget);
    expect(find.byKey(const Key('ani_shell_top_bar_fade_tail')), findsNothing);
    expect(find.byKey(const Key('shell_topbar_brand_btn')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('shell_topbar_brand_btn')),
        matching: find.byKey(const Key('shell_topbar_brand_icon')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('shell_topbar_profile_menu')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('shell_topbar_profile_menu')),
        matching: find.byKey(const Key('shell_topbar_avatar_btn')),
      ),
      findsOneWidget,
    );
    // Username stays hidden from mobile top bar until profile menu is opened
    expect(find.text('NatsukiSub'), findsNothing);

    // Compact height & uniform glassmorphic surface (no bottom-transparent gradient)
    final barBox = tester.getRect(find.byKey(const Key('ani_shell_top_bar')));
    expect(barBox.height, lessThanOrEqualTo(42.0));
    final topSurface = tester.widget<Container>(
      find.byKey(const Key('ani_shell_top_bar_surface')),
    );
    final surfaceDecoration = topSurface.decoration! as BoxDecoration;
    expect(surfaceDecoration.gradient, isNull);
    expect(surfaceDecoration.color, isNotNull);
    expect(surfaceDecoration.border, isA<Border>());

    // Persistent right utility bar: Search, Bell, Settings, Profile Avatar pinned flush right
    final searchBtnFinder = find.byKey(const Key('shell_topbar_search_btn'));
    final bellFinder = find.byKey(const Key('shell_topbar_bell_slot'));
    final settingsBtnFinder = find.byKey(const Key('shell_topbar_settings_btn'));
    final avatarBtnFinder = find.byKey(const Key('shell_topbar_avatar_btn'));
    expect(searchBtnFinder, findsOneWidget);
    expect(bellFinder, findsOneWidget);
    expect(settingsBtnFinder, findsOneWidget);
    expect(avatarBtnFinder, findsOneWidget);

    // Watchlist contextual actions visible on /watchlist beside persistent icons
    final refreshIconFinder = find.byIcon(Symbols.refresh);
    expect(find.byIcon(Symbols.filter_list), findsOneWidget);
    expect(find.byIcon(Symbols.podcasts), findsOneWidget);
    expect(refreshIconFinder, findsOneWidget);

    final refreshRight = tester.getRect(refreshIconFinder).right;
    final searchRect = tester.getRect(searchBtnFinder);
    final bellRect = tester.getRect(bellFinder);
    final settingsRect = tester.getRect(settingsBtnFinder);
    final avatarRect = tester.getRect(avatarBtnFinder);
    expect(refreshRight, lessThan(searchRect.left));
    expect(searchRect.right, lessThanOrEqualTo(bellRect.left + 1));
    expect(bellRect.right, lessThanOrEqualTo(settingsRect.left + 1));
    expect(settingsRect.right, lessThanOrEqualTo(avatarRect.left + 1));
    expect(avatarRect.right, greaterThanOrEqualTo(barBox.right - 20.0));

    // Equal-size (34x34), vertically aligned utility targets and enlarged 28px avatar
    expect(searchRect.size, equals(const Size(34, 34)));
    expect(bellRect.size, equals(const Size(34, 34)));
    expect(settingsRect.size, equals(const Size(34, 34)));
    expect(avatarRect.size, equals(const Size(34, 34)));
    expect(searchRect.center.dy, closeTo(bellRect.center.dy, 0.5));
    expect(bellRect.center.dy, closeTo(settingsRect.center.dy, 0.5));
    expect(settingsRect.center.dy, closeTo(avatarRect.center.dy, 0.5));
    final topBarAvatar = tester.widget<UserAvatarBadge>(
      find.descendant(
        of: avatarBtnFinder,
        matching: find.byType(UserAvatarBadge),
      ),
    );
    expect(topBarAvatar.size, equals(28.0));
    final searchIcon = tester.widget<Icon>(find.byIcon(Symbols.search));
    final settingsIcon = tester.widget<Icon>(find.byIcon(Symbols.settings));
    expect(searchIcon.size, equals(21.0));
    expect(searchIcon.weight, equals(600.0));
    expect(settingsIcon.size, equals(21.0));
    expect(settingsIcon.weight, equals(600.0));

    // Tapping right profile avatar opens streamlined account menu (View Profile, App Settings, Log Out)
    await tester.tap(find.byKey(const Key('shell_topbar_avatar_btn')));
    await tester.pumpAndSettle();
    expect(find.text('NatsukiSub'), findsOneWidget);
    expect(find.text('Change Profile Picture'), findsNothing);
    expect(find.text('Account Settings'), findsNothing);
    expect(find.text('View Profile'), findsOneWidget);
    expect(find.text('App Settings'), findsOneWidget);
    expect(find.text('Log Out'), findsOneWidget);

    // Tapping View Profile navigates directly to /u/<username>
    await tester.tap(find.text('View Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile View: NatsukiSub'), findsOneWidget);
  });

  testWidgets(
      'Desktop MainShell shows vertically compact sidebar with persistent profile username, avatar edit trigger, and brand mark',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      id: 42,
      email: 'otaku@anitrack.local',
      username: 'NatsukiSub',
      countryCode: 'JP',
      role: 'user',
      isVerified: true,
    );

    final shellKey = GlobalKey<NavigatorState>(debugLabel: 'desktopShell');
    final router = GoRouter(
      initialLocation: AppRoutes.discover,
      routes: [
        ShellRoute(
          navigatorKey: shellKey,
          builder: (context, state, child) => MainShell(
            shellNavigatorKey: shellKey,
            currentPath: state.uri.path,
            shellChild: child,
          ),
          routes: [
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.discover,
              builder: (_, _) => const Center(child: Text('Discover Content')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.userProfile,
              builder: (_, state) => Center(
                child: Text('Profile View: ${state.pathParameters['identifier']}'),
              ),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: '/settings/:category',
              builder: (_, state) => Center(
                child: Text('Settings Category: ${state.pathParameters['category']}'),
              ),
            ),
          ],
        ),
        GoRoute(
          path: AppRoutes.search,
          builder: (_, _) => const Scaffold(body: Text('Search Body')),
        ),
        GoRoute(
          path: AppRoutes.profile,
          builder: (_, _) => const Scaffold(body: Text('Settings Body')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Top bar omits profile menu on desktop and renders uniform glass surface
    expect(find.byKey(const Key('shell_topbar_profile_menu')), findsNothing);
    expect(find.byKey(const Key('ani_shell_top_bar_fade_tail')), findsNothing);
    expect(find.byKey(const Key('desktop_sidebar_profile_menu')), findsOneWidget);

    // Compact sidebar shows both brand identity and user profile persistently
    expect(find.byType(AniBrandMark), findsOneWidget);
    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text('NatsukiSub'), findsOneWidget);
    expect(find.byType(AnimatedProfileAvatar), findsOneWidget);

    // Full-height dock fills the desktop viewport height minus vertical 10px margins
    final dockSize = tester.getSize(find.byKey(const Key('desktop_sidebar_dock')));
    expect(dockSize.height, equals(800.0 - 20.0));

    // Tapping the profile picture opens the streamlined account menu
    await tester.tap(find.byType(AnimatedProfileAvatar));
    await tester.pumpAndSettle();
    expect(find.text('Change Profile Picture'), findsNothing);
    expect(find.text('Account Settings'), findsNothing);
    expect(find.text('View Profile'), findsOneWidget);
    expect(find.text('App Settings'), findsOneWidget);
    expect(find.text('Log Out'), findsOneWidget);

    await tester.tap(find.text('View Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile View: NatsukiSub'), findsOneWidget);
  });

  testWidgets(
      'Mobile MainShell keeps 4 bottom destinations (Discover, Community, Search, My List) and places Settings in top bar',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shellKey = GlobalKey<NavigatorState>(debugLabel: 'mobileShell');
    final router = GoRouter(
      initialLocation: AppRoutes.discover,
      routes: [
        ShellRoute(
          navigatorKey: shellKey,
          builder: (context, state, child) => MainShell(
            shellNavigatorKey: shellKey,
            currentPath: state.uri.path,
            shellChild: child,
          ),
          routes: [
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.discover,
              builder: (_, _) => const Center(child: Text('Discover Content')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.community,
              builder: (_, _) => const Center(child: Text('Community Content')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.search,
              builder: (_, _) => const Center(child: Text('Search Content')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.watchlist,
              builder: (_, _) => const Center(child: Text('Watchlist Content')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.profile,
              builder: (_, _) => const Center(child: Text('Settings Content')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final navBarFinder = find.byType(NavigationBar);
    expect(navBarFinder, findsOneWidget);
    final navBar = tester.widget<NavigationBar>(navBarFinder);
    expect(navBar.destinations.length, 6);
    expect(find.descendant(of: navBarFinder, matching: find.text('Discover')), findsOneWidget);
    expect(find.descendant(of: navBarFinder, matching: find.text('Community')), findsOneWidget);
    expect(find.descendant(of: navBarFinder, matching: find.text('Search')), findsOneWidget);
    expect(find.descendant(of: navBarFinder, matching: find.text('My List')), findsOneWidget);
    expect(find.descendant(of: navBarFinder, matching: find.text('Goblin')), findsOneWidget);
    expect(find.descendant(of: navBarFinder, matching: find.text('Board')), findsOneWidget);
    expect(find.descendant(of: navBarFinder, matching: find.text('Settings')), findsNothing);

    // Tapping persistent top bar Settings button routes cleanly to /profile (Settings branch)
    await tester.tap(find.byKey(const Key('shell_topbar_settings_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Settings Content'), findsOneWidget);
  });

  testWidgets('CommunityHubScreen switches between Feed and Social tabs in-place',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          feedPostsProvider.overrideWith(
            (ref, params) async => FeedPostPaginationModel.fromJson(
              const {
                'items': <dynamic>[],
                'total': 0,
                'page': 1,
                'per_page': 20,
                'total_pages': 1,
              },
            ),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: CommunityHubScreen(initialTabIndex: 0)),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('community_hub_tab_feed')), findsOneWidget);
    expect(find.byKey(const Key('community_hub_tab_social')), findsOneWidget);
    final switchRect =
        tester.getRect(find.byKey(const Key('community_hub_switch_container')));
    expect(switchRect.width, lessThanOrEqualTo(300.0));
    expect(switchRect.center.dx, closeTo(450.0, 2.0));
    expect(container.read(communityActiveTabProvider), 0);

    await tester.tap(find.byKey(const Key('community_hub_tab_social')));
    await tester.pumpAndSettle();
    expect(container.read(communityActiveTabProvider), 1);
  });

  testWidgets(
      'ProfileOnboardingScreen validates region requirement and submits completion',
      (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const newUser = UserModel(
      id: 77,
      email: 'newbie@anitrack.local',
      username: 'FreshOtaku',
      countryCode: null,
      profileCompleted: false,
      role: 'user',
      isVerified: true,
    );
    final authNotifier = _TestAuthNotifier(newUser);

    final router = GoRouter(
      initialLocation: AppRoutes.onboarding,
      routes: [
        GoRoute(
          path: AppRoutes.onboarding,
          builder: (_, _) => const ProfileOnboardingScreen(),
        ),
        GoRoute(
          path: AppRoutes.discover,
          builder: (_, _) => const Scaffold(body: Text('Discover Landed')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => authNotifier),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Upload Photo'), findsOneWidget);
    expect(find.text('Finish & Continue'), findsOneWidget);

    // Submitting without choosing region should show region validation error and stay on screen
    await tester.tap(find.text('Finish & Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Please select your region to continue.'), findsOneWidget);
    expect(authNotifier.lastCompletedFlag, isNull);

    // Select United States from region dropdown then submit
    await tester.tap(find.text('Select your region'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('United States').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Finish & Continue'));
    await tester.pumpAndSettle();

    expect(authNotifier.lastUpdatedRegion, 'US');
    expect(authNotifier.lastCompletedFlag, true);
    expect(find.text('Discover Landed'), findsOneWidget);
  });

  testWidgets(
      'AccountSettings Edit Profile enforces 7-day username cooldown UI as read-only',
      (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nextChange = DateTime.now().toUtc().add(const Duration(days: 5));
    final lockedUser = UserModel(
      id: 88,
      email: 'locked@anitrack.local',
      username: 'LockedName',
      countryCode: 'US',
      profileCompleted: true,
      usernameUpdatedAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
      usernameNextChangeAt: nextChange,
      role: 'user',
      isVerified: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _TestAuthNotifier(lockedUser)),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(child: AccountSettingsSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit Profile'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Username can be changed once every 7 days. Next change:'),
      findsOneWidget,
    );

    final usernameAniField = find.byWidgetPredicate(
      (w) => w is AniTextField && w.labelText == 'Username',
    );
    expect(usernameAniField, findsOneWidget);
    final usernameTextField = tester.widget<TextField>(
      find.descendant(of: usernameAniField, matching: find.byType(TextField)),
    );
    expect(usernameTextField.readOnly, isTrue);
  });

  testWidgets(
      'AniShellTopBar skips BackdropFilter on Android mobile and ambient slide changes do not rebuild shell child',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      var shellChildBuilds = 0;
      late ProviderContainer container;
      final shellKey = GlobalKey<NavigatorState>(debugLabel: 'perfGuardShell');
      final router = GoRouter(
        initialLocation: AppRoutes.discover,
        routes: [
          ShellRoute(
            navigatorKey: shellKey,
            builder: (context, state, child) => MainShell(
              shellNavigatorKey: shellKey,
              currentPath: state.uri.path,
              shellChild: child,
            ),
            routes: [
              GoRoute(
                parentNavigatorKey: shellKey,
                path: AppRoutes.discover,
                builder: (_, _) {
                  shellChildBuilds++;
                  return const Center(child: Text('Discover Leaf'));
                },
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp.router(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top bar skips live BackdropFilter on Android mobile while preserving glassmorphic surface
      expect(
        find.ancestor(
          of: find.byKey(const Key('ani_shell_top_bar_surface')),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('ani_shell_top_bar_surface')), findsOneWidget);
      final buildsAfterMount = shellChildBuilds;

      // Updating HeroSlideshow ambient image URL must isolate rebuild to _ShellAmbientBackdrop only
      container.read(ambientDiscoverImageUrlProvider.notifier).state =
          'https://example.invalid/poster_2.jpg';
      await tester.pump();
      expect(shellChildBuilds, equals(buildsAfterMount));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'Settings page displays desktop back button and PopScope returns to last visited screen instead of exiting',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      id: 42,
      email: 'otaku@anitrack.local',
      username: 'NatsukiSub',
      countryCode: 'JP',
      role: 'user',
      isVerified: true,
    );

    final shellKey = GlobalKey<NavigatorState>(debugLabel: 'settingsBackShell');
    final router = GoRouter(
      initialLocation: AppRoutes.search,
      routes: [
        ShellRoute(
          navigatorKey: shellKey,
          builder: (context, state, child) => MainShell(
            shellNavigatorKey: shellKey,
            currentPath: state.uri.path,
            shellChild: child,
          ),
          routes: [
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.discover,
              builder: (_, _) => const Center(child: Text('Discover Screen Marker')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.search,
              builder: (_, _) => const Center(child: Text('Search Screen Marker')),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: AppRoutes.profile,
              builder: (_, _) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search Screen Marker'), findsOneWidget);

    // Push Settings from the top-bar gear icon on /search
    await tester.tap(find.byKey(const Key('shell_topbar_settings_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(DesktopSettingsLayout), findsOneWidget);
    expect(find.byKey(const Key('desktop_settings_back_btn')), findsOneWidget);

    // 1. Clicking Desktop Settings back button pops cleanly back to /search
    await tester.tap(find.byKey(const Key('desktop_settings_back_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Search Screen Marker'), findsOneWidget);

    // 2. Navigating to Settings via go() (no pop stack) + system Back (PopScope) returns to /search, not exit
    router.go(AppRoutes.profile);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopSettingsLayout), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Search Screen Marker'), findsOneWidget);
  });

  testWidgets(
      'AvatarPickerDialog shows 10 anime emblems in 5x2 grid, upload rules label, previous avatars, and client validation rejects invalid files',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      id: 42,
      email: 'otaku@anitrack.local',
      username: 'NatsukiSub',
      countryCode: 'JP',
      role: 'user',
      isVerified: true,
      avatarHistory: ['/media/uploads/old_avatar_1.png'],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Center(child: AvatarPickerDialog())),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text(kProfileAvatarRulesLabel), findsOneWidget);
    expect(find.text('Previously Uploaded'), findsOneWidget);
    expect(find.text('Anime Vector Emblems'), findsOneWidget);
    expect(find.text('Golden Supporter Emblems'), findsOneWidget);
    expect(find.text('App Supporter'), findsOneWidget);
    expect(find.text('Straw Hat'), findsNWidgets(2));
    expect(find.text('Leaf Crest'), findsNWidgets(2));
    expect(find.text('Scout Wings'), findsNWidgets(2));
    expect(find.text('Katana Hilt'), findsNWidgets(2));
    expect(find.text('Alchemy Seal'), findsNWidgets(2));
    expect(find.text('Shrine Gate'), findsNWidgets(2));
    expect(find.text('Mask Seal'), findsNWidgets(2));
    expect(find.text('Capsule Orb'), findsNWidgets(2));
    expect(find.text('Hollow Mask'), findsNWidgets(2));
    expect(find.text('Mecha V-Fin'), findsNWidgets(2));

    final standardGrid = tester.widget<GridView>(
      find.byKey(const Key('standard_emblems_grid')),
    );
    final standardDelegate =
        standardGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(standardDelegate.crossAxisCount, equals(5));

    final goldenGrid = tester.widget<GridView>(
      find.byKey(const Key('golden_supporter_emblems_grid')),
    );
    final goldenDelegate =
        goldenGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(goldenDelegate.crossAxisCount, equals(5));

    // Validate client-side rejection rules directly
    final unsupported = await validateProfileAvatarBytes(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'bad.gif',
    );
    expect(unsupported.ok, isFalse);
    expect(unsupported.error, contains('PNG, JPG, JPEG, or WebP'));

    final tooBig = await validateProfileAvatarBytes(
      bytes: Uint8List(kProfileAvatarMaxBytes + 1),
      filename: 'oversize.png',
    );
    expect(tooBig.ok, isFalse);
    expect(tooBig.error, contains('2 MB'));
  });

  testWidgets('AniBrandMark displays free slime for free users and golden slime for pro/supporter/admin users', (tester) async {
    Future<String> resolveAssetForUser(UserModel? user) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            if (user != null)
              authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: Center(child: AniBrandMark())),
          ),
        ),
      );
      await tester.pump();
      final img = tester.widget<Image>(find.byType(Image));
      final provider = img.image;
      final asset = provider is ResizeImage
          ? provider.imageProvider as AssetImage
          : provider as AssetImage;
      return asset.assetName;
    }

    expect(await resolveAssetForUser(null), equals(AniBrandMark.freeAssetPath));
    expect(
      await resolveAssetForUser(
        const UserModel(
          id: 1,
          email: 'free@anitrack.local',
          username: 'FreeUser',
          role: 'user',
        ),
      ),
      equals(AniBrandMark.freeAssetPath),
    );
    expect(
      await resolveAssetForUser(
        const UserModel(
          id: 2,
          email: 'supporter@anitrack.local',
          username: 'SupporterUser',
          role: 'user',
          isSupporter: true,
        ),
      ),
      equals(AniBrandMark.proAssetPath),
    );
    expect(
      await resolveAssetForUser(
        const UserModel(
          id: 3,
          email: 'admin@anitrack.local',
          username: 'AdminUser',
          role: 'admin',
        ),
      ),
      equals(AniBrandMark.proAssetPath),
    );
  });
}
