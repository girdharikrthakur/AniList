import 'dart:typed_data';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/widgets/desktop_sidebar_profile_card.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/widgets/avatar_picker_dialog.dart';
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

  String? uploadedFilename;
  int uploadedByteLength = 0;

  @override
  Future<void> checkAuthStatus() async {}

  @override
  Future<({bool ok, UserModel? user, String? error})> uploadAvatar({
    required Uint8List bytes,
    required String filename,
  }) async {
    uploadedFilename = filename;
    uploadedByteLength = bytes.lengthInBytes;
    final current = (state as Authenticated).user;
    final updated = UserModel(
      id: current.id,
      email: current.email,
      username: current.username,
      avatarUrl: 'https://cdn.local/avatars/$filename',
      countryCode: current.countryCode,
      role: current.role,
      isVerified: current.isVerified,
    );
    state = Authenticated(user: updated, accessToken: 'test-token');
    return (ok: true, user: updated, error: null);
  }
}

void main() {
  testWidgets(
      'Compact desktop sidebar shows persistent username, animated avatar edit trigger, collapse/expand, and emblem picker upload',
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
    final authNotifier = _TestAuthNotifier(user);

    final shellKey = GlobalKey<NavigatorState>(debugLabel: 'desktopCompactShell');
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
                child: Text(
                  'Profile View: ${state.pathParameters['identifier']}',
                ),
              ),
            ),
            GoRoute(
              parentNavigatorKey: shellKey,
              path: '/settings/:category',
              builder: (_, state) => Center(
                child: Text(
                  'Settings Category: ${state.pathParameters['category']}',
                ),
              ),
            ),
          ],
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

    // 1. Both brand header & username render persistently with zero empty stretch
    expect(find.byType(AniBrandMark), findsOneWidget);
    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text('NatsukiSub'), findsOneWidget);
    expect(find.byType(DesktopSidebarProfileCard), findsOneWidget);
    expect(find.byType(AnimatedProfileAvatar), findsOneWidget);

    final dockSize = tester.getSize(find.byKey(const Key('desktop_sidebar_dock')));
    expect(dockSize.height, equals(800.0 - 20.0));
    expect(dockSize.width, equals(182.0));

    // 2. Hover activates orbital animation cleanly without errors
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(
      tester.getCenter(find.byType(DesktopSidebarProfileCard)),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.moveTo(const Offset(900, 400));
    await tester.pumpAndSettle();

    // 3. Tapping the avatar opens the streamlined profile menu (View Profile, App Settings, Log Out)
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

    // 4. Direct AvatarPickerDialog check (now launched from UserProfileScreen)
    await tester.runAsync(() async {});
    final dialogCtx = tester.element(find.byType(Scaffold).first);
    showDialog<void>(
      context: dialogCtx,
      builder: (_) => const AvatarPickerDialog(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AvatarPickerDialog), findsOneWidget);
    final standardShrineGate = find.descendant(
      of: find.byKey(const Key('standard_emblems_grid')),
      matching: find.text('Shrine Gate'),
    );
    expect(standardShrineGate, findsOneWidget);

    await tester.tap(standardShrineGate);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(authNotifier.uploadedFilename, equals('emblem_torii.png'));
    expect(authNotifier.uploadedByteLength, greaterThan(100));

    // 5. Collapse and expand sidebar cleanly
    await tester.tap(find.byTooltip('Collapse sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('My List'), findsNothing);
    expect(find.text('NatsukiSub'), findsNothing);
    expect(find.byType(AnimatedProfileAvatar), findsOneWidget);
    expect(find.byTooltip('Expand sidebar'), findsOneWidget);

    await tester.tap(find.byTooltip('Expand sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('My List'), findsOneWidget);
    expect(find.text('NatsukiSub'), findsOneWidget);
  });
}
