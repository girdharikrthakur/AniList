import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/admin_dashboard_screen.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';

void main() {
  const superAdmin = UserModel(
    id: 1,
    email: 'admin@anitrack.local',
    username: 'admin_root',
    role: 'super_admin',
  );

  const overview = AdminAnalyticsOverviewModel(
    stats: AdminDashboardModel(
      totalAnime: 1250,
      customAnime: 12,
      totalUsers: 420,
      activeUsers: 190,
      totalWatchlistItems: 3400,
      totalRatings: 890,
      missingCoverCount: 3,
      missingBannerCount: 5,
      totalEpisodesCount: 15200,
      curationsCount: 6,
      lastSyncStatus: 'SUCCESS',
      catalogCompletenessPct: 99.4,
      cacheHitRatioPct: 97.2,
      inFlightRequests: 2,
      apiHealth: {'anilist': 'ONLINE', 'jikan': 'OK', 'database': 'HEALTHY'},
    ),
    dailySignups: [
      AdminTimeSeriesPointModel(label: '2026-11-28', value: 12),
      AdminTimeSeriesPointModel(label: '2026-11-29', value: 18),
      AdminTimeSeriesPointModel(label: '2026-11-30', value: 15),
    ],
    dailyRatings: [
      AdminTimeSeriesPointModel(label: '2026-11-28', value: 34),
      AdminTimeSeriesPointModel(label: '2026-11-29', value: 49),
      AdminTimeSeriesPointModel(label: '2026-11-30', value: 41),
    ],
    formatBreakdown: [
      AdminBreakdownModel(name: 'TV', count: 800),
      AdminBreakdownModel(name: 'MOVIE', count: 250),
      AdminBreakdownModel(name: 'OVA', count: 200),
    ],
    topGenres: [
      AdminBreakdownModel(name: 'Action', count: 520),
      AdminBreakdownModel(name: 'Fantasy', count: 410),
    ],
    zeroResultSearches: [
      ZeroResultQueryModel(
        query: 'Sakamoto Days',
        hits: 9,
        lastSearchedAt: '2026-11-30T10:00:00Z',
      ),
    ],
  );

  Widget buildDashboard() {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(superAdmin),
        adminAnalyticsProvider.overrideWith((ref) async => overview),
        adminBehaviorAnalyticsProvider.overrideWith(
          (ref) async => const BehaviorAnalyticsSummaryModel(),
        ),
        creatorOpportunitiesProvider.overrideWith(
          (ref) async => const CreatorOpportunitiesResponseModel(),
        ),
      ],
      child: const MaterialApp(
        home: AdminDashboardScreen(),
      ),
    );
  }

  testWidgets('AdminDashboardScreen renders web-parity shell, 6 KPIs, charts, and Command Palette on desktop',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildDashboard());
    await tester.pumpAndSettle();

    // Brand & Command Header
    expect(find.text('AniTrack'), findsOneWidget);
    expect(find.text('ENTERPRISE ADMIN'), findsOneWidget);
    expect(find.text('Control Plane'), findsOneWidget);
    expect(find.text('Quick Command...'), findsOneWidget);

    // 6-card KPI Bento Grid
    expect(find.text('Total Anime'), findsOneWidget);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(find.text('Community Engagement'), findsOneWidget);
    expect(find.text('Artwork Health'), findsOneWidget);
    expect(find.text('Catalog Completeness'), findsOneWidget);
    expect(find.text('Cache Efficiency'), findsOneWidget);

    // Charts & Insights
    expect(find.text('14-Day Community Activity'), findsOneWidget);
    expect(find.text('Catalog Format Mix'), findsOneWidget);
    expect(find.text('Zero-Result Search Insights'), findsOneWidget);
    expect(find.text('Top Catalog Genres'), findsOneWidget);

    // Open Command Palette and filter
    await tester.tap(find.text('Quick Command...'));
    await tester.pumpAndSettle();
    expect(find.text('NAVIGATION'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Sync');
    await tester.pumpAndSettle();
    expect(find.text('QUICK ACTIONS'), findsOneWidget);
    expect(find.text('Run Full Catalog Sync'), findsOneWidget);
  });

  testWidgets('AdminDashboardScreen adapts cleanly to mobile (400px) and tablet (800px) without overflow',
      (tester) async {
    for (final size in const [Size(400, 800), Size(800, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(buildDashboard());
      await tester.pumpAndSettle();

      // Mobile/tablet shows drawer menu button instead of persistent sidebar
      expect(find.byTooltip('Open Navigation'), findsOneWidget);
      expect(find.text('Executive Overview & BI Telemetry'), findsOneWidget);
    }
    tester.view.resetPhysicalSize();
  });
}
