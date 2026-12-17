import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/services/analytics_service.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/features/profile/widgets/user_behavior_insights_sheet.dart';

class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  int nextStatusCode = 202;
  Map<String, dynamic> Function(RequestOptions options)? responseBuilder;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final payload = responseBuilder != null
        ? responseBuilder!(options)
        : <String, dynamic>{'accepted': 1};
    return ResponseBody.fromString(
      jsonEncode(payload),
      nextStatusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('AppLogger ring buffer', () {
    test('enforces maxEntries bound and records severity levels', () {
      final logger = AppLogger.instance;
      logger.clear();

      for (var i = 0; i < AppLogger.maxEntries + 25; i++) {
        logger.info('test', 'Event #$i');
      }
      logger.warning('network', 'Slow call');
      logger.error('ui', 'Render issue');

      final entries = logger.recentEntries;
      expect(entries.length, AppLogger.maxEntries);
      expect(entries.last.level, AppLogLevel.error);
      expect(entries.last.source, 'ui');
      expect(entries.any((e) => e.message == 'Event #0'), isFalse);
      logger.clear();
    });
  });

  group('AnalyticsService collection, privacy, and batching', () {
    test('queues events, enforces 1s dwell floor, respects opt-out, and flushes via Dio', () async {
      final adapter = _RecordingAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      dio.httpClientAdapter = adapter;

      final service = AnalyticsService(
        dio: dio,
        analyticsEnabled: true,
        flushThreshold: 10,
      );

      // Sub-1s dwell should be ignored as accidental scroll noise
      service.trackAnimeDwell(42, 650);
      expect(service.queuedCount, 0);

      service.trackAnimeDwell(42, 4800);
      service.trackSearch(query: 'frieren', resultCount: 4, hasFilters: true);
      expect(service.queuedCount, 2);

      final flushed = await service.flush();
      expect(flushed, isTrue);
      expect(service.queuedCount, 0);
      expect(adapter.requests.length, 1);
      expect(adapter.requests.first.path, '/analytics/events');
      final body = adapter.requests.first.data as Map<String, dynamic>;
      expect((body['events'] as List).length, 2);

      // Disabling analytics must immediately purge queued events and block new ones
      service.trackScreenView('/discover');
      expect(service.queuedCount, 1);
      service.setAnalyticsEnabled(false);
      expect(service.isEnabled, isFalse);
      expect(service.queuedCount, 0);

      service.trackSearch(query: 'ignored', resultCount: 0);
      expect(service.queuedCount, 0);
    });
  });

  group('User Behavior Insights widget', () {
    testWidgets('UserBehaviorInsightsSheet renders taste archetype, genre affinities, and search intents', (tester) async {
      const mockInsights = UserBehaviorInsightsModel(
        analyticsEnabled: true,
        totalEvents: 48,
        daysActive: 12,
        estimatedTasteArchetype: 'Mind-Game Strategist',
        topGenres: [
          LearnedAffinityModel(name: 'Psychological', score: 0.88, sharePercent: 62.0),
          LearnedAffinityModel(name: 'Mystery', score: 0.74, sharePercent: 38.0),
        ],
        topSearchIntent: ['Time Travel', 'Death Note'],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            myBehaviorInsightsProvider.overrideWith((ref) async => mockInsights),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: UserBehaviorInsightsSheet(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ESTIMATED TASTE ARCHETYPE'), findsOneWidget);
      expect(find.text('Mind-Game Strategist'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('48'), findsOneWidget);
      expect(find.text('Psychological'), findsOneWidget);
      expect(find.text('Mystery'), findsOneWidget);
      expect(find.text('Time Travel'), findsOneWidget);
      expect(find.text('Death Note'), findsOneWidget);
      expect(find.text('Clear History'), findsOneWidget);
    });
  });
}
