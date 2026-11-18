import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';

class FontPresetItem {
  final String id;
  final String name;
  final String subtitle;

  const FontPresetItem({
    required this.id,
    required this.name,
    required this.subtitle,
  });
}

const List<FontPresetItem> kAppFontPresets = [
  FontPresetItem(id: 'google_sans', name: 'Google Sans Flex', subtitle: 'Modern anime clean aesthetic'),
  FontPresetItem(id: 'outfit', name: 'Outfit', subtitle: 'Curved and friendly display'),
  FontPresetItem(id: 'poppins', name: 'Poppins', subtitle: 'Geometric contemporary styling'),
  FontPresetItem(id: 'inter', name: 'Inter', subtitle: 'Crisp readability & precision'),
  FontPresetItem(id: 'jetbrains_mono', name: 'JetBrains Mono', subtitle: 'Cyberpunk otaku monospace'),
];

class UserPreferences {
  final String themeMode; // 'dark' | 'light' | 'system'
  final String themePresetId;
  final bool oledMode;
  final String fontFamilyId;
  final String titleLanguage; // 'Romaji' | 'English' | 'Native Japanese'
  final String preferredStreaming;
  final bool autoPlayTrailers;
  final bool skipFillerEnabled;
  final bool analyticsEnabled;
  final List<String> tasteSeedAxes;
  final DateTime? updatedAt;
  final bool pendingSync;
  final bool isSyncing;

  const UserPreferences({
    this.themeMode = 'dark',
    this.themePresetId = 'amber',
    this.oledMode = false,
    this.fontFamilyId = 'google_sans',
    this.titleLanguage = 'Romaji',
    this.preferredStreaming = 'Crunchyroll',
    this.autoPlayTrailers = false,
    this.skipFillerEnabled = false,
    this.analyticsEnabled = true,
    this.tasteSeedAxes = const [],
    this.updatedAt,
    this.pendingSync = false,
    this.isSyncing = false,
  });

