import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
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
  static const double minFontScale = 0.85;
  static const double maxFontScale = 1.35;
  static const double minGlassTransparency = 0.15;
  static const double maxGlassTransparency = 0.85;
  static const double defaultGlassTransparency = 0.48;

  final String themeMode; // 'dark' | 'light' | 'system'
  final String themePresetId;
  final bool oledMode;
  final bool glassmorphismEnabled;
  final double glassTransparency;
  final String fontFamilyId;
  final double fontScale;
  final String appLocale; // 'system' | 'en' | 'ja' | 'es' | 'pt_BR' | 'fr' | 'hi'
  final String titleLanguage; // 'Romaji' | 'English' | 'Native Japanese'
  final String preferredStreaming;
  final bool autoPlayTrailers;
  final bool skipFillerEnabled;
  final bool analyticsEnabled;
  final bool filter18Plus;
  final List<String> tasteSeedAxes;
  final bool scrobbleEnabled;
  final double scrobbleThresholdPercent;
  final bool scrobbleAutoComplete;
  final bool scrobbleAllowRewatch;
  final bool notifyWatchlistEpisodes;
  final bool notifyInterests;
  final bool notifyBlogNews;
  final bool notifyOsPopups;
  final int notifyLeadMinutes;
  final bool lowPowerMode;
  final DateTime? updatedAt;
  final bool pendingSync;
  final bool isSyncing;

  const UserPreferences({
    this.themeMode = 'dark',
    this.themePresetId = 'amber',
    this.oledMode = false,
    this.glassmorphismEnabled = true,
    this.glassTransparency = defaultGlassTransparency,
    this.fontFamilyId = 'google_sans',
    this.fontScale = 1.0,
    this.appLocale = kSystemAppLocaleCode,
    this.titleLanguage = 'Romaji',
    this.preferredStreaming = 'Crunchyroll',
    this.autoPlayTrailers = false,
    this.skipFillerEnabled = false,
    this.analyticsEnabled = true,
    this.filter18Plus = true,
    this.tasteSeedAxes = const [],
    this.scrobbleEnabled = true,
    this.scrobbleThresholdPercent = 80.0,
    this.scrobbleAutoComplete = true,
    this.scrobbleAllowRewatch = false,
    this.notifyWatchlistEpisodes = true,
    this.notifyInterests = true,
    this.notifyBlogNews = true,
    this.notifyOsPopups = true,
    this.notifyLeadMinutes = 15,
    this.lowPowerMode = false,
    this.updatedAt,
    this.pendingSync = false,
    this.isSyncing = false,
  });

  ThemeMode get resolvedThemeMode => switch (themeMode) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };

  ThemePreset get resolvedThemePreset =>
      AppColors.resolvePresetById(themePresetId);

  FontPresetItem get resolvedFontPreset => kAppFontPresets.firstWhere(
        (f) => f.id == fontFamilyId,
        orElse: () => kAppFontPresets.first,
      );

  UserPreferences copyWith({
    String? themeMode,
    String? themePresetId,
    bool? oledMode,
    bool? glassmorphismEnabled,
    double? glassTransparency,
    String? fontFamilyId,
    double? fontScale,
    String? appLocale,
    String? titleLanguage,
    String? preferredStreaming,
    bool? autoPlayTrailers,
    bool? skipFillerEnabled,
    bool? analyticsEnabled,
    bool? filter18Plus,
    List<String>? tasteSeedAxes,
    bool? scrobbleEnabled,
    double? scrobbleThresholdPercent,
    bool? scrobbleAutoComplete,
    bool? scrobbleAllowRewatch,
    bool? notifyWatchlistEpisodes,
    bool? notifyInterests,
    bool? notifyBlogNews,
    bool? notifyOsPopups,
    int? notifyLeadMinutes,
    bool? lowPowerMode,
    DateTime? updatedAt,
    bool clearUpdatedAt = false,
    bool? pendingSync,
    bool? isSyncing,
  }) {
    return UserPreferences(
      themeMode: themeMode ?? this.themeMode,
      themePresetId: themePresetId ?? this.themePresetId,
      oledMode: oledMode ?? this.oledMode,
      glassmorphismEnabled: glassmorphismEnabled ?? this.glassmorphismEnabled,
      glassTransparency: glassTransparency ?? this.glassTransparency,
      fontFamilyId: fontFamilyId ?? this.fontFamilyId,
      fontScale: fontScale ?? this.fontScale,
      appLocale: appLocale ?? this.appLocale,
      titleLanguage: titleLanguage ?? this.titleLanguage,
      preferredStreaming: preferredStreaming ?? this.preferredStreaming,
      autoPlayTrailers: autoPlayTrailers ?? this.autoPlayTrailers,
      skipFillerEnabled: skipFillerEnabled ?? this.skipFillerEnabled,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      filter18Plus: filter18Plus ?? this.filter18Plus,
      tasteSeedAxes: tasteSeedAxes ?? this.tasteSeedAxes,
      scrobbleEnabled: scrobbleEnabled ?? this.scrobbleEnabled,
      scrobbleThresholdPercent: scrobbleThresholdPercent ?? this.scrobbleThresholdPercent,
      scrobbleAutoComplete: scrobbleAutoComplete ?? this.scrobbleAutoComplete,
      scrobbleAllowRewatch: scrobbleAllowRewatch ?? this.scrobbleAllowRewatch,
      notifyWatchlistEpisodes:
          notifyWatchlistEpisodes ?? this.notifyWatchlistEpisodes,
      notifyInterests: notifyInterests ?? this.notifyInterests,
      notifyBlogNews: notifyBlogNews ?? this.notifyBlogNews,
      notifyOsPopups: notifyOsPopups ?? this.notifyOsPopups,
      notifyLeadMinutes: notifyLeadMinutes ?? this.notifyLeadMinutes,
      lowPowerMode: lowPowerMode ?? this.lowPowerMode,
      updatedAt: clearUpdatedAt ? null : (updatedAt ?? this.updatedAt),
      pendingSync: pendingSync ?? this.pendingSync,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }

  Map<String, dynamic> toApiMap() => {
        'theme_mode': themeMode,
        'theme_preset_id': themePresetId,
        'oled_mode': oledMode,
        'glassmorphism_enabled': glassmorphismEnabled,
        'glass_transparency': glassTransparency,
        'font_family_id': fontFamilyId,
        'font_scale': fontScale,
        'app_locale': appLocale,
        'title_language': titleLanguage,
        'preferred_streaming': preferredStreaming,
        'auto_play_trailers': autoPlayTrailers,
        'skip_filler_enabled': skipFillerEnabled,
        'analytics_enabled': analyticsEnabled,
        'filter_18_plus': filter18Plus,
        'taste_seed_axes': tasteSeedAxes,
        'scrobble_enabled': scrobbleEnabled,
        'scrobble_threshold_percent': scrobbleThresholdPercent,
        'scrobble_auto_complete': scrobbleAutoComplete,
        'scrobble_allow_rewatch': scrobbleAllowRewatch,
        'notify_watchlist_episodes': notifyWatchlistEpisodes,
        'notify_interests': notifyInterests,
        'notify_blog_news': notifyBlogNews,
        'notify_os_popups': notifyOsPopups,
        'notify_lead_minutes': notifyLeadMinutes,
      };

  Map<String, dynamic> toStorageMap() => {
        ...toApiMap(),
        'low_power_mode': lowPowerMode,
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
    final safePreset = AppColors.resolvePresetById(rawPreset).id;

    final rawFont = map['font_family_id'] as String?;
    final safeFont = kAppFontPresets.any((f) => f.id == rawFont) ? rawFont! : 'google_sans';

    final rawGlassTransparency =
        (map['glass_transparency'] as num?)?.toDouble() ?? UserPreferences.defaultGlassTransparency;
    final safeGlassTransparency = rawGlassTransparency.isFinite
        ? rawGlassTransparency.clamp(
            UserPreferences.minGlassTransparency,
            UserPreferences.maxGlassTransparency,
          )
        : UserPreferences.defaultGlassTransparency;

    final rawFontScale = (map['font_scale'] as num?)?.toDouble() ?? 1.0;
    final safeFontScale = rawFontScale.isFinite
        ? rawFontScale.clamp(UserPreferences.minFontScale, UserPreferences.maxFontScale)
        : 1.0;

    final safeAppLocale = parseAppLocaleCode(map['app_locale'] as String?);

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

    final rawThreshold = (map['scrobble_threshold_percent'] as num?)?.toDouble() ?? 80.0;
    final safeThreshold = rawThreshold.clamp(50.0, 99.0);

    final rawLead = (map['notify_lead_minutes'] as num?)?.toInt() ?? 15;
    final safeLead = rawLead.clamp(0, 180);

    return UserPreferences(
      themeMode: safeMode,
      themePresetId: safePreset,
      oledMode: map['oled_mode'] as bool? ?? false,
      glassmorphismEnabled: map['glassmorphism_enabled'] as bool? ?? true,
      glassTransparency: safeGlassTransparency,
      fontFamilyId: safeFont,
      fontScale: safeFontScale,
      appLocale: safeAppLocale,
      titleLanguage: safeLang,
      preferredStreaming: safeStreaming,
      autoPlayTrailers: map['auto_play_trailers'] as bool? ?? false,
      skipFillerEnabled: map['skip_filler_enabled'] as bool? ?? false,
      analyticsEnabled: map['analytics_enabled'] as bool? ?? true,
      filter18Plus: map['filter_18_plus'] as bool? ?? true,
      tasteSeedAxes: safeAxes,
      scrobbleEnabled: map['scrobble_enabled'] as bool? ?? true,
      scrobbleThresholdPercent: safeThreshold,
      scrobbleAutoComplete: map['scrobble_auto_complete'] as bool? ?? true,
      scrobbleAllowRewatch: map['scrobble_allow_rewatch'] as bool? ?? false,
      notifyWatchlistEpisodes:
          map['notify_watchlist_episodes'] as bool? ?? true,
      notifyInterests: map['notify_interests'] as bool? ?? true,
      notifyBlogNews: map['notify_blog_news'] as bool? ?? true,
      notifyOsPopups: map['notify_os_popups'] as bool? ?? true,
      notifyLeadMinutes: safeLead,
      lowPowerMode: map['low_power_mode'] as bool? ?? false,
      updatedAt: parsedUpdated,
      pendingSync: map['pending_sync'] as bool? ?? pendingSync,
    );
  }
}

