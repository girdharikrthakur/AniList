import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';

final animeCacheBoxProvider = Provider<Box>((ref) {
  return Hive.box(AppConstants.animeBoxName);
});

final communityCacheBoxProvider = Provider<Box>((ref) {
  return Hive.box(AppConstants.communityBoxName);
});

final watchlistCacheBoxProvider = Provider<Box>((ref) {
  return Hive.box(AppConstants.watchlistBoxName);
});

final settingsCacheBoxProvider = Provider<Box>((ref) {
  return Hive.box(AppConstants.settingsBoxName);
});
