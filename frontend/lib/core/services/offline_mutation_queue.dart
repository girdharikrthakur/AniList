import 'dart:convert';
import 'dart:developer' as developer;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';

enum OfflineWatchlistOpType {
  add('add'),
  update('update'),
  delete('delete');

  final String wireName;
  const OfflineWatchlistOpType(this.wireName);

  static OfflineWatchlistOpType fromWire(String? raw) {
    return OfflineWatchlistOpType.values.firstWhere(
      (e) => e.wireName == raw,
      orElse: () => OfflineWatchlistOpType.update,
    );
  }
}

class OfflineWatchlistMutation {
  final int animeId;
  final int? userId;
  final OfflineWatchlistOpType op;
  final Map<String, dynamic> payload;
  final DateTime queuedAt;
  final int retryCount;

  const OfflineWatchlistMutation({
    required this.animeId,
    this.userId,
    required this.op,
    required this.payload,
    required this.queuedAt,
    this.retryCount = 0,
  });

  OfflineWatchlistMutation copyWith({
    OfflineWatchlistOpType? op,
    int? userId,
    Map<String, dynamic>? payload,
    DateTime? queuedAt,
    int? retryCount,
  }) {
    return OfflineWatchlistMutation(
      animeId: animeId,
      userId: userId ?? this.userId,
      op: op ?? this.op,
      payload: payload ?? this.payload,
      queuedAt: queuedAt ?? this.queuedAt,
      retryCount: retryCount ?? this.retryCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'anime_id': animeId,
        if (userId != null) 'user_id': userId,
        'op': op.wireName,
        'payload': payload,
        'queued_at': queuedAt.toUtc().toIso8601String(),
        'retry_count': retryCount,
      };

  factory OfflineWatchlistMutation.fromJson(Map<String, dynamic> json) {
    return OfflineWatchlistMutation(
      animeId: (json['anime_id'] as num).toInt(),
      userId: (json['user_id'] as num?)?.toInt(),
      op: OfflineWatchlistOpType.fromWire(json['op'] as String?),
      payload: Map<String, dynamic>.from(
        (json['payload'] as Map?) ?? const {},
      ),
      queuedAt: DateTime.tryParse(json['queued_at'] as String? ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class OfflineQueueReplayResult {
  final int replayedCount;
  final int droppedClientErrors;
  final int remainingCount;
  final List<Map<String, dynamic>> serverUpdatedEntries;
  final List<int> deletedAnimeIds;

  const OfflineQueueReplayResult({
    this.replayedCount = 0,
    this.droppedClientErrors = 0,
    this.remainingCount = 0,
    this.serverUpdatedEntries = const [],
    this.deletedAnimeIds = const [],
  });
}

/// Persistent Hive-backed offline mutation queue for Watchlist add/update/delete operations.
/// Automatically coalesces sequential edits for the same [animeId] so offline `+1` taps
/// never create duplicate sync operations.
class OfflineMutationQueue {
  static const _queueKey = 'watchlist_pending_ops_v1';
  final Box? _boxOverride;
  Future<void> _lockTail = Future<void>.value();

  OfflineMutationQueue({Box? queueBox}) : _boxOverride = queueBox;

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final next = _lockTail.then((_) => action());
    _lockTail = next.then((_) {}, onError: (_) {});
    return next;
  }

  Box? _box() {
    if (_boxOverride != null) return _boxOverride;
    try {
      if (Hive.isBoxOpen(AppConstants.offlineQueueBoxName)) {
        return Hive.box(AppConstants.offlineQueueBoxName);
      }
    } catch (_) {}
    return null;
  }

  List<OfflineWatchlistMutation> loadAll() {
    final box = _box();
    if (box == null) return const [];
    final raw = box.get(_queueKey);
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => OfflineWatchlistMutation.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveAll(List<OfflineWatchlistMutation> ops) async {
    final box = _box();
    if (box == null) return;
    try {
      if (ops.isEmpty) {
        await box.delete(_queueKey);
      } else {
        await box.put(
          _queueKey,
          jsonEncode(ops.map((e) => e.toJson()).toList()),
        );
      }
    } catch (e) {
      developer.log('Failed saving offline queue: $e', name: 'AniTrack.OfflineQueue');
    }
  }

  Set<int> pendingAnimeIds() => loadAll().map((e) => e.animeId).toSet();
  int get pendingCount => loadAll().length;

  int pendingCountForUser(int? userId) {
    final ops = loadAll();
    if (userId == null) return ops.length;
    return ops.where((e) => e.userId == null || e.userId == userId).length;
  }

  Future<void> enqueue(OfflineWatchlistMutation incoming) => _synchronized(() async {
    final ops = List<OfflineWatchlistMutation>.from(loadAll());
    final idx = ops.indexWhere((e) => e.animeId == incoming.animeId);
    if (idx == -1) {
      ops.add(incoming);
      await _saveAll(ops);
      return;
    }

    final existing = ops[idx];
    final effectiveUserId = incoming.userId ?? existing.userId;
    switch (incoming.op) {
      case OfflineWatchlistOpType.add:
        ops[idx] = existing.copyWith(
          op: OfflineWatchlistOpType.add,
          userId: effectiveUserId,
          payload: {...existing.payload, ...incoming.payload},
          queuedAt: incoming.queuedAt,
        );
      case OfflineWatchlistOpType.update:
        // Merge into existing add OR update so multiple +1 increments collapse to one request
        ops[idx] = existing.copyWith(
          op: existing.op == OfflineWatchlistOpType.add
              ? OfflineWatchlistOpType.add
              : OfflineWatchlistOpType.update,
          userId: effectiveUserId,
          payload: {...existing.payload, ...incoming.payload},
          queuedAt: incoming.queuedAt,
        );
      case OfflineWatchlistOpType.delete:
        if (existing.op == OfflineWatchlistOpType.add) {
          // Created offline then deleted before ever reaching server: cancel cleanly
          ops.removeAt(idx);
        } else {
          ops[idx] = incoming.copyWith(userId: effectiveUserId);
        }
    }
    await _saveAll(ops);
  });

  Future<void> clearAll() => _synchronized(() => _saveAll(const []));

  /// Remove pending mutations belonging to [userId] (e.g. explicit logout/delete)
  /// while leaving any other user's scoped entries intact.
  Future<void> clearForUser(int userId) => _synchronized(() async {
    final retained = loadAll()
        .where((op) => op.userId != null && op.userId != userId)
        .toList();
    await _saveAll(retained);
  });

  /// Remove pending mutations belonging to accounts other than [activeUserId]
  /// so a new login on a shared device never inherits or replays prior user ops.
  Future<void> clearForOtherUsers(int activeUserId) => _synchronized(() async {
    final retained = loadAll()
        .where((op) => op.userId == null || op.userId == activeUserId)
        .toList();
    await _saveAll(retained);
  });

  static bool _isRetryableDioError(DioException e) {
    final code = e.response?.statusCode;
    if (code == null) return true; // offline, DNS, socket, timeout
    if (code == 408 || code == 429 || code >= 500) return true;
    return false;
  }

  Future<OfflineQueueReplayResult> replay(Dio dio, {int? currentUserId}) =>
      _synchronized(() async {
    final ops = List<OfflineWatchlistMutation>.from(loadAll());
    if (ops.isEmpty) {
      return const OfflineQueueReplayResult();
    }

    var replayed = 0;
    var dropped = 0;
    final updatedEntries = <Map<String, dynamic>>[];
    final deletedIds = <int>[];
    final remaining = <OfflineWatchlistMutation>[];
    var stopForConnectivity = false;

    for (var i = 0; i < ops.length; i++) {
      final item = ops[i];
      // Prevent cross-account leakage if an orphaned entry from another user persisted
      if (currentUserId != null &&
          item.userId != null &&
          item.userId != currentUserId) {
        dropped++;
        continue;
      }
      if (stopForConnectivity) {
        remaining.add(item);
        continue;
      }

      try {
        if (item.op == OfflineWatchlistOpType.add) {
          final body = <String, dynamic>{
            'anime_id': item.animeId,
            ...item.payload,
          };
          final res = await dio.post('/watchlist', data: body);
          if (res.data is Map) {
            updatedEntries.add(Map<String, dynamic>.from(res.data as Map));
          }
          replayed++;
        } else if (item.op == OfflineWatchlistOpType.update) {
          final res = await dio.patch(
            '/watchlist/${item.animeId}',
            data: item.payload,
          );
          if (res.data is Map) {
            updatedEntries.add(Map<String, dynamic>.from(res.data as Map));
          }
          replayed++;
        } else {
          await dio.delete('/watchlist/${item.animeId}');
          deletedIds.add(item.animeId);
          replayed++;
        }
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (item.op == OfflineWatchlistOpType.add && status == 409) {
          // Entry already existed server-side; downgrade to PATCH on next pass
          try {
            final patchBody = Map<String, dynamic>.from(item.payload)..remove('anime_id');
            if (patchBody.isNotEmpty) {
              final res = await dio.patch('/watchlist/${item.animeId}', data: patchBody);
              if (res.data is Map) {
                updatedEntries.add(Map<String, dynamic>.from(res.data as Map));
              }
            }
            replayed++;
            continue;
          } on DioException catch (patchErr) {
            if (_isRetryableDioError(patchErr)) {
              remaining.add(item.copyWith(op: OfflineWatchlistOpType.update, retryCount: item.retryCount + 1));
              stopForConnectivity = true;
              continue;
            }
          }
        }
        if (item.op == OfflineWatchlistOpType.delete && status == 404) {
          deletedIds.add(item.animeId);
          replayed++;
          continue;
        }
        if (_isRetryableDioError(e)) {
          remaining.add(item.copyWith(retryCount: item.retryCount + 1));
          stopForConnectivity = true;
        } else {
          // Deterministic 4xx rejection (e.g. invalid anime_id/bounds): drop to avoid permanent head-of-line block
          dropped++;
          developer.log(
            'Dropped non-retryable offline mutation op=${item.op.wireName} anime=${item.animeId} status=$status',
            name: 'AniTrack.OfflineQueue',
          );
        }
      } catch (e) {
        remaining.add(item.copyWith(retryCount: item.retryCount + 1));
        stopForConnectivity = true;
      }
    }

    await _saveAll(remaining);
    return OfflineQueueReplayResult(
      replayedCount: replayed,
      droppedClientErrors: dropped,
      remainingCount: remaining.length,
      serverUpdatedEntries: updatedEntries,
      deletedAnimeIds: deletedIds,
    );
  });
}

final offlineMutationQueueProvider = Provider<OfflineMutationQueue>((ref) {
  return OfflineMutationQueue();
});
