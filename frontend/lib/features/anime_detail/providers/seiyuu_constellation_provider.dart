import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/anime_detail/models/seiyuu_constellation_model.dart';

final seiyuuConstellationProvider = FutureProvider.autoDispose.family<SeiyuuConstellationResponseModel, int>((ref, animeId) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/anime/$animeId/seiyuu-constellation');
  return SeiyuuConstellationResponseModel.fromJson(res.data as Map<String, dynamic>);
});
