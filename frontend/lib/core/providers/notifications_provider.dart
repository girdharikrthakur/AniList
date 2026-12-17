import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

enum AppNotificationType {
  airing,
  watchlistAiring,
  episodeReminder,
  episodeDrop,
  interestMatch,
  blogNews,
  verification,
  sync,
  system,
}

enum NotificationFilterTab {
  all,
  watchlist,
  episodeDrops,
  interests,
  news,
}

class AppNotification {
  final String id;
  final int? serverId;
  final String title;
  final String body;
  final AppNotificationType type;
  final DateTime createdAt;
  final String? route;
  final String? imageUrl;
  final int? animeId;
  final int? postId;
  final bool isRead;

  const AppNotification({
    required this.id,
    this.serverId,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.route,
    this.imageUrl,
    this.animeId,
    this.postId,
    this.isRead = false,
  });

  static AppNotificationType typeFromServerCategory(String? category) =>
      switch (category) {
        'watchlist_airing' => AppNotificationType.watchlistAiring,
        'episode_reminder' => AppNotificationType.episodeReminder,
        'episode_drop' => AppNotificationType.episodeDrop,
        'interest_match' => AppNotificationType.interestMatch,
        'blog_news' => AppNotificationType.blogNews,
        _ => AppNotificationType.system,
      };

  static int? parseAnimeIdFromRoute(String? route) {
    if (route == null || route.isEmpty) return null;
    final match = RegExp(r'^/anime/(\d+)').firstMatch(route.trim());
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  static DateTime _parseServerTimestamp(String? raw) {
    if (raw == null || raw.trim().isEmpty) return DateTime.now();
    final trimmed = raw.trim();
    final hasExplicitZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(trimmed);
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return DateTime.now();
    if (hasExplicitZone) return parsed.toLocal();
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
      parsed.microsecond,
    ).toLocal();
  }

  factory AppNotification.fromServerJson(Map<String, dynamic> json) {
    final idNum = (json['id'] as num?)?.toInt() ?? 0;
    final createdRaw = json['created_at'] as String?;
    final rawRoute = (json['route'] as String?)?.trim();
    final parsedAnimeId =
        (json['anime_id'] as num?)?.toInt() ?? parseAnimeIdFromRoute(rawRoute);
    final resolvedRoute = (rawRoute != null && rawRoute.isNotEmpty)
        ? rawRoute
        : (parsedAnimeId != null
            ? AppRoutes.animeDetailRoute(parsedAnimeId)
            : null);
    return AppNotification(
      id: 'srv_$idNum',
      serverId: idNum,
      title: (json['title'] as String?) ?? 'AniTrack Update',
      body: (json['body'] as String?) ?? '',
      type: typeFromServerCategory(json['category'] as String?),
      createdAt: _parseServerTimestamp(createdRaw),
      route: resolvedRoute,
      imageUrl: resolveMediaUrl(json['image_url']),
      animeId: parsedAnimeId,
      postId: (json['post_id'] as num?)?.toInt(),
      isRead: json['is_read'] as bool? ?? false,
    );
  }

  AppNotification copyWith({
    bool? isRead,
    String? imageUrl,
    int? animeId,
    String? route,
  }) {
    return AppNotification(
      id: id,
      serverId: serverId,
      title: title,
      body: body,
      type: type,
      createdAt: createdAt,
      route: route ?? this.route,
      imageUrl: imageUrl ?? this.imageUrl,
      animeId: animeId ?? this.animeId,
      postId: postId,
      isRead: isRead ?? this.isRead,
    );
  }
}

class NotificationsState {
  final List<AppNotification> items;
  final bool isLoading;
  final bool notificationsEnabled;

  const NotificationsState({
    this.items = const [],
    this.isLoading = false,
    this.notificationsEnabled = true,
  });

  int get unreadCount =>
      notificationsEnabled ? items.where((n) => !n.isRead).length : 0;

  List<AppNotification> filtered(NotificationFilterTab tab) {
    if (!notificationsEnabled) return const [];
    return switch (tab) {
      NotificationFilterTab.all => items,
      NotificationFilterTab.watchlist => items
          .where(
            (n) =>
                n.type == AppNotificationType.airing ||
                n.type == AppNotificationType.watchlistAiring ||
                n.type == AppNotificationType.episodeReminder,
          )
          .toList(),
      NotificationFilterTab.episodeDrops => items
          .where((n) => n.type == AppNotificationType.episodeDrop)
          .toList(),
      NotificationFilterTab.interests => items
          .where((n) => n.type == AppNotificationType.interestMatch)
          .toList(),
      NotificationFilterTab.news => items
          .where((n) => n.type == AppNotificationType.blogNews)
          .toList(),
    };
  }

