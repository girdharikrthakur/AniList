import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/admin_dashboard_screen.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';

void main() {
  testWidgets('PostEditorScreen supports inline formatting chips, duplicate block, and word counter',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PostEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify reading stats badge & inline toolbar chips
    expect(find.textContaining('words · ~'), findsOneWidget);
    expect(find.text('Bold'), findsOneWidget);
    expect(find.text('Italic'), findsOneWidget);
    expect(find.text('Spoiler'), findsOneWidget);
    expect(find.text('Link'), findsOneWidget);

    // Tap Bold chip to insert markdown template into active block
    await tester.ensureVisible(find.text('Bold'));
    await tester.tap(find.text('Bold'));
    await tester.pump();
    expect(find.textContaining('**bold text**'), findsOneWidget);

    // Duplicate the block and confirm 2 PARAGRAPH badges exist
    await tester.ensureVisible(find.byTooltip('Duplicate Block').first);
    await tester.tap(find.byTooltip('Duplicate Block').first);
    await tester.pump();
    expect(find.text('PARAGRAPH'), findsNWidgets(2));
  });

  testWidgets('AdminDashboardScreen Users tab shows Create User, Permissions, and bulk selection',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const catalog = AdminPermissionsCatalogModel(
      permissions: [
        AdminPermissionMetaModel(
          key: 'catalog:write',
          label: 'Catalog Management',
          description: 'Manage catalog titles',
        ),
        AdminPermissionMetaModel(
          key: 'posts:moderate',
          label: 'Content Moderation',
          description: 'Moderate posts and ratings',
        ),
      ],
      roleDefaults: {
        'user': [],
        'moderator': ['posts:moderate'],
      },
    );

    const users = [
      AdminUserItemModel(
        id: 10,
        email: 'editor@anitrack.local',
        username: 'editor_user',
        role: 'user',
        isActive: true,
        permissions: ['catalog:write'],
        hasCustomPermissions: true,
        watchlistCount: 3,
        ratingsCount: 1,
      ),
    ];

    const overview = AdminAnalyticsOverviewModel(
      stats: AdminDashboardModel(
        totalAnime: 100,
        customAnime: 5,
        totalUsers: 25,
        lastSyncStatus: 'SUCCESS',
        apiHealth: {'anilist': 'ONLINE', 'jikan': 'ONLINE'},
      ),
      formatBreakdown: [],
      topGenres: [],
      zeroResultSearches: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(
            const UserModel(
              id: 1,
              email: 'super@anitrack.local',
              username: 'super_admin',
              role: 'super_admin',
            ),
          ),
          adminAnalyticsProvider.overrideWith((ref) async => overview),
          adminBehaviorAnalyticsProvider.overrideWith(
            (ref) async => const BehaviorAnalyticsSummaryModel(),
          ),
          creatorOpportunitiesProvider.overrideWith(
            (ref) async => const CreatorOpportunitiesResponseModel(),
          ),
          adminPermissionsCatalogProvider.overrideWith((ref) async => catalog),
          adminUsersProvider.overrideWith((ref, _) async => users),
          adminRatingsProvider.overrideWith((ref, _) async => const []),
        ],
        child: const MaterialApp(
          home: AdminDashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to Users tab in NavigationRail
    await tester.tap(find.text('Users').first);
    await tester.pumpAndSettle();

    expect(find.text('Create User'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.textContaining('1 perms (custom)'), findsOneWidget);

    // Selecting row checkbox surfaces bulk action bar
    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(find.text('1 user(s) selected'), findsOneWidget);
    expect(find.text('Bulk Delete (1)'), findsOneWidget);

    // Open Create User modal
    await tester.tap(find.text('Create User'));
    await tester.pumpAndSettle();
    expect(find.text('Create User & Permissions'), findsOneWidget);
    expect(find.text('Catalog Management'), findsOneWidget);
  });
}
