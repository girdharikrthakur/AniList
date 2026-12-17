import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/notifications_inbox_sheet.dart';

class _TestFlagsNotifier extends FeatureFlagsNotifier {
  _TestFlagsNotifier(Map<String, dynamic> initial) : super(Dio()) {
    state = FeatureFlagsState(flags: initial, isLoading: false);
  }

  @override
  Future<void> loadFlags() async {}
}

class _FakeNotificationsNotifier extends NotificationsNotifier {
  final VoidCallback? onSync;

  _FakeNotificationsNotifier(super.ref, NotificationsState seed, {this.onSync}) {
    state = seed;
  }

  @override
  Future<void> syncFromServer({bool force = false}) async {
    onSync?.call();
  }
}

class _FakeSubAuthNotifier extends AuthStateNotifier {
  _FakeSubAuthNotifier()
      : super(
          Dio(),
          TokenStorage(const FlutterSecureStorage()),
          DataCacheService(),
        ) {
    state = const Unauthenticated();
  }

  @override
  Future<void> checkAuthStatus() async {}
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('anitrack_notif_test_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Notification Flags & UserPreferences Serialization', () {
    test('Master kill switch disables all granular notification surfaces', () {
      const enabled = FeatureFlagsState(flags: {});
      expect(enabled.isNotificationsEnabled, isTrue);
      expect(enabled.isOsNotificationsEnabled, isTrue);
      expect(enabled.isNotificationCardBellEnabled, isTrue);
      expect(enabled.isWatchlistNotificationsEnabled, isTrue);
      expect(enabled.isInterestNotificationsEnabled, isTrue);
      expect(enabled.isPostNotificationsEnabled, isTrue);
      expect(enabled.isScheduleNotificationsEnabled, isTrue);

      const killed = FeatureFlagsState(
        flags: {'feature_notifications_enabled': false},
      );
      expect(killed.isNotificationsEnabled, isFalse);
      expect(killed.isOsNotificationsEnabled, isFalse);
      expect(killed.isNotificationCardBellEnabled, isFalse);
      expect(killed.isWatchlistNotificationsEnabled, isFalse);
      expect(killed.isInterestNotificationsEnabled, isFalse);
      expect(killed.isPostNotificationsEnabled, isFalse);
      expect(killed.isScheduleNotificationsEnabled, isFalse);
    });

    test('Granular flags isolate individual channels cleanly', () {
      const partial = FeatureFlagsState(
        flags: {
          'feature_notifications_enabled': true,
          'feature_notifications_interests_enabled': false,
          'feature_notifications_card_bell_enabled': false,
          'notifications_default_lead_minutes': 30,
        },
      );
      expect(partial.isNotificationsEnabled, isTrue);
      expect(partial.isWatchlistNotificationsEnabled, isTrue);
      expect(partial.isInterestNotificationsEnabled, isFalse);
      expect(partial.isNotificationCardBellEnabled, isFalse);
      expect(partial.isScheduleNotificationsEnabled, isTrue);
      expect(partial.notificationsDefaultLeadMinutes, 30);
    });

    test('UserPreferences round-trips notification fields cleanly', () {
      final prefs = UserPreferences.fromMap({
        'notify_watchlist_episodes': false,
        'notify_interests': true,
        'notify_blog_news': false,
        'notify_os_popups': false,
        'notify_lead_minutes': 45,
      });
      expect(prefs.notifyWatchlistEpisodes, isFalse);
      expect(prefs.notifyInterests, isTrue);
      expect(prefs.notifyBlogNews, isFalse);
      expect(prefs.notifyOsPopups, isFalse);
      expect(prefs.notifyLeadMinutes, 45);
      final api = prefs.toApiMap();
      expect(api['notify_watchlist_episodes'], isFalse);
      expect(api['notify_blog_news'], isFalse);
      expect(api['notify_lead_minutes'], 45);
    });

    test('NotificationsState filters by Watchlist, Episode Drops, For You, and News', () {
      final now = DateTime.now();
      final state = NotificationsState(
        notificationsEnabled: true,
        items: [
          AppNotification(
            id: 'w1',
            title: 'Watchlist Ep',
            body: 'Ep 5 airs in 30m',
            type: AppNotificationType.watchlistAiring,
            createdAt: now,
          ),
          AppNotification(
            id: 'd1',
            title: 'Dropped Show • Ep 6 Dropped',
            body: 'New episode drop: Episode 6 is out now.',
            type: AppNotification.typeFromServerCategory('episode_drop'),
            createdAt: now,
          ),
          AppNotification(
            id: 'i1',
            title: 'Picked For You',
            body: 'Matches your sci-fi taste',
            type: AppNotificationType.interestMatch,
            createdAt: now,
          ),
          AppNotification(
            id: 'n1',
            title: 'Editorial Update',
            body: 'Spring roundup live',
            type: AppNotificationType.blogNews,
            createdAt: now,
          ),
        ],
      );
      expect(state.unreadCount, 4);
      expect(state.filtered(NotificationFilterTab.watchlist).length, 1);
      expect(state.filtered(NotificationFilterTab.episodeDrops).length, 1);
      expect(
        state.filtered(NotificationFilterTab.episodeDrops).first.type,
        AppNotificationType.episodeDrop,
      );
      expect(state.filtered(NotificationFilterTab.interests).length, 1);
      expect(state.filtered(NotificationFilterTab.news).length, 1);
    });

    test('AppNotification.fromServerJson treats tz-less timestamps as UTC before converting to local', () {
      final nowUtc = DateTime.now().toUtc();
      final tzLessUtcIso = nowUtc.toIso8601String().replaceFirst('Z', '');
      final notif = AppNotification.fromServerJson({
        'id': 901,
        'category': 'system',
        'title': 'Broadcast',
        'body': 'Live system alert',
        'created_at': tzLessUtcIso,
      });
      final diffSeconds =
          DateTime.now().difference(notif.createdAt).inSeconds.abs();
      expect(diffSeconds, lessThan(10));
    });

    test('AnimeNotificationSubsNotifier resets stale subscriptions when switching user scope', () async {
      final box = Hive.box(AppConstants.settingsBoxName);
      await box.delete('anime_notification_subs_guest');
      await box.put(
        'anime_notification_subs_99',
        '[{"anime_id":777,"anime_title":"User 99 Show"}]',
      );

      UserModel? activeUser = const UserModel(
        id: 99,
        email: 'u99@anitrack.local',
        username: 'User99',
        role: 'user',
        isVerified: true,
      );

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(
            Dio()
              ..interceptors.add(
                InterceptorsWrapper(
                  onRequest: (options, handler) => handler.resolve(
                    Response(
                      requestOptions: options,
                      data: const {'items': []},
                      statusCode: 200,
                    ),
                  ),
                ),
              ),
          ),
          authStateProvider.overrideWith((_) => _FakeSubAuthNotifier()),
          airingScheduleProvider(0).overrideWith((_) async => []),
          currentUserProvider.overrideWith((_) => activeUser),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(animeNotificationSubsProvider).isSubscribed(777),
        isTrue,
      );

      // Sign out -> activeUser becomes null (guest key is absent)
      activeUser = null;
      container.invalidate(currentUserProvider);
      container.invalidate(animeNotificationSubsProvider);
      expect(
        container.read(animeNotificationSubsProvider).subscriptions,
        isEmpty,
      );
    });
  });

  group('AnimeReminderBellButton & NotificationsInboxSheet Widgets', () {
    testWidgets('Bell button hides on kill switch and toggles when enabled',
        (tester) async {
      // Disabled card bell flag -> invisible
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith(
              (_) => _TestFlagsNotifier(
                {'feature_notifications_card_bell_enabled': false},
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: AnimeReminderBellButton(
                animeId: 101,
                animeTitle: 'Test Anime',
                label: 'Notify',
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Symbols.notifications), findsNothing);

      // Enabled -> displays bell and toggles subscription on tap
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            featureFlagsProvider.overrideWith(
              (_) => _TestFlagsNotifier(
                {
                  'feature_notifications_enabled': true,
                  'feature_notifications_card_bell_enabled': true,
                  'feature_notifications_schedule_enabled': true,
                },
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: AnimeReminderBellButton(
                animeId: 202,
                animeTitle: 'Solo Leveling',
                episode: 12,
                airingAt: DateTime.now().add(const Duration(hours: 2)),
                scheduleContext: true,
                label: 'Notify',
              ),
            ),
          ),
        ),
      );

      expect(find.byIcon(Symbols.notifications), findsOneWidget);
      await tester.tap(find.byIcon(Symbols.notifications));
      await tester.pumpAndSettle();
      expect(find.byIcon(Symbols.notifications_active), findsOneWidget);
      // Dispose ProviderScope & cancel any scheduled session timer cleanly
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Inbox sheet shows items and supports category filters',
        (tester) async {
      final now = DateTime.now();
      final seedState = NotificationsState(
        notificationsEnabled: true,
        items: [
          AppNotification(
            id: 'wl_1',
            title: 'Frieren Ep 28',
            body: 'Airing in 15m',
            type: AppNotificationType.watchlistAiring,
            createdAt: now,
          ),
          AppNotification(
            id: 'news_1',
            title: 'Summer Anime Guide',
            body: 'Editorial blog post published',
            type: AppNotificationType.blogNews,
            createdAt: now,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith(
              (_) => _TestFlagsNotifier({'feature_notifications_enabled': true}),
            ),
            notificationsProvider.overrideWith(
              (ref) => _FakeNotificationsNotifier(ref, seedState),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(body: NotificationsInboxSheet()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Frieren Ep 28'), findsOneWidget);
      expect(find.text('Summer Anime Guide'), findsOneWidget);

      // Verify all header control icons render with visible high-contrast onSurface color on dark surface
      for (final iconData in [
        Symbols.refresh,
        Symbols.done_all,
        Symbols.delete_sweep,
        Symbols.close,
      ]) {
        final iconWidget = tester.widget<Icon>(find.byIcon(iconData).first);
        expect(iconWidget.color, isNotNull);
        expect(iconWidget.color!.computeLuminance(), greaterThan(0.4));
      }

      await tester.tap(find.text('News').first);
      await tester.pumpAndSettle();

      expect(find.text('Summer Anime Guide'), findsOneWidget);
      expect(find.text('Frieren Ep 28'), findsNothing);
    });

    testWidgets('Sync notifications are suppressed and circular app-bar bell renders matching circle style',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith(
              (_) => _TestFlagsNotifier({
                'feature_notifications_enabled': true,
                'feature_notifications_card_bell_enabled': true,
              }),
            ),
            authStateProvider.overrideWith((_) => _FakeSubAuthNotifier()),
            airingScheduleProvider(0).overrideWith((_) async => []),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  // Ensure notificationsProvider initializes even with recent sync activity
                  ref.watch(dataSyncProvider);
                  final notifState = ref.watch(notificationsProvider);
                  return Column(
                    children: [
                      const AnimeReminderBellButton(
                        animeId: 303,
                        animeTitle: 'Re:ZERO',
                        circularAppBar: true,
                      ),
                      Text(
                        'syncCount:${notifState.items.where((n) => n.type == AppNotificationType.sync).length}',
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('syncCount:0'), findsOneWidget);
      expect(find.text('Catalog & feed updated'), findsNothing);

      final bellContainer = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(AnimeReminderBellButton),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = bellContainer.decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
      expect(find.descendant(of: find.byType(AnimeReminderBellButton), matching: find.byType(IconButton)), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('AppNotification.fromServerJson normalizes relative /media covers and anime routes', () {
      final notif = AppNotification.fromServerJson({
        'id': 99,
        'category': 'interest_match',
        'title': 'Picked for you: Test Anime',
        'body': 'Matches Action (Score 8.6).',
        'anime_id': null,
        'route': '/anime/42',
        'image_url': '/media/covers/42.jpg',
        'is_read': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(notif.animeId, 42);
      expect(notif.route, '/anime/42');
      expect(notif.imageUrl, isNotNull);
      expect(notif.imageUrl, contains('/media/covers/42.jpg'));
      expect(notif.imageUrl!.startsWith('http'), isTrue);

      final routeFromId = AppNotification.fromServerJson({
        'id': 100,
        'category': 'watchlist_airing',
        'title': 'Sample - Ep 2',
        'body': 'Airs in 30m',
        'anime_id': 88,
        'route': '',
        'image_url': null,
        'is_read': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(routeFromId.animeId, 88);
      expect(routeFromId.route, '/anime/88');
    });

    testWidgets(
      'Expanded glassmorphic Inbox renders compact anime cover and opens related anime on tap',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final rootKey = GlobalKey<NavigatorState>();
        final shellKey = GlobalKey<NavigatorState>();
        final router = GoRouter(
          navigatorKey: rootKey,
          initialLocation: '/discover',
          routes: [
            ShellRoute(
              navigatorKey: shellKey,
              builder: (_, _, child) => Scaffold(body: child),
              routes: [
                GoRoute(
                  path: '/discover',
                  builder: (ctx, _) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () => NotificationsInboxSheet.show(ctx),
                        child: const Text('Open Notifications'),
                      ),
                    ),
                  ),
                ),
                GoRoute(
                  parentNavigatorKey: shellKey,
                  path: '/anime/:id',
                  builder: (_, state) => Scaffold(
                    body: Text('Anime Detail ${state.pathParameters['id']}'),
                  ),
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);

        final seedState = NotificationsState(
          notificationsEnabled: true,
          items: [
            AppNotification(
              id: 'srv_77',
              title: 'Picked for you: Steel Ball Run',
              body: 'Matches your Action interest profile (Score 8.6).',
              type: AppNotificationType.interestMatch,
              createdAt: DateTime.now(),
              animeId: 77,
              route: '/anime/77',
              imageUrl: 'https://cdn.example.com/sbr_cover.jpg',
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              featureFlagsProvider.overrideWith(
                (_) => _TestFlagsNotifier({'feature_notifications_enabled': true}),
              ),
              notificationsProvider.overrideWith(
                (ref) => _FakeNotificationsNotifier(ref, seedState),
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.darkTheme(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Notifications'));
        await tester.pumpAndSettle();

        final sheetSize = tester.getSize(find.byType(NotificationsInboxSheet));
        expect(sheetSize.width, greaterThanOrEqualTo(560));
        expect(sheetSize.height, greaterThanOrEqualTo(540));

        final coverFinder = find.byType(CachedNetworkImage);
        expect(coverFinder, findsOneWidget);
        expect(tester.getSize(coverFinder), const Size(40, 56));

        await tester.tap(find.text('Picked for you: Steel Ball Run'));
        await tester.pumpAndSettle();

        expect(find.byType(NotificationsInboxSheet), findsNothing);
        expect(find.text('Anime Detail 77'), findsOneWidget);
      },
    );

    testWidgets(
        'stale cached schedule item with past airingAt emits episodeDrop for Episode Drops tab',
        (tester) async {
      final pastAiringEpoch =
          DateTime.now().subtract(const Duration(minutes: 12)).millisecondsSinceEpoch ~/ 1000;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith(
              (_) => _TestFlagsNotifier({
                'feature_notifications_enabled': true,
                'feature_notifications_watchlist_enabled': true,
                'feature_notifications_schedule_enabled': true,
              }),
            ),
            airingScheduleProvider(0).overrideWith(
              (ref) async => [
                AiringScheduleItem(
                  id: 501,
                  episode: 10,
                  airingAt: pastAiringEpoch,
                  timeUntilAiring: 1800, // Stale cached positive countdown
                  animeId: 501,
                  titleRomaji: 'Overgeared',
                  titleEnglish: 'Overgeared',
                  genres: const ['Action'],
                ),
              ],
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Consumer(
                builder: (context, ref, _) {
                  // Subscribe anime 501 in schedule subs & watch notifications
                  final notifState = ref.watch(notificationsProvider);
                  final drops = notifState.filtered(NotificationFilterTab.episodeDrops);
                  return Scaffold(
                    body: Column(
                      children: [
                        ElevatedButton(
                          onPressed: () {
                            ref.read(animeNotificationSubsProvider.notifier).state =
                                AnimeNotificationSubsState(
                              subscriptions: {
                                501: AnimeNotificationSubscription(
                                  animeId: 501,
                                  notifyEpisodes: true,
                                  notifyPremiere: true,
                                  leadMinutes: 15,
                                  createdAt: DateTime.now(),
                                ),
                              },
                            );
                          },
                          child: const Text('Subscribe 501'),
                        ),
                        Text('Drops: ${drops.length}'),
                        for (final d in drops) Text(d.title),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Subscribe 501'));
      await tester.pumpAndSettle();

      expect(find.text('Drops: 1'), findsOneWidget);
      expect(find.text('Overgeared • Ep 10 Dropped'), findsOneWidget);
    });

    testWidgets(
        'Mobile Android NotificationsInboxSheet applies bounded modal BackdropFilter and defers sync until entrance settles',
        variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.android}),
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var syncCalls = 0;
      final seedState = NotificationsState(
        notificationsEnabled: true,
        items: [
          AppNotification(
            id: 'mob_1',
            title: 'Episode 12 Aired',
            body: 'New episode ready to watch.',
            type: AppNotificationType.episodeDrop,
            createdAt: DateTime.now(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith(
              (_) => _TestFlagsNotifier({'feature_notifications_enabled': true}),
            ),
            notificationsProvider.overrideWith(
              (ref) => _FakeNotificationsNotifier(
                ref,
                seedState,
                onSync: () => syncCalls += 1,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Consumer(
              builder: (ctx, ref, _) {
                ref.watch(notificationsProvider);
                return Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => NotificationsInboxSheet.show(ctx),
                      child: const Text('Open Mobile Inbox'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      syncCalls = 0;

      await tester.tap(find.text('Open Mobile Inbox'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // Bounded sheet BackdropFilter runs smoothly while network/Hive sync waits until entrance settles.
      expect(find.byType(NotificationsInboxSheet), findsOneWidget);
      expect(find.byType(BackdropFilter), findsWidgets);
      expect(syncCalls, 0);

      // Once entrance settles beyond AppMotion.sheetDuration, deferred sync runs.
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BackdropFilter), findsWidgets);
      expect(syncCalls, 1);
    });
  });
}