  NotificationsState copyWith({
    List<AppNotification>? items,
    bool? isLoading,
    bool? notificationsEnabled,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    );
  }
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  final Ref _ref;
  final List<AppNotification> _customItems = [];
  List<AppNotification> _serverItems = [];
  int? _registeredUserId;
  bool _fetching = false;
  DateTime? _lastFetchAt;
  Timer? _pollTimer;
  Map<int, String> _cachedHiveCoverById = const {};
  Map<String, int> _cachedHiveIdByTitle = const {};
  DateTime? _hiveIndexBuiltAt;

  NotificationsNotifier(this._ref) : super(const NotificationsState()) {
    _rebuild();
    Future.microtask(syncFromServer);
  }

  void startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      if (_ref.read(authStateProvider) is Authenticated) {
        unawaited(syncFromServer(force: true));
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    super.dispose();
  }

  String get _readIdsKey {
    final user = _ref.read(currentUserProvider);
    return user != null
        ? 'notifications_read_ids_${user.id}'
        : 'notifications_read_ids_guest';
  }

  String get _dismissedIdsKey {
    final user = _ref.read(currentUserProvider);
    return user != null
        ? 'notifications_dismissed_ids_${user.id}'
        : 'notifications_dismissed_ids_guest';
  }

  String get _osSeenIdsKey {
    final user = _ref.read(currentUserProvider);
    return user != null
        ? 'notifications_os_seen_${user.id}'
        : 'notifications_os_seen_guest';
  }

