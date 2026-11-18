import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/analytics_service.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/behavior_intelligence_panel.dart';
import 'package:anitrack/features/admin/widgets/creator_studio_panel.dart';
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

  group('Admin Behavior & Creator Studio widgets', () {
    testWidgets('BehaviorIntelligencePanel renders metrics and UX learning insights',
        (tester) async {
      const summary = BehaviorAnalyticsSummaryModel(
        windowDays: 30,
        totalEvents: 420,
        dau: 38,
        wau: 112,
        activeSessions: 145,
        avgSessionMinutes: 9.4,
        recommendationCtrPercent: 24.5,
        actionableInsights: [
          ActionableInsightModel(
            severity: 'high',
            category: 'search',
            title: 'Zero-result search cluster detected',
            detail: 'Users searched "blue box s2" 14 times with 0 results.',
            metricBadge: '14 misses',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminBehaviorAnalyticsProvider.overrideWith((ref) async => summary),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BehaviorIntelligencePanel(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('38 / 112'), findsOneWidget);
      expect(find.text('420'), findsOneWidget);
      expect(find.text('24.5%'), findsOneWidget);
      expect(find.text('Automated Product & UX Learning Insights'), findsOneWidget);
      expect(find.text('search · Zero-result search cluster detected'), findsOneWidget);
    });

    testWidgets('CreatorStudioPanel loads opportunities and generates YouTube/Social pack',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final adapter = _RecordingAdapter()
        ..nextStatusCode = 200
        ..responseBuilder = (options) {
          if (options.path.contains('/admin/analytics/content-pack')) {
            return {
              'headline': 'Why Solo Leveling Arise Broke 92% Completion',
              'anime_id': 77,
              'anime_title': 'Solo Leveling: Arise from the Shadow',
              'best_post_window': 'Thu 20:00 UTC',
              'stat_callouts': ['92% Completion', '3.4x Watchlist Surge'],
              'youtube': {
                'titles': ['The Real Reason Everyone Finished Solo Leveling S2'],
                'thumbnail_text': '92% FINISHED IT',
                'hook_60s': 'In the last 7 days, completion rates spiked to 92%...',
                'outline_chapters': ['00:00 The Data Spike', '02:15 Pacing Breakdown'],
                'description': 'Data-backed breakdown.',
                'tags': ['anime', 'sololeveling'],
              },
              'short_form': {
                'hook_3s': 'Stop scrolling—92% of viewers binged this in one week.',
                'body_beats': ['Beat 1: 3.4x surge', 'Beat 2: Zero drop-off after ep 4'],
                'cta_outro': 'Follow for daily anime data.',
                'on_screen_captions': ['92% COMPLETION'],
                'hashtags': ['#anime', '#shorts'],
              },
              'social': {
                'x_thread': ['1/ The numbers on Solo Leveling S2 are unreal:'],
                'instagram_carousel': ['Slide 1: 92% Completion'],
                'poll_question': 'Did S2 beat S1 for you?',
                'poll_options': ['Yes', 'Equal', 'No'],
              },
              'anitrack_post_title': 'Data Spotlight: Solo Leveling S2',
              'anitrack_post_body': 'Community completion hit 92% this week.',
            };
          }
          return {};
        };
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      dio.httpClientAdapter = adapter;

      const opps = CreatorOpportunitiesResponseModel(
        peakPostingWindow: 'Thu 20:00 UTC',
        audienceSummary: 'Peak anime discovery happens Thursday nights.',
        opportunities: [
          CreatorOpportunityModel(
            opportunityId: 'breakout_77',
            opportunityType: 'breakout_rising',
            badgeLabel: 'BREAKOUT',
            title: 'Solo Leveling: Arise from the Shadow',
            hookAngle: '3.4x surge in watchlist adds and 92% completion rate.',
            opportunityScore: 94,
            animeId: 77,
            animeTitle: 'Solo Leveling: Arise from the Shadow',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            creatorOpportunitiesProvider.overrideWith((ref) async => opps),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: CreatorStudioPanel(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('YouTube & Social Creator Studio'), findsOneWidget);
      expect(find.text('Peak Window: Thu 20:00 UTC'), findsOneWidget);
      expect(find.text('Solo Leveling: Arise from the Shadow'), findsOneWidget);

      await tester.tap(find.text('Generate YT & Social Pack'));
      await tester.pumpAndSettle();

      expect(find.text('Why Solo Leveling Arise Broke 92% Completion'), findsOneWidget);
      expect(find.text('Open in AniTrack Post Studio'), findsOneWidget);
      expect(find.text('The Real Reason Everyone Finished Solo Leveling S2'), findsOneWidget);

      // Switch to Shareable Card tab and toggle aspect ratio
      await tester.tap(find.text('Shareable Card'));
      await tester.pumpAndSettle();
      expect(find.text('Export PNG Card'), findsOneWidget);
      expect(find.text('92% FINISHED IT'), findsOneWidget);

      await tester.tap(find.text('16:9 YouTube Thumbnail'));
      await tester.pumpAndSettle();
      expect(find.text('AniTrack Audience Data'), findsOneWidget);
    });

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
