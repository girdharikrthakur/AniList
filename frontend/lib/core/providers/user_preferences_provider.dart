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
import 'package:anitrack/core/services/media_cache_manager.dart';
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
  FontPresetItem(id: 'plus_jakarta_sans', name: 'Plus Jakarta Sans', subtitle: 'Sharp modern editorial geometry'),
  FontPresetItem(id: 'dm_sans', name: 'DM Sans', subtitle: 'Clean minimalist low-contrast sans'),
  FontPresetItem(id: 'manrope', name: 'Manrope', subtitle: 'Balanced technical humanist'),
  FontPresetItem(id: 'space_grotesk', name: 'Space Grotesk', subtitle: 'Expressive neo-grotesk headlines'),
  FontPresetItem(id: 'nunito', name: 'Nunito', subtitle: 'Warm rounded soft typography'),
  FontPresetItem(id: 'sora', name: 'Sora', subtitle: 'Futuristic sci-fi proportions'),
  FontPresetItem(id: 'rubik', name: 'Rubik', subtitle: 'Softly-squared balanced letterforms'),
  FontPresetItem(id: 'figtree', name: 'Figtree', subtitle: 'Friendly high-clarity geometric'),
  FontPresetItem(id: 'urbanist', name: 'Urbanist', subtitle: 'Sleek modern UI display'),
  FontPresetItem(id: 'noto_sans_jp', name: 'Noto Sans JP', subtitle: 'Native Japanese & bilingual crispness'),
];

class UserPreferences {
  static const double minFontScale = 0.85;
  static const double maxFontScale = 1.35;
  static const int minFontWeightStep = 0;
  static const int maxFontWeightStep = 3;
  static const double minGlassTransparency = 0.15;
  static const double maxGlassTransparency = 0.85;
  static const double defaultGlassTransparency = 0.48;
  static const Set<String> validShadowModes = {
    'none',
    'subtle',
    'standard',
    'elevated',
  };
  static const Set<String> validCoverDubLanguages = {
    'all',
    'HI',
    'EN',
    'TA',
    'TE',
    'JA',
    'off',
  };
  static const List<int> validCacheRetentionDays = [30, 60, 90];
  static const int defaultCacheRetentionDays = 30;
  static const List<int> validCacheMaxSizeMb = [100, 200, 500, 1024];
  static const int defaultCacheMaxSizeMb = 200;
  static const Set<String> validDensityModes = {'compact', 'comfortable', 'spacious'};
  static const Set<String> validCardSizes = {'compact', 'default', 'large'};
  static const Set<String> validCornerStyles = {
    'sharp',
    'subtle',
    'standard',
    'soft',
    'pill',
  };
  static const Set<String> validContentWidthModes = {'contained', 'full'};
  static const List<String> validLaunchRoutes = [
    '/discover',
    '/community',
    '/feed',
    '/social',
    '/search',
    '/watchlist',
    '/schedule',
  ];

  final String themeMode; // 'dark' | 'light' | 'system'
  final String themePresetId;
  final bool customThemeEnabled;
  final String? customAccentHex;
  final String? customSecondaryHex;
  final String? customBackgroundHex;
  final String? customForegroundHex;
  final String? customTextHex;
  final String? customBorderHex;
  final String? customShadowHex;
  final bool oledMode;
  final bool highContrastMode;
  final String densityMode; // 'compact' | 'comfortable' | 'spacious'
  final String gridCardSize; // 'compact' | 'default' | 'large'
  final String listCardSize; // 'compact' | 'default' | 'large'
  final String cornerStyle; // 'sharp' | 'subtle' | 'standard' | 'soft' | 'pill'
  final String shadowMode; // 'none' | 'subtle' | 'standard' | 'elevated'
  final String contentWidthMode; // 'contained' | 'full'
  final String defaultLaunchRoute; // '/discover' | '/feed' | '/social' | '/search' | '/watchlist' | '/schedule'
  final bool glassmorphismEnabled;
  final double glassTransparency;
  final String fontFamilyId;
  final double fontScale;
  final int fontWeightStep; // 0..3 (+0, +100, +200, +300)
  final bool tabularNumerals;
  final bool reducedMotion;
  final String appLocale; // 'system' | 'en' | 'ja' | 'es' | 'pt_BR' | 'fr' | 'hi'
  final String titleLanguage; // 'Romaji' | 'English' | 'Native Japanese'
  final String preferredStreaming;
  final String coverDubLanguage; // 'all' | 'HI' | 'EN' | 'TA' | 'TE' | 'JA' | 'off'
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
  final int cacheRetentionDays;
  final int cacheMaxSizeMb;
  final DateTime? updatedAt;
  final bool pendingSync;
  final bool isSyncing;

