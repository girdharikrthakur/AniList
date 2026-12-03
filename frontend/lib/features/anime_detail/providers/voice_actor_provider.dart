import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/anime_detail/models/voice_actor_model.dart';

final voiceActorDetailProvider = FutureProvider.autoDispose.family<VoiceActorDetailModel, String>((ref, identifier) async {
  final dio = ref.watch(dioProvider);
  final encoded = Uri.encodeComponent(identifier);
  final res = await dio.get('/voice-actors/$encoded');
  return VoiceActorDetailModel.fromJson(res.data as Map<String, dynamic>);
});
