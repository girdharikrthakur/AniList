import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/models/scrobble_models.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';

class ScrobbleState {
  final bool isLoading;
  final List<ScrobbleTokenItem> tokens;
  final List<ScrobbleWebhookItem> webhooks;
  final List<ScrobbleEventItem> events;
  final List<ScrobbleMappingItem> mappings;
  final int pendingCount;
  final String? error;

  const ScrobbleState({
    this.isLoading = false,
    this.tokens = const [],
    this.webhooks = const [],
    this.events = const [],
    this.mappings = const [],
    this.pendingCount = 0,
    this.error,
  });

  ScrobbleState copyWith({
    bool? isLoading,
    List<ScrobbleTokenItem>? tokens,
    List<ScrobbleWebhookItem>? webhooks,
    List<ScrobbleEventItem>? events,
    List<ScrobbleMappingItem>? mappings,
    int? pendingCount,
    String? error,
    bool clearError = false,
  }) {
    return ScrobbleState(
      isLoading: isLoading ?? this.isLoading,
      tokens: tokens ?? this.tokens,
      webhooks: webhooks ?? this.webhooks,
      events: events ?? this.events,
      mappings: mappings ?? this.mappings,
      pendingCount: pendingCount ?? this.pendingCount,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class ScrobbleNotifier extends StateNotifier<ScrobbleState> {
  final Dio _dio;
  final Ref _ref;

  ScrobbleNotifier(this._dio, this._ref) : super(const ScrobbleState()) {
    if (_ref.read(isAuthenticatedProvider)) {
      Future.microtask(refreshAll);
    }
    _ref.listen(isAuthenticatedProvider, (_, next) {
      if (next) {
        refreshAll();
      } else {
        state = const ScrobbleState();
      }
    });
  }

  Future<void> refreshAll() async {
    if (!_ref.read(isAuthenticatedProvider)) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        _dio.get('/scrobble/tokens'),
        _dio.get('/scrobble/webhooks'),
        _dio.get('/scrobble/events', queryParameters: {'limit': 50}),
        _dio.get('/scrobble/mappings'),
      ]);

      final tokens = (results[0].data as List)
          .whereType<Map>()
          .map((e) => ScrobbleTokenItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final webhooks = (results[1].data as List)
          .whereType<Map>()
          .map((e) => ScrobbleWebhookItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final eventsMap = Map<String, dynamic>.from(results[2].data as Map);
      final events = ((eventsMap['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => ScrobbleEventItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final pendingCount = (eventsMap['pending_count'] as num?)?.toInt() ?? 0;
      final mappings = (results[3].data as List)
          .whereType<Map>()
          .map((e) => ScrobbleMappingItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        tokens: tokens,
        webhooks: webhooks,
        events: events,
        mappings: mappings,
        pendingCount: pendingCount,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: AppErrorFormatter.format(e).message,
      );
    }
  }

  Future<ScrobbleTokenCreated?> createToken({
    required String name,
    int? expiresInDays,
  }) async {
    try {
      final res = await _dio.post(
        '/scrobble/tokens',
        data: {
          'name': name.trim(),
          'expires_in_days': expiresInDays,
        },
      );
      final created = ScrobbleTokenCreated.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
      state = state.copyWith(tokens: [created, ...state.tokens], clearError: true);
      return created;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return null;
    }
  }

  Future<bool> revokeToken(int tokenId) async {
    try {
      await _dio.delete('/scrobble/tokens/$tokenId');
      state = state.copyWith(
        tokens: state.tokens
            .map((t) => t.id == tokenId
                ? ScrobbleTokenItem(
                    id: t.id,
                    name: t.name,
                    tokenPrefix: t.tokenPrefix,
                    scopes: t.scopes,
                    isRevoked: true,
                    expiresAt: t.expiresAt,
                    lastUsedAt: t.lastUsedAt,
                    createdAt: t.createdAt,
                  )
                : t)
            .toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return false;
    }
  }

  Future<ScrobbleWebhookCreated?> createWebhook({
    required String provider,
    required String label,
  }) async {
    try {
      final res = await _dio.post(
        '/scrobble/webhooks',
        data: {'provider': provider, 'label': label.trim()},
      );
      final created = ScrobbleWebhookCreated.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
      state = state.copyWith(webhooks: [created, ...state.webhooks], clearError: true);
      return created;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return null;
    }
  }

  Future<bool> deleteWebhook(int integrationId) async {
    try {
      await _dio.delete('/scrobble/webhooks/$integrationId');
      state = state.copyWith(
        webhooks: state.webhooks.where((w) => w.id != integrationId).toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return false;
    }
  }

  Future<ScrobbleEventItem?> ingestPlaybackEvent({
    required String provider,
    required String rawTitle,
    required int episodeNumber,
    required double progressPercent,
    required int watchedSeconds,
    int? durationSeconds,
    String? providerSeriesId,
    String? providerUrl,
    int? seasonNumber,
    int? animeIdHint,
    required String idempotencyKey,
  }) async {
    try {
      final res = await _dio.post(
        '/scrobble/events',
        data: {
          'provider': provider,
          'provider_series_id': providerSeriesId,
          'provider_url': providerUrl,
          'raw_title': rawTitle,
          'season_number': seasonNumber,
          'episode_number': episodeNumber,
          'progress_percent': progressPercent,
          'watched_seconds': watchedSeconds,
          'duration_seconds': durationSeconds,
          'idempotency_key': idempotencyKey,
          'event_type': progressPercent >= 98.0 ? 'ended' : 'progress',
          'anime_id_hint': animeIdHint,
        },
      );
      final event = ScrobbleEventItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
      await refreshAll();
      if (event.status == 'APPLIED') {
        await _ref.read(watchlistProvider.notifier).fetchWatchlist(force: true);
      }
      return event;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return null;
    }
  }

  Future<bool> confirmPendingEvent({
    required int eventId,
    required int animeId,
    bool saveMapping = true,
    int episodeOffset = 0,
  }) async {
    try {
      await _dio.post(
        '/scrobble/events/$eventId/confirm',
        data: {
          'anime_id': animeId,
          'save_mapping': saveMapping,
          'episode_offset': episodeOffset,
        },
      );
      await refreshAll();
      await _ref.read(watchlistProvider.notifier).fetchWatchlist(force: true);
      return true;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return false;
    }
  }

  Future<bool> revertEvent(int eventId) async {
    try {
      await _dio.post('/scrobble/events/$eventId/revert');
      await refreshAll();
      await _ref.read(watchlistProvider.notifier).fetchWatchlist(force: true);
      return true;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return false;
    }
  }

  Future<bool> deleteMapping(int mappingId) async {
    try {
      await _dio.delete('/scrobble/mappings/$mappingId');
      state = state.copyWith(
        mappings: state.mappings.where((m) => m.id != mappingId).toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: AppErrorFormatter.format(e).message);
      return false;
    }
  }
}

final scrobbleProvider =
    StateNotifierProvider<ScrobbleNotifier, ScrobbleState>((ref) {
  return ScrobbleNotifier(ref.watch(dioProvider), ref);
});