class UserPreferencesNotifier extends StateNotifier<UserPreferences> {
  final Ref _ref;
  Timer? _pushDebounce;
  UserPreferences? _pendingPersistPrefs;
  bool _isPersistingLocal = false;

  static const _unifiedKey = 'user_preferences_v2';
  static const _legacyThemeModeKey = 'app_theme_mode';
  static const _legacyPresetKey = 'app_theme_preset_id';
  static const _legacyOledKey = 'app_oled_mode';
  static const _legacyFontKey = 'app_font_family_id';
  static const _legacyFontScaleKey = 'app_font_scale';
  static const _legacyAppLocaleKey = 'app_locale';
  static const _legacyTitleLangKey = 'title_language';
  static const _legacyStreamingKey = 'preferred_streaming';
  static const _legacyAutoPlayKey = 'auto_play_trailers';
  static const _legacySkipFillerKey = 'skip_filler_enabled';
  static const _legacyAnalyticsKey = 'analytics_enabled';
  static const _legacyFilter18PlusKey = 'filter_18_plus';
  static const _legacyTasteAxesKey = 'taste_dna_seed_axes';

  UserPreferencesNotifier(this._ref) : super(_loadInitial()) {
    _ref.listen<AuthState>(authStateProvider, (previous, next) {
      if (next is Authenticated) {
        if (previous is! Authenticated || previous.user.id != next.user.id) {
          unawaited(syncWithServer());
        }
      } else if (next is Unauthenticated && previous is Authenticated) {
        state = const UserPreferences();
        unawaited(_persistLocal(state));
      }
    });

    Future.microtask(() {
      if (_ref.read(authStateProvider) is Authenticated &&
          (state.updatedAt == null || state.pendingSync)) {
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
        'font_scale': box.get(_legacyFontScaleKey, defaultValue: 1.0),
        'app_locale': box.get(_legacyAppLocaleKey, defaultValue: kSystemAppLocaleCode),
        'title_language': box.get(_legacyTitleLangKey, defaultValue: 'Romaji'),
        'preferred_streaming': box.get(_legacyStreamingKey, defaultValue: 'Crunchyroll'),
        'auto_play_trailers': box.get(_legacyAutoPlayKey, defaultValue: false),
        'skip_filler_enabled': box.get(_legacySkipFillerKey, defaultValue: false),
        'analytics_enabled': box.get(_legacyAnalyticsKey, defaultValue: true),
        'filter_18_plus': box.get(_legacyFilter18PlusKey, defaultValue: true),
        'taste_seed_axes': legacyAxes,
      });
    } catch (e) {
      developer.log('Failed reading cached preferences: $e', name: 'AniTrack.Prefs');
      return const UserPreferences();
    }
  }

