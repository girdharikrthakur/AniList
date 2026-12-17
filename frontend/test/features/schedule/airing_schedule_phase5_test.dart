import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/schedule/screens/airing_schedule_screen.dart';
import 'package:anitrack/features/schedule/widgets/schedule_tree_timeline_view.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/streaming_platform_icon.dart';

class _TestFeatureFlagsNotifier extends FeatureFlagsNotifier {
  _TestFeatureFlagsNotifier() : super(Dio()) {
    state = const FeatureFlagsState(
      flags: {'feature_notifications_enabled': false},
      isLoading: false,
    );
  }

  @override
  Future<void> loadFlags() async {}
}

void main() {
  group('Phase 5 Airing Schedule Timezone, Filters & Responsive Grid', () {
    test('AiringScheduleItem parses regional audio, watch platforms & local DateTime', () {
      const epochSec = 1775000000;
      final item = AiringScheduleItem.fromJson({
        'id': 501,
        'anime_id': 10,
        'anilist_id': 21,
        'title_romaji': 'Orb: On the Movements of the Earth',
        'episode': 25,
        'airing_at': epochSec,
        'time_until_airing': 1200,
        'genres': ['Drama', 'Historical'],
        'available_languages': ['Japanese', 'Hindi', 'English'],
        'watch_platforms': ['Netflix'],
        'is_dubbed': true,
      });

      expect(item.isDubbed, isTrue);
      expect(item.regionalDubCodes, ['HI', 'EN']);
      expect(item.watchPlatforms, ['Netflix']);
      expect(
        item.airingDateTime,
        DateTime.fromMillisecondsSinceEpoch(epochSec * 1000, isUtc: true).toLocal(),
      );
    });

    test('airingScheduleProvider sends tz_offset_min, watching_only, dubbed_only & audio_language', () async {
      final capturedParams = <Map<String, dynamic>>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedParams.add(Map<String, dynamic>.from(options.queryParameters));
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {
                    'id': 1,
                    'anime_id': 2,
                    'anilist_id': 3,
                    'title_romaji': 'Test Broadcast',
                    'episode': 4,
                    'airing_at': 1775000000,
                    'time_until_airing': 600,
                    'genres': ['Action'],
                    'available_languages': ['Hindi'],
                    'is_dubbed': true,
                  },
                ],
              ),
            );
          },
        ),
      );

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          dataCacheServiceProvider.overrideWithValue(DataCacheService()),
        ],
      );
      addTearDown(container.dispose);

      container.read(scheduleWatchingOnlyProvider.notifier).state = true;
      container.read(scheduleDubbedOnlyProvider.notifier).state = true;
      container.read(scheduleAudioLanguageProvider.notifier).state = 'Hindi';

      final items = await container.read(airingScheduleProvider(1).future);
      expect(items.length, 1);
      expect(items.first.isDubbed, isTrue);
      expect(capturedParams.last['day_offset'], 1);
      expect(capturedParams.last['tz_offset_min'], isA<int>());
      expect(capturedParams.last['watching_only'], true);
      expect(capturedParams.last['dubbed_only'], true);
      expect(capturedParams.last['audio_language'], 'Hindi');
    });

    testWidgets('AiringScheduleScreen renders mobile 1-column grid without cramping & filter chips work', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith((ref) => _TestFeatureFlagsNotifier()),
            airingScheduleProvider(0).overrideWith(
              (ref) async => [
                AiringScheduleItem(
                  id: 1,
                  episode: 7,
                  airingAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
                  timeUntilAiring: 3600,
                  animeId: 100,
                  titleRomaji: 'Very Long Anime Broadcast Title For Mobile Phone Layout Verification',
                  format: 'TV',
                  genres: const ['Fantasy'],
                  availableLanguages: const ['Hindi', 'Japanese'],
                  isDubbed: true,
                ),
              ],
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AiringScheduleScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Watching Only'), findsOneWidget);
      expect(find.text('Dubbed Only'), findsNothing);
      expect(find.text('Hindi'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Dubs: All Languages'), findsOneWidget);

      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 1);
    });

    testWidgets(
        'AiringScheduleScreen renders desktop table-like grid rows, streaming platform icons, and season label',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith((ref) => _TestFeatureFlagsNotifier()),
            airingScheduleProvider(0).overrideWith(
              (ref) async => [
                AiringScheduleItem(
                  id: 22,
                  episode: 9,
                  episodes: 12,
                  airingAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
                  timeUntilAiring: 3600,
                  animeId: 202,
                  titleRomaji: 'Hotel Inhumans Season 2',
                  titleEnglish: 'Hotel Inhumans Season 2',
                  format: 'TV',
                  season: 'SPRING',
                  seasonYear: 2026,
                  genres: const ['Action', 'Drama'],
                  watchPlatforms: const ['Crunchyroll', 'Netflix'],
                  availableLanguages: const ['Japanese', 'English'],
                  isDubbed: true,
                  averageScore: 8.4,
                ),
              ],
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AiringScheduleScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hotel Inhumans Season 2'), findsOneWidget);
      expect(find.text('Ep 9 / 12'), findsOneWidget);
      expect(find.text('S2 · Spring 2026'), findsOneWidget);
      expect(find.textContaining('UTC'), findsOneWidget);
      expect(find.text('8.4'), findsOneWidget);
      expect(find.byType(StreamingPlatformIconStrip), findsOneWidget);
      expect(find.byTooltip('Crunchyroll'), findsOneWidget);
      expect(find.byTooltip('Netflix'), findsOneWidget);
    });

    testWidgets(
      'Tree view mode sorts chronologically top-to-bottom and alternates cards left and right on desktop',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final laterItem = AiringScheduleItem(
          id: 2,
          episode: 8,
          episodes: 12,
          airingAt: nowSec + 7200,
          timeUntilAiring: 7200,
          animeId: 202,
          titleRomaji: 'Later Broadcast Beta',
          format: 'TV',
          genres: const ['Fantasy'],
        );
        final earlierItem = AiringScheduleItem(
          id: 1,
          episode: 4,
          episodes: 12,
          airingAt: nowSec - 1800,
          timeUntilAiring: -1800,
          animeId: 101,
          titleRomaji: 'Earlier Broadcast Alpha',
          format: 'TV',
          genres: const ['Action'],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith((ref) => _TestFeatureFlagsNotifier()),
              airingScheduleProvider(0).overrideWith(
                // Intentionally unsorted input to verify chronological sorting top-to-bottom.
                (ref) async => [laterItem, earlierItem],
              ),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: AiringScheduleScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('schedule_view_mode_switcher')), findsOneWidget);
        await tester.tap(find.byKey(const Key('schedule_view_tree_btn')));
        await tester.pumpAndSettle();

        final earlierLeftKey = find.byKey(const Key('schedule_tree_left_1'));
        final laterRightKey = find.byKey(const Key('schedule_tree_right_2'));
        expect(earlierLeftKey, findsOneWidget);
        expect(laterRightKey, findsOneWidget);

        final leftRect = tester.getRect(earlierLeftKey);
        final rightRect = tester.getRect(laterRightKey);
        expect(leftRect.top, lessThan(rightRect.top));
        expect(leftRect.center.dx, lessThan(rightRect.center.dx));
        expect(find.text('UP NEXT'), findsOneWidget);

        // Verify Tree view cards match the exact Grid view card width
        final expectedMetrics = ScheduleGridMetrics.fromWidth(
          width: 1280,
          textScale: 1.0,
        );
        expect(leftRect.width, closeTo(expectedMetrics.cardWidth, 1.0));
        expect(rightRect.width, closeTo(expectedMetrics.cardWidth, 1.0));

        // Verify mobile width switches cleanly without layout overflow
        tester.view.physicalSize = const Size(380, 820);
        await tester.pumpAndSettle();
        expect(find.text('Earlier Broadcast Alpha'), findsOneWidget);
        expect(find.text('Later Broadcast Beta'), findsOneWidget);
      },
    );
  });
}
