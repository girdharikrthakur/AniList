import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/admin_dashboard_screen.dart';
import 'package:anitrack/features/admin/widgets/creator_studio_card_exporter.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class _StubAuthNotifier extends AuthStateNotifier {
  _StubAuthNotifier(AuthState initial, Ref ref)
      : super(
          ref.read(dioProvider),
          ref.read(tokenStorageProvider),
          ref.read(dataCacheServiceProvider),
        ) {
    state = initial;
  }

  @override
  Future<void> checkAuthStatus() async {}
}

void main() {
  testWidgets(
      'Client social PostEditorScreen shows X/Twitter composer without Rich Text Studio options on desktop and mobile',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const regularUser = UserModel(
      id: 10,
      email: 'member@test.local',
      username: 'anime_fan',
      role: 'user',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(
            (ref) => _StubAuthNotifier(
              const Authenticated(user: regularUser, accessToken: 'tok'),
              ref,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const PostEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('Create Post'), findsOneWidget);
    expect(find.text('LIVE POST PREVIEW'), findsOneWidget);
    expect(find.text('Social Card'), findsOneWidget);
    expect(find.text("What's happening in anime?"), findsOneWidget);

    // Rich text editorial block tools must NOT appear for client social users
    expect(find.text('Rich Post Studio'), findsNothing);
    expect(find.text('PARAGRAPH'), findsNothing);
    expect(find.text('+ Heading'), findsNothing);
    expect(find.text('+ Scorecard'), findsNothing);

    // Typing updates live Twitter/X preview and word count
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == "What's happening in anime?",
      ),
      'Frieren episode 28 direction was pure cinema!',
    );
    await tester.pump();
    expect(find.text('Frieren episode 28 direction was pure cinema!'), findsNWidgets(2));
    expect(find.text('7 words'), findsOneWidget);

    // Mobile responsive viewport (375x812) renders with Live Preview toggle and zero overflow
    tester.view.physicalSize = const Size(375, 812);
    await tester.pumpAndSettle();
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.byTooltip('Live Preview'), findsOneWidget);
    await tester.tap(find.byTooltip('Live Preview'));
    await tester.pumpAndSettle();
    expect(find.text('LIVE POST PREVIEW'), findsOneWidget);
  });

  testWidgets(
      'Staff with posts:publish permission opening editorial news retains inline formatting & block tools',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const staffUser = UserModel(
      id: 2,
      email: 'editor@test.local',
      username: 'staff_editor',
      role: 'analyst',
      permissions: ['posts:publish'],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(
            (ref) => _StubAuthNotifier(
              const Authenticated(user: staffUser, accessToken: 'tok'),
              ref,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const PostEditorScreen(initialPostType: 'news'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify reading stats badge & inline toolbar chips for authorized staff editorial mode
    expect(find.text('Editorial Post Studio'), findsOneWidget);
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

    // Switch to Users & Permissions tab in Sidebar
    await tester.tap(find.text('Users & Permissions').first);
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

  testWidgets(
      'CreatorStudioCardExporter renders grid-aligned controls with all presets visible',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const sampleAnime = AnimeModel(
      id: 1,
      titleRomaji: "So What's Wrong with Getting Reborn as a Goblin?",
      format: 'ONA',
      season: 'FALL',
      seasonYear: 2026,
      avgScore: 64,
    );

    const emptyBundle = DiscoverBundleData(
      featured: [],
      trending: [sampleAnime],
      seasonal: [],
      action: [],
      romance: [],
      sliceOfLife: [],
      psychological: [],
      sciFi: [],
      topRated: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          discoverBundleProvider.overrideWith((ref) async => emptyBundle),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 840),
              child: const CreatorStudioCardExporter(initialAnime: sampleAnime),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('Creator Studio: Social Card Exporter'), findsOneWidget);
    expect(find.text('Export High-Res PNG'), findsOneWidget);

    // All 3 aspect ratio tiles on the same row
    final yt = tester.getRect(find.text('16:9 YT / X'));
    final sq = tester.getRect(find.text('1:1 Square'));
    final reel = tester.getRect(find.text('9:16 Reel'));
    expect(yt.top, equals(sq.top));
    expect(sq.top, equals(reel.top));

    // 2x2 visual aesthetic grid
    final cyber = tester.getRect(find.text('Cyberpunk Neon'));
    final gold = tester.getRect(find.text('Golden Prestige'));
    final frosted = tester.getRect(find.text('Frosted Glass'));
    final crimson = tester.getRect(find.text('Crimson Shonen'));
    expect(cyber.top, equals(gold.top));
    expect(frosted.top, equals(crimson.top));

    // All 5 headline presets are rendered in-bounds (not clipped in horizontal scroll)
    expect(find.text('Peak Fiction of the Season'), findsWidgets);
    expect(find.text('Anime of the Year Material'), findsOneWidget);
    expect(find.text('Absolute Masterpiece Cinema'), findsOneWidget);
    expect(find.text('An Underrated Hidden Gem'), findsOneWidget);
    expect(find.text('Unreal Sakuga & Animation'), findsOneWidget);

    // Verify Badge Stamp rows align evenly
    expect(
      tester.getRect(find.text('Masterpiece')).top,
      equals(tester.getRect(find.text('Top 1% Ranked')).top),
    );
    expect(
      tester.getRect(find.text('Must Watch')).top,
      equals(tester.getRect(find.text('S-Tier Classic')).top),
    );
  });
}