  Future<void> _persistLocal(UserPreferences prefs) {
    _pendingPersistPrefs = prefs;
    if (_isPersistingLocal) return Future.value();
    _isPersistingLocal = true;
    return Zone.root.run(() async {
      try {
        while (_pendingPersistPrefs != null) {
          final next = _pendingPersistPrefs!;
          _pendingPersistPrefs = null;
          final box = _settingsBox();
          if (box == null || !box.isOpen) break;
          await box.putAll({
            _unifiedKey: jsonEncode(next.toStorageMap()),
            // Mirror keys so synchronous startup readers always match
            _legacyThemeModeKey: next.themeMode,
            _legacyPresetKey: next.themePresetId,
            _legacyOledKey: next.oledMode,
            _legacyFontKey: next.fontFamilyId,
            _legacyFontScaleKey: next.fontScale,
            _legacyAppLocaleKey: next.appLocale,
            _legacyTitleLangKey: next.titleLanguage,
            _legacyStreamingKey: next.preferredStreaming,
            _legacyAutoPlayKey: next.autoPlayTrailers,
            _legacySkipFillerKey: next.skipFillerEnabled,
            _legacyAnalyticsKey: next.analyticsEnabled,
            _legacyFilter18PlusKey: next.filter18Plus,
            _legacyTasteAxesKey: next.tasteSeedAxes,
          });
        }
      } catch (e) {
        developer.log('Failed persisting preferences: $e', name: 'AniTrack.Prefs');
      } finally {
        _isPersistingLocal = false;
      }
    });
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
    final modeStr = preset.preferredMode == ThemeMode.light ? 'light' : 'dark';
    _update((c) => c.copyWith(themePresetId: preset.id, themeMode: modeStr));
  }

