import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_compare_model.dart';

typedef ComparePair = (int id1, int id2);

final animeCompareProvider =
    FutureProvider.autoDispose.family<AnimeComparisonResponseModel, ComparePair>((ref, pair) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/anime/compare', queryParameters: {
    'id1': pair.$1,
    'id2': pair.$2,
  });
  return AnimeComparisonResponseModel.fromJson(res.data as Map<String, dynamic>);
});
