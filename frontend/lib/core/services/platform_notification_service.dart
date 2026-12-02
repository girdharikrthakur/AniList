import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:anitrack/core/services/app_background_manager.dart';

/// Current OS notification authorization state reported by the platform.
enum NotificationPermissionState {
  granted,
  denied,
  unsupported,
  unknown,
}

/// Abstract cross-platform OS / browser notification bridge.
/// Supports Windows, Android, macOS, Linux, iOS, and Web safely, and degrades
/// cleanly to a no-op inside widget/unit test environments.
abstract class NotificationTransport {
  Future<void> initialize({void Function(String? route)? onTap});
  Future<bool> requestPermission();
  Future<NotificationPermissionState> checkPermissionStatus();
  Future<bool> openNotificationSettings();
  bool get canOpenNotificationSettings;
  bool get supportsBackgroundScheduledReminders;
  String? consumePendingLaunchRoute();
  Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    String? route,
    String channelId = 'anitrack_alerts',
  });
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? route,
  });
  Future<void> cancel(int id);
  String get platformKey;
}

class PlatformNotificationService implements NotificationTransport {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<int, Timer> _sessionTimers = {};
  bool _initialized = false;
  bool _tzInitialized = false;
  bool _pluginAvailable = true;
  String? _pendingLaunchRoute;
  void Function(String? route)? _onTap;

  static int reminderIdForAnime(int animeId) =>
      100000 + (animeId.abs() % 200000000);

  @visibleForTesting
  void setPendingLaunchRouteForTesting(String? route) {
    _pendingLaunchRoute = (route != null && route.startsWith('/')) ? route : null;
  }

  @override
  String? consumePendingLaunchRoute() {
    final route = _pendingLaunchRoute;
    _pendingLaunchRoute = null;
    return route;
  }

  @override
  bool get canOpenNotificationSettings =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> openNotificationSettings() =>
      AppBackgroundManager.openNotificationSettings();