  void setOledMode(bool enabled) {
    _update((c) => c.copyWith(oledMode: enabled));
  }

  void setGlassmorphismEnabled(bool enabled) {
    _update((c) => c.copyWith(glassmorphismEnabled: enabled));
  }

  void setGlassTransparency(double transparency) {
    final safe = transparency.isFinite
        ? double.parse(
            transparency
                .clamp(
                  UserPreferences.minGlassTransparency,
                  UserPreferences.maxGlassTransparency,
                )
                .toStringAsFixed(2),
          )
        : UserPreferences.defaultGlassTransparency;
    _update((c) => c.copyWith(glassTransparency: safe));
  }

  void setFontPreset(FontPresetItem preset) {
    _update((c) => c.copyWith(fontFamilyId: preset.id));
  }

  void setFontScale(double scale) {
    final safe = scale.isFinite
        ? double.parse(
            scale
                .clamp(UserPreferences.minFontScale, UserPreferences.maxFontScale)
                .toStringAsFixed(2),
          )
        : 1.0;
    _update((c) => c.copyWith(fontScale: safe));
  }

  void setAppLocale(String localeCode) {
    _update((c) => c.copyWith(appLocale: parseAppLocaleCode(localeCode)));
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

  void setFilter18Plus(bool enabled) {
    _update((c) => c.copyWith(filter18Plus: enabled));
  }

  void setTasteSeedAxes(List<String> axes) {
    _update((c) => c.copyWith(tasteSeedAxes: List<String>.unmodifiable(axes.take(3))));
  }

  void setScrobbleEnabled(bool enabled) {
    _update((c) => c.copyWith(scrobbleEnabled: enabled));
  }

  void setScrobbleThresholdPercent(double threshold) {
    _update((c) => c.copyWith(scrobbleThresholdPercent: threshold.clamp(50.0, 99.0)));
  }

  void setScrobbleAutoComplete(bool enabled) {
    _update((c) => c.copyWith(scrobbleAutoComplete: enabled));
  }

  void setScrobbleAllowRewatch(bool enabled) {
    _update((c) => c.copyWith(scrobbleAllowRewatch: enabled));
  }

  void setNotifyWatchlistEpisodes(bool enabled) {
    _update((c) => c.copyWith(notifyWatchlistEpisodes: enabled));
  }

  void setNotifyInterests(bool enabled) {
    _update((c) => c.copyWith(notifyInterests: enabled));
  }

  void setNotifyBlogNews(bool enabled) {
    _update((c) => c.copyWith(notifyBlogNews: enabled));
  }

  void setNotifyOsPopups(bool enabled) {
    _update((c) => c.copyWith(notifyOsPopups: enabled));
  }

  void setNotifyLeadMinutes(int minutes) {
    _update((c) => c.copyWith(notifyLeadMinutes: minutes.clamp(0, 180)));
  }

  /// Device-local battery and data-saver toggle; preserved across server syncs.
  void setLowPowerMode(bool enabled) {
    if (state.lowPowerMode == enabled) return;
    final next = state.copyWith(lowPowerMode: enabled);
    state = next;
    _ref
        .read(analyticsServiceProvider)
        .setLowPowerMode(enabled || _ref.read(osPowerSaveModeProvider));
    unawaited(_persistLocal(next));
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
      final rawPrefs = (data['preferences'] as Map<String, dynamic>?) ?? payload;
      final prefsJson = Map<String, dynamic>.from(rawPrefs);
      if (!prefsJson.containsKey('app_locale')) {
        prefsJson['app_locale'] = state.appLocale;
      }
      final updatedAtStr = data['updated_at'] as String?;
      final serverUpdatedAt =
          updatedAtStr != null ? DateTime.tryParse(updatedAtStr)?.toUtc() : DateTime.now().toUtc();

      final synced = UserPreferences.fromMap(
        {
          ...prefsJson,
          'low_power_mode': state.lowPowerMode,
        },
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
          final mergedMap = Map<String, dynamic>.from(remoteMap);
          if (!mergedMap.containsKey('app_locale')) {
            mergedMap['app_locale'] = state.appLocale;
          }
          mergedMap['low_power_mode'] = state.lowPowerMode;
          final merged = UserPreferences.fromMap(
            mergedMap,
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

/// Tracks live OS Battery Saver state (populated on Android lifecycle resume/init).
final osPowerSaveModeProvider = StateProvider<bool>((ref) => false);

/// Effective low-power flag combining user opt-in preference and OS Battery Saver.
final effectiveLowPowerModeProvider = Provider<bool>((ref) {
  final userOptIn = ref.watch(userPreferencesProvider.select((p) => p.lowPowerMode));
  final osSave = ref.watch(osPowerSaveModeProvider);
  return userOptIn || osSave;
});
