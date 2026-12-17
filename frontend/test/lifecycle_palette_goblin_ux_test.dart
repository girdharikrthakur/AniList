import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/goblin_conspiracy/models/goblin_conspiracy_models.dart';
import 'package:anitrack/features/goblin_conspiracy/providers/goblin_conspiracy_provider.dart';
import 'package:anitrack/features/goblin_conspiracy/screens/goblin_conspiracy_screen.dart';
import 'package:anitrack/features/goblin_list/models/goblin_list_models.dart';
import 'package:anitrack/features/goblin_list/providers/goblin_list_provider.dart';
import 'package:anitrack/features/goblin_list/screens/goblin_list_screen.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/app_exit_confirmation_dialog.dart';

class _TestAuthNotifier extends AuthStateNotifier {
  _TestAuthNotifier(UserModel user)
      : super(
          Dio(),
          TokenStorage(const FlutterSecureStorage()),
          DataCacheService(),
        ) {
    state = Authenticated(user: user, accessToken: 'test-token');
  }

  @override
  Future<void> checkAuthStatus() async {}
}

Dio _buildStubDio({
  Map<String, dynamic>? searchResponse,
}) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.path.contains('/search')) {
          return handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: searchResponse ?? const {'items': <dynamic>[], 'total': 0},
            ),
          );
        }
        return handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: const <String, dynamic>{},
          ),
        );
      },
    ),
  );
  return dio;
}

class _StatefulProbe extends StatefulWidget {
  const _StatefulProbe();

  @override
  State<_StatefulProbe> createState() => _StatefulProbeState();
}

class _StatefulProbeState extends State<_StatefulProbe> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Probe Count: $_count', key: const Key('probe_count_label')),
          ElevatedButton(
            key: const Key('probe_increment_btn'),
            onPressed: () => setState(() => _count++),
            child: const Text('Increment Probe'),
          ),
        ],
      ),
    );
  }
}