  Box? _settingsBox() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        return Hive.box(AppConstants.settingsBoxName);
      }
    } catch (_) {}
    return null;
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
    final trimmed = values.length > 300
        ? values.skip(values.length - 300).toList()
        : values.toList();
    await box.put(key, trimmed);
  }

  void refreshFromContext() => _rebuild();

  bool _isTypeAllowed(
    AppNotificationType type,
    FeatureFlagsState flags,
    UserPreferences prefs,
  ) {
    if (!flags.isNotificationsEnabled) return false;
    return switch (type) {
      AppNotificationType.airing ||
      AppNotificationType.watchlistAiring =>
        flags.isWatchlistNotificationsEnabled && prefs.notifyWatchlistEpisodes,
      AppNotificationType.episodeReminder =>
        flags.isScheduleNotificationsEnabled,
      AppNotificationType.episodeDrop =>
        (flags.isWatchlistNotificationsEnabled ||
                flags.isScheduleNotificationsEnabled) &&
            prefs.notifyWatchlistEpisodes,
      AppNotificationType.interestMatch =>
        flags.isInterestNotificationsEnabled && prefs.notifyInterests,
      AppNotificationType.blogNews =>
        flags.isPostNotificationsEnabled && prefs.notifyBlogNews,
      AppNotificationType.sync => false,
      AppNotificationType.verification ||
      AppNotificationType.system =>
        true,
    };
  }

  void _rebuild() {
    final flags = _ref.read(featureFlagsProvider);
    final prefs = _ref.read(userPreferencesProvider);
    if (!flags.isNotificationsEnabled) {
      state = const NotificationsState(
        items: [],
        isLoading: false,
        notificationsEnabled: false,
      );
      return;
    }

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

    // 2. Local fallback watchlist airing alerts if server hasn't already generated them
    final watchlistState = _ref.read(watchlistProvider);
    final scheduleAsync = _ref.read(airingScheduleProvider(0));
    final subs = _ref.read(animeNotificationSubsProvider);
    if (scheduleAsync.hasValue) {
      final watchingIds = watchlistState is WatchlistLoaded
          ? watchlistState.data.items
              .where((e) => e.status == 'WATCHING' || e.status == 'PLAN_TO_WATCH')
              .map((e) => e.animeId)
              .toSet()
          : const <int>{};
      final subscribedIds = subs.subscriptions.keys.toSet();
      final List<AiringScheduleItem> todayAiring = scheduleAsync.value ?? [];
      final now = DateTime.now();
      for (final item in todayAiring) {
        final isSub = subscribedIds.contains(item.animeId);
        final isWatching = watchingIds.contains(item.animeId);
        if (!isSub && !isWatching) continue;
        final isSoon = item.airingDateTime.isAfter(now);
        final notifType = !isSoon
            ? AppNotificationType.episodeDrop
            : isSub
                ? AppNotificationType.episodeReminder
                : AppNotificationType.watchlistAiring;
        if (!_isTypeAllowed(notifType, flags, prefs)) continue;

        final alreadyFromServer = _serverItems.any(
          (s) =>
              s.animeId == item.animeId &&
              (notifType == AppNotificationType.episodeDrop
                  ? s.type == AppNotificationType.episodeDrop
                  : (s.type == AppNotificationType.watchlistAiring ||
                      s.type == AppNotificationType.episodeReminder)),
        );
        if (alreadyFromServer) continue;

        final mins = (item.timeUntilAiring.abs() / 60).round();
        final timing = isSoon
            ? (mins >= 60 ? 'airs in ${(mins / 60).round()}h' : 'airs in ${mins}m')
            : 'out now';
        generated.add(
          AppNotification(
            id: notifType == AppNotificationType.episodeDrop
                ? 'drop_${item.animeId}_ep_${item.episode}'
                : 'airing_${item.animeId}_ep_${item.episode}',
            animeId: item.animeId,
            imageUrl: item.coverImage,
            title: notifType == AppNotificationType.episodeDrop
                ? '${item.displayTitle} • Ep ${item.episode} Dropped'
                : '${item.displayTitle} - Ep ${item.episode}',
            body: notifType == AppNotificationType.episodeDrop
                ? 'New episode drop: Episode ${item.episode} is out now.'
                : isSub
                    ? 'Schedule reminder: Episode ${item.episode} $timing.'
                    : 'Episode ${item.episode} on your Watchlist $timing.',
            type: notifType,
            createdAt: item.airingDateTime,
            route: AppRoutes.animeDetailRoute(item.animeId),
          ),
        );
      }
    }

    // Sync status updates are intentionally suppressed from user notifications.
    _customItems.removeWhere((n) => n.type == AppNotificationType.sync);

    // Merge server + generated + custom while deduplicating by id
    final seenIds = <String>{};
    final merged = <AppNotification>[];
    for (final n in [..._serverItems, ...generated, ..._customItems]) {
      if (!seenIds.add(n.id)) continue;
      if (dismissedIds.contains(n.id)) continue;
      if (!_isTypeAllowed(n.type, flags, prefs)) continue;
      final normalizedImg = resolveMediaUrl(n.imageUrl);
      merged.add(
        n.serverId != null
            ? n.copyWith(
                isRead: n.isRead || readIds.contains(n.id),
                imageUrl: normalizedImg,
              )
            : n.copyWith(
                isRead: readIds.contains(n.id),
                imageUrl: normalizedImg,
              ),
      );
    }

    final enriched = _enrichAnimeMetadata(merged, watchlistState, scheduleAsync);
    enriched.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    state = NotificationsState(
      items: enriched,
      isLoading: false,
      notificationsEnabled: true,
    );
  }

  static String? _extractCandidateTitle(AppNotification item) {
    final raw = item.title.trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('Picked for you:')) {
      return raw.substring('Picked for you:'.length).trim().toLowerCase();
    }
    final epIdx = raw.lastIndexOf(' - Ep ');
    if (epIdx > 0) {
      return raw.substring(0, epIdx).trim().toLowerCase();
    }
    final bulletEpIdx = raw.lastIndexOf(' • Ep ');
    if (bulletEpIdx > 0) {
      return raw.substring(0, bulletEpIdx).trim().toLowerCase();
    }
    return raw.toLowerCase();
  }

  List<AppNotification> _enrichAnimeMetadata(
    List<AppNotification> items,
    WatchlistState watchlistState,
    AsyncValue<List<AiringScheduleItem>> scheduleAsync,
  ) {
    final needsHydration = items.any(
      (n) =>
          n.type != AppNotificationType.verification &&
          n.type != AppNotificationType.blogNews &&
          (n.imageUrl == null ||
              n.imageUrl!.isEmpty ||
              n.animeId == null ||
              n.route == null ||
              n.route!.isEmpty),
    );
    if (!needsHydration) return items;

    final coverById = <int, String>{};
    final idByTitle = <String, int>{};

    void registerAnime({
      required int id,
      String? cover,
      String? titleRomaji,
      String? titleEnglish,
    }) {
      final resolvedCover = resolveMediaUrl(cover);
      if (resolvedCover != null && resolvedCover.isNotEmpty) {
        coverById.putIfAbsent(id, () => resolvedCover);
      }
      if (titleRomaji != null && titleRomaji.trim().isNotEmpty) {
        idByTitle.putIfAbsent(titleRomaji.trim().toLowerCase(), () => id);
      }
      if (titleEnglish != null && titleEnglish.trim().isNotEmpty) {
        idByTitle.putIfAbsent(titleEnglish.trim().toLowerCase(), () => id);
      }
    }

    if (watchlistState is WatchlistLoaded) {
      for (final entry in watchlistState.data.items) {
        registerAnime(
          id: entry.animeId,
          cover: entry.anime.coverImageMedium ?? entry.anime.coverImageLarge,
          titleRomaji: entry.anime.titleRomaji,
          titleEnglish: entry.anime.titleEnglish,
        );
      }
    }
    if (scheduleAsync.hasValue) {
      for (final ep in scheduleAsync.value ?? const <AiringScheduleItem>[]) {
        registerAnime(
          id: ep.animeId,
          cover: ep.coverImage,
          titleRomaji: ep.titleRomaji,
          titleEnglish: ep.titleEnglish,
        );
      }
    }

    // Only touch the Hive catalog index if an item still lacks an ID or cover
    // after checking in-memory watchlist + schedule providers.
    final stillUnresolved = items.any((n) {
      if (n.type == AppNotificationType.verification ||
          n.type == AppNotificationType.blogNews) {
        return false;
      }
      var aid = n.animeId ?? AppNotification.parseAnimeIdFromRoute(n.route);
      if (aid == null) {
        final candidate = _extractCandidateTitle(n);
        if (candidate != null) aid = idByTitle[candidate];
      }
      final hasCover = (n.imageUrl != null && n.imageUrl!.isNotEmpty) ||
          (aid != null && coverById.containsKey(aid));
      final hasRoute =
          (n.route != null && n.route!.trim().isNotEmpty) || aid != null;
      return !hasCover || !hasRoute;
    });

    if (stillUnresolved) {
      final now = DateTime.now();
      final indexStale = _hiveIndexBuiltAt == null ||
          now.difference(_hiveIndexBuiltAt!).inSeconds >= 60;
      if (indexStale) {
        final hiveCovers = <int, String>{};
        final hiveTitles = <String, int>{};
        try {
          for (final rawMap
              in _ref.read(dataCacheServiceProvider).readCachedAnimeMaps()) {
            final id = (rawMap['id'] as num?)?.toInt();
            if (id == null) continue;
            final resolvedCover = resolveMediaUrl(
              (rawMap['cover_image_medium'] ?? rawMap['cover_image_large'])
                  as String?,
            );
            if (resolvedCover != null && resolvedCover.isNotEmpty) {
              hiveCovers.putIfAbsent(id, () => resolvedCover);
            }
            final romaji = rawMap['title_romaji'] as String?;
            if (romaji != null && romaji.trim().isNotEmpty) {
              hiveTitles.putIfAbsent(romaji.trim().toLowerCase(), () => id);
            }
            final english = rawMap['title_english'] as String?;
            if (english != null && english.trim().isNotEmpty) {
              hiveTitles.putIfAbsent(english.trim().toLowerCase(), () => id);
            }
          }
        } catch (_) {}
        _cachedHiveCoverById = hiveCovers;
        _cachedHiveIdByTitle = hiveTitles;
        _hiveIndexBuiltAt = now;
      }
      for (final e in _cachedHiveCoverById.entries) {
        coverById.putIfAbsent(e.key, () => e.value);
      }
      for (final e in _cachedHiveIdByTitle.entries) {
        idByTitle.putIfAbsent(e.key, () => e.value);
      }
    }

    return items.map((n) {
      if (n.type == AppNotificationType.verification ||
          n.type == AppNotificationType.blogNews) {
        return n;
      }
      var aid = n.animeId ?? AppNotification.parseAnimeIdFromRoute(n.route);
      if (aid == null) {
        final candidate = _extractCandidateTitle(n);
        if (candidate != null) {
          aid = idByTitle[candidate];
        }
      }
      final cover = (n.imageUrl != null && n.imageUrl!.isNotEmpty)
          ? n.imageUrl
          : (aid != null ? coverById[aid] : null);
      final route = (n.route != null && n.route!.trim().isNotEmpty)
          ? n.route
          : (aid != null ? AppRoutes.animeDetailRoute(aid) : null);

      if (aid == n.animeId && cover == n.imageUrl && route == n.route) {
        return n;
      }
      return n.copyWith(animeId: aid, imageUrl: cover, route: route);
    }).toList();
  }

  Future<void> syncFromServer({bool force = false}) async {
    if (!mounted) return;
    final flags = _ref.read(featureFlagsProvider);
    if (!flags.isNotificationsEnabled) {
      _serverItems = [];
      _rebuild();
      return;
    }

    final auth = _ref.read(authStateProvider);
    if (auth is! Authenticated) {
      _serverItems = [];
      _registeredUserId = null;
      _rebuild();
      return;
    }

    final now = DateTime.now();
    if (_fetching) return;
    if (!force &&
        _lastFetchAt != null &&
        now.difference(_lastFetchAt!).inSeconds < 10) {
      return;
    }

    _fetching = true;
    _lastFetchAt = now;
    try {
      final dio = _ref.read(dioProvider);
      if (_registeredUserId != auth.user.id) {
        _registeredUserId = auth.user.id;
        unawaited(_registerDeviceEndpoint(auth.user.id));
      }

      final res = await dio.get('/notifications', queryParameters: {'limit': 60});
      if (!mounted) return;
      final data = res.data as Map<String, dynamic>;
      final enabled = data['notifications_enabled'] as bool? ?? true;
      if (!enabled) {
        _serverItems = [];
        state = const NotificationsState(
          items: [],
          isLoading: false,
          notificationsEnabled: false,
        );
        return;
      }

      final rawItems = (data['items'] as List?) ?? const [];
      _serverItems = rawItems
          .whereType<Map<String, dynamic>>()
          .map(AppNotification.fromServerJson)
          .toList();
      _rebuild();
      unawaited(_dispatchNewServerItemsToOs());
    } catch (e) {
      developer.log('Notifications fetch failed: $e', name: 'AniTrack.Notif');
    } finally {
      _fetching = false;
    }
  }

  Future<void> _registerDeviceEndpoint(int userId) async {
    try {
      final platformSvc = _ref.read(platformNotificationServiceProvider);
      final plat = platformSvc.platformKey;
      final dio = _ref.read(dioProvider);
      await dio.post(
        '/notifications/devices',
        data: {
          'platform': plat,
          'push_token': 'local_${plat}_user_$userId',
          'device_name': 'AniTrack ($plat)',
        },
      );
    } catch (e) {
      developer.log('Device registration skipped: $e', name: 'AniTrack.Notif');
    }
  }

  Future<void> _dispatchNewServerItemsToOs() async {
    final flags = _ref.read(featureFlagsProvider);
    final prefs = _ref.read(userPreferencesProvider);
    if (!flags.isOsNotificationsEnabled || !prefs.notifyOsPopups) return;

    final seen = _readSet(_osSeenIdsKey);
    final platformSvc = _ref.read(platformNotificationServiceProvider);
    final cutoff = DateTime.now().subtract(const Duration(hours: 2));

    var popped = 0;
    for (final item in state.items) {
      if (item.serverId == null || item.isRead || seen.contains(item.id)) {
        continue;
      }
      seen.add(item.id);
      if (item.createdAt.isBefore(cutoff)) continue;
      if (popped >= 3) continue;
      popped += 1;

      final channelId = switch (item.type) {
        AppNotificationType.watchlistAiring ||
        AppNotificationType.episodeReminder ||
        AppNotificationType.episodeDrop ||
        AppNotificationType.airing =>
          'anitrack_watchlist',
        AppNotificationType.interestMatch => 'anitrack_interests',
        AppNotificationType.blogNews => 'anitrack_news',
        _ => 'anitrack_alerts',
      };

      await platformSvc.showInstant(
        id: item.serverId! & 0x7fffffff,
        title: item.title,
        body: item.body,
        route: item.route,
        channelId: channelId,
      );
    }

    if (seen.isNotEmpty) {
      await _saveSet(_osSeenIdsKey, seen);
    }
  }

  Future<void> pushNotification(AppNotification notification) async {
    _customItems.removeWhere((n) => n.id == notification.id);
    _customItems.insert(0, notification);
    _rebuild();
  }

  Future<void> markRead(String id) async {
    final readIds = _readSet(_readIdsKey)..add(id);
    await _saveSet(_readIdsKey, readIds);
    AppNotification? match;
    for (final item in _serverItems) {
      if (item.id == id) {
        match = item;
        break;
      }
    }
    _serverItems = _serverItems
        .map((item) => item.id == id ? item.copyWith(isRead: true) : item)
        .toList();
    _rebuild();

    if (match?.serverId != null && _ref.read(authStateProvider) is Authenticated) {
      try {
        await _ref
            .read(dioProvider)
            .post('/notifications/${match!.serverId}/read');
      } catch (e) {
        developer.log('Mark read API failed: $e', name: 'AniTrack.Notif');
      }
    }
  }

  Future<void> markAllRead() async {
    final readIds = _readSet(_readIdsKey)
      ..addAll(state.items.map((e) => e.id));
    await _saveSet(_readIdsKey, readIds);
    _serverItems =
        _serverItems.map((item) => item.copyWith(isRead: true)).toList();
    _rebuild();

    if (_ref.read(authStateProvider) is Authenticated) {
      try {
        await _ref.read(dioProvider).post('/notifications/read-all');
      } catch (e) {
        developer.log('Mark all read API failed: $e', name: 'AniTrack.Notif');
      }
    }
  }

  Future<void> dismiss(String id) async {
    final dismissedIds = _readSet(_dismissedIdsKey)..add(id);
    await _saveSet(_dismissedIdsKey, dismissedIds);
    AppNotification? match;
    for (final item in _serverItems) {
      if (item.id == id) {
        match = item;
        break;
      }
    }
    _serverItems.removeWhere((n) => n.id == id);
    _customItems.removeWhere((n) => n.id == id);
    _rebuild();

    if (match?.serverId != null && _ref.read(authStateProvider) is Authenticated) {
      try {
        await _ref.read(dioProvider).delete('/notifications/${match!.serverId}');
      } catch (e) {
        developer.log('Delete notification failed: $e', name: 'AniTrack.Notif');
      }
    }
  }

  Future<void> clearAll() async {
    final dismissedIds = _readSet(_dismissedIdsKey)
      ..addAll(state.items.map((e) => e.id));
    await _saveSet(_dismissedIdsKey, dismissedIds);
    final serverIdsToDelete =
        _serverItems.map((e) => e.serverId).whereType<int>().toList();
    _serverItems.clear();
    _customItems.clear();
    _rebuild();

    if (_ref.read(authStateProvider) is Authenticated) {
      final dio = _ref.read(dioProvider);
      for (final sid in serverIdsToDelete) {
        try {
          await dio.delete('/notifications/$sid');
        } catch (_) {}
      }
    }
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  final notifier = NotificationsNotifier(ref);
  notifier.startPolling();
  ref.listen(currentUserProvider, (prev, next) {
    notifier.refreshFromContext();
    if (prev?.id != next?.id) {
      unawaited(notifier.syncFromServer(force: true));
    }
  });
  ref.listen(featureFlagsProvider, (_, _) {
    notifier.refreshFromContext();
  });
  ref.listen(userPreferencesProvider, (_, _) {
    notifier.refreshFromContext();
  });
  ref.listen(watchlistProvider, (_, _) => notifier.refreshFromContext());
  ref.listen(airingScheduleProvider(0), (_, _) => notifier.refreshFromContext());
  ref.listen(animeNotificationSubsProvider, (_, _) => notifier.refreshFromContext());
  ref.listen(dataSyncProvider, (prev, next) {
    notifier.refreshFromContext();
    if (prev?.timestamps.userTimestamp != next.timestamps.userTimestamp ||
        prev?.timestamps.communityTimestamp !=
            next.timestamps.communityTimestamp ||
        prev?.lastSyncedRefreshAt != next.lastSyncedRefreshAt) {
      unawaited(notifier.syncFromServer(force: true));
    }
  });
  return notifier;
});

