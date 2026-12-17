import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/features/search/widgets/anime_search_command_palette.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_quick_peek_modal.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';

class _TestWatchlistNotifier extends WatchlistNotifier {
  _TestWatchlistNotifier(WatchlistSummaryModel summary, Ref ref)
      : super(Dio(), DataCacheService(), ref) {
    state = WatchlistLoaded(summary);
  }

  @override
  Future<void> fetchWatchlist({String? statusFilter, bool force = false}) async {}
}

Dio _stubDio() {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: const <String, dynamic>{'items': <dynamic>[], 'total': 0},
        ),
      ),
    ),
  );
  return dio;
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dialog_layout_test_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
    await Hive.openBox(AppConstants.authBoxName);
    await Hive.openBox(AppConstants.offlineQueueBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('AnimeQuickPeekModal layout, enlarged cover, and symmetric footer grid', () {
    const sampleAnime = AnimeModel(
      id: 404,
      titleRomaji: 'Full Clearing Another World under a Goddess with Zero Believers',
      titleEnglish: 'Full Clearing Another World under a Goddess with Zero Believers',
      format: 'TV',
      seasonYear: 2026,
      avgScore: 6.5,
      genres: ['Adventure', 'Fantasy'],
      description: 'RPG player Makoto Takatsuki is hurled into another world with awful skills and stats.',
    );

    const watchingEntry = WatchlistEntryModel(
      id: 1,
      userId: 1,
      animeId: 404,
      status: 'WATCHING',
      progress: 0,
      anime: sampleAnime,
    );

    testWidgets(
        'Desktop 1280px aligns enlarged cover, grid metrics, Watchlist spaceBetween, and equal-width footer columns',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final stubDio = _stubDio();
      final taste = TasteDnaProfile(
        axes: kTasteAxisLabels
            .map((label) => TasteAxisScore(label: label, value: 0.7))
            .toList(),
        archetypeTitle: 'Balanced',
        archetypeDescription: 'Balanced taste',
        analyzedEntries: 10,
        topGenres: const ['Fantasy'],
      );
      const detail = AnimeDetailModel(
        id: 404,
        titleRomaji: 'Full Clearing Another World under a Goddess with Zero Believers',
        titleEnglish: 'Full Clearing Another World under a Goddess with Zero Believers',
        format: 'TV',
        seasonYear: 2026,
        avgScore: 6.5,
        genres: ['Adventure', 'Fantasy'],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(stubDio),
            isAuthenticatedProvider.overrideWith((_) => true),
            featureFlagsProvider.overrideWith((_) => FeatureFlagsNotifier(stubDio)),
            watchlistProvider.overrideWith(
              (ref) => _TestWatchlistNotifier(
                const WatchlistSummaryModel(
                  total: 1,
                  byStatus: {'WATCHING': 1},
                  episodesWatched: 0,
                  items: [watchingEntry],
                ),
                ref,
              ),
            ),
            tasteDnaProvider.overrideWithValue(taste),
            animeDetailProvider(404).overrideWith((_) async => detail),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: Center(
                child: AnimeQuickPeekModal(anime: sampleAnime),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('anime_quick_peek_modal')), findsOneWidget);

      // No naked spinner inside modal
      expect(
        find.descendant(
          of: find.byKey(const Key('anime_quick_peek_modal')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );

      // Enlarged poster dimensions (114x164 minus 1.4*2 border >= 108x158)
      final posterSize = tester.getSize(
        find.ancestor(
          of: find.byIcon(Symbols.movie),
          matching: find.byType(Container),
        ).first,
      );
      expect(posterSize.width, greaterThanOrEqualTo(108));
      expect(posterSize.height, greaterThanOrEqualTo(156));

      // Footer buttons aligned in symmetrical 50/50 equal-height grid across footer
      final notifyRect = tester.getRect(find.byType(AnimeReminderBellButton));
      final detailsRect = tester.getRect(
        find.ancestor(
          of: find.text('Full Details'),
          matching: find.byType(AniButton),
        ),
      );
      final footerRect = tester.getRect(find.byKey(const Key('quick_peek_footer_actions')));

      expect((notifyRect.top - detailsRect.top).abs(), lessThanOrEqualTo(1.5));
      expect((notifyRect.height - detailsRect.height).abs(), lessThanOrEqualTo(1.5));
      expect((notifyRect.width - detailsRect.width).abs(), lessThanOrEqualTo(1.5));
      expect(notifyRect.right, lessThan(detailsRect.left));
      // Edge-to-edge alignment inside footer padding
      expect((notifyRect.left - footerRect.left).abs(), lessThanOrEqualTo(20));
      expect((footerRect.right - detailsRect.right).abs(), lessThanOrEqualTo(20));
    });

    testWidgets(
        'Mobile 360px with 3 footer actions (Trailer, Notify, Full Details) wraps cleanly into 2+1 grid without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final stubDio = _stubDio();
      const taste = TasteDnaProfile(
        axes: [],
        archetypeTitle: 'Balanced',
        archetypeDescription: 'Balanced taste',
        analyzedEntries: 0,
        topGenres: [],
        isUncalibrated: true,
      );
      const detailWithTrailer = AnimeDetailModel(
        id: 404,
        titleRomaji: 'Test Anime',
        titleEnglish: 'Test Anime',
        format: 'TV',
        seasonYear: 2026,
        avgScore: 8.4,
        imdbRating: 8.6,
        imdbVotes: '12K',
        genres: ['Action', 'Adventure', 'Fantasy'],
        trailerUrl: 'https://youtube.com/watch?v=dQw4w9WgXcQ',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(stubDio),
            isAuthenticatedProvider.overrideWith((_) => false),
            featureFlagsProvider.overrideWith((_) => FeatureFlagsNotifier(stubDio)),
            watchlistProvider.overrideWith(
              (ref) => _TestWatchlistNotifier(WatchlistSummaryModel.empty(), ref),
            ),
            tasteDnaProvider.overrideWithValue(taste),
            animeDetailProvider(404).overrideWith((_) async => detailWithTrailer),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: Center(
                child: AnimeQuickPeekModal(anime: sampleAnime),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final trailerRect = tester.getRect(
        find.ancestor(
          of: find.text('Trailer'),
          matching: find.byType(AniButton),
        ),
      );
      final notifyRect = tester.getRect(find.byType(AnimeReminderBellButton));
      final detailsRect = tester.getRect(
        find.ancestor(
          of: find.text('Full Details'),
          matching: find.byType(AniButton),
        ),
      );

      // Top row: Trailer & Notify side-by-side in equal 50/50 split
      expect((trailerRect.top - notifyRect.top).abs(), lessThanOrEqualTo(1.5));
      expect((trailerRect.width - notifyRect.width).abs(), lessThanOrEqualTo(1.5));
      // Bottom row: Full Details spans the full combined width of Row 1
      expect(detailsRect.top, greaterThan(trailerRect.bottom));
      expect((detailsRect.left - trailerRect.left).abs(), lessThanOrEqualTo(1.5));
      expect((detailsRect.right - notifyRect.right).abs(), lessThanOrEqualTo(1.5));
    });
  });

  group('AnimeSearchCommandPalette enlarged covers & layout', () {
    const quickItems = [
      AnimeModel(
        id: 1,
        titleRomaji: 'Attack on Titan',
        format: 'TV',
        seasonYear: 2013,
        episodes: 25,
        avgScore: 8.5,
        genres: ['Action', 'Drama'],
      ),
      AnimeModel(
        id: 2,
        titleRomaji: 'Hunter x Hunter (2011)',
        format: 'TV',
        seasonYear: 2011,
        episodes: 148,
        avgScore: 8.9,
        genres: ['Adventure', 'Fantasy'],
      ),
    ];

    testWidgets(
        'Renders enlarged anime covers (>= 52x76) on 1280px and adapts cleanly to 360px without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final stubDio = _stubDio();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(stubDio),
            quickIndexProvider.overrideWith((_) async => quickItems),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: AnimeSearchCommandPalette(hostContext: context),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('anime_search_command_palette')), findsOneWidget);
      expect(find.text('Attack on Titan'), findsOneWidget);
      expect(find.byKey(const Key('command_palette_full_search_btn')), findsOneWidget);

      final coverSizeDesktop = tester.getSize(
        find.ancestor(
          of: find.byIcon(Symbols.movie).first,
          matching: find.byType(Container),
        ).first,
      );
      expect(coverSizeDesktop.width, greaterThanOrEqualTo(52));
      expect(coverSizeDesktop.height, greaterThanOrEqualTo(76));

      // Verify compact 320px via showGeneralDialog (AnimeSearchCommandPalette.show) avoids overflow
      tester.view.physicalSize = const Size(320, 700);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final coverSizeCompact = tester.getSize(
        find.ancestor(
          of: find.byIcon(Symbols.movie).first,
          matching: find.byType(Container),
        ).first,
      );
      expect(coverSizeCompact.width, greaterThanOrEqualTo(44));
      expect(coverSizeCompact.height, greaterThanOrEqualTo(64));
    });

    testWidgets(
        'AnimeSearchCommandPalette.show handles 1280px -> 320px shrink with zero RenderFlex overflow',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final stubDio = _stubDio();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(stubDio),
            quickIndexProvider.overrideWith((_) async => quickItems),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => AnimeSearchCommandPalette.show(context),
                    child: const Text('Open Palette'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.binding.setSurfaceSize(const Size(320, 700));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Palette'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('anime_search_command_palette')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