  ThemeMode get resolvedThemeMode => switch (themeMode) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };

  ThemePreset get resolvedThemePreset => AppColors.themePresets.firstWhere(
        (p) => p.id == themePresetId,
        orElse: () => AppColors.themePresets.first,
      );

  FontPresetItem get resolvedFontPreset => kAppFontPresets.firstWhere(
        (f) => f.id == fontFamilyId,
        orElse: () => kAppFontPresets.first,
      );

  UserPreferences copyWith({
    String? themeMode,
    String? themePresetId,
    bool? oledMode,
    String? fontFamilyId,
    String? titleLanguage,
    String? preferredStreaming,
    bool? autoPlayTrailers,
    bool? skipFillerEnabled,
    bool? analyticsEnabled,
    List<String>? tasteSeedAxes,
    DateTime? updatedAt,
    bool clearUpdatedAt = false,
    bool? pendingSync,
    bool? isSyncing,
  }) {
    return UserPreferences(
      themeMode: themeMode ?? this.themeMode,
      themePresetId: themePresetId ?? this.themePresetId,
      oledMode: oledMode ?? this.oledMode,
      fontFamilyId: fontFamilyId ?? this.fontFamilyId,
      titleLanguage: titleLanguage ?? this.titleLanguage,
      preferredStreaming: preferredStreaming ?? this.preferredStreaming,
      autoPlayTrailers: autoPlayTrailers ?? this.autoPlayTrailers,
      skipFillerEnabled: skipFillerEnabled ?? this.skipFillerEnabled,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      tasteSeedAxes: tasteSeedAxes ?? this.tasteSeedAxes,
      updatedAt: clearUpdatedAt ? null : (updatedAt ?? this.updatedAt),
      pendingSync: pendingSync ?? this.pendingSync,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }

  Map<String, dynamic> toApiMap() => {
        'theme_mode': themeMode,
        'theme_preset_id': themePresetId,
        'oled_mode': oledMode,
        'font_family_id': fontFamilyId,
        'title_language': titleLanguage,
        'preferred_streaming': preferredStreaming,
        'auto_play_trailers': autoPlayTrailers,
        'skip_filler_enabled': skipFillerEnabled,
        'analytics_enabled': analyticsEnabled,
        'taste_seed_axes': tasteSeedAxes,
      };

  Map<String, dynamic> toStorageMap() => {
        ...toApiMap(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'pending_sync': pendingSync,
      };

  factory UserPreferences.fromMap(
    Map<String, dynamic> map, {
    DateTime? fallbackUpdatedAt,
    bool pendingSync = false,
  }) {
    final rawMode = map['theme_mode'] as String?;
    final safeMode = const {'dark', 'light', 'system'}.contains(rawMode) ? rawMode! : 'dark';

    final rawPreset = map['theme_preset_id'] as String?;
    final safePreset = AppColors.themePresets.any((p) => p.id == rawPreset) ? rawPreset! : 'amber';

    final rawFont = map['font_family_id'] as String?;
    final safeFont = kAppFontPresets.any((f) => f.id == rawFont) ? rawFont! : 'google_sans';

    final rawLang = map['title_language'] as String?;
    final safeLang = const {'Romaji', 'English', 'Native Japanese'}.contains(rawLang)
        ? rawLang!
        : 'Romaji';

    final rawStreaming = (map['preferred_streaming'] as String?)?.trim();
    final safeStreaming =
        (rawStreaming != null && rawStreaming.isNotEmpty) ? rawStreaming : 'Crunchyroll';

    final rawAxes = map['taste_seed_axes'];
    final safeAxes = rawAxes is List
        ? rawAxes.whereType<String>().take(3).toList()
        : const <String>[];

    final rawUpdated = map['updated_at'] as String?;
    final parsedUpdated =
        rawUpdated != null ? DateTime.tryParse(rawUpdated)?.toUtc() : fallbackUpdatedAt?.toUtc();

    return UserPreferences(
      themeMode: safeMode,
      themePresetId: safePreset,
      oledMode: map['oled_mode'] as bool? ?? false,
      fontFamilyId: safeFont,
      titleLanguage: safeLang,
      preferredStreaming: safeStreaming,
      autoPlayTrailers: map['auto_play_trailers'] as bool? ?? false,
      skipFillerEnabled: map['skip_filler_enabled'] as bool? ?? false,
      analyticsEnabled: map['analytics_enabled'] as bool? ?? true,
      tasteSeedAxes: safeAxes,
      updatedAt: parsedUpdated,
      pendingSync: map['pending_sync'] as bool? ?? pendingSync,
    );
  }
}

class UserPreferencesNotifier extends StateNotifier<UserPreferences> {
  final Ref _ref;
  Timer? _pushDebounce;

  static const _unifiedKey = 'user_preferences_v2';
  static const _legacyThemeModeKey = 'app_theme_mode';
  static const _legacyPresetKey = 'app_theme_preset_id';
  static const _legacyOledKey = 'app_oled_mode';
  static const _legacyFontKey = 'app_font_family_id';
  static const _legacyTitleLangKey = 'title_language';
  static const _legacyStreamingKey = 'preferred_streaming';
  static const _legacyAutoPlayKey = 'auto_play_trailers';
  static const _legacySkipFillerKey = 'skip_filler_enabled';
  static const _legacyAnalyticsKey = 'analytics_enabled';
  static const _legacyTasteAxesKey = 'taste_dna_seed_axes';

  UserPreferencesNotifier(this._ref) : super(_loadInitial()) {
    _ref.listen<AuthState>(authStateProvider, (previous, next) {
      if (next is Authenticated) {
        if (previous is! Authenticated || previous.user.id != next.user.id) {
          unawaited(syncWithServer());
        }
      } else if (next is Unauthenticated && previous is Authenticated) {
        state = state.copyWith(pendingSync: false, isSyncing: false);
        unawaited(_persistLocal(state));
      }
    });

    Future.microtask(() {
      if (_ref.read(authStateProvider) is Authenticated) {
        unawaited(syncWithServer());
      }
    });
  }

  static Box? _settingsBox() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        return Hive.box(AppConstants.settingsBoxName);
      }
    } catch (_) {}
    return null;
  }

  static UserPreferences _loadInitial() {
    final box = _settingsBox();
    if (box == null) return const UserPreferences();

    try {
      final rawUnified = box.get(_unifiedKey);
      if (rawUnified is String && rawUnified.isNotEmpty) {
        final decoded = jsonDecode(rawUnified);
        if (decoded is Map<String, dynamic>) {
          return UserPreferences.fromMap(decoded);
        }
      } else if (rawUnified is Map) {
        return UserPreferences.fromMap(Map<String, dynamic>.from(rawUnified));
      }

      // Migrate legacy individual keys seamlessly
      final legacyAxesRaw = box.get(_legacyTasteAxesKey);
      final legacyAxes = legacyAxesRaw is List
          ? legacyAxesRaw.whereType<String>().take(3).toList()
          : const <String>[];
      return UserPreferences.fromMap({
        'theme_mode': box.get(_legacyThemeModeKey, defaultValue: 'dark'),
        'theme_preset_id': box.get(_legacyPresetKey, defaultValue: 'amber'),
        'oled_mode': box.get(_legacyOledKey, defaultValue: false),
        'font_family_id': box.get(_legacyFontKey, defaultValue: 'google_sans'),
        'title_language': box.get(_legacyTitleLangKey, defaultValue: 'Romaji'),
        'preferred_streaming': box.get(_legacyStreamingKey, defaultValue: 'Crunchyroll'),
        'auto_play_trailers': box.get(_legacyAutoPlayKey, defaultValue: false),
        'skip_filler_enabled': box.get(_legacySkipFillerKey, defaultValue: false),
        'analytics_enabled': box.get(_legacyAnalyticsKey, defaultValue: true),
        'taste_seed_axes': legacyAxes,
      });
    } catch (e) {
      developer.log('Failed reading cached preferences: $e', name: 'AniTrack.Prefs');
      return const UserPreferences();
    }
  }

  Future<void> _persistLocal(UserPreferences prefs) async {
    final box = _settingsBox();
    if (box == null) return;
    try {
      await box.put(_unifiedKey, jsonEncode(prefs.toStorageMap()));
      // Mirror keys so synchronous startup readers always match
      await box.put(_legacyThemeModeKey, prefs.themeMode);
      await box.put(_legacyPresetKey, prefs.themePresetId);
      await box.put(_legacyOledKey, prefs.oledMode);
      await box.put(_legacyFontKey, prefs.fontFamilyId);
      await box.put(_legacyTitleLangKey, prefs.titleLanguage);
      await box.put(_legacyStreamingKey, prefs.preferredStreaming);
      await box.put(_legacyAutoPlayKey, prefs.autoPlayTrailers);
      await box.put(_legacySkipFillerKey, prefs.skipFillerEnabled);
      await box.put(_legacyAnalyticsKey, prefs.analyticsEnabled);
      await box.put(_legacyTasteAxesKey, prefs.tasteSeedAxes);
      await box.flush();
    } catch (e) {
      developer.log('Failed persisting preferences: $e', name: 'AniTrack.Prefs');
    }
  }

  void _update(UserPreferences Function(UserPreferences current) updater) {
    final nowUtc = DateTime.now().toUtc();
    final isSignedIn = _ref.read(authStateProvider) is Authenticated;
    final next = updater(state).copyWith(
      updatedAt: nowUtc,
      pendingSync: isSignedIn,
    );
    state = next;
    unawaited(_persistLocal(next));

    if (isSignedIn) {
      _pushDebounce?.cancel();
      _pushDebounce = Timer(const Duration(milliseconds: 450), () {
        unawaited(_pushToServer());
      });
    }
  }

  void setThemeMode(ThemeMode mode) {
    final str = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    _update((c) => c.copyWith(themeMode: str));
  }

  void setThemePreset(ThemePreset preset) {
    _update((c) => c.copyWith(themePresetId: preset.id));
  }

  void setOledMode(bool enabled) {
    _update((c) => c.copyWith(oledMode: enabled));
  }

  void setFontPreset(FontPresetItem preset) {
    _update((c) => c.copyWith(fontFamilyId: preset.id));
  }

  void setTitleLanguage(String language) {
    _update((c) => c.copyWith(titleLanguage: language));
  }

  void setPreferredStreaming(String provider) {
    _update((c) => c.copyWith(preferredStreaming: provider));
  }

  void setAutoPlayTrailers(bool enabled) {
    _update((c) => c.copyWith(autoPlayTrailers: enabled));
  }

  void setSkipFillerEnabled(bool enabled) {
    _update((c) => c.copyWith(skipFillerEnabled: enabled));
  }

  void setAnalyticsEnabled(bool enabled) {
    _ref.read(analyticsServiceProvider).setAnalyticsEnabled(enabled);
    _update((c) => c.copyWith(analyticsEnabled: enabled));
  }

  void setTasteSeedAxes(List<String> axes) {
    _update((c) => c.copyWith(tasteSeedAxes: List<String>.unmodifiable(axes.take(3))));
  }

  Future<void> _pushToServer() async {
    if (!mounted) return;
    if (_ref.read(authStateProvider) is! Authenticated) return;

    final dio = _ref.read(dioProvider);
    final cache = _ref.read(dataCacheServiceProvider);
    final payload = state.toApiMap();

    state = state.copyWith(isSyncing: true);
    try {
      final res = await dio.patch('/auth/preferences', data: payload);
      if (!mounted) return;
      final data = res.data as Map<String, dynamic>;
      final prefsJson = (data['preferences'] as Map<String, dynamic>?) ?? payload;
      final updatedAtStr = data['updated_at'] as String?;
      final serverUpdatedAt =
          updatedAtStr != null ? DateTime.tryParse(updatedAtStr)?.toUtc() : DateTime.now().toUtc();

      final synced = UserPreferences.fromMap(
        prefsJson,
        fallbackUpdatedAt: serverUpdatedAt,
        pendingSync: false,
      );
      state = synced.copyWith(isSyncing: false, pendingSync: false);
      _ref.read(analyticsServiceProvider).setAnalyticsEnabled(state.analyticsEnabled);
      await _persistLocal(state);
      await cache.syncAfterLocalMutation(dio);
    } catch (e) {
      developer.log('Online preferences push failed (kept locally): $e', name: 'AniTrack.Prefs');
      if (mounted) {
        state = state.copyWith(isSyncing: false, pendingSync: true);
        await _persistLocal(state);
      }
    }
  }

  /// Synchronizes preferences with backend: pushes offline edits if [pendingSync],
  /// otherwise adopts remote preferences when server [updated_at] is newer.
  Future<void> syncWithServer() async {
    if (!mounted) return;
    if (_ref.read(authStateProvider) is! Authenticated) return;

    if (state.pendingSync) {
      await _pushToServer();
      return;
    }

    final dio = _ref.read(dioProvider);
    state = state.copyWith(isSyncing: true);
    try {
      final res = await dio.get('/auth/preferences');
      if (!mounted) return;
      final data = res.data as Map<String, dynamic>;
      final remoteMap = data['preferences'] as Map<String, dynamic>?;
      final updatedAtStr = data['updated_at'] as String?;
      final remoteUpdated =
          updatedAtStr != null ? DateTime.tryParse(updatedAtStr)?.toUtc() : null;

      if (remoteMap != null && remoteUpdated != null) {
        final localUpdated = state.updatedAt?.toUtc();
        if (localUpdated == null || remoteUpdated.isAfter(localUpdated)) {
          final merged = UserPreferences.fromMap(
            remoteMap,
            fallbackUpdatedAt: remoteUpdated,
            pendingSync: false,
          );
          state = merged.copyWith(isSyncing: false);
          _ref.read(analyticsServiceProvider).setAnalyticsEnabled(state.analyticsEnabled);
          await _persistLocal(state);
          return;
        }
        // Local edits exist from before sign-in and are newer than server snapshot
        if (localUpdated.isAfter(remoteUpdated)) {
          state = state.copyWith(isSyncing: false, pendingSync: true);
          await _pushToServer();
          return;
        }
      } else if (state.updatedAt != null) {
        // First time syncing local preferences to an empty cloud account
        state = state.copyWith(isSyncing: false, pendingSync: true);
        await _pushToServer();
        return;
      }

      if (mounted) {
        state = state.copyWith(isSyncing: false);
      }
    } catch (e) {
      developer.log('Online preferences fetch failed: $e', name: 'AniTrack.Prefs');
      if (mounted) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }

  @override
  void dispose() {
    _pushDebounce?.cancel();
    super.dispose();
  }
}

final userPreferencesProvider =
    StateNotifierProvider<UserPreferencesNotifier, UserPreferences>((ref) {
  return UserPreferencesNotifier(ref);
});
