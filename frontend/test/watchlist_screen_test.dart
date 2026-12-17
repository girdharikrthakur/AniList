import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/watchlist/screens/watchlist_screen.dart';
import 'package:anitrack/features/watchlist/widgets/watchlist_entry_editor_sheet.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class _TestWatchlistNotifier extends WatchlistNotifier {
  _TestWatchlistNotifier(WatchlistSummaryModel summary, Ref ref)
      : super(Dio(), DataCacheService(), ref) {
    state = WatchlistLoaded(summary);
  }

  @override
  Future<void> fetchWatchlist({String? statusFilter, bool force = false}) async {}
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('wl_test_hive_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('WatchlistScreen buckets ALL/Paused, shows personal rating, caps +1, and sorts',
      (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final summary = WatchlistSummaryModel(
      total: 2,
      byStatus: const {'WATCHING': 1, 'PAUSED': 1},
      meanScore: 9.0,
      episodesWatched: 14,
      items: [
        const WatchlistEntryModel(
          id: 1,
          userId: 1,
          animeId: 101,
          status: 'WATCHING',
          progress: 2,
          score: null,
          anime: AnimeModel(
            id: 101,
            titleRomaji: 'One Piece',
            titleEnglish: 'ONE PIECE',
            avgScore: 8.7,
            format: 'TV',
            seasonYear: 1999,
            genres: ['Action'],
          ),
        ),
        const WatchlistEntryModel(
          id: 2,
          userId: 1,
          animeId: 102,
          status: 'ON_HOLD',
          progress: 12,
          score: 9.0,
          anime: AnimeModel(
            id: 102,
            titleRomaji: 'Frieren',
            titleEnglish: 'Frieren',
            episodes: 12,
            avgScore: 9.3,
            format: 'TV',
            seasonYear: 2023,
            genres: ['Adventure'],
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          watchlistProvider.overrideWith((ref) => _TestWatchlistNotifier(summary, ref)),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WatchlistScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Stats bar displays personal mean rating (9.0, not diluted by unrated One Piece's 8.7 community score)
    expect(find.text('2'), findsWidgets);
    expect(find.text('14'), findsOneWidget);
    expect(find.text('9.0'), findsWidgets);

    // ALL tab is visible and shows both titles + status pill
    expect(find.text('All'), findsOneWidget);
    expect(find.text('ONE PIECE'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);

    // Cap check: Frieren is 12 / 12 so check icon appears instead of enabled +1
    expect(find.text('12 / 12'), findsOneWidget);

    // Switch to Paused tab -> legacy ON_HOLD normalizes into PAUSED tab
    final pausedTab = find.byKey(const Key('watchlist_status_btn_PAUSED'));
    await tester.ensureVisible(pausedTab);
    await tester.pumpAndSettle();
    await tester.tap(pausedTab);
    await tester.pumpAndSettle();
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('ONE PIECE'), findsNothing);

    // Switch back to All, toggle Grid View, and open Sort dialog
    final allTab = find.byKey(const Key('watchlist_status_btn_ALL'));
    await tester.ensureVisible(allTab);
    await tester.pumpAndSettle();
    await tester.tap(allTab);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('watchlist_view_grid')));
    await tester.pumpAndSettle();
    expect(find.text('12/12 ep'), findsOneWidget);

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, greaterThanOrEqualTo(3));

    await tester.tap(find.byKey(const Key('watchlist_view_list')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sort: Default Order'));
    await tester.pumpAndSettle();
    expect(find.text('Sort Watchlist'), findsOneWidget);
    await tester.tap(find.text('Title (A-Z)'));
    await tester.pumpAndSettle();
    expect(find.text('Sort: Title (A-Z)'), findsOneWidget);
  });

  testWidgets('WatchlistScreen grid fits 3 cards horizontally on narrow 390px mobile viewport',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final summary = WatchlistSummaryModel(
      total: 3,
      byStatus: const {'WATCHING': 3},
      meanScore: 8.5,
      episodesWatched: 9,
      items: [
        for (int i = 1; i <= 3; i++)
          WatchlistEntryModel(
            id: i,
            userId: 1,
            animeId: 200 + i,
            status: 'WATCHING',
            progress: i,
            score: 8.5,
            anime: AnimeModel(
              id: 200 + i,
              titleRomaji: 'Anime Title $i',
              titleEnglish: 'Anime Title $i',
              episodes: 12,
              avgScore: 8.5,
              format: 'TV',
              seasonYear: 2024,
              genres: const ['Adventure'],
            ),
          ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          watchlistProvider.overrideWith((ref) => _TestWatchlistNotifier(summary, ref)),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WatchlistScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('watchlist_view_grid')));
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);

    final card1Top = tester.getTopLeft(find.text('Anime Title 1')).dy;
    final card2Top = tester.getTopLeft(find.text('Anime Title 2')).dy;
    final card3Top = tester.getTopLeft(find.text('Anime Title 3')).dy;
    expect(card1Top, equals(card2Top));
    expect(card2Top, equals(card3Top));
  });

  testWidgets('WatchlistEntryEditorSheet uses smooth slider capped at available episodes',
      (tester) async {
    const entry = WatchlistEntryModel(
      id: 10,
      userId: 1,
      animeId: 301,
      status: 'WATCHING',
      progress: 3,
      anime: AnimeModel(
        id: 301,
        titleRomaji: 'Seasonal Airing Anime',
        titleEnglish: 'Seasonal Airing Anime',
        status: 'RELEASING',
        episodes: 24,
        availableEpisodes: 7,
      ),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: WatchlistEntryEditorSheet(entry: entry),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 / 7 avail (24 total)'), findsOneWidget);
    final slider = tester.widget<Slider>(
      find.byKey(const Key('watchlist_entry_progress_slider')),
    );
    expect(slider.max, equals(7.0));
    expect(slider.divisions, isNull);
    expect(slider.value, equals(3.0));
  });

  testWidgets('AppearanceSettingsSection provides smooth font scale slider and updates provider',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppearanceSettingsSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sliderFinder = find.byKey(const Key('appearance_font_scale_slider'));
    expect(sliderFinder, findsOneWidget);
    final slider = tester.widget<Slider>(sliderFinder);
    expect(slider.divisions, isNull);
    expect(slider.min, equals(0.85));
    expect(slider.max, equals(1.35));

    await tester.ensureVisible(sliderFinder);
    await tester.drag(sliderFinder, const Offset(80, 0));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(tester.element(sliderFinder));
    expect(container.read(fontScaleProvider), greaterThan(1.0));
  });

  testWidgets('WatchlistScreen uses ~40% smaller compact cards on desktop Grid View',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final summary = WatchlistSummaryModel(
      total: 3,
      byStatus: const {'WATCHING': 3},
      meanScore: 8.5,
      episodesWatched: 9,
      items: [
        for (int i = 1; i <= 3; i++)
          WatchlistEntryModel(
            id: i,
            userId: 1,
            animeId: 400 + i,
            status: 'WATCHING',
            progress: i,
            score: 8.5,
            anime: AnimeModel(
              id: 400 + i,
              titleRomaji: 'Desktop Grid $i',
              titleEnglish: 'Desktop Grid $i',
              episodes: 12,
              avgScore: 8.5,
              format: 'TV',
              seasonYear: 2024,
              genres: const ['Action'],
            ),
          ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isAuthenticatedProvider.overrideWithValue(true),
          watchlistProvider.overrideWith((ref) => _TestWatchlistNotifier(summary, ref)),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WatchlistScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('watchlist_view_grid')));
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, greaterThanOrEqualTo(8));
  });
}