  @override
  String get platformKey {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'linux',
    };
  }

  @override
  bool get supportsBackgroundScheduledReminders =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.linux;

  @override
  Future<NotificationPermissionState> checkPermissionStatus() async {
    await initialize();
    if (!_pluginAvailable) return NotificationPermissionState.unknown;
    try {
      if (kIsWeb) {
        return NotificationPermissionState.unknown;
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final android = _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
          final enabled = await android?.areNotificationsEnabled();
          if (enabled == null) return NotificationPermissionState.unknown;
          return enabled
              ? NotificationPermissionState.granted
              : NotificationPermissionState.denied;
        case TargetPlatform.iOS:
          final ios = _plugin.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
          final opts = await ios?.checkPermissions();
          if (opts == null) return NotificationPermissionState.unknown;
          return opts.isEnabled
              ? NotificationPermissionState.granted
              : NotificationPermissionState.denied;
        case TargetPlatform.macOS:
          final macos = _plugin.resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin>();
          final opts = await macos?.checkPermissions();
          if (opts == null) return NotificationPermissionState.unknown;
          return opts.isEnabled
              ? NotificationPermissionState.granted
              : NotificationPermissionState.denied;
        case TargetPlatform.windows:
        case TargetPlatform.linux:
          return NotificationPermissionState.granted;
        case TargetPlatform.fuchsia:
          return NotificationPermissionState.unsupported;
      }
    } on MissingPluginException {
      _pluginAvailable = false;
      return NotificationPermissionState.unknown;
    } catch (_) {
      return NotificationPermissionState.unknown;
    }
  }

  void _ensureTimezones() {
    if (_tzInitialized) return;
    try {
      tzdata.initializeTimeZones();
      final now = DateTime.now();
      final targetOffset = now.timeZoneOffset;
      final targetAbbr = now.timeZoneName;
      tz.Location? bestMatch;
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (!loc.name.contains('/')) continue;
        final current = loc.currentTimeZone;
        if (current.offset == targetOffset) {
          bestMatch ??= loc;
          if (current.abbreviation == targetAbbr) {
            bestMatch = loc;
            break;
          }
        }
      }
      if (bestMatch != null) {
        tz.setLocalLocation(bestMatch);
      }
      _tzInitialized = true;
    } catch (_) {
      // Safe fallback to default UTC tz.local if bundle loading fails in tests.
    }
  }

  @override
  Future<void> initialize({void Function(String? route)? onTap}) async {
    _onTap = onTap ?? _onTap;
    if (_initialized || !_pluginAvailable) return;
    _ensureTimezones();
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const linuxInit = LinuxInitializationSettings(
        defaultActionName: 'Open AniTrack',
      );
      const windowsInit = WindowsInitializationSettings(
        appName: 'AniTrack',
        appUserModelId: 'AniTrack.AnimeWatchlist.App',
        guid: 'c8f431d9-72b0-4f7a-9e2a-91d6402f50c4',
      );
      const webInit = WebInitializationSettings();

      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
        linux: linuxInit,
        windows: windowsInit,
        web: webInit,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final payload = response.payload;
          if (payload != null && payload.startsWith('/')) {
            _onTap?.call(payload);
          }
        },
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      final launchPayload = launchDetails?.notificationResponse?.payload;
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchPayload != null &&
          launchPayload.startsWith('/')) {
        _pendingLaunchRoute = launchPayload;
      }
      _initialized = true;
    } on MissingPluginException {
      _pluginAvailable = false;
    } catch (e) {
      if (e is Error && e.toString().contains('LateInitializationError')) {
        _pluginAvailable = false;
      } else {
        debugPrint('[PlatformNotificationService] init skipped: $e');
      }
    }
  }

  @override
  Future<bool> requestPermission() async {
    await initialize();
    if (!_pluginAvailable) return false;
    try {
      if (kIsWeb) {
        final web = _plugin.resolvePlatformSpecificImplementation<
            WebFlutterLocalNotificationsPlugin>();
        return (await web?.requestNotificationsPermission()) ?? false;
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final android = _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
          return (await android?.requestNotificationsPermission()) ?? false;
        case TargetPlatform.iOS:
          final ios = _plugin.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
          return (await ios?.requestPermissions(
                alert: true,
                badge: true,
                sound: true,
              )) ??
              false;
        case TargetPlatform.macOS:
          final macos = _plugin.resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin>();
          return (await macos?.requestPermissions(
                alert: true,
                badge: true,
                sound: true,
              )) ??
              false;
        case TargetPlatform.windows:
        case TargetPlatform.linux:
        case TargetPlatform.fuchsia:
          return true;
      }
    } on MissingPluginException {
      _pluginAvailable = false;
      return false;
    } catch (e) {
      debugPrint('[PlatformNotificationService] permission error: $e');
      return false;
    }
  }

  NotificationDetails _detailsForChannel(String channelId) {
    final androidChannelName = switch (channelId) {
      'anitrack_watchlist' => 'Watchlist & Airing Alerts',
      'anitrack_interests' => 'Taste & Interest Picks',
      'anitrack_news' => 'News & Editorial Updates',
      _ => 'AniTrack Notifications',
    };
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        androidChannelName,
        channelDescription: 'AniTrack anime schedule, watchlist, and news notifications.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      linux: const LinuxNotificationDetails(
        urgency: LinuxNotificationUrgency.normal,
      ),
      windows: const WindowsNotificationDetails(
        duration: WindowsNotificationDuration.short,
      ),
      web: const WebNotificationDetails(
        renotify: false,
      ),
    );
  }

  @override
  Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    String? route,
    String channelId = 'anitrack_alerts',
  }) async {
    await initialize();
    if (!_pluginAvailable) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _detailsForChannel(channelId),
        payload: route,
      );
    } on MissingPluginException {
      _pluginAvailable = false;
    } catch (e) {
      debugPrint('[PlatformNotificationService] showInstant failed: $e');
    }
  }

  @override
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? route,
  }) async {
    await initialize();
    _sessionTimers.remove(id)?.cancel();

    final now = DateTime.now();
    if (!scheduledAt.isAfter(now)) {
      await showInstant(
        id: id,
        title: title,
        body: body,
        route: route,
        channelId: 'anitrack_watchlist',
      );
      return;
    }

    if (!_pluginAvailable) return;

    var scheduledNatively = false;
    // Linux currently lacks persistent zonedSchedule in the platform plugin,
    // and browser tabs drop Web timers after reload, so try native schedule on
    // Android, iOS, macOS, and Windows first and keep an in-session Timer fallback.
    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.linux) {
      try {
        _ensureTimezones();
        final tzWhen = tz.TZDateTime.from(scheduledAt.toLocal(), tz.local);
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tzWhen,
          notificationDetails: _detailsForChannel('anitrack_watchlist'),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: route,
        );
        scheduledNatively = true;
      } on UnimplementedError {
        scheduledNatively = false;
      } on MissingPluginException {
        _pluginAvailable = false;
        return;
      } catch (e) {
        debugPrint('[PlatformNotificationService] zonedSchedule error: $e');
      }
    }

    if (!scheduledNatively) {
      final delay = scheduledAt.difference(now);
      if (delay.inHours <= 24) {
        _sessionTimers[id] = Timer(delay, () {
          _sessionTimers.remove(id);
          unawaited(
            showInstant(
              id: id,
              title: title,
              body: body,
              route: route,
              channelId: 'anitrack_watchlist',
            ),
          );
        });
      }
    }
  }

  @override
  Future<void> cancel(int id) async {
    _sessionTimers.remove(id)?.cancel();
    if (!_pluginAvailable) return;
    try {
      await _plugin.cancel(id: id);
    } on MissingPluginException {
      _pluginAvailable = false;
    } catch (e) {
      debugPrint('[PlatformNotificationService] cancel error: $e');
    }
  }

  Future<void> scheduleEpisodeReminder({
    required int animeId,
    required String title,
    required String body,
    required DateTime airingAt,
    required int leadMinutes,
    String? route,
  }) async {
    final triggerAt = airingAt.subtract(Duration(minutes: leadMinutes));
    await scheduleAt(
      id: reminderIdForAnime(animeId),
      title: title,
      body: body,
      scheduledAt: triggerAt,
      route: route,
    );
  }

  Future<void> cancelEpisodeReminder(int animeId) =>
      cancel(reminderIdForAnime(animeId));

  void dispose() {
    for (final timer in _sessionTimers.values) {
      timer.cancel();
    }
    _sessionTimers.clear();
  }
}

final platformNotificationServiceProvider =
    Provider<PlatformNotificationService>((ref) {
  final svc = PlatformNotificationService();
  ref.onDispose(svc.dispose);
  return svc;
});

final notificationPermissionStatusProvider =
    FutureProvider.autoDispose<NotificationPermissionState>((ref) async {
  return ref.read(platformNotificationServiceProvider).checkPermissionStatus();
});