class AnimeNotificationSubscription {
  final int animeId;
  final bool notifyEpisodes;
  final bool notifyPremiere;
  final int leadMinutes;
  final DateTime createdAt;

  const AnimeNotificationSubscription({
    required this.animeId,
    this.notifyEpisodes = true,
    this.notifyPremiere = true,
    this.leadMinutes = 15,
    required this.createdAt,
  });

  factory AnimeNotificationSubscription.fromJson(Map<String, dynamic> json) {
    final rawCreated = json['created_at'] as String?;
    return AnimeNotificationSubscription(
      animeId: (json['anime_id'] as num).toInt(),
      notifyEpisodes: json['notify_episodes'] as bool? ?? true,
      notifyPremiere: json['notify_premiere'] as bool? ?? true,
      leadMinutes: (json['lead_minutes'] as num?)?.toInt() ?? 15,
      createdAt: (rawCreated != null ? DateTime.tryParse(rawCreated) : null)
              ?.toLocal() ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'anime_id': animeId,
        'notify_episodes': notifyEpisodes,
        'notify_premiere': notifyPremiere,
        'lead_minutes': leadMinutes,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

class AnimeNotificationSubsState {
  final Map<int, AnimeNotificationSubscription> subscriptions;
  final bool isLoading;

  const AnimeNotificationSubsState({
    this.subscriptions = const {},
    this.isLoading = false,
  });

  bool isSubscribed(int animeId) => subscriptions.containsKey(animeId);
}

class AnimeNotificationSubsNotifier
    extends StateNotifier<AnimeNotificationSubsState> {
  final Ref _ref;
  final Set<String> _dispatchedScheduleReminders = {};

  AnimeNotificationSubsNotifier(this._ref)
      : super(const AnimeNotificationSubsState()) {
    _loadLocal();
    Future.microtask(syncFromServer);
  }

  String get _storageKey {
    final user = _ref.read(currentUserProvider);
    return user != null
        ? 'anime_notification_subs_${user.id}'
        : 'anime_notification_subs_guest';
  }

  Box? _settingsBox() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        return Hive.box(AppConstants.settingsBoxName);
      }
    } catch (_) {}
    return null;
  }

