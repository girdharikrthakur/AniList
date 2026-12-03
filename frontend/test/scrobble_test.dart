import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/scrobble/models/scrobble_models.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/scrobble/widgets/scrobble_activity_sheet.dart';
import 'package:anitrack/features/settings/widgets/playback_settings_section.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

class _TestScrobbleNotifier extends ScrobbleNotifier {
  int? lastConfirmedEventId;
  int? lastConfirmedAnimeId;
  int? lastRevertedEventId;

  _TestScrobbleNotifier(Ref ref, ScrobbleState initial) : super(Dio(), ref) {
    state = initial;
  }

  @override
  Future<void> refreshAll() async {}

  @override
  Future<bool> confirmPendingEvent({
    required int eventId,
    required int animeId,
    bool saveMapping = true,
    int episodeOffset = 0,
  }) async {
    lastConfirmedEventId = eventId;
    lastConfirmedAnimeId = animeId;
    return true;
  }

  @override
  Future<bool> revertEvent(int eventId) async {
    lastRevertedEventId = eventId;
    return true;
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('scrobble_test_hive_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('UserPreferences clamps scrobble threshold and roundtrips serialization', () {
    final prefs = UserPreferences.fromMap({
      'scrobble_enabled': false,
      'scrobble_threshold_percent': 120.0,
      'scrobble_auto_complete': false,
      'scrobble_allow_rewatch': true,
    });
    expect(prefs.scrobbleEnabled, false);
    expect(prefs.scrobbleThresholdPercent, 99.0);
    expect(prefs.scrobbleAutoComplete, false);
    expect(prefs.scrobbleAllowRewatch, true);

    final apiMap = prefs.toApiMap();
    expect(apiMap['scrobble_threshold_percent'], 99.0);
    expect(apiMap['scrobble_allow_rewatch'], true);
  });

  test('Scrobble models deserialize tokens, webhooks, and pending events', () {
    final tok = ScrobbleTokenCreated.fromJson({
      'id': 1,
      'name': 'Chrome',
      'token_prefix': 'at_scr_abc123',
      'scopes': 'scrobble:write',
      'is_revoked': false,
      'created_at': '2026-11-28T10:00:00Z',
      'raw_token': 'at_scr_secret_value',
    });
    expect(tok.rawToken, 'at_scr_secret_value');

    final ev = ScrobbleEventItem.fromJson({
      'id': 9,
      'user_id': 2,
      'provider': 'crunchyroll',
      'raw_title': 'Frieren',
      'parsed_episode': 4,
      'progress_percent': 87.5,
      'watched_seconds': 1100,
      'status': 'PENDING_CONFIRMATION',
      'created_at': '2026-11-28T10:00:00Z',
      'candidates': [
        {
          'anime_id': 55,
          'title_romaji': 'Sousou no Frieren',
          'score': 0.81,
        }
      ],
    });
    expect(ev.candidates.length, 1);
    expect(ev.candidates.first.animeId, 55);
  });

  testWidgets('ScrobbleActivitySheet renders pending matches and undo history cleanly',
      (tester) async {
    late _TestScrobbleNotifier testNotifier;
    final initialState = ScrobbleState(
      pendingCount: 1,
      events: [
        ScrobbleEventItem(
          id: 101,
          userId: 1,
          provider: 'crunchyroll',
          rawTitle: 'Unknown Show',
          parsedEpisode: 3,
          progressPercent: 88.0,
          watchedSeconds: 1150,
          status: 'PENDING_CONFIRMATION',
          reason: 'Low confidence match',
          candidates: const [
            ScrobbleCandidateItem(
              animeId: 77,
              titleRomaji: 'Sousou no Frieren',
              score: 0.79,
            ),
          ],
          createdAt: DateTime.utc(2026, 11, 28),
        ),
        ScrobbleEventItem(
          id: 102,
          userId: 1,
          animeId: 88,
          animeTitle: 'Solo Leveling',
          provider: 'plex',
          rawTitle: 'Solo Leveling',
          parsedEpisode: 5,
          appliedEpisode: 5,
          progressPercent: 100.0,
          watchedSeconds: 0,
          status: 'APPLIED',
          createdAt: DateTime.utc(2026, 11, 28),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scrobbleProvider.overrideWith((ref) {
            testNotifier = _TestScrobbleNotifier(ref, initialState);
            return testNotifier;
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ScrobbleActivitySheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending Matches (1)'), findsOneWidget);
    expect(find.textContaining('Sousou no Frieren (79%)'), findsOneWidget);
    expect(find.text('Solo Leveling'), findsOneWidget);

    await tester.tap(find.textContaining('Sousou no Frieren (79%)'));
    await tester.pumpAndSettle();
    expect(testNotifier.lastConfirmedEventId, 101);
    expect(testNotifier.lastConfirmedAnimeId, 77);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(testNotifier.lastRevertedEventId, 102);
  });

  testWidgets('PlaybackSettingsSection displays Auto-Tracking controls without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scrobbleProvider.overrideWith(
            (ref) => _TestScrobbleNotifier(ref, const ScrobbleState()),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: PlaybackSettingsSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Auto-Tracking & Scrobbling'), findsOneWidget);
    expect(find.text('Auto-Update Watchlist Episodes'), findsOneWidget);
    expect(find.textContaining('Completion Threshold'), findsOneWidget);
    expect(find.text('Auto-Complete on Final Episode'), findsOneWidget);
    expect(find.text('Track Rewatches Automatically'), findsOneWidget);
  });
}
