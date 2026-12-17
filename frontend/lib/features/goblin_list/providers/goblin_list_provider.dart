import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/goblin_list/models/goblin_list_models.dart';

class GoblinListFilter {
  final String? tab;
  final String? week;
  final String? category;

  const GoblinListFilter({this.tab, this.week, this.category});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GoblinListFilter &&
          other.tab == tab &&
          other.week == week &&
          other.category == category;

  @override
  int get hashCode => Object.hash(tab, week, category);
}

final goblinListProvider = FutureProvider.autoDispose
    .family<GoblinListPublicData, GoblinListFilter>((ref, filter) async {
  final dio = ref.watch(dioProvider);
  final params = <String, dynamic>{};
  if (filter.tab != null && filter.tab!.isNotEmpty) {
    params['tab'] = filter.tab;
  }
  if (filter.week != null && filter.week!.isNotEmpty) {
    params['week'] = filter.week;
  }
  if (filter.category != null && filter.category!.isNotEmpty) {
    params['category'] = filter.category;
  }
  final res = await dio.get<Map<String, dynamic>>(
    '/goblin/list',
    queryParameters: params.isEmpty ? null : params,
  );
  final data = res.data;
  if (data == null) return const GoblinListPublicData();
  return GoblinListPublicData.fromJson(data);
});
