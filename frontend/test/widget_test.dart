import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/analytics_service.dart';
import 'package:anitrack/features/discover/widgets/top_three_podium.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/main.dart';

class _NoOpAnalyticsService extends AnalyticsService {
  _NoOpAnalyticsService(Dio dio) : super(dio: dio);

  @override
  Future<void> initializeHardwareTelemetry(BuildContext context) async {}

  @override
  void startPeriodicFlush({Duration interval = const Duration(seconds: 25)}) {}

  @override
  void stopPeriodicFlush() {}

  @override
  Future<bool> flush() async => true;
}

class _OfflineTestAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return Future<ResponseBody>.error(
      DioException.connectionError(requestOptions: options, reason: 'Offline test'),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('widget_test_hive_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  testWidgets('AniTrackApp loads shell with discover screen and navigation',
      (WidgetTester tester) async {
    final testDio = Dio()
      ..httpClientAdapter = _OfflineTestAdapter()
      ..transformer = SyncTransformer();
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(testDio),
            analyticsServiceProvider.overrideWithValue(_NoOpAnalyticsService(testDio)),
            topByYearProvider.overrideWith((ref, era) => Future.value([])),
            discoverBundleProvider.overrideWith((ref) => Future.value(const DiscoverBundleData(
              featured: [],
              trending: [
                AnimeModel(id: 1, titleRomaji: 'Frieren', avgScore: 9.5),
              ],
              seasonal: [],
              action: [],
              romance: [],
              sliceOfLife: [],
              psychological: [],
              sciFi: [],
              topRated: [],
            ))),
          ],
          child: const AniTrackApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));

      // Initial load should show Discover shell navigation; scroll to Trending Now if below fold
      if (find.byType(Scrollable).evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          find.text('Trending Now'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Trending Now'), findsOneWidget);
      }

      // Navigation bar should have primary destination labels (Settings moved to profile/header menu)
      expect(find.text('Discover'), findsWidgets);
      expect(find.text('Community'), findsWidgets);
      expect(find.text('Search'), findsWidgets);
      expect(find.text('My List'), findsWidgets);

      // Unmount app to cancel background timers cleanly
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    } finally {
      testDio.close(force: true);
    }
  });
}
