import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Navigation Theme High-Contrast Verification', () {
    test('Dark theme navigation bar & rail have explicit high-contrast colors', () {
      final theme = AppTheme.darkTheme();
      final navBar = theme.navigationBarTheme;
      final navRail = theme.navigationRailTheme;

      expect(navBar.indicatorColor, isNotNull);
      expect(navBar.iconTheme, isNotNull);
      expect(navBar.labelTextStyle, isNotNull);

      final selectedIcon = navBar.iconTheme!.resolve({WidgetState.selected});
      final unselectedIcon = navBar.iconTheme!.resolve({});

      expect(selectedIcon?.color, equals(theme.colorScheme.primary));
      expect(unselectedIcon?.color, equals(const Color(0xFF94A3B8)));

      final selectedLabel = navBar.labelTextStyle!.resolve({WidgetState.selected});
      final unselectedLabel = navBar.labelTextStyle!.resolve({});

      expect(selectedLabel?.color, equals(const Color(0xFFF8FAFC)));
      expect(unselectedLabel?.color, equals(const Color(0xFF94A3B8)));

      // NavigationRail verification
      expect(navRail.selectedIconTheme?.color, equals(theme.colorScheme.primary));
      expect(navRail.unselectedIconTheme?.color, equals(const Color(0xFF94A3B8)));
      expect(navRail.selectedLabelTextStyle?.color, equals(const Color(0xFFF8FAFC)));
      expect(navRail.unselectedLabelTextStyle?.color, equals(const Color(0xFF94A3B8)));
    });

    test('Light theme navigation bar & rail have explicit high-contrast colors', () {
      final theme = AppTheme.lightTheme();
      final navBar = theme.navigationBarTheme;
      final navRail = theme.navigationRailTheme;

      expect(navBar.indicatorColor, isNotNull);
      expect(navBar.iconTheme, isNotNull);
      expect(navBar.labelTextStyle, isNotNull);

      final selectedIcon = navBar.iconTheme!.resolve({WidgetState.selected});
      final unselectedIcon = navBar.iconTheme!.resolve({});

      expect(selectedIcon?.color, equals(theme.colorScheme.primary));
      expect(unselectedIcon?.color, equals(const Color(0xFF64748B)));

      final selectedLabel = navBar.labelTextStyle!.resolve({WidgetState.selected});
      final unselectedLabel = navBar.labelTextStyle!.resolve({});

      expect(selectedLabel?.color, equals(theme.colorScheme.primary));
      expect(unselectedLabel?.color, equals(const Color(0xFF64748B)));

      // NavigationRail verification
      expect(navRail.selectedIconTheme?.color, equals(theme.colorScheme.primary));
      expect(navRail.unselectedIconTheme?.color, equals(const Color(0xFF64748B)));
      expect(navRail.selectedLabelTextStyle?.color, equals(theme.colorScheme.primary));
      expect(navRail.unselectedLabelTextStyle?.color, equals(const Color(0xFF64748B)));
    });
  });

  group('Desktop Sidebar Persistence & Responsive Collapse', () {
    GoRouter buildTestRouter(GlobalKey<NavigatorState> shellKey) {
      return GoRouter(
        initialLocation: AppRoutes.discover,
        routes: [
          ShellRoute(
            navigatorKey: shellKey,
            builder: (context, state, child) => MainShell(
              shellChild: child,
              currentPath: state.uri.path,
              shellNavigatorKey: shellKey,
            ),
            routes: [
              GoRoute(
                parentNavigatorKey: shellKey,
                path: AppRoutes.discover,
                builder: (context, state) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => context.push(AppRoutes.animeDetailRoute(42)),
                      child: const Text('Open Anime Detail'),
                    ),
                  ),
                ),
              ),
              GoRoute(
                parentNavigatorKey: shellKey,
                path: '/anime/:id',
                builder: (context, state) => Scaffold(
                  appBar: AppBar(title: Text('Anime ${state.pathParameters['id']}')),
                  body: const Center(child: Text('Detail Body')),
                ),
              ),
              GoRoute(
                parentNavigatorKey: shellKey,
                path: AppRoutes.schedule,
                builder: (context, state) => const Scaffold(
                  body: Center(child: Text('Schedule View')),
                ),
              ),
              GoRoute(
                parentNavigatorKey: shellKey,
                path: AppRoutes.upcoming,
                builder: (context, state) => const Scaffold(
                  body: Center(child: Text('Upcoming View')),
                ),
              ),
            ],
          ),
        ],
      );
    }

    testWidgets('Sidebar stays visible on pushed detail route, supports collapse button, and auto-collapses when width shrinks',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shellKey = GlobalKey<NavigatorState>(debugLabel: 'testShell');
      final router = buildTestRouter(shellKey);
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

      // Sidebar is expanded on 1400px desktop (AniShellTopBar also displays active section title)
      expect(find.text('Discover'), findsAtLeastNWidgets(1));
      expect(find.text('Community'), findsOneWidget);
      expect(find.text('My List'), findsOneWidget);

      // Push Anime Detail page -> sidebar must remain visible
      await tester.tap(find.text('Open Anime Detail'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Body'), findsOneWidget);
      expect(find.text('Discover'), findsAtLeastNWidgets(1));
      expect(find.text('My List'), findsOneWidget);

      // Manual collapse button shrinks sidebar to icon-only and shows expand button
      await tester.tap(find.byTooltip('Collapse sidebar'));
      await tester.pumpAndSettle();
      expect(find.text('My List'), findsNothing);
      expect(find.byTooltip('Expand sidebar'), findsOneWidget);

      // Expand button restores full sidebar labels
      await tester.tap(find.byTooltip('Expand sidebar'));
      await tester.pumpAndSettle();
      expect(find.text('My List'), findsOneWidget);

      // Shrinking width to 1000px (< 1200px) auto-collapses sidebar while keeping it visible
      tester.view.physicalSize = const Size(1000, 900);
      await tester.pumpAndSettle();
      expect(find.text('Detail Body'), findsOneWidget);
      expect(find.text('My List'), findsNothing);

      // Expanding shows Airing Calendar and Upcoming desktop sidebar shortcuts
      expect(find.byKey(const Key('desktop_shortcut_schedule')), findsOneWidget);
      expect(find.byKey(const Key('desktop_shortcut_upcoming')), findsOneWidget);

      await tester.tap(find.byKey(const Key('desktop_shortcut_schedule')));
      await tester.pumpAndSettle();
      expect(find.text('Schedule View'), findsOneWidget);

      await tester.tap(find.byKey(const Key('desktop_shortcut_upcoming')));
      await tester.pumpAndSettle();
      expect(find.text('Upcoming View'), findsOneWidget);

      // Widening back to 1400px restores expanded sidebar automatically
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text('My List'), findsOneWidget);
    });

    testWidgets('Desktop sidebar theme toggle displays opposite mode label and switches theme on tap',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shellKey = GlobalKey<NavigatorState>(debugLabel: 'themeToggleShell');
      final router = buildTestRouter(shellKey);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              final mode = ref.watch(themeModeProvider);
              return MaterialApp.router(
                themeMode: mode,
                theme: AppTheme.lightTheme(),
                darkTheme: AppTheme.darkTheme(),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default dark mode -> sidebar toggle offers "Light Mode"
      expect(find.text('Light Mode'), findsOneWidget);
      expect(find.text('Dark Mode'), findsNothing);

      await tester.tap(find.text('Light Mode'));
      await tester.pumpAndSettle();

      // Now in light mode -> sidebar toggle offers "Dark Mode"
      expect(find.text('Dark Mode'), findsOneWidget);
      expect(find.text('Light Mode'), findsNothing);
    });
  });
}
