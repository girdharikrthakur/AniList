import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';

enum AppNotificationType {
  airing,
  verification,
  sync,
  system,
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final AppNotificationType type;
  final DateTime createdAt;
  final String? route;
  final bool isRead;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.route,
    this.isRead = false,
  });

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      title: title,
      body: body,
      type: type,
      createdAt: createdAt,
      route: route,
      isRead: isRead ?? this.isRead,
    );
  }
}

class NotificationsState {
  final List<AppNotification> items;

  const NotificationsState({this.items = const []});

  int get unreadCount => items.where((n) => !n.isRead).length;
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  static const _readIdsKey = 'notifications_read_ids';
  static const _dismissedIdsKey = 'notifications_dismissed_ids';

  final Ref _ref;
  final List<AppNotification> _customItems = [];
  DateTime? _lastObservedSyncAt;

  NotificationsNotifier(this._ref) : super(const NotificationsState()) {
    _rebuild();
  }

  Box? _settingsBox() {
    if (!Hive.isBoxOpen(AppConstants.settingsBoxName)) return null;
    return Hive.box(AppConstants.settingsBoxName);
  }

  Set<String> _readSet(String key) {
    final raw = _settingsBox()?.get(key);
    if (raw is List) {
      return raw.map((e) => e.toString()).toSet();
    }
    return <String>{};
  }

  Future<void> _saveSet(String key, Set<String> values) async {
    final box = _settingsBox();
    if (box == null) return;
    await box.put(key, values.toList());
  }

  void refreshFromContext() => _rebuild();

  void _rebuild() {
    final readIds = _readSet(_readIdsKey);
    final dismissedIds = _readSet(_dismissedIdsKey);
    final generated = <AppNotification>[];

    // 1. Account email verification reminder
    final user = _ref.read(currentUserProvider);
    if (user != null && !user.isVerified) {
      generated.add(
        AppNotification(
          id: 'verify_email_${user.id}',
          title: 'Verify your email address',
          body: 'Confirm ${user.email} with a 6-digit OTP to secure your account.',
          type: AppNotificationType.verification,
          createdAt: DateTime.now(),
          route: '${AppRoutes.verifyEmail}?send=1',
        ),
      );
    }

    // 2. Watchlist airing alerts from today's schedule
    final watchlistState = _ref.read(watchlistProvider);
    final scheduleAsync = _ref.read(airingScheduleProvider(0));
    if (watchlistState is WatchlistLoaded && scheduleAsync.hasValue) {
      final watchingIds = watchlistState.data.items
          .where((e) => e.status == 'WATCHING')
          .map((e) => e.animeId)
          .toSet();
      final List<AiringScheduleItem> todayAiring = scheduleAsync.value ?? [];
      for (final item in todayAiring) {
        if (watchingIds.contains(item.animeId)) {
          final isSoon = item.timeUntilAiring > 0;
          final mins = (item.timeUntilAiring.abs() / 60).round();
          final timing = isSoon
              ? (mins >= 60 ? 'airs in ${(mins / 60).round()}h' : 'airs in ${mins}m')
              : 'aired recently';
          generated.add(
            AppNotification(
              id: 'airing_${item.animeId}_ep_${item.episode}',
              title: '${item.displayTitle} • Ep ${item.episode}',
              body: 'Episode ${item.episode} on your Watching list $timing.',
              type: AppNotificationType.airing,
              createdAt: item.airingDateTime,
              route: AppRoutes.animeDetailRoute(item.animeId),
            ),
          );
        }
      }
    }

    // 3. Catalog sync update notification
    final syncState = _ref.read(dataSyncProvider);
    final syncedAt = syncState.lastSyncedRefreshAt;
    if (syncedAt != null && syncedAt != _lastObservedSyncAt) {
      _lastObservedSyncAt = syncedAt;
      _customItems.removeWhere((n) => n.type == AppNotificationType.sync);
      _customItems.insert(
        0,
        AppNotification(
          id: 'sync_${syncedAt.millisecondsSinceEpoch}',
          title: 'Catalog & feed updated',
          body: 'Fresh anime schedules and community updates were synced.',
          type: AppNotificationType.sync,
          createdAt: syncedAt,
        ),
      );
    }

    final merged = <AppNotification>[
      ...generated,
      ..._customItems,
    ]
        .where((n) => !dismissedIds.contains(n.id))
        .map((n) => n.copyWith(isRead: readIds.contains(n.id)))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    state = NotificationsState(items: merged);
  }

  Future<void> pushNotification(AppNotification notification) async {
    _customItems.removeWhere((n) => n.id == notification.id);
    _customItems.insert(0, notification);
    _rebuild();
  }

  Future<void> markRead(String id) async {
    final readIds = _readSet(_readIdsKey)..add(id);
    await _saveSet(_readIdsKey, readIds);
    _rebuild();
  }

  Future<void> markAllRead() async {
    final readIds = _readSet(_readIdsKey)
      ..addAll(state.items.map((e) => e.id));
    await _saveSet(_readIdsKey, readIds);
    _rebuild();
  }

  Future<void> dismiss(String id) async {
    final dismissedIds = _dismissedIdsKeySet()..add(id);
    await _saveSet(_dismissedIdsKey, dismissedIds);
    _customItems.removeWhere((n) => n.id == id);
    _rebuild();
  }

  Set<String> _dismissedIdsKeySet() => _readSet(_dismissedIdsKey);

  Future<void> clearAll() async {
    final dismissedIds = _dismissedIdsKeySet()
      ..addAll(state.items.map((e) => e.id));
    await _saveSet(_dismissedIdsKey, dismissedIds);
    _customItems.clear();
    _rebuild();
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  final notifier = NotificationsNotifier(ref);
  ref.listen(currentUserProvider, (_, _) => notifier.refreshFromContext());
  ref.listen(watchlistProvider, (_, _) => notifier.refreshFromContext());
  ref.listen(airingScheduleProvider(0), (_, _) => notifier.refreshFromContext());
  ref.listen(dataSyncProvider, (_, _) => notifier.refreshFromContext());
  return notifier;
});
