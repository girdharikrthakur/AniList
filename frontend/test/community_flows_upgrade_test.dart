import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/anime_detail/screens/anime_compare_screen.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/features/community/models/tournament_model.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/providers/tier_list_provider.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';
import 'package:anitrack/features/community/screens/seasonal_tournaments_screen.dart';
import 'package:anitrack/features/community/screens/tier_list_studio_screen.dart';
import 'package:anitrack/features/community/screens/watch_party_screen.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/discover/screens/discover_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class _StubAdapter implements HttpClientAdapter {
  final Map<String, dynamic> Function(RequestOptions options) resolver;

  _StubAdapter(this.resolver);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final payload = resolver(options);
    final bytes = utf8.encode(jsonEncode(payload));
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempHiveDir;

  setUpAll(() async {
    tempHiveDir = await Directory.systemTemp.createTemp('anitrack_flows_test_');
    Hive.init(tempHiveDir.path);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
    await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (tempHiveDir.existsSync()) {
        tempHiveDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  const sampleTrending = [
    AnimeModel(
      id: 101,
      anilistId: 101,
      titleRomaji: 'Frieren',
      titleEnglish: 'Frieren',
      format: 'TV',
      avgScore: 9.1,
      popularity: 250000,
    ),
    AnimeModel(
      id: 102,
      anilistId: 102,
      titleRomaji: 'Vinland Saga',
      titleEnglish: 'Vinland Saga',
      format: 'TV',
      avgScore: 8.8,
      popularity: 180000,
    ),
  ];

  const sampleBundle = DiscoverBundleData(
    featured: [],
    trending: sampleTrending,
    seasonal: [],
    action: [],
    romance: [],
    sliceOfLife: [],
    psychological: [],
    sciFi: [],
    topRated: [],
  );

  Dio createStubDio() {
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
    dio.httpClientAdapter = _StubAdapter((options) {
      if (options.path.contains('/anime/compare')) {
        return {
          'anime1': {
            'id': 101,
            'title': 'Frieren',
            'score': 9.1,
            'popularity': 250000,
            'episodes': 28,
            'duration': 24,
            'total_hours': 11.2,
            'format': 'TV',
            'studios': ['Madhouse'],
            'genres': ['Fantasy'],
          },
          'anime2': {
            'id': 102,
            'title': 'Vinland Saga',
            'score': 8.8,
            'popularity': 180000,
            'episodes': 24,
            'duration': 24,
            'total_hours': 9.6,
            'format': 'TV',
            'studios': ['Wit Studio'],
            'genres': ['Action'],
          },
          'score_winner_id': 101,
          'popularity_winner_id': 101,
          'episodes_winner_id': 101,
          'verdict': 'Frieren leads on both score and popularity.',
        };
      }
      if (options.path.contains('/community/watch-party/rooms/room_1')) {
        return {
          'id': 'room_1',
          'anime_id': 101,
          'anime_title': 'Frieren',
          'episode_number': 1,
          'room_title': 'Frieren Premiere Watchalong',
          'host_handle': 'host_user',
          'member_count': 4,
          'is_playing': false,
          'current_timestamp_seconds': 42,
          'created_at': '2026-12-01T12:00:00Z',
          'messages': [],
        };
      }
      return {};
    });
    return dio;
  }

  Widget wrapWithApp(Widget child, {List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(createStubDio()),
        discoverBundleProvider.overrideWith((ref) async => sampleBundle),
        ...overrides,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  testWidgets(
      'TierListStudioScreen starts empty and loads saved tier list from sheet',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final savedLists = [
      CommunityTierListModel(
        id: 'tl_saved_1',
        title: 'My Winter Favorites',
        userHandle: 'tester',
        visibility: 'private',
        createdAt: DateTime(2026, 12, 1),
        rows: [
          CommunityTierRowData(
            tier: 'S',
            animeIds: const [101],
            animes: [sampleTrending.first],
          ),
        ],
      ),
    ];

    await tester.pumpWidget(
      wrapWithApp(
        const TierListStudioScreen(),
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          currentUserProvider.overrideWithValue(
            const UserModel(id: 7, email: 't@test.local', username: 'tester', role: 'user'),
          ),
          myTierListsProvider.overrideWith((ref) async => savedLists),
          communityTierListsProvider.overrideWith((ref) async => savedLists),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Starts completely empty instead of dumping 15 anime automatically
    expect(find.text('Unranked Tray (0) · Ranked (0)'), findsOneWidget);
    expect(find.text('Your Tier List Board is Empty'), findsOneWidget);
    expect(find.text('Load Suggestions'), findsOneWidget);
    expect(find.text('Add Anime'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    // Optional suggestions still work on demand
    await tester.tap(find.text('Load Suggestions'));
    await tester.pumpAndSettle();
    expect(find.text('Unranked Tray (2) · Ranked (0)'), findsOneWidget);

    // Let transient toast dismiss before tapping top AppBar action
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // Open Saved & Community Tier Lists sheet, view saved list, inspect export options, then load
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('My Winter Favorites'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('saved_tier_view_tl_saved_1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('viewer_export_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('viewer_load_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('viewer_export_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tier_export_png_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('tier_export_json_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('tier_export_text_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tier_export_text_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('viewer_load_btn')));
    await tester.pumpAndSettle();
    expect(find.text('My Winter Favorites'), findsWidgets);
    expect(find.text('Unranked Tray (1) · Ranked (1)'), findsOneWidget);
  });

  testWidgets(
      'TierListStudioScreen supports drag-and-drop from tray to tiers, between tiers, and back to tray',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      wrapWithApp(
        const TierListStudioScreen(),
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          currentUserProvider.overrideWithValue(
            const UserModel(id: 7, email: 't@test.local', username: 'tester', role: 'user'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Load suggestions (id 101 and id 102) into the unranked tray
    await tester.tap(find.text('Load Suggestions'));
    await tester.pumpAndSettle();
    expect(find.text('Unranked Tray (2) · Ranked (0)'), findsOneWidget);

    Future<void> dragTileTo(Finder source, Finder target) async {
      final start = tester.getCenter(source);
      final end = tester.getCenter(target);
      final gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveTo(Offset.lerp(start, end, 0.5)!);
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveTo(end);
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    // Drag unranked cover 101 into Tier S
    await dragTileTo(
      find.byKey(const ValueKey('unranked_tile_101')),
      find.byKey(const ValueKey('tier_drop_S')),
    );
    expect(find.byKey(const ValueKey('tier_tile_S_101')), findsOneWidget);
    expect(find.byKey(const ValueKey('unranked_tile_101')), findsNothing);
    expect(find.text('Unranked Tray (1) · Ranked (1)'), findsOneWidget);

    // Drag unranked cover 102 into Tier S
    await dragTileTo(
      find.byKey(const ValueKey('unranked_tile_102')),
      find.byKey(const ValueKey('tier_drop_S')),
    );
    expect(find.byKey(const ValueKey('tier_tile_S_102')), findsOneWidget);
    expect(find.text('Unranked Tray (0) · Ranked (2)'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('tier_tile_S_101'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('tier_tile_S_102'))).dx),
    );

    // Reorder within Tier S: drag 102 onto the left edge of 101
    final targetLeftEdge =
        tester.getTopLeft(find.byKey(const ValueKey('tier_tile_S_101'))) +
            const Offset(4, 30);
    final reorderStart =
        tester.getCenter(find.byKey(const ValueKey('tier_tile_S_102')));
    final reorderGesture = await tester.startGesture(reorderStart);
    await tester.pump(const Duration(milliseconds: 40));
    await reorderGesture.moveTo(targetLeftEdge);
    await tester.pump(const Duration(milliseconds: 40));
    await reorderGesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('tier_tile_S_102'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('tier_tile_S_101'))).dx),
    );

    // Drag cover 101 from Tier S down to Tier A
    await dragTileTo(
      find.byKey(const ValueKey('tier_tile_S_101')),
      find.byKey(const ValueKey('tier_drop_A')),
    );
    expect(find.byKey(const ValueKey('tier_tile_S_101')), findsNothing);
    expect(find.byKey(const ValueKey('tier_tile_A_101')), findsOneWidget);
    expect(find.text('Unranked Tray (0) · Ranked (2)'), findsOneWidget);

    // Drag cover 101 from Tier A back to Unranked Tray
    await dragTileTo(
      find.byKey(const ValueKey('tier_tile_A_101')),
      find.byKey(const ValueKey('unranked_tray_drop_target')),
    );
    expect(find.byKey(const ValueKey('tier_tile_A_101')), findsNothing);
    expect(find.byKey(const ValueKey('unranked_tile_101')), findsOneWidget);
    expect(find.text('Unranked Tray (1) · Ranked (1)'), findsOneWidget);
  });

  testWidgets(
      'TierListStudioScreen defaults unranked cards to half-size S with 3 size options and scrolls only tray',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final manyTrending = List.generate(
      36,
      (i) => AnimeModel(
        id: 200 + i,
        anilistId: 200 + i,
        titleRomaji: 'Anime Candidate $i',
        titleEnglish: 'Anime Candidate $i',
        format: 'TV',
        avgScore: 8.2,
        popularity: 100000 - i * 100,
      ),
    );
    final richBundle = DiscoverBundleData(
      featured: const [],
      trending: manyTrending,
      seasonal: const [],
      action: const [],
      romance: const [],
      sliceOfLife: const [],
      psychological: const [],
      sciFi: const [],
      topRated: const [],
    );

    await tester.pumpWidget(
      wrapWithApp(
        const TierListStudioScreen(),
        overrides: [
          discoverBundleProvider.overrideWith((ref) async => richBundle),
          isAuthenticatedProvider.overrideWithValue(true),
          currentUserProvider.overrideWithValue(
            const UserModel(id: 7, email: 't@test.local', username: 'tester', role: 'user'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Load Suggestions'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('tray_card_size_selector')), findsOneWidget);
    expect(find.byKey(const ValueKey('tray_size_small')), findsOneWidget);
    expect(find.byKey(const ValueKey('tray_size_medium')), findsOneWidget);
    expect(find.byKey(const ValueKey('tray_size_large')), findsOneWidget);

    final firstTile = find.byKey(const ValueKey('unranked_tile_200'));
    final smallWidth = tester.getSize(firstTile).width;

    await tester.tap(find.byKey(const ValueKey('tray_size_medium')));
    await tester.pumpAndSettle();
    final mediumWidth = tester.getSize(firstTile).width;

    await tester.tap(find.byKey(const ValueKey('tray_size_large')));
    await tester.pumpAndSettle();
    final largeWidth = tester.getSize(firstTile).width;

    expect(smallWidth, lessThan(mediumWidth));
    expect(mediumWidth, lessThan(largeWidth));
    expect(smallWidth, lessThanOrEqualTo(largeWidth * 0.55));

    // Scrolling inside the unranked tray moves cards without scrolling Tier S–D board
    final tierS = find.byKey(const ValueKey('tier_drop_S'));
    final tierSBeforeDy = tester.getTopLeft(tierS).dy;
    final tileBeforeDy = tester.getTopLeft(firstTile).dy;

    final trayCenter = tester.getCenter(find.byKey(const ValueKey('unranked_tray_drop_target')));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(trayCenter));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 240)));
    await tester.pumpAndSettle();

    final tierSAfterDy = tester.getTopLeft(tierS).dy;
    final tileAfterDy = tester.getTopLeft(firstTile).dy;

    expect(tierSAfterDy, equals(tierSBeforeDy));
    expect(tileAfterDy, lessThan(tileBeforeDy));
  });

  testWidgets(
      'TierListStudioScreen opens saved list and viewer as desktop Dialogs and loads without popping shell navigator',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final savedLists = [
      CommunityTierListModel(
        id: 'tl_saved_shell',
        title: 'Shell Safe Tier List',
        userHandle: 'tester',
        visibility: 'private',
        createdAt: DateTime(2026, 12, 1),
        rows: [
          const CommunityTierRowData(
            tier: 'S',
            animeIds: [1],
            animes: [
              AnimeModel(id: 1, titleRomaji: 'Frieren', format: 'TV', avgScore: 92),
            ],
          ),
        ],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          currentUserProvider.overrideWithValue(
            const UserModel(
              id: 1,
              email: 'tester@example.com',
              username: 'tester',
              role: 'member',
              isActive: true,
              isVerified: true,
            ),
          ),
          myTierListsProvider.overrideWith((ref) async => savedLists),
          communityTierListsProvider.overrideWith((ref) async => savedLists),
          discoverBundleProvider.overrideWith(
            (ref) async => DiscoverBundleData(
              featured: const [],
              trending: const [
                AnimeModel(id: 1, titleRomaji: 'Frieren'),
                AnimeModel(id: 2, titleRomaji: 'Dandadan'),
              ],
              seasonal: const [],
              action: const [],
              romance: const [],
              sliceOfLife: const [],
              psychological: const [],
              sciFi: const [],
              topRated: const [],
            ),
          ),
        ],
        child: MaterialApp(
          home: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => const TierListStudioScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open Saved & Community Tier Lists on desktop -> opens inside Dialog
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Shell Safe Tier List'), findsOneWidget);

    // 2. Tap direct Load -> closes only the Dialog, keeps shell & TierListStudioScreen alive
    await tester.tap(find.byKey(const ValueKey('saved_tier_load_tl_saved_shell')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(TierListStudioScreen), findsOneWidget);
    expect(find.text('Shell Safe Tier List'), findsWidgets);

    // 3. Wait for confirmation toast to dismiss, re-open Saved -> open Viewer Dialog -> Load into Editor
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('saved_tier_view_tl_saved_shell')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('viewer_load_btn')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(TierListStudioScreen), findsOneWidget);
  });

  testWidgets(
      'AnimeCompareScreen opens Start Setup window first and launches comparison',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(wrapWithApp(const AnimeCompareScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Start Comparison'), findsOneWidget);
    expect(find.text('Quick Trending Matchups'), findsOneWidget);
    expect(find.text('Frieren  vs  Vinland Saga'), findsOneWidget);

    // Tapping quick matchup enters comparison matrix and exposes New Matchup button
    await tester.tap(find.text('Frieren  vs  Vinland Saga'));
    await tester.pumpAndSettle();

    expect(find.text('AniTrack Comparison Verdict'), findsOneWidget);
    expect(find.text('Frieren leads on both score and popularity.'), findsOneWidget);
    expect(find.text('New Matchup'), findsOneWidget);
  });

  testWidgets(
      'WatchPartyScreen opens Lobby when initialRoomId is null and allows joining a room',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final rooms = [
      WatchPartyRoomModel(
        id: 'room_1',
        animeId: 101,
        animeTitle: 'Frieren',
        episodeNumber: 1,
        roomTitle: 'Frieren Premiere Watchalong',
        hostHandle: 'host_user',
        memberCount: 4,
        isPlaying: false,
        currentTimestampSeconds: 42,
        createdAt: DateTime(2026, 12, 1),
      ),
    ];

    await tester.pumpWidget(
      wrapWithApp(
        const WatchPartyScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(
            const UserModel(id: 9, email: 'h@test.local', username: 'host_user', role: 'user'),
          ),
          watchPartyRoomsProvider.overrideWith((ref) async => rooms),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Lobby shown instead of auto-joining first room
    expect(find.text('Frieren Premiere Watchalong'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
    expect(find.byTooltip('End Room'), findsOneWidget);

    // Tapping Join enters the room and reveals the Lobby back button
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    expect(find.text('Lobby'), findsOneWidget);
    expect(find.text('SYNCED LIVE COMPANION'), findsOneWidget);
  });

  testWidgets(
      'SeasonalTournamentsScreen shows Empty screen when none exist and omits client creation controls',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const emptyTournament = SeasonalTournamentModel(
      id: 'none',
      title: 'No Active Tournament',
      season: 'WINTER',
      year: 2026,
      status: 'empty',
      totalVotes: 0,
      matchups: [],
    );

    await tester.pumpWidget(
      wrapWithApp(
        const SeasonalTournamentsScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(
            const UserModel(id: 5, email: 'u@test.local', username: 'host_user', role: 'user'),
          ),
          communityTournamentsProvider.overrideWith((ref) async => const []),
          seasonalTournamentProvider.overrideWith((ref) async => emptyTournament),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No Tournaments Yet'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
    expect(find.text('New Tournament'), findsNothing);
    expect(find.text('Start Tournament'), findsNothing);
  });

  testWidgets(
      'SeasonalTournamentsScreen hides LEADER on 0-0 tie and omits host management controls',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const activeBracket = SeasonalTournamentModel(
      id: 'tournament_abc12345',
      title: 'My Custom Bracket',
      season: 'SPRING',
      year: 2026,
      status: 'active',
      totalVotes: 0,
      hostHandle: 'host_user',
      matchups: [
        TournamentMatchupModel(
          id: 'championship',
          roundName: 'Championship Match',
          competitor1: TournamentCompetitorModel(
            animeId: 101,
            title: 'Frieren',
            seed: 1,
            votes: 0,
          ),
          competitor2: TournamentCompetitorModel(
            animeId: 102,
            title: 'Vinland Saga',
            seed: 2,
            votes: 0,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      wrapWithApp(
        const SeasonalTournamentsScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(
            const UserModel(id: 5, email: 'u@test.local', username: 'host_user', role: 'user'),
          ),
          communityTournamentsProvider.overrideWith((ref) async => const [activeBracket]),
          seasonalTournamentProvider.overrideWith((ref) async => activeBracket),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Custom Bracket'), findsOneWidget);
    expect(find.text('Hosted by @host_user'), findsOneWidget);
    expect(find.text('LEADER'), findsNothing);
    expect(find.text('New Tournament'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Complete'), findsNothing);
    expect(find.text('Reset Votes'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Vote'), findsNWidgets(2));
  });

  testWidgets(
      'DiscoverScreen shows Tournaments chip only when at least one tournament exists',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const activeBracket = SeasonalTournamentModel(
      id: 'tournament_discover_1',
      title: 'Spring Anime Bracket',
      season: 'SPRING',
      year: 2026,
      status: 'active',
      totalVotes: 3,
      matchups: [
        TournamentMatchupModel(
          id: 'championship',
          roundName: 'Championship Match',
          competitor1: TournamentCompetitorModel(
            animeId: 101,
            title: 'Frieren',
            seed: 1,
            votes: 2,
          ),
          competitor2: TournamentCompetitorModel(
            animeId: 102,
            title: 'Vinland Saga',
            seed: 2,
            votes: 1,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      wrapWithApp(
        const DiscoverScreen(),
        overrides: [
          communityTournamentsProvider.overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tournaments'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      wrapWithApp(
        const DiscoverScreen(),
        overrides: [
          communityTournamentsProvider.overrideWith((ref) async => const [activeBracket]),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tournaments'), findsOneWidget);
  });

  testWidgets(
      'SeasonalTournamentsScreen aligns Vote buttons, percentages, and wide-grid cards evenly',
      (tester) async {
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const activeBracket = SeasonalTournamentModel(
      id: 'tournament_align_test',
      title: '2026 Winter Community Anime Championship',
      season: 'WINTER',
      year: 2026,
      status: 'active',
      totalVotes: 0,
      matchups: [
        TournamentMatchupModel(
          id: 'qf_1',
          roundName: 'Quarterfinals',
          competitor1: TournamentCompetitorModel(
            animeId: 101,
            title: 'Overgeared',
            seed: 1,
            votes: 0,
          ),
          competitor2: TournamentCompetitorModel(
            animeId: 102,
            title: "As a Reincarnated Aristocrat, I'll Use My Appraisal Skill to Rise in the World",
            seed: 2,
            votes: 0,
          ),
        ),
        TournamentMatchupModel(
          id: 'qf_2',
          roundName: 'Quarterfinals',
          competitor1: TournamentCompetitorModel(
            animeId: 103,
            title: 'ONE PIECE',
            seed: 3,
            votes: 0,
          ),
          competitor2: TournamentCompetitorModel(
            animeId: 104,
            title: 'The Apothecary Diaries Season 3',
            seed: 4,
            votes: 0,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      wrapWithApp(
        const SeasonalTournamentsScreen(),
        overrides: [
          communityTournamentsProvider.overrideWith((ref) async => const [activeBracket]),
          seasonalTournamentProvider.overrideWith((ref) async => activeBracket),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ErrorWidget), findsNothing);

    final voteButtons = find.text('Vote');
    expect(voteButtons, findsNWidgets(4));

    final b1 = tester.getRect(voteButtons.at(0));
    final b2 = tester.getRect(voteButtons.at(1));
    expect(b1.top, equals(b2.top));
    expect(b1.height, equals(b2.height));

    final pctTexts = find.text('50.0% (0)');
    expect(pctTexts, findsNWidgets(4));
    expect(tester.getTopLeft(pctTexts.at(0)).dy, equals(tester.getTopLeft(pctTexts.at(1)).dy));

    // Also verify 2-column desktop row equalizes matchup card heights
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    expect(find.byType(ErrorWidget), findsNothing);
    final card1Rect = tester.getRect(find.text('Overgeared'));
    final card2Rect = tester.getRect(find.text('ONE PIECE'));
    expect(card1Rect.top, equals(card2Rect.top));
  });
}
