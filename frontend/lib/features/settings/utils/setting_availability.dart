import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';

/// Centralized platform and runtime/admin availability guards for Settings.
class SettingAvailability {
  SettingAvailability._();

  static bool isWeb({bool? isWebOverride}) => isWebOverride ?? kIsWeb;

  static TargetPlatform currentPlatform({TargetPlatform? platformOverride}) =>
      platformOverride ?? defaultTargetPlatform;

  static bool isNativeAndroid({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      !isWeb(isWebOverride: isWebOverride) &&
      currentPlatform(platformOverride: platformOverride) ==
          TargetPlatform.android;

  static bool isNativeIOS({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      !isWeb(isWebOverride: isWebOverride) &&
      currentPlatform(platformOverride: platformOverride) == TargetPlatform.iOS;

  static bool isNativeMobile({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      isNativeAndroid(
        isWebOverride: isWebOverride,
        platformOverride: platformOverride,
      ) ||
      isNativeIOS(
        isWebOverride: isWebOverride,
        platformOverride: platformOverride,
      );

  static bool isLinuxDesktop({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      !isWeb(isWebOverride: isWebOverride) &&
      currentPlatform(platformOverride: platformOverride) == TargetPlatform.linux;

  /// Whether an entire [SettingCategory] is active under current admin [flags].
  static bool isCategoryAvailable(
    SettingCategory category, {
    required FeatureFlagsState flags,
  }) {
    switch (category) {
      case SettingCategory.notifications:
        return flags.isNotificationsEnabled;
      default:
        return true;
    }
  }

  static List<SettingCategory> visibleCategories({
    required FeatureFlagsState flags,
  }) {
    return SettingCategory.values
        .where((category) => isCategoryAvailable(category, flags: flags))
        .toList();
  }

  /// AniList OAuth linking availability on Account Settings.
  static bool isAniListSyncAvailable(FeatureFlagsState flags) =>
      flags.isEnabled('anilist_sync_enabled', defaultValue: true);

  /// Whether real-time `BackdropFilter` glass blur executes on this device.
  static bool supportsRealtimeGlassBlur({
    required bool lowPowerMode,
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      !lowPowerMode;

  /// Whether Content Canvas Max-Width toggle has any visual effect at this width.
  static bool supportsContentWidthToggle(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;

  /// Filters startup launch routes by enabled feature flags.
  static List<String> availableLaunchRoutes(FeatureFlagsState flags) {
    return UserPreferences.validLaunchRoutes.where((route) {
      switch (route) {
        case '/community':
          return flags.isFeedEnabled || flags.isSocialEnabled;
        case '/feed':
          return flags.isFeedEnabled;
        case '/social':
          return flags.isSocialEnabled;
        case '/schedule':
          return flags.isPageEnabled('schedule');
        default:
          return true;
      }
    }).toList();
  }

  /// Whether Auto-Play Trailers is relevant (trailer section enabled on detail page).
  static bool isAutoPlayTrailersAvailable(FeatureFlagsState flags) =>
      flags.isDetailSectionEnabled('trailer');

  /// Browser Extension & Local Desktop Watcher tokens apply on Desktop and Web.
  static bool supportsExtensionAndWatcherTokens({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      !isNativeMobile(
        isWebOverride: isWebOverride,
        platformOverride: platformOverride,
      );

  /// Native OS alert delivery & permission checks are only available outside Web.
  static bool supportsOsNativeNotifications({bool? isWebOverride}) =>
      !isWeb(isWebOverride: isWebOverride);

  /// Scheduled episode lead-time alerts require enabled notifications & non-Web/Linux OS.
  static bool supportsScheduledReminders({
    required FeatureFlagsState flags,
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      flags.isNotificationsEnabled &&
      !isWeb(isWebOverride: isWebOverride) &&
      !isLinuxDesktop(
        isWebOverride: isWebOverride,
        platformOverride: platformOverride,
      );

  /// Custom LAN/localhost HTTP backend switching is excluded on Web (HTTPS Mixed Content).
  static bool supportsLocalBackendConfig({bool? isWebOverride}) =>
      !isWeb(isWebOverride: isWebOverride);

  /// `10.0.2.2` loopback preset applies specifically to Android emulators.
  static bool supportsAndroidEmulatorPreset({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) =>
      isNativeAndroid(
        isWebOverride: isWebOverride,
        platformOverride: platformOverride,
      );
}
