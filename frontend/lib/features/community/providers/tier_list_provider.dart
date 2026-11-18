import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';

final communityTierListsProvider =
    FutureProvider<List<CommunityTierListModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/community/tier-lists');
  final list = res.data as List<dynamic>;
  return list.map((e) => CommunityTierListModel.fromJson(e as Map<String, dynamic>)).toList();
});

class TierListActionsNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref _ref;

  TierListActionsNotifier(this._ref) : super(const AsyncValue.data(null));

  Future<bool> publishTierList({
    required String title,
    String? description,
    required List<TierRowModel> rows,
  }) async {
    state = const AsyncValue.loading();
    try {
      final dio = _ref.read(dioProvider);
      final payloadRows = rows.map((r) => {
        'tier': r.tier,
        'anime_ids': r.animes.map((a) => a.id).toList(),
      }).toList();

      await dio.post(
        '/community/tier-lists',
        data: {
          'title': title,
          'description': description,
          'rows': payloadRows,
        },
      );
      state = const AsyncValue.data(null);
      _ref.invalidate(communityTierListsProvider);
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
