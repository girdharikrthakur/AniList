import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';

final communityTierListsProvider =
    FutureProvider<List<CommunityTierListModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists', queryParameters: {'scope': 'community'});
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) => CommunityTierListModel.fromJson(e as Map<String, dynamic>)).toList();
});

final myTierListsProvider =
    FutureProvider<List<CommunityTierListModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists', queryParameters: {'scope': 'mine'});
  final list = res.data as List<dynamic>? ?? const [];
  return list.map((e) => CommunityTierListModel.fromJson(e as Map<String, dynamic>)).toList();
});

class TierListActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  TierListActionsNotifier(this._ref) : super(const AsyncValue.data(null));

  Future<CommunityTierListModel?> saveTierList({
    String? existingId,
    required String title,
    String? description,
    required String visibility,
    required List<TierRowModel> rows,
  }) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      final payloadRows = rows.map((r) => {
        'tier': r.tier,
        'anime_ids': r.animes.map((a) => a.id).toList(),
      }).toList();

      final payload = {
        'title': title,
        'description': description,
        'visibility': visibility,
        'rows': payloadRows,
      };

      final res = existingId != null && existingId.isNotEmpty
          ? await dio.put('/community/tier-lists/$existingId', data: payload)
          : await dio.post('/community/tier-lists', data: payload);

      final saved = CommunityTierListModel.fromJson(res.data as Map<String, dynamic>);
      state = const AsyncValue.data(null);
      _ref.invalidate(communityTierListsProvider);
      _ref.invalidate(myTierListsProvider);
      return saved;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<bool> publishTierList({
    required String title,
    String? description,
    required List<TierRowModel> rows,
  }) async {
    final saved = await saveTierList(
      title: title,
      description: description,
      visibility: 'public',
      rows: rows,
    );
    return saved != null;
  }

  Future<bool> deleteTierList(String id) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete('/community/tier-lists/$id');
      state = const AsyncValue.data(null);
      _ref.invalidate(communityTierListsProvider);
      _ref.invalidate(myTierListsProvider);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final tierListActionsProvider =
    StateNotifierProvider<TierListActionsNotifier, AsyncValue<void>>((ref) {
  return TierListActionsNotifier(ref);
});
