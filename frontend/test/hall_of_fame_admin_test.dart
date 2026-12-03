import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/admin_dashboard_screen.dart';
import 'package:anitrack/features/admin/widgets/hall_of_fame_panel.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  const dummyAnime1 = AnimeModel(
    id: 101,
    titleRomaji: 'Frieren: Beyond Journey\'s End',
    titleEnglish: 'Frieren: Beyond Journey\'s End',
    seasonYear: 2024,
    format: 'TV',
    avgScore: 9.3,
  );

  const dummyAnime2 = AnimeModel(
    id: 102,
    titleRomaji: 'Bleach: Thousand-Year Blood War',
    titleEnglish: 'Bleach: TYBW',
    seasonYear: 2024,
    format: 'TV',
    avgScore: 9.0,
  );

  const dummyAnime3 = AnimeModel(
    id: 103,
    titleRomaji: 'Dungeon Meshi',
    titleEnglish: 'Delicious in Dungeon',
    seasonYear: 2024,
    format: 'TV',
    avgScore: 8.7,
  );

  final mockHof2024 = AdminHallOfFameResponseModel(
    era: '2024',
    availableEras: const ['2024', '2023', '2022', '2021', '2020', '2010s', 'Classics'],
    slots: const [
      AdminHallOfFameSlotModel(
        rank: 1,
        anime: dummyAnime1,
        isPinned: true,
        curationId: 42,
        customTitle: 'Champion of 2024',
      ),
      AdminHallOfFameSlotModel(
        rank: 2,
        anime: dummyAnime2,
        isPinned: false,
        curationId: null,
      ),
      AdminHallOfFameSlotModel(
        rank: 3,
        anime: dummyAnime3,
        isPinned: false,
        curationId: null,
      ),
    ],
  );

  final mockHof2023 = AdminHallOfFameResponseModel(
    era: '2023',
    availableEras: const ['2024', '2023', '2022', '2021', '2020', '2010s', 'Classics'],
    slots: const [
      AdminHallOfFameSlotModel(
        rank: 1,
        anime: dummyAnime2,
        isPinned: false,
      ),
      AdminHallOfFameSlotModel(
        rank: 2,
        anime: dummyAnime3,
        isPinned: false,
      ),
      AdminHallOfFameSlotModel(
        rank: 3,
        anime: dummyAnime1,
        isPinned: false,
      ),
    ],
  );

  const testUser = UserModel(
    id: 1,
    email: 'admin@anitrack.local',
    username: 'admin',
    role: 'super_admin',
  );

  testWidgets('HallOfFamePanel renders podium with #1 Champion, #2 Silver, #3 Bronze cards',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminHallOfFameProvider.overrideWith((ref, era) async {
            if (era == '2023') return mockHof2023;
            return mockHof2024;
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: HallOfFamePanel(currentUser: testUser),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Header
    expect(find.text('Hall of Fame & Era Podiums'), findsOneWidget);

    // Verify Podium Slots
    expect(find.text('#1 Champion'), findsOneWidget);
    expect(find.text('#2 Silver'), findsOneWidget);
    expect(find.text('#3 Bronze'), findsOneWidget);

    // Verify Anime Titles
    expect(find.text('Frieren: Beyond Journey\'s End'), findsWidgets);
    expect(find.text('Bleach: TYBW'), findsWidgets);
    expect(find.text('Delicious in Dungeon'), findsWidgets);

    // Verify Pinned vs Algorithmic badges
    expect(find.text('Pinned Override'), findsWidgets);
    expect(find.text('Algorithmic Top Rated'), findsWidgets);
    expect(find.text('Label: "Champion of 2024"'), findsOneWidget);

    // Verify Revert to Natural button on the pinned slot
    expect(find.text('Revert to Natural'), findsWidgets);

    // Switch era to 2023
    await tester.tap(find.text('2023'));
    await tester.pumpAndSettle();

    // In 2023, slot 1 is Bleach: TYBW
    expect(find.text('Podium Champions · 2023'), findsOneWidget);
  });

  testWidgets('AdminDashboardScreen NavigationRail has Hall of Fame tab',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const overview = AdminAnalyticsOverviewModel(
      stats: AdminDashboardModel(
        totalAnime: 100,
        customAnime: 5,
        totalUsers: 25,
        lastSyncStatus: 'SUCCESS',
        apiHealth: {'anilist': 'ONLINE'},
      ),
      formatBreakdown: [],
      topGenres: [],
      zeroResultSearches: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(testUser),
          adminAnalyticsProvider.overrideWith((ref) async => overview),
          adminBehaviorAnalyticsProvider.overrideWith(
            (ref) async => const BehaviorAnalyticsSummaryModel(),
          ),
          creatorOpportunitiesProvider.overrideWith(
            (ref) async => const CreatorOpportunitiesResponseModel(),
          ),
          adminCurationsProvider.overrideWith((ref) async => const []),
          adminHallOfFameProvider.overrideWith((ref, era) async => mockHof2024),
        ],
        child: const MaterialApp(
          home: AdminDashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Spotlights & Pins exists in navigation and houses Hall of Fame
    final spotlightsDest = find.text('Spotlights & Pins');
    expect(spotlightsDest, findsWidgets);

    await tester.tap(spotlightsDest.first);
    await tester.pumpAndSettle();

    final hofDest = find.text('Hall of Fame');
    expect(hofDest, findsWidgets);

    // Tap Hall of Fame sub-tab
    await tester.tap(hofDest.first);
    await tester.pumpAndSettle();

    // Confirm Hall of Fame panel renders
    expect(find.text('Hall of Fame & Era Podiums'), findsOneWidget);
    expect(find.text('#1 Champion'), findsOneWidget);
  });
}
