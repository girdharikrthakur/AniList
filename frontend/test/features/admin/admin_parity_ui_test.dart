import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_settings_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_sync_panel.dart';
import 'package:anitrack/features/admin/widgets/edit_anime_sheet.dart';
import 'package:anitrack/features/admin/widgets/service_verification_panel.dart';
import 'package:anitrack/features/auth/models/user_model.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const superAdmin = UserModel(
    id: 1,
    email: 'root@anitrack.local',
    username: 'root',
    role: 'super_admin',
    isVerified: true,
  );

  group('Admin Web Parity Controls', () {
    testWidgets('AdminSettingsPanel renders MVP Focus Mode toggle and Notifications filter',
        (tester) async {
      final calls = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            calls.add('${options.method} ${options.path}');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'key': 'mvp_mode', 'value': true},
              ),
            );
          },
        ),
      );

      const settings = [
        SystemSettingModel(
          key: 'mvp_mode',
          value: false,
          description: 'Restrict app to MVP flows',
          category: 'core',
        ),
        SystemSettingModel(
          key: 'feature_notifications_enabled',
          value: true,
          description: 'Master notifications toggle',
          category: 'notifications',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            adminSettingsProvider.overrideWith((ref) async => settings),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: AdminSettingsPanel(currentUser: superAdmin),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MVP Focus Mode'), findsOneWidget);
      expect(find.text('Notifications'), findsOneWidget);

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(calls, contains('PATCH /admin/settings/mvp_mode'));
    });

    testWidgets('AdminSyncPanel triggers POST /anime/tags/sync on Micro-Trope Taxonomy action',
        (tester) async {
      final calls = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            calls.add('${options.method} ${options.path}');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'synced_count': 42},
              ),
            );
          },
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            adminSourcesHealthProvider.overrideWith((ref) async => const []),
            adminSourceLogsProvider.overrideWith((ref) async => const []),
            syncLogsProvider.overrideWith((ref) async => const []),
            adminBackupsProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: AdminSyncPanel(currentUser: superAdmin),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sync Workers'));
      await tester.pumpAndSettle();

      expect(find.text('Sync Micro-Trope Taxonomy'), findsOneWidget);
      await tester.tap(find.text('Sync Micro-Trope Taxonomy'));
      await tester.pumpAndSettle();

      expect(calls, contains('POST /anime/tags/sync'));
    });

    testWidgets('ServiceVerificationPanel opens OAuth Config dialog with AniList OAuth & masked secret preservation',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Map<String, dynamic>? savedPayload;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'GET' && options.path == '/admin/auth-security/config') {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'email': {'enabled': true},
                    'sms': {'enabled': false},
                    'oauth': {
                      'anilist_enabled': true,
                      'anilist_client_id': 'client-123',
                      'anilist_client_secret': '••••4567',
                      'anilist_redirect_uri': 'anitrack://oauth/anilist/callback',
                    },
                    'admin_max_concurrent_sessions': 2,
                  },
                ),
              );
              return;
            }
            if (options.method == 'POST' && options.path == '/admin/auth-security/config') {
              savedPayload = Map<String, dynamic>.from(options.data as Map);
              handler.resolve(
                Response(requestOptions: options, statusCode: 200, data: savedPayload),
              );
              return;
            }
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: {}));
          },
        ),
      );

      const overview = ServiceVerificationOverviewModel(
        windowHours: 24,
        totalEvents24h: 0,
        totalFailures24h: 0,
        healthyServices: 0,
        runningServices: 0,
        unconfiguredServices: 0,
        failingServices: 0,
        totalServices: 0,
        services: [],
      );
      const logs = ServiceDeliveryLogPageModel(items: [], total: 0, page: 1, totalPages: 1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            serviceVerificationOverviewProvider.overrideWith((ref) async => overview),
            serviceDeliveryLogsProvider.overrideWith((ref, _) async => logs),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ServiceVerificationPanel(currentUser: superAdmin),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AniList'), findsOneWidget);
      expect(find.text('Configure OAuth'), findsOneWidget);

      await tester.tap(find.text('Configure OAuth'));
      await tester.pumpAndSettle();

      expect(find.text('AniList OAuth2 (Watchlist Sync & Login)'), findsOneWidget);
      expect(find.text('Client Secret (Stored: ••••4567)'), findsOneWidget);

      await tester.tap(find.text('Save Configuration'));
      await tester.pumpAndSettle();

      expect(savedPayload, isNotNull);
      final oauthOut = savedPayload!['oauth'] as Map<String, dynamic>;
      expect(oauthOut['anilist_enabled'], isTrue);
      expect(oauthOut['anilist_client_id'], 'client-123');
      // Masked secret preserved when blank
      expect(oauthOut['anilist_client_secret'], '••••4567');
    });

    testWidgets('EditAnimeSheet exposes Continuation, Audio & Streams, and Episodes & Canon tabs wired to API',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final calls = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            calls.add('${options.method} ${options.path}');
            if (options.method == 'GET' && options.path == '/admin/anime/77') {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'id': 77,
                    'title_romaji': 'Frieren',
                    'manga_source_type': 'Manga',
                    'manga_start_chapter': '61',
                    'manga_adapted_range': 'Ch. 1 - 60',
                    'manga_verification_source': 'admin_verified',
                    'continuation_status': 'VERIFIED',
                    'audio_tracks': [
                      {
                        'id': 1,
                        'language': 'Hindi',
                        'dub_status': 'SIMULDUB',
                        'platform': 'Crunchyroll',
                        'verified_source': 'admin_verified',
                      },
                    ],
                    'streaming_links': [],
                    'episodes_list': [
                      {
                        'id': 10,
                        'number': 1,
                        'title': 'The Journey Begins',
                        'is_filler': false,
                        'is_recap': false,
                        'canon_type': 'canon',
                      },
                    ],
                    'canon_breakdown': {
                      'total_episodes': 1,
                      'canon_count': 1,
                      'mixed_canon_count': 0,
                      'anime_canon_count': 0,
                      'filler_count': 0,
                      'recap_count': 0,
                      'filler_percentage': 0.0,
                    },
                  },
                ),
              );
              return;
            }
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: {}));
          },
        ),
      );

      const row = AdminAnimeRowModel(
        id: 77,
        titleRomaji: 'Frieren',
        status: 'FINISHED',
        format: 'TV',
        episodes: 28,
        source: 'anilist',
        isCustom: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dioProvider.overrideWithValue(dio)],
          child: const MaterialApp(
            home: Scaffold(
              body: EditAnimeSheet(anime: row),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Continuation tab
      await tester.tap(find.text('Continuation'));
      await tester.pumpAndSettle();
      expect(calls, contains('GET /admin/anime/77'));

      await tester.tap(find.text('Save Continuation Guide'));
      await tester.pumpAndSettle();
      expect(calls, contains('PUT /anime/77/continuation'));

      // Switch to Audio & Streams tab
      await tester.tap(find.text('Audio & Streams'));
      await tester.pumpAndSettle();
      expect(find.text('Hindi · SIMULDUB · Crunchyroll'), findsOneWidget);

      await tester.tap(find.text('Save Audio Tracks'));
      await tester.pumpAndSettle();
      expect(calls, contains('PUT /anime/77/audio-tracks'));

      // Switch to Episodes & Canon tab
      await tester.tap(find.text('Episodes & Canon'));
      await tester.pumpAndSettle();
      expect(find.text('Canon: 1'), findsOneWidget);
      expect(find.text('Ep 1 · The Journey Begins'), findsOneWidget);
    });
  });
}