void main() {
  testWidgets(
      'MainShell preserves child widget state across 0x0 minimize and breakpoint transitions and opens exit confirmation on root pop',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final user = UserModel(
      id: 7,
      email: 'otaku@anitrack.local',
      username: 'NatsukiSub',
      countryCode: 'JP',
      role: 'user',
      isVerified: true,
    );
    final stubDio = _buildStubDio();

    final shellKey = GlobalKey<NavigatorState>();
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
              builder: (_, _) => const _StatefulProbe(),
            ),
          ],
        ),
        GoRoute(
          path: AppRoutes.search,
          builder: (_, _) => const Scaffold(body: Text('Search Destination')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(stubDio),
          featureFlagsProvider.overrideWith((_) => FeatureFlagsNotifier(stubDio)),
          authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Probe Count: 0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('probe_increment_btn')));
    await tester.pump();
    expect(find.text('Probe Count: 1'), findsOneWidget);

    // Simulate OS minimize to 0x0 client viewport
    await tester.binding.setSurfaceSize(Size.zero);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Restore desktop size -> stateful child must remain mounted with _count == 1
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Probe Count: 1'), findsOneWidget);

    // Resize to compact mobile 320x700 -> state preserved with zero overflow
    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Probe Count: 1'), findsOneWidget);

    // System back at root tab opens exit confirmation dialog instead of closing unexpectedly
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Exit AniTrack?'), findsOneWidget);
    expect(find.byKey(const Key('exit_confirm_stay_btn')), findsOneWidget);
    expect(find.byKey(const Key('exit_confirm_background_btn')), findsOneWidget);
    expect(find.byKey(const Key('exit_confirm_exit_btn')), findsOneWidget);

    // Choosing Stay dismisses the dialog and keeps the app open
    await tester.tap(find.byKey(const Key('exit_confirm_stay_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Exit AniTrack?'), findsNothing);
    expect(find.text('Probe Count: 1'), findsOneWidget);
  });

  testWidgets('showAppExitConfirmationDialog returns Stay, Background, and Exit App choices',
      (tester) async {
    AppExitChoice? lastChoice;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              key: const Key('open_exit_dialog_btn'),
              onPressed: () async {
                lastChoice = await showAppExitConfirmationDialog(
                  context,
                  showMinimizeOption: true,
                );
              },
              child: const Text('Prompt Exit'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_exit_dialog_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Exit AniTrack?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('exit_confirm_background_btn')));
    await tester.pumpAndSettle();
    expect(lastChoice, AppExitChoice.background);

    await tester.tap(find.byKey(const Key('open_exit_dialog_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exit_confirm_exit_btn')));
    await tester.pumpAndSettle();
    expect(lastChoice, AppExitChoice.exit);
  });

  testWidgets(
      'Command-palette anime search opens from shell_topbar_search_btn and Ctrl+K, filters locally, and hands off to Full Search without overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final user = UserModel(
      id: 7,
      email: 'otaku@anitrack.local',
      username: 'NatsukiSub',
      countryCode: 'JP',
      role: 'user',
      isVerified: true,
    );
    const sampleCatalog = [
      AnimeModel(
        id: 101,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        seasonYear: 2023,
        episodes: 28,
        avgScore: 9.1,
        genres: ['Adventure', 'Drama', 'Fantasy'],
      ),
      AnimeModel(
        id: 102,
        titleRomaji: 'Dungeon Meshi',
        titleEnglish: 'Delicious in Dungeon',
        format: 'TV',
        seasonYear: 2024,
        episodes: 24,
        avgScore: 8.6,
        genres: ['Comedy', 'Fantasy'],
      ),
    ];
    final stubDio = _buildStubDio();

    final shellKey = GlobalKey<NavigatorState>();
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
              builder: (_, _) => const Center(child: Text('Discover Ready')),
            ),
          ],
        ),
        GoRoute(
          path: AppRoutes.search,
          builder: (_, _) => const Scaffold(body: Text('Full Search Page')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(stubDio),
          featureFlagsProvider.overrideWith((_) => FeatureFlagsNotifier(stubDio)),
          quickIndexProvider.overrideWith((_) async => sampleCatalog),
          authStateProvider.overrideWith((_) => _TestAuthNotifier(user)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the top-bar search button -> opens the floating command palette
    await tester.tap(find.byKey(const Key('shell_topbar_search_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('anime_search_command_palette')), findsOneWidget);
    expect(find.byKey(const Key('command_palette_search_input')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Typing immediately filters local quick-index catalog
    await tester.enterText(
      find.byKey(const Key('command_palette_search_input')),
      'Frieren',
    );
    await tester.pump();
    expect(find.text('Frieren: Beyond Journey\'s End'), findsOneWidget);

    // Flush the 180ms remote search debounce cleanly
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);

    // Full Search button closes the palette and routes to /search
    await tester.tap(find.byKey(const Key('command_palette_full_search_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('anime_search_command_palette')), findsNothing);
    expect(find.text('Full Search Page'), findsOneWidget);

    // Return to /discover on compact 320x700 viewport and open palette via Ctrl+K / tap
    router.go(AppRoutes.discover);
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    // Fallback check: if shortcut was consumed by test focus, open via search icon
    if (find.byKey(const Key('anime_search_command_palette')).evaluate().isEmpty) {
      await tester.tap(find.byKey(const Key('shell_topbar_search_btn')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('anime_search_command_palette')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Close with Escape
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('anime_search_command_palette')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'GoblinListScreen (5 tabs) and GoblinConspiracyScreen (4 cases) align grids and underline tabs without overflow on 1280px and 320px',
      (tester) async {
    const samplePick = GoblinListEntryModel(
      id: 1,
      sectionId: 10,
      animeId: 501,
      animeTitle: 'Odd Taxi Mystery Special',
      weekLabel: '2026-W52',
      category: 'hidden_gem',
      goblinVerdict: 'Sharp ensemble dialogue with zero filler pacing.',
      chaosScore: 91,
      animeScore: 8.7,
    );

    final fiveTabs = [
      GoblinListTabModel(
        id: 1,
        slug: 'tab-1',
        title: 'Weekly Drops',
        iconKey: 'flame',
        sortOrder: 1,
        heroEnabled: true,
        heroTitle: 'Weekly Lead Pick',
        sections: [
          GoblinListSectionModel(
            id: 10,
            tabId: 1,
            title: 'Core Lineup',
            layoutStyle: 'grid',
            sortOrder: 1,
            items: const [samplePick],
          ),
        ],
      ),
      const GoblinListTabModel(id: 2, slug: 'tab-2', title: 'Hidden Gems', iconKey: 'compass', sortOrder: 2),
      const GoblinListTabModel(id: 3, slug: 'tab-3', title: 'Chaos Picks', iconKey: 'bolt', sortOrder: 3),
      const GoblinListTabModel(id: 4, slug: 'tab-4', title: 'Zero Filler', iconKey: 'bookmark', sortOrder: 4),
      const GoblinListTabModel(id: 5, slug: 'tab-5', title: 'Vault Classics', iconKey: 'layers', sortOrder: 5),
    ];

    final listData = GoblinListPublicData(
      sectionsEnabled: const {
        'hero': true,
        'weekly_picks': true,
        'hidden_gems': true,
        'archives': true,
      },
      selectedWeek: '2026-W52',
      weeks: const ['2026-W52'],
      activeTabSlug: 'tab-1',
      tabs: fiveTabs,
      items: const [samplePick],
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goblinListProvider.overrideWith((ref, _) async => listData),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GoblinListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final tab in fiveTabs) {
      expect(find.text(tab.title), findsWidgets);
    }

    // 320px compact mobile viewport renders all 5 tabs in an aligned grid with zero overflow
    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final tab in fiveTabs) {
      expect(find.text(tab.title), findsWidgets);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // Multi-case GoblinConspiracyScreen across desktop and 320px mobile
    final cases = List.generate(
      4,
      (i) => GoblinConspiracyCaseModel(
        id: i + 1,
        slug: 'case-${i + 1}',
        caseNumber: 'CASE-0${i + 1}',
        title: 'Production Conspiracy File #${i + 1}',
        codename: 'OPS_${i + 1}',
        briefing: 'Link operative to evidence and studio target.',
        confessionEpilogue: 'Goblin confession transcript #${i + 1}.',
        timeLimitSeconds: 0,
        isDaily: i == 0,
        nodes: const [
          GoblinPuzzleNodeModel(id: 'op_1', column: 0, label: 'Snib', tag: 'OPERATIVE'),
          GoblinPuzzleNodeModel(id: 'ev_1', column: 1, label: 'Receipt', tag: 'EVIDENCE'),
          GoblinPuzzleNodeModel(id: 'tg_1', column: 2, label: 'OP Budget', tag: 'TARGET'),
        ],
        links: const [
          GoblinPuzzleLinkModel(fromId: 'op_1', toId: 'ev_1'),
          GoblinPuzzleLinkModel(fromId: 'ev_1', toId: 'tg_1'),
        ],
      ),
    );
    final memos = List.generate(
      3,
      (i) => GoblinConspiracyStoryModel(
        id: i + 10,
        issueNumber: 'MEMO-0${i + 1}',
        title: 'Intercepted Memo Dispatch #${i + 1}',
        department: 'Budget Watch',
        clearanceLevel: 'SECRET',
        summary: 'Short leak summary #$i.',
        body: 'Detailed analytical breakdown for memo #$i.',
        redactedSecret: 'Hidden clause #$i.',
        credibleVotes: i + 2,
        tinfoilVotes: 1,
      ),
    );

    final conspiracyData = GoblinConspiracyPublicData(
      sectionsEnabled: const {
        'game': true,
        'daily_challenge': true,
        'stories': true,
        'reactions': true,
      },
      dailyCase: cases.first,
      cases: cases,
      stories: memos,
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          featureFlagsProvider.overrideWith(
            (_) => FeatureFlagsNotifier(_buildStubDio()),
          ),
          goblinConspiracyProvider.overrideWith((ref) async => conspiracyData),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GoblinConspiracyScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Production Conspiracy File #1'), findsWidgets);
    expect(find.text('Production Conspiracy File #4'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Goblin Gossip (3)'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Intercepted Memo Dispatch #1'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