  void _loadLocal() {
    final box = _settingsBox();
    if (box == null) {
      state = const AnimeNotificationSubsState();
      return;
    }
    try {
      final raw = box.get(_storageKey);
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final map = <int, AnimeNotificationSubscription>{};
          for (final item in decoded.whereType<Map>()) {
            final sub = AnimeNotificationSubscription.fromJson(
              Map<String, dynamic>.from(item),
            );
            map[sub.animeId] = sub;
          }
          state = AnimeNotificationSubsState(subscriptions: map);
          return;
        }
      }
      state = const AnimeNotificationSubsState();
    } catch (e) {
      developer.log('Load local anime subs failed: $e', name: 'AniTrack.Notif');
      state = const AnimeNotificationSubsState();
    }
  }

  Future<void> _persistLocal(
    Map<int, AnimeNotificationSubscription> map,
  ) async {
    final box = _settingsBox();
    if (box == null) return;
    final list = map.values.map((e) => e.toJson()).toList();
    await box.put(_storageKey, jsonEncode(list));
  }

  Future<void> syncFromServer() async {
    if (!mounted) return;
    final flags = _ref.read(featureFlagsProvider);
    if (!flags.isNotificationsEnabled) {
      state = const AnimeNotificationSubsState();
      return;
    }

    if (_ref.read(authStateProvider) is! Authenticated) {
      _loadLocal();
      return;
    }

    state = AnimeNotificationSubsState(
      subscriptions: state.subscriptions,
      isLoading: true,
    );
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.get('/notifications/subscriptions');
      if (!mounted) return;
      final data = res.data as Map<String, dynamic>;
      final rawItems = (data['items'] as List?) ?? const [];
      final map = <int, AnimeNotificationSubscription>{};
      for (final item in rawItems.whereType<Map<String, dynamic>>()) {
        final sub = AnimeNotificationSubscription.fromJson(item);
        map[sub.animeId] = sub;
      }
      await _persistLocal(map);
      state = AnimeNotificationSubsState(subscriptions: map, isLoading: false);
    } catch (e) {
      developer.log('Sync anime subs failed: $e', name: 'AniTrack.Notif');
      if (mounted) {
        state = AnimeNotificationSubsState(
          subscriptions: state.subscriptions,
          isLoading: false,
        );
      }
    }
  }

  /// Toggles notification bell alert for [animeId]. Returns true if now subscribed.
  Future<bool> toggleSubscription({
    required int animeId,
    required String animeTitle,
    int? episode,
    DateTime? airingAt,
    String? route,
  }) async {
    final flags = _ref.read(featureFlagsProvider);
    if (!flags.isNotificationsEnabled || !flags.isNotificationCardBellEnabled) {
      return state.isSubscribed(animeId);
    }

    final prefs = _ref.read(userPreferencesProvider);
    final platformSvc = _ref.read(platformNotificationServiceProvider);
    final wasSubscribed = state.isSubscribed(animeId);
    final updated = Map<int, AnimeNotificationSubscription>.from(
      state.subscriptions,
    );

    if (wasSubscribed) {
      updated.remove(animeId);
      state = AnimeNotificationSubsState(subscriptions: updated);
      await _persistLocal(updated);
      unawaited(platformSvc.cancelEpisodeReminder(animeId));

      if (_ref.read(authStateProvider) is Authenticated) {
        try {
          await _ref
              .read(dioProvider)
              .delete('/notifications/subscriptions/$animeId');
        } catch (e) {
          developer.log('Unsubscribe API failed: $e', name: 'AniTrack.Notif');
        }
      }
      return false;
    }

    final leadMinutes = prefs.notifyLeadMinutes;
    final sub = AnimeNotificationSubscription(
      animeId: animeId,
      leadMinutes: leadMinutes,
      createdAt: DateTime.now(),
    );
    updated[animeId] = sub;
    state = AnimeNotificationSubsState(subscriptions: updated);
    await _persistLocal(updated);

    if (flags.isOsNotificationsEnabled && prefs.notifyOsPopups) {
      await platformSvc.requestPermission();
      if (airingAt != null && airingAt.isAfter(DateTime.now())) {
        final epLabel = episode != null ? ' - Episode $episode' : '';
        await platformSvc.scheduleEpisodeReminder(
          animeId: animeId,
          title: '$animeTitle$epLabel',
          body: leadMinutes > 0
              ? 'Airing in $leadMinutes minutes on AniTrack.'
              : 'New episode is airing now!',
          airingAt: airingAt,
          leadMinutes: leadMinutes,
          route: route ?? AppRoutes.animeDetailRoute(animeId),
        );
      }
    }

    if (_ref.read(authStateProvider) is Authenticated) {
      try {
        await _ref.read(dioProvider).put(
          '/notifications/subscriptions/$animeId',
          data: {
            'notify_episodes': true,
            'notify_premiere': true,
            'lead_minutes': leadMinutes,
          },
        );
      } catch (e) {
        developer.log('Subscribe API failed: $e', name: 'AniTrack.Notif');
      }
    }
    return true;
  }

  Future<void> syncScheduleReminders(List<AiringScheduleItem> items) async {
    final flags = _ref.read(featureFlagsProvider);
    final prefs = _ref.read(userPreferencesProvider);
    if (!flags.isOsNotificationsEnabled ||
        !flags.isScheduleNotificationsEnabled ||
        !prefs.notifyOsPopups) {
      return;
    }

    final platformSvc = _ref.read(platformNotificationServiceProvider);
    final now = DateTime.now();
    for (final item in items) {
      final sub = state.subscriptions[item.animeId];
      if (sub == null) continue;
      if (!item.airingDateTime.isAfter(now)) continue;
      final triggerAt = item.airingDateTime.subtract(
        Duration(minutes: prefs.notifyLeadMinutes),
      );
      final reminderKey = '${item.animeId}_ep_${item.episode}';
      if (!triggerAt.isAfter(now)) {
        if (!_dispatchedScheduleReminders.add(reminderKey)) {
          continue;
        }
      }
      await platformSvc.scheduleEpisodeReminder(
        animeId: item.animeId,
        title: '${item.displayTitle} - Episode ${item.episode}',
        body: prefs.notifyLeadMinutes > 0
            ? 'Airing in ${prefs.notifyLeadMinutes} minutes.'
            : 'Episode ${item.episode} is airing now!',
        airingAt: item.airingDateTime,
        leadMinutes: prefs.notifyLeadMinutes,
        route: AppRoutes.animeDetailRoute(item.animeId),
      );
    }
  }
}

final animeNotificationSubsProvider = StateNotifierProvider<
    AnimeNotificationSubsNotifier, AnimeNotificationSubsState>((ref) {
  final notifier = AnimeNotificationSubsNotifier(ref);
  ref.listen(currentUserProvider, (prev, next) {
    if (prev?.id != next?.id) {
      unawaited(notifier.syncFromServer());
    }
  });
  ref.listen(airingScheduleProvider(0), (_, next) {
    final items = next.valueOrNull;
    if (items != null && items.isNotEmpty) {
      unawaited(notifier.syncScheduleReminders(items));
    }
  });
  return notifier;
});