  const UserPreferences({
    this.themeMode = 'dark',
    this.themePresetId = 'amber',
    this.customThemeEnabled = false,
    this.customAccentHex,
    this.customSecondaryHex,
    this.customBackgroundHex,
    this.customForegroundHex,
    this.customTextHex,
    this.customBorderHex,
    this.customShadowHex,
    this.oledMode = false,
    this.highContrastMode = false,
    this.densityMode = 'comfortable',
    this.gridCardSize = 'default',
    this.listCardSize = 'default',
    this.cornerStyle = 'standard',
    this.shadowMode = 'standard',
    this.contentWidthMode = 'contained',
    this.defaultLaunchRoute = '/discover',
    this.glassmorphismEnabled = false,
    this.glassTransparency = defaultGlassTransparency,
    this.fontFamilyId = 'google_sans',
    this.fontScale = 1.0,
    this.fontWeightStep = 0,
    this.tabularNumerals = false,
    this.reducedMotion = false,
    this.appLocale = kSystemAppLocaleCode,
    this.titleLanguage = 'Romaji',
    this.preferredStreaming = 'Crunchyroll',
    this.coverDubLanguage = 'all',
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
    this.cacheRetentionDays = defaultCacheRetentionDays,
    this.cacheMaxSizeMb = defaultCacheMaxSizeMb,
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

  Color? get resolvedCustomAccentColor =>
      AppColors.tryParseHexColor(customAccentHex);

  Color? get resolvedCustomSecondaryColor =>
      AppColors.tryParseHexColor(customSecondaryHex);

  Color? get resolvedCustomBackgroundColor =>
      AppColors.tryParseHexColor(customBackgroundHex);

  Color? get resolvedCustomForegroundColor =>
      AppColors.tryParseHexColor(customForegroundHex);

  Color? get resolvedCustomTextColor =>
      AppColors.tryParseHexColor(customTextHex);

  Color? get resolvedCustomBorderColor =>
      AppColors.tryParseHexColor(customBorderHex);

  Color? get resolvedCustomShadowColor =>
      AppColors.tryParseHexColor(customShadowHex);

  Color? get activeCustomAccentColor =>
      customThemeEnabled ? resolvedCustomAccentColor : null;

  Color? get activeCustomSecondaryColor =>
      customThemeEnabled ? resolvedCustomSecondaryColor : null;

  Color? get activeCustomBackgroundColor =>
      customThemeEnabled ? resolvedCustomBackgroundColor : null;

  Color? get activeCustomForegroundColor =>
      customThemeEnabled ? resolvedCustomForegroundColor : null;

  Color? get activeCustomTextColor =>
      customThemeEnabled ? resolvedCustomTextColor : null;

  Color? get activeCustomBorderColor =>
      customThemeEnabled ? resolvedCustomBorderColor : null;

  Color? get activeCustomShadowColor =>
      customThemeEnabled ? resolvedCustomShadowColor : null;

  bool get hasSavedCustomColor =>
      resolvedCustomAccentColor != null ||
      resolvedCustomSecondaryColor != null ||
      resolvedCustomBackgroundColor != null ||
      resolvedCustomForegroundColor != null ||
      resolvedCustomTextColor != null ||
      resolvedCustomBorderColor != null ||
      resolvedCustomShadowColor != null;

  bool get hasAnyCustomColor => customThemeEnabled && hasSavedCustomColor;

  Color get resolvedAccentColor =>
      activeCustomAccentColor ?? resolvedThemePreset.primary;

  FontPresetItem get resolvedFontPreset => kAppFontPresets.firstWhere(
        (f) => f.id == fontFamilyId,
        orElse: () => kAppFontPresets.first,
      );

  UserPreferences copyWith({
    String? themeMode,
    String? themePresetId,
    bool? customThemeEnabled,
    String? customAccentHex,
    bool clearCustomAccentHex = false,
    String? customSecondaryHex,
    bool clearCustomSecondaryHex = false,
    String? customBackgroundHex,
    bool clearCustomBackgroundHex = false,
    String? customForegroundHex,
    bool clearCustomForegroundHex = false,
    String? customTextHex,
    bool clearCustomTextHex = false,
    String? customBorderHex,
    bool clearCustomBorderHex = false,
    String? customShadowHex,
    bool clearCustomShadowHex = false,
    bool clearAllCustomColors = false,
    bool? oledMode,
    bool? highContrastMode,
    String? densityMode,
    String? gridCardSize,
    String? listCardSize,
    String? cornerStyle,
    String? shadowMode,
    String? contentWidthMode,
    String? defaultLaunchRoute,
    bool? glassmorphismEnabled,
    double? glassTransparency,
    String? fontFamilyId,
    double? fontScale,
    int? fontWeightStep,
    bool? tabularNumerals,
    bool? reducedMotion,
    String? appLocale,
    String? titleLanguage,
    String? preferredStreaming,
    String? coverDubLanguage,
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
    int? cacheRetentionDays,
    int? cacheMaxSizeMb,
    DateTime? updatedAt,
    bool clearUpdatedAt = false,
    bool? pendingSync,
    bool? isSyncing,
  }) {
    return UserPreferences(
      themeMode: themeMode ?? this.themeMode,
      themePresetId: themePresetId ?? this.themePresetId,
      customThemeEnabled: clearAllCustomColors
          ? false
          : (customThemeEnabled ?? this.customThemeEnabled),
      customAccentHex: (clearAllCustomColors || clearCustomAccentHex)
          ? null
          : (customAccentHex ?? this.customAccentHex),
      customSecondaryHex: (clearAllCustomColors || clearCustomSecondaryHex)
          ? null
          : (customSecondaryHex ?? this.customSecondaryHex),
      customBackgroundHex: (clearAllCustomColors || clearCustomBackgroundHex)
          ? null
          : (customBackgroundHex ?? this.customBackgroundHex),
      customForegroundHex: (clearAllCustomColors || clearCustomForegroundHex)
          ? null
          : (customForegroundHex ?? this.customForegroundHex),
      customTextHex: (clearAllCustomColors || clearCustomTextHex)
          ? null
          : (customTextHex ?? this.customTextHex),
      customBorderHex: (clearAllCustomColors || clearCustomBorderHex)
          ? null
          : (customBorderHex ?? this.customBorderHex),
      customShadowHex: (clearAllCustomColors || clearCustomShadowHex)
          ? null
          : (customShadowHex ?? this.customShadowHex),
      oledMode: oledMode ?? this.oledMode,
      highContrastMode: highContrastMode ?? this.highContrastMode,
      densityMode: densityMode ?? this.densityMode,
      gridCardSize: gridCardSize ?? this.gridCardSize,
      listCardSize: listCardSize ?? this.listCardSize,
      cornerStyle: cornerStyle ?? this.cornerStyle,
      shadowMode: shadowMode ?? this.shadowMode,
      contentWidthMode: contentWidthMode ?? this.contentWidthMode,
      defaultLaunchRoute: defaultLaunchRoute ?? this.defaultLaunchRoute,
      glassmorphismEnabled: glassmorphismEnabled ?? this.glassmorphismEnabled,
      glassTransparency: glassTransparency ?? this.glassTransparency,
      fontFamilyId: fontFamilyId ?? this.fontFamilyId,
      fontScale: fontScale ?? this.fontScale,
      fontWeightStep: fontWeightStep ?? this.fontWeightStep,
      tabularNumerals: tabularNumerals ?? this.tabularNumerals,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      appLocale: appLocale ?? this.appLocale,
      titleLanguage: titleLanguage ?? this.titleLanguage,
      preferredStreaming: preferredStreaming ?? this.preferredStreaming,
      coverDubLanguage: coverDubLanguage ?? this.coverDubLanguage,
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
      cacheRetentionDays: cacheRetentionDays ?? this.cacheRetentionDays,
      cacheMaxSizeMb: cacheMaxSizeMb ?? this.cacheMaxSizeMb,
      updatedAt: clearUpdatedAt ? null : (updatedAt ?? this.updatedAt),
      pendingSync: pendingSync ?? this.pendingSync,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }

  Map<String, dynamic> toApiMap() => {
        'theme_mode': themeMode,
        'theme_preset_id': themePresetId,
        'custom_theme_enabled': customThemeEnabled,
        'custom_accent_hex': customAccentHex,
        'custom_secondary_hex': customSecondaryHex,
        'custom_background_hex': customBackgroundHex,
        'custom_foreground_hex': customForegroundHex,
        'custom_text_hex': customTextHex,
        'custom_border_hex': customBorderHex,
        'custom_shadow_hex': customShadowHex,
        'oled_mode': oledMode,
        'high_contrast_mode': highContrastMode,
        'density_mode': densityMode,
        'grid_card_size': gridCardSize,
        'list_card_size': listCardSize,
        'corner_style': cornerStyle,
        'shadow_mode': shadowMode,
        'content_width_mode': contentWidthMode,
        'default_launch_route': defaultLaunchRoute,
        'glassmorphism_enabled': glassmorphismEnabled,
        'glass_transparency': glassTransparency,
        'font_family_id': fontFamilyId,
        'font_scale': fontScale,
        'font_weight_step': fontWeightStep,
        'tabular_numerals': tabularNumerals,
        'reduced_motion': reducedMotion,
        'app_locale': appLocale,
        'title_language': titleLanguage,
        'preferred_streaming': preferredStreaming,
        'cover_dub_language': coverDubLanguage,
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
        'cache_retention_days': cacheRetentionDays,
        'cache_max_size_mb': cacheMaxSizeMb,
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

    final safeCustomAccentHex =
        AppColors.normalizeHexColor(map['custom_accent_hex'] as String?);
    final safeCustomSecondaryHex =
        AppColors.normalizeHexColor(map['custom_secondary_hex'] as String?);
    final safeCustomBackgroundHex =
        AppColors.normalizeHexColor(map['custom_background_hex'] as String?);
    final safeCustomForegroundHex =
        AppColors.normalizeHexColor(map['custom_foreground_hex'] as String?);
    final safeCustomTextHex =
        AppColors.normalizeHexColor(map['custom_text_hex'] as String?);
    final safeCustomBorderHex =
        AppColors.normalizeHexColor(map['custom_border_hex'] as String?);
    final safeCustomShadowHex =
        AppColors.normalizeHexColor(map['custom_shadow_hex'] as String?);
    final hasAnySavedHex =
        safeCustomAccentHex != null ||
        safeCustomSecondaryHex != null ||
        safeCustomBackgroundHex != null ||
        safeCustomForegroundHex != null ||
        safeCustomTextHex != null ||
        safeCustomBorderHex != null ||
        safeCustomShadowHex != null;
    final rawCustomEnabled = map['custom_theme_enabled'];
    final safeCustomThemeEnabled = rawCustomEnabled is bool
        ? rawCustomEnabled
        : hasAnySavedHex;

    final rawDensity = (map['density_mode'] as String?)?.trim();
    final safeDensity = (rawDensity != null && validDensityModes.contains(rawDensity))
        ? rawDensity
        : 'comfortable';

    final rawGridCardSize = (map['grid_card_size'] as String?)?.trim();
    final safeGridCardSize =
        (rawGridCardSize != null && validCardSizes.contains(rawGridCardSize))
            ? rawGridCardSize
            : 'default';

    final rawListCardSize = (map['list_card_size'] as String?)?.trim();
    final safeListCardSize =
        (rawListCardSize != null && validCardSizes.contains(rawListCardSize))
            ? rawListCardSize
            : 'default';

    final rawCorner = (map['corner_style'] as String?)?.trim();
    final safeCorner = (rawCorner != null && validCornerStyles.contains(rawCorner))
        ? rawCorner
        : 'standard';

    final rawShadow = (map['shadow_mode'] as String?)?.trim();
    final safeShadow = (rawShadow != null && validShadowModes.contains(rawShadow))
        ? rawShadow
        : 'standard';

    final rawWidthMode = (map['content_width_mode'] as String?)?.trim();
    final safeWidthMode =
        (rawWidthMode != null && validContentWidthModes.contains(rawWidthMode))
            ? rawWidthMode
            : 'contained';

    final rawLaunchRoute = (map['default_launch_route'] as String?)?.trim();
    final safeLaunchRoute =
        (rawLaunchRoute != null && validLaunchRoutes.contains(rawLaunchRoute))
            ? rawLaunchRoute
            : '/discover';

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

    final rawFontWeightStep = (map['font_weight_step'] as num?)?.toInt() ?? 0;
    final safeFontWeightStep = rawFontWeightStep.clamp(
      UserPreferences.minFontWeightStep,
      UserPreferences.maxFontWeightStep,
    );

    final safeAppLocale = parseAppLocaleCode(map['app_locale'] as String?);

    final rawLang = map['title_language'] as String?;
    final safeLang = const {'Romaji', 'English', 'Native Japanese'}.contains(rawLang)
        ? rawLang!
        : 'Romaji';

    final rawStreaming = (map['preferred_streaming'] as String?)?.trim();
    final safeStreaming =
        (rawStreaming != null && rawStreaming.isNotEmpty) ? rawStreaming : 'Crunchyroll';

    final rawCoverDub = (map['cover_dub_language'] as String?)?.trim();
    final safeCoverDub = (rawCoverDub != null &&
            validCoverDubLanguages.contains(rawCoverDub))
        ? rawCoverDub
        : 'all';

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

    final rawRetention =
        (map['cache_retention_days'] as num?)?.toInt() ?? defaultCacheRetentionDays;
    final safeRetention = validCacheRetentionDays.contains(rawRetention)
        ? rawRetention
        : defaultCacheRetentionDays;

    final rawMaxSizeMb =
        (map['cache_max_size_mb'] as num?)?.toInt() ?? defaultCacheMaxSizeMb;
    final safeMaxSizeMb = validCacheMaxSizeMb.contains(rawMaxSizeMb)
        ? rawMaxSizeMb
        : defaultCacheMaxSizeMb;

    return UserPreferences(
      themeMode: safeMode,
      themePresetId: safePreset,
      customThemeEnabled: safeCustomThemeEnabled,
      customAccentHex: safeCustomAccentHex,
      customSecondaryHex: safeCustomSecondaryHex,
      customBackgroundHex: safeCustomBackgroundHex,
      customForegroundHex: safeCustomForegroundHex,
      customTextHex: safeCustomTextHex,
      customBorderHex: safeCustomBorderHex,
      customShadowHex: safeCustomShadowHex,
      oledMode: map['oled_mode'] as bool? ?? false,
      highContrastMode: map['high_contrast_mode'] as bool? ?? false,
      densityMode: safeDensity,
      gridCardSize: safeGridCardSize,
      listCardSize: safeListCardSize,
      cornerStyle: safeCorner,
      shadowMode: safeShadow,
      contentWidthMode: safeWidthMode,
      defaultLaunchRoute: safeLaunchRoute,
      glassmorphismEnabled: map['glassmorphism_enabled'] as bool? ?? false,
      glassTransparency: safeGlassTransparency,
      fontFamilyId: safeFont,
      fontScale: safeFontScale,
      fontWeightStep: safeFontWeightStep,
      tabularNumerals: map['tabular_numerals'] as bool? ?? false,
      reducedMotion: map['reduced_motion'] as bool? ?? false,
      appLocale: safeAppLocale,
      titleLanguage: safeLang,
      preferredStreaming: safeStreaming,
      coverDubLanguage: safeCoverDub,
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
      cacheRetentionDays: safeRetention,
      cacheMaxSizeMb: safeMaxSizeMb,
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
        EtagCacheInterceptor.instance.clear();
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
    _update(
      (c) => c.copyWith(
        themePresetId: preset.id,
        themeMode: modeStr,
        clearAllCustomColors: true,
      ),
    );
  }

  void setCustomAccentHex(String? hex) {
    final normalized = AppColors.normalizeHexColor(hex);
    if (normalized == null) {
      _update((c) => c.copyWith(clearCustomAccentHex: true));
      return;
    }
    _update(
      (c) => c.copyWith(customThemeEnabled: true, customAccentHex: normalized),
    );
  }

  void setCustomThemeEnabled(bool enabled) {
    _update((c) => c.copyWith(customThemeEnabled: enabled));
  }

  void applySeededCustomPalette({
    required Color background,
    required Color foreground,
    required Color accent,
    required Color secondary,
    required Color text,
    required Color border,
    required Color shadow,
  }) {
    _update(
      (c) => c.copyWith(
        customThemeEnabled: true,
        customBackgroundHex: _colorToHex(background),
        customForegroundHex: _colorToHex(foreground),
        customAccentHex: _colorToHex(accent),
        customSecondaryHex: _colorToHex(secondary),
        customTextHex: _colorToHex(text),
        customBorderHex: _colorToHex(border),
        customShadowHex: _colorToHex(shadow),
      ),
    );
  }

  String? _colorToHex(Color? color) =>
      color == null ? null : AppColors.formatHexColor(color);

  void setCustomAccentColor(Color? color) =>
      setCustomAccentHex(_colorToHex(color));

  void setCustomSecondaryColor(Color? color) {
    final hex = _colorToHex(color);
    _update(
      (c) => hex == null
          ? c.copyWith(clearCustomSecondaryHex: true)
          : c.copyWith(customThemeEnabled: true, customSecondaryHex: hex),
    );
  }

  void setCustomBackgroundColor(Color? color) {
    final hex = _colorToHex(color);
    _update(
      (c) => hex == null
          ? c.copyWith(clearCustomBackgroundHex: true)
          : c.copyWith(customThemeEnabled: true, customBackgroundHex: hex),
    );
  }

  void setCustomForegroundColor(Color? color) {
    final hex = _colorToHex(color);
    _update(
      (c) => hex == null
          ? c.copyWith(clearCustomForegroundHex: true)
          : c.copyWith(customThemeEnabled: true, customForegroundHex: hex),
    );
  }

  void setCustomTextColor(Color? color) {
    final hex = _colorToHex(color);
    _update(
      (c) => hex == null
          ? c.copyWith(clearCustomTextHex: true)
          : c.copyWith(customThemeEnabled: true, customTextHex: hex),
    );
  }

  void setCustomBorderColor(Color? color) {
    final hex = _colorToHex(color);
    _update(
      (c) => hex == null
          ? c.copyWith(clearCustomBorderHex: true)
          : c.copyWith(customThemeEnabled: true, customBorderHex: hex),
    );
  }

  void setCustomShadowColor(Color? color) {
    final hex = _colorToHex(color);
    _update(
      (c) => hex == null
          ? c.copyWith(clearCustomShadowHex: true)
          : c.copyWith(customThemeEnabled: true, customShadowHex: hex),
    );
  }

  void clearAllCustomColors() {
    _update(
      (c) => c.copyWith(
        customThemeEnabled: false,
        clearAllCustomColors: true,
      ),
    );
  }

  void setOledMode(bool enabled) {
    _update((c) => c.copyWith(oledMode: enabled));
  }

  void setHighContrastMode(bool enabled) {
    _update((c) => c.copyWith(highContrastMode: enabled));
  }

  void setDensityMode(String mode) {
    final safe = UserPreferences.validDensityModes.contains(mode)
        ? mode
        : 'comfortable';
    _update((c) => c.copyWith(densityMode: safe));
  }

  void setGridCardSize(String size) {
    final safe =
        UserPreferences.validCardSizes.contains(size) ? size : 'default';
    _update((c) => c.copyWith(gridCardSize: safe));
  }

  void setListCardSize(String size) {
    final safe =
        UserPreferences.validCardSizes.contains(size) ? size : 'default';
    _update((c) => c.copyWith(listCardSize: safe));
  }

  void setCornerStyle(String style) {
    final safe =
        UserPreferences.validCornerStyles.contains(style) ? style : 'standard';
    _update((c) => c.copyWith(cornerStyle: safe));
  }

  void setShadowMode(String mode) {
    final safe = UserPreferences.validShadowModes.contains(mode)
        ? mode
        : 'standard';
    _update((c) => c.copyWith(shadowMode: safe));
  }

  void setFontWeightStep(int step) {
    final safe = step.clamp(
      UserPreferences.minFontWeightStep,
      UserPreferences.maxFontWeightStep,
    );
    _update((c) => c.copyWith(fontWeightStep: safe));
  }

  void setContentWidthMode(String mode) {
    final safe = UserPreferences.validContentWidthModes.contains(mode)
        ? mode
        : 'contained';
    _update((c) => c.copyWith(contentWidthMode: safe));
  }

  void setDefaultLaunchRoute(String route) {
    final safe = UserPreferences.validLaunchRoutes.contains(route)
        ? route
        : '/discover';
    _update((c) => c.copyWith(defaultLaunchRoute: safe));
  }

  void setTabularNumerals(bool enabled) {
    _update((c) => c.copyWith(tabularNumerals: enabled));
  }

  void setReducedMotion(bool enabled) {
    _update((c) => c.copyWith(reducedMotion: enabled));
  }

  void resetWorkspaceStudioDefaults() {
    _update(
      (c) => c.copyWith(
        themeMode: 'dark',
        themePresetId: 'amber',
        clearAllCustomColors: true,
        oledMode: false,
        highContrastMode: false,
        densityMode: 'comfortable',
        gridCardSize: 'default',
        listCardSize: 'default',
        cornerStyle: 'standard',
        shadowMode: 'standard',
        contentWidthMode: 'contained',
        defaultLaunchRoute: '/discover',
        glassmorphismEnabled: false,
        glassTransparency: UserPreferences.defaultGlassTransparency,
        fontFamilyId: 'google_sans',
        fontScale: 1.0,
        fontWeightStep: 0,
        tabularNumerals: false,
        reducedMotion: false,
      ),
    );
  }

  static const Set<String> _studioKeys = {
    'theme_mode',
    'theme_preset_id',
    'custom_theme_enabled',
    'custom_accent_hex',
    'custom_secondary_hex',
    'custom_background_hex',
    'custom_foreground_hex',
    'custom_text_hex',
    'custom_border_hex',
    'custom_shadow_hex',
    'oled_mode',
    'high_contrast_mode',
    'density_mode',
    'grid_card_size',
    'list_card_size',
    'corner_style',
    'shadow_mode',
    'content_width_mode',
    'default_launch_route',
    'glassmorphism_enabled',
    'glass_transparency',
    'font_family_id',
    'font_scale',
    'font_weight_step',
    'tabular_numerals',
    'reduced_motion',
  };

  String exportStudioThemeJson() {
    final map = <String, dynamic>{
      for (final key in _studioKeys) key: state.toApiMap()[key],
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  bool importStudioThemeJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is! Map) return false;
      final incoming = Map<String, dynamic>.from(decoded);
      final hasStudioKey = incoming.keys.any(_studioKeys.contains);
      if (!hasStudioKey) return false;
      final sanitized = <String, dynamic>{};
      for (final key in _studioKeys) {
        if (incoming.containsKey(key)) {
          sanitized[key] = incoming[key];
        }
      }
      _update((current) {
        final merged = <String, dynamic>{
          ...current.toApiMap(),
          ...sanitized,
        };
        return UserPreferences.fromMap(
          merged,
          fallbackUpdatedAt: current.updatedAt,
          pendingSync: current.pendingSync,
        ).copyWith(
          lowPowerMode: current.lowPowerMode,
          cacheRetentionDays: current.cacheRetentionDays,
          cacheMaxSizeMb: current.cacheMaxSizeMb,
        );
      });
      return true;
    } catch (_) {
      return false;
    }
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
    final parsed = parseAppLocaleCode(localeCode);
    if (state.appLocale != parsed) {
      EtagCacheInterceptor.instance.clear();
    }
    _update((c) => c.copyWith(appLocale: parsed));
  }

  void setTitleLanguage(String language) {
    _update((c) => c.copyWith(titleLanguage: language));
  }

  void setPreferredStreaming(String provider) {
    _update((c) => c.copyWith(preferredStreaming: provider));
  }

  void setCoverDubLanguage(String languageCode) {
    final safe = UserPreferences.validCoverDubLanguages.contains(languageCode)
        ? languageCode
        : 'all';
    _update((c) => c.copyWith(coverDubLanguage: safe));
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
    if (state.filter18Plus != enabled) {
      EtagCacheInterceptor.instance.clear();
    }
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

  /// Device-local cache retention window (30, 60, or 90 days); preserved across server syncs.
  Future<void> setCacheRetentionDays(int days) async {
    final safeDays = UserPreferences.validCacheRetentionDays.contains(days)
        ? days
        : UserPreferences.defaultCacheRetentionDays;
    final next = state.copyWith(cacheRetentionDays: safeDays);
    state = next;
    await _persistLocal(next);
    final cache = _ref.read(dataCacheServiceProvider);
    cache.updatePolicy(retentionDays: safeDays);
    await cache.pruneExpiredAndOversized(retentionDays: safeDays);
    await AniMediaCacheManager.instance.enforcePolicy(
      retentionDays: safeDays,
      maxSizeMb: next.cacheMaxSizeMb,
    );
  }

  /// Device-local maximum disk image cache size (e.g. 200 MB); preserved across server syncs.
  Future<void> setCacheMaxSizeMb(int maxMb) async {
    final safeMb = UserPreferences.validCacheMaxSizeMb.contains(maxMb)
        ? maxMb
        : UserPreferences.defaultCacheMaxSizeMb;
    final next = state.copyWith(cacheMaxSizeMb: safeMb);
    state = next;
    await _persistLocal(next);
    await AniMediaCacheManager.instance.enforcePolicy(
      retentionDays: next.cacheRetentionDays,
      maxSizeMb: safeMb,
    );
  }

  Future<void> _pushToServer() async {
    if (!mounted) return;
    if (_ref.read(authStateProvider) is! Authenticated) return;

    final dio = _ref.read(dioProvider);
    final cache = _ref.read(dataCacheServiceProvider);
    final pushedAt = state.updatedAt;
    final payload = state.toApiMap();

    state = state.copyWith(isSyncing: true);
    try {
      final res = await dio.patch('/auth/preferences', data: payload);
      if (!mounted) return;
      final data = res.data as Map<String, dynamic>;
      final rawPrefs = (data['preferences'] as Map<String, dynamic>?) ?? payload;
      // Preserve any keys omitted by older backend schemas so newer local settings
      // (custom colors, shadow depth, font weight) are never wiped after sync.
      final prefsJson = <String, dynamic>{
        ...payload,
        ...rawPrefs,
      };
      if (!prefsJson.containsKey('app_locale')) {
        prefsJson['app_locale'] = state.appLocale;
      }
      final updatedAtStr = data['updated_at'] as String?;
      final serverUpdatedAt = updatedAtStr != null
          ? DateTime.tryParse(updatedAtStr)?.toUtc()
          : DateTime.now().toUtc();

      // If newer edits occurred locally while this push was in flight, do not
      // overwrite them with the older response; let the queued debounce push next.
      if (state.updatedAt != pushedAt) {
        state = state.copyWith(isSyncing: false, pendingSync: true);
        return;
      }

      final synced = UserPreferences.fromMap(
        {
          ...prefsJson,
          'low_power_mode': state.lowPowerMode,
          'cache_retention_days': state.cacheRetentionDays,
          'cache_max_size_mb': state.cacheMaxSizeMb,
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
          final mergedMap = <String, dynamic>{
            ...state.toApiMap(),
            ...remoteMap,
          };
          if (!mergedMap.containsKey('app_locale')) {
            mergedMap['app_locale'] = state.appLocale;
          }
          mergedMap['low_power_mode'] = state.lowPowerMode;
          mergedMap['cache_retention_days'] = state.cacheRetentionDays;
          mergedMap['cache_max_size_mb'] = state.cacheMaxSizeMb;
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
